package vn.fpt.campusstay.service.maintenance;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.service.assignment.Residences;
import vn.fpt.campusstay.security.AuthenticatedUser;
import vn.fpt.campusstay.security.BlockScope;
import vn.fpt.campusstay.security.CurrentUser;
import vn.fpt.campusstay.security.Role;
import vn.fpt.campusstay.service.auth.UserDirectory;
import vn.fpt.campusstay.service.inventory.MaintenanceLocks;
import vn.fpt.campusstay.service.inventory.RoomThings;
import vn.fpt.campusstay.service.setting.Lookups;
import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.repository.maintenance.RequestStore;

/**
 * The student's view of Maintenance Requests (reporting and the life cycle are {@link MaintenanceActions}), and the
 * option lists both portals use.
 */
@Service
public class MaintenanceService {

    public record StaffOption(String id, String name, List<String> skills) {
    }

    /**
     * Something of the student's Room a request may name: {@code kind} ITEM or FIXTURE; {@code openRequest} the code of
     * the request already open on it (no second one), or null.
     */
    public record ThingOption(String kind, String id, String label, String labelVi, String condition,
            String openRequest) {
    }

    /** {@code things}: what the student may report in their Room and Bed (empty for staff and non-residents). */
    public record Options(List<String> categories, List<String> locations, List<String> priorities,
            List<StaffOption> staff, List<ThingOption> things) {
    }

    public record Photo(String name, byte[] bytes) {
    }

    public record StudentEvent(String who, Instant at, String message) {
    }

    public record StudentView(String id, String title, String status, String room, String category, String location,
            Instant reportedAt, String assignee, String visitWindow, String description, List<StudentEvent> events,
            boolean reportedByYou, boolean toConfirm, String cancelReason, String kind,
            MaintenanceDeskService.Target target) {
    }

    static final String MAINTENANCE = "MAINTENANCE";

    private final RequestStore requests;
    private final CurrentUser currentUser;
    private final BlockScope blockScope;
    private final Residences residences;
    private final UserDirectory users;
    private final Lookups lookups;
    private final RoomThings things;
    private final MaintenanceLocks locks;

    public MaintenanceService(RequestStore requests, CurrentUser currentUser, BlockScope blockScope,
            Residences residences, UserDirectory users, Lookups lookups, RoomThings things, MaintenanceLocks locks) {
        this.requests = requests;
        this.currentUser = currentUser;
        this.blockScope = blockScope;
        this.residences = residences;
        this.users = users;
        this.lookups = lookups;
        this.things = things;
        this.locks = locks;
    }

    /** @param forWhom {@code student} or {@code staff}; the staff list needs a back-office user */
    @Transactional(readOnly = true)
    public Options options(String forWhom) {
        AuthenticatedUser user = currentUser.get();
        List<String> categories = labels("MAINTENANCE_CATEGORY");
        List<String> locations = labels("MAINTENANCE_LOCATION");
        if (!"staff".equalsIgnoreCase(forWhom == null ? "" : forWhom.trim()) || !user.role().isBackOffice()) {
            List<ThingOption> furniture = user.role() != Role.STUDENT ? List.of()
                    : residences.current(user.userId()).filter(Residences.Residence::resident)
                            .map(this::thingsOf).orElse(List.of());
            return new Options(categories, locations, List.of(), List.of(), furniture);
        }
        return new Options(categories, locations, RequestStore.PRIORITY_LABELS, staffOptions(blockScope.resolve(null).ids()),
                List.of());
    }

    /** The staff of these Blocks, maintenance handlers first, each with the kinds of work they handle. */
    List<StaffOption> staffOptions(Collection<Long> buildingIds) {
        List<Lookups.Lookup> handles = lookups.list("STAFF_HANDLE");
        Map<String, String> handleLabels = handles.stream()
                .collect(Collectors.toMap(Lookups.Lookup::code, Lookups.Lookup::label));
        List<String> order = handles.stream().map(Lookups.Lookup::code).toList();
        return users.staffOf(buildingIds).stream()
                .sorted(Comparator.comparing((UserDirectory.StaffMember m) -> !m.handles().contains(MAINTENANCE))
                        .thenComparing(UserDirectory.StaffMember::name))
                .map(m -> new StaffOption(String.valueOf(m.userId()), m.name(), m.handles().stream()
                        .filter(handleLabels::containsKey)
                        .sorted(Comparator.comparing((String h) -> !h.equals(MAINTENANCE)).thenComparing(order::indexOf))
                        .map(handleLabels::get).toList()))
                .toList();
    }

    /** The things of the student's Room: the items of their own Bed, the shared items and the fixtures. */
    private List<ThingOption> thingsOf(Residences.Residence home) {
        Map<String, String> open = locks.openInRoom(home.roomId());
        return things.thingsOf(home.roomId()).stream()
                .filter(t -> !t.personal() || Objects.equals(t.bedId(), home.bedId()))
                .map(t -> new ThingOption(t.kind(), String.valueOf(t.id()), t.label(), t.labelVi(), t.condition(),
                        open.get(t.kind() + t.id())))
                .toList();
    }

    @Transactional(readOnly = true)
    public StudentView studentView(String idOrCode) {
        long me = currentUser.require(Role.STUDENT).userId();
        RequestStore.Request r = visible(idOrCode, false);
        List<RequestStore.Event> history = requests.events(r.id()).stream().filter(e -> !e.internal()).toList();
        List<Long> people = new ArrayList<>(history.stream().map(RequestStore.Event::actorId)
                .filter(Objects::nonNull).toList());
        if (r.assigneeId() != null) {
            people.add(r.assigneeId());
        }
        Map<Long, String> names = users.displayNames(Set.copyOf(people));
        return new StudentView(r.code(), r.title(), RequestStore.statusLabel(r.status()), r.roomCode(),
                label("MAINTENANCE_CATEGORY", r.category()), label("MAINTENANCE_LOCATION", r.location()), r.reportedAt(),
                r.assigneeId() == null ? null : names.get(r.assigneeId()),
                RequestStore.visitWindow(r.visitStart(), r.visitEnd()), r.description(),
                history.stream().map(e -> new StudentEvent(e.actorId() == null ? "CampusStay" : names.get(e.actorId()),
                        e.at(), e.message() != null ? e.message() : e.text())).toList(),
                r.reporterId() == me, me == (r.confirmBy() == null ? -1 : r.confirmBy())
                        && r.status().equals("AWAITING_CONFIRMATION"), r.cancelReason(), r.kind(),
                MaintenanceDeskService.Target.of(things, r));
    }

    /** A request the signed-in student reported or is asked to confirm; anyone else's is 404. */
    private RequestStore.Request visible(String idOrCode, boolean lock) {
        long me = currentUser.require(Role.STUDENT).userId();
        return requests.find(idOrCode, lock).filter(r -> r.reporterId() == me && !r.status().equals("DRAFT")
                        || Objects.equals(r.confirmBy(), me))
                .orElseThrow(() -> ApiException.notFound("This Maintenance Request does not exist."));
    }

    private List<String> labels(String listKey) {
        return lookups.list(listKey).stream().map(Lookups.Lookup::label).toList();
    }

    String label(String listKey, String code) {
        return lookups.find(listKey, code).map(Lookups.Lookup::label).orElse(code);
    }
}
