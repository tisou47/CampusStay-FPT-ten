package vn.fpt.campusstay.service.maintenance;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;

import org.springframework.context.ApplicationEventPublisher;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.common.file.FileStore;
import vn.fpt.campusstay.event.MaintenanceReported;
import vn.fpt.campusstay.event.MaintenanceStaffNotice;
import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.exception.FieldErrors;
import vn.fpt.campusstay.repository.maintenance.RequestStore;
import vn.fpt.campusstay.security.AuthenticatedUser;
import vn.fpt.campusstay.security.BlockScope;
import vn.fpt.campusstay.security.CurrentUser;
import vn.fpt.campusstay.security.Permission;
import vn.fpt.campusstay.security.Role;
import vn.fpt.campusstay.service.assignment.CheckInFindings;
import vn.fpt.campusstay.service.assignment.ThingCharges;
import vn.fpt.campusstay.service.assignment.Residences;
import vn.fpt.campusstay.service.auth.StaffShifts;
import vn.fpt.campusstay.service.auth.UserDirectory;
import vn.fpt.campusstay.service.inventory.RoomThings;
import vn.fpt.campusstay.service.setting.Parameters;

/**
 * The life cycle of a Maintenance Request (spec 2026-12-07 §3): one request per thing (a furniture item or a fixture),
 * Draft → Created → In progress → Awaiting confirmation → Completed, or Cancelled. An open request (Created or In
 * progress) holds the thing at Needs repair or Missing; done sets it fine again, cancel puts back what it was.
 */
@Service
public class MaintenanceActions {

    public record CreateCommand(String targetKind, String targetId, String kind, String description, String urgency,
            String draft, String handoverId, String staffMayEnter, List<MaintenanceService.Photo> photos) {
    }

    public record Created(String id, String status) {
    }

    /** A request waiting for its student's confirmation that a Manager may close. */
    public record Awaiting(String id, String room, String title, Instant resolvedAt, String confirmBy,
            boolean confirmerLeft) {
    }

    private static final Set<String> PLUMBING = Set.of("TOILET", "WASHBASIN", "WATER_PIPES");
    private static final Set<String> SANITARY = Set.of("TOILET", "WASHBASIN");

    private final JdbcClient jdbc;
    private final RequestStore requests;
    private final MaintenanceRequests port;
    private final CurrentUser currentUser;
    private final BlockScope blockScope;
    private final Residences residences;
    private final RoomThings things;
    private final CheckInFindings findings;
    private final ThingCharges charges;
    private final MaintenanceSupply supplies;
    private final UserDirectory users;
    private final StaffShifts shifts;
    private final Parameters parameters;
    private final FileStore files;
    private final RequestAudience audience;
    private final ApplicationEventPublisher events;
    private final Clock clock;

    MaintenanceActions(JdbcClient jdbc, RequestStore requests, MaintenanceRequests port, CurrentUser currentUser,
            BlockScope blockScope, Residences residences, RoomThings things, CheckInFindings findings,
            ThingCharges charges, MaintenanceSupply supplies, UserDirectory users, StaffShifts shifts, Parameters parameters, FileStore files,
            RequestAudience audience, ApplicationEventPublisher events, Clock clock) {
        this.jdbc = jdbc;
        this.requests = requests;
        this.port = port;
        this.currentUser = currentUser;
        this.blockScope = blockScope;
        this.residences = residences;
        this.things = things;
        this.findings = findings;
        this.charges = charges;
        this.supplies = supplies;
        this.users = users;
        this.shifts = shifts;
        this.parameters = parameters;
        this.files = files;
        this.audience = audience;
        this.events = events;
        this.clock = clock;
    }

    // ---------------------------------------------------------------- create and submit

    @Transactional
    public Created create(CreateCommand cmd) {
        AuthenticatedUser user = currentUser.get();
        boolean student = user.role() == Role.STUDENT;
        if (!student) {
            currentUser.require(Permission.PROCESS_MAINTENANCE);
        }
        FieldErrors errors = new FieldErrors();
        String targetKind = cmd.targetKind() == null ? "" : cmd.targetKind().trim().toUpperCase();
        errors.check(Set.of(RoomThings.ITEM, RoomThings.FIXTURE).contains(targetKind), "targetKind",
                "Choose a furniture item or a fixture.");
        Long targetId = number(cmd.targetId());
        errors.check(targetId != null, "targetId", "Choose what needs repair.");
        String kind = cmd.kind() == null || cmd.kind().isBlank() ? "REPAIR" : cmd.kind().trim().toUpperCase();
        errors.check(kind.equals("REPAIR") || kind.equals("MISSING") && targetKind.equals(RoomThings.ITEM), "kind",
                "Choose Needs repair, or Missing for a furniture item.");
        String description = cmd.description() == null ? "" : cmd.description().trim();
        errors.check(!description.isEmpty(), "description", "Describe the problem.");
        errors.check(description.length() <= 2000, "description", "Keep the description under 2,000 characters.");
        String urgency = RequestStore.urgencyCode(cmd.urgency() == null ? "Normal" : cmd.urgency()).orElse(null);
        errors.check(urgency != null, "urgency", "Choose Normal or Urgent.");
        List<MaintenanceService.Photo> photos = cmd.photos() == null ? List.of()
                : cmd.photos().stream().filter(p -> p.bytes() != null && p.bytes().length > 0).toList();
        int maxPhotos = parameters.intValue("upload.max_photos");
        long maxBytes = parameters.intValue("upload.max_photo_mb") * 1024L * 1024L;
        errors.check(photos.size() <= maxPhotos, "photos", "Attach at most " + maxPhotos + " photos.");
        errors.check(photos.stream().allMatch(p -> p.bytes().length <= maxBytes), "photos",
                "Each photo must be " + parameters.intValue("upload.max_photo_mb") + " MB or smaller.");
        Long handoverId = number(cmd.handoverId());
        errors.check(cmd.handoverId() == null || cmd.handoverId().isBlank() || handoverId != null, "handoverId",
                "Choose a line of a check-in report.");
        errors.throwIfAny();

        RoomThings.Thing thing = things.thing(targetKind, targetId);
        Long termId = null;
        Long bedId = thing.bedId();
        String source;
        Long confirmBy = null;
        boolean draft = false;
        if (student) {
            Residences.Residence home = residences.current(user.userId()).filter(Residences.Residence::resident)
                    .orElseThrow(() -> ApiException.conflict("NOT_CHECKED_IN",
                            "You can report a problem once you have checked in to your Room."));
            if (!Objects.equals(thing.roomId(), home.roomId()) || thing.personal() && !Objects.equals(thing.bedId(),
                    home.bedId())) {
                throw ApiException.forbidden("NOT_YOUR_ROOM", "Choose something of your own Room or Bed.");
            }
            source = "STUDENT";
            confirmBy = user.userId();
            termId = home.termId();
            bedId = home.bedId();
        } else {
            requireBlock(thing.buildingId());
            draft = Boolean.parseBoolean(cmd.draft() == null ? "false" : cmd.draft().trim());
            source = handoverId != null ? "CHECK_IN" : "STAFF";
        }
        if (locked(targetKind, targetId)) {
            throw alreadyOpen();
        }

        Instant now = Instant.now(clock);
        String category = targetKind.equals(RoomThings.ITEM) ? "FURNITURE"
                : PLUMBING.contains(thing.code()) ? "PLUMBING" : "ELECTRICAL";
        String location = targetKind.equals(RoomThings.FIXTURE) && SANITARY.contains(thing.code()) ? "BATHROOM" : "ROOM";
        String roomCode = thing.roomId() != null ? roomCode(thing.roomId()) : storeCode(thing.buildingId());
        record Inserted(long id, String code) {
        }
        Inserted row = jdbc.sql("""
                WITH next AS (SELECT nextval(pg_get_serial_sequence('mnt_request', 'id')) AS id)
                INSERT INTO mnt_request (id, code, term_id, room_id, bed_id, building_id, room_code, reporter_id, source,
                                         title, description, category, location, urgency, priority, staff_may_enter,
                                         reported_at, furniture_item_id, room_fixture_id, kind, status, handover_id,
                                         confirm_by)
                OVERRIDING SYSTEM VALUE
                SELECT id, 'MR-' || lpad(id::text, greatest(6, length(id::text)), '0'), :term, :room, :bed, :building,
                       :roomCode, :reporter, :source, :title, :description, :category, :location, :urgency, :priority,
                       :mayEnter, :now, :item, :fixture, :kind, 'DRAFT', :handover, :confirmBy
                FROM next
                RETURNING id, code
                """)
                .param("term", termId).param("room", thing.roomId()).param("bed", thing.personal() ? bedId : null)
                .param("building", thing.buildingId()).param("roomCode", roomCode).param("reporter", user.userId())
                .param("source", source).param("title", title(thing))
                .param("description", description).param("category", category).param("location", location)
                .param("urgency", urgency).param("priority", urgency.equals("URGENT") ? "HIGH" : "MEDIUM")
                .param("mayEnter", Boolean.parseBoolean(cmd.staffMayEnter() == null ? "false" : cmd.staffMayEnter().trim()))
                .param("now", Timestamp.from(now))
                .param("item", targetKind.equals(RoomThings.ITEM) ? targetId : null)
                .param("fixture", targetKind.equals(RoomThings.FIXTURE) ? targetId : null).param("kind", kind)
                .param("handover", handoverId).param("confirmBy", confirmBy)
                .query((rs, i) -> new Inserted(rs.getLong("id"), rs.getString("code"))).single();
        for (MaintenanceService.Photo photo : photos) {
            long fileId = files.store("mnt", photo.name(), photo.bytes(), FileStore.IMAGES, user.userId()).id();
            jdbc.sql("INSERT INTO mnt_request_photo (request_id, file_id) VALUES (:request, :file)")
                    .param("request", row.id()).param("file", fileId).update();
        }
        requests.event(row.id(), user.userId(), user.role().name(), "Draft saved", null, true, now);
        if (draft) {
            return new Created(row.code(), RequestStore.statusLabel("DRAFT"));
        }
        submit(load(String.valueOf(row.id())), user, now);
        return new Created(row.code(), RequestStore.statusLabel("SUBMITTED"));
    }

    /** Staff send their draft: the same checks as a new request, made now. */
    @Transactional
    public void submitDraft(String idOrCode) {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        RequestStore.Request r = load(idOrCode);
        requireBlock(r.buildingId());
        if (!r.status().equals("DRAFT")) {
            throw wrongStatus();
        }
        if (r.reporterId() != user.userId() && !manager(user)) {
            throw ApiException.forbidden("NOT_YOUR_DRAFT", "Only who wrote the draft or a Manager can send it.");
        }
        if (locked(r.targetKind(), r.targetId())) {
            throw alreadyOpen();
        }
        submit(r, user, Instant.now(clock));
    }

    /**
     * Draft → Created. Staff need the Room empty now, or a check-in report line that found the thing broken (that
     * report's student then confirms the fix). The thing is held at Needs repair or Missing until the request ends.
     */
    private void submit(RequestStore.Request r, AuthenticatedUser user, Instant now) {
        RoomThings.Thing thing = things.thing(r.targetKind(), r.targetId());
        Long confirmBy = r.confirmBy();
        if (!r.source().equals("STUDENT")) {
            if (r.handoverId() != null) {
                CheckInFindings.Finding finding = findings.find(r.handoverId(), r.targetKind(), r.targetId())
                        .orElseThrow(() -> FieldErrors.single("handoverId",
                                "This check-in report did not find this thing broken."));
                confirmBy = finding.studentId();
            } else if (thing.roomId() != null && !audience.residentsOf(thing.roomId()).isEmpty()) {
                throw ApiException.conflict("ROOM_OCCUPIED", "Students live in this Room: they report its problems,"
                        + " or open the request from a line of their check-in report.");
            }
        }
        String held = "MISSING".equals(r.kind()) ? "MISSING" : "NEEDS_REPAIR";
        try {
            jdbc.sql("""
                    UPDATE mnt_request SET status = 'SUBMITTED', prev_condition = :prev, confirm_by = :confirmBy,
                           reported_at = :now, version = version + 1
                    WHERE id = :id
                    """).param("prev", thing.condition()).param("confirmBy", confirmBy)
                    .param("now", Timestamp.from(now)).param("id", r.id()).update();
        } catch (DuplicateKeyException e) {
            throw alreadyOpen();
        }
        things.setCondition(r.targetKind(), r.targetId(), held, r.code(), r.id(), user.userId());
        logThing(r, "Request " + r.code() + " created", user.userId());
        requests.event(r.id(), user.userId(), user.role().name(), "Request created", null, false, now);
        events.publishEvent(new MaintenanceReported(r.id(), r.code(), r.buildingId(), r.category(), r.urgency()));
    }

    // ---------------------------------------------------------------- work

    /** Staff of the Block who handle maintenance take a Created request for themselves. */
    @Transactional
    public void take(String idOrCode) {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        RequestStore.Request r = load(idOrCode);
        requireBlock(r.buildingId());
        if (user.role() != Role.STAFF) {
            throw ApiException.forbidden("STAFF_ONLY", "Staff take requests; a Manager assigns them.");
        }
        if (!r.status().equals("SUBMITTED")) {
            throw wrongStatus();
        }
        if (!handlesMaintenance(user.userId(), r.buildingId())) {
            throw ApiException.forbidden("NOT_MAINTENANCE_STAFF", "Only maintenance Staff of this Block take requests.");
        }
        port.assign(r.id(), user.userId(), "taken", user.userId(), user.role().name());
    }

    /** A Manager gives the request to any Staff member of its Block (also to move it from one to another). */
    @Transactional
    public void assign(String idOrCode, Long staffId) {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        RequestStore.Request r = load(idOrCode);
        requireBlock(r.buildingId());
        if (!manager(user)) {
            throw ApiException.forbidden("MANAGER_ONLY", "Only a Manager assigns a request.");
        }
        if (!r.open()) {
            throw wrongStatus();
        }
        if (staffId == null || users.staffOf(List.of(r.buildingId())).stream().noneMatch(m -> m.userId() == staffId)) {
            throw FieldErrors.single("staffId", "Choose a staff member of this Block.");
        }
        port.assign(r.id(), staffId, "assigned", user.userId(), user.role().name());
        events.publishEvent(new MaintenanceStaffNotice(List.of(staffId), "MAINTENANCE_ASSIGNED", r.code(), r.title()));
    }

    /**
     * The work is done: the thing is fine again; damage by students is charged from its last record. The student who
     * reported it (or whose check-in found it) confirms; a request nobody confirms is completed now.
     */
    @Transactional
    public void done(String idOrCode, String cause, String note) {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        RequestStore.Request r = load(idOrCode);
        requireBlock(r.buildingId());
        if (!r.status().equals("IN_PROGRESS")) {
            throw wrongStatus();
        }
        if (!Objects.equals(r.assigneeId(), user.userId()) && !manager(user)) {
            throw ApiException.forbidden("NOT_IN_CHARGE", "Only the person in charge or a Manager finishes a request.");
        }
        if ("REQUESTED".equals(r.supplyStatus()) || "DELIVERED".equals(r.supplyStatus())) {
            throw ApiException.conflict("SUPPLY_PENDING", "Receive the replacement before you finish the request.");
        }
        // A Missing item is done only once replaced; an item found again is a cancel, not a repair.
        if ("MISSING".equals(r.kind()) && !"RECEIVED".equals(r.supplyStatus())) {
            throw ApiException.conflict("SUPPLY_NEEDED", "A missing item is done once its replacement is received. If it was found, cancel the request.");
        }
        if (!"STUDENT_DAMAGE".equals(cause) && !"WEAR".equals(cause)) {
            throw FieldErrors.single("cause", "Choose the cause: damaged by students or wear.");
        }
        String text = note == null || note.isBlank() ? null : note.trim();
        if (text != null && text.length() > 500) {
            throw FieldErrors.single("note", "Keep the note under 500 characters.");
        }
        Instant now = Instant.now(clock);
        String fine = r.targetKind().equals(RoomThings.FIXTURE) ? "OK" : "USABLE";
        if (!"RECEIVED".equals(r.supplyStatus())) { // replaced: the old item already left (Lost or in the store)
            things.setCondition(r.targetKind(), r.targetId(), fine, "Repaired: " + r.code(), r.id(), user.userId());
        }
        String status = r.confirmBy() != null ? "AWAITING_CONFIRMATION" : "COMPLETED";
        jdbc.sql("""
                UPDATE mnt_request SET status = :status, cause = :cause, resolved_at = :now,
                       completed_at = CASE WHEN :status = 'COMPLETED' THEN CAST(:now AS timestamptz) END, version = version + 1
                WHERE id = :id
                """).param("status", status).param("cause", cause).param("now", Timestamp.from(now))
                .param("id", r.id()).update();
        String charged = "";
        if (cause.equals("STUDENT_DAMAGE")) {
            boolean found = "CHECK_IN".equals(r.source()) && r.confirmBy() != null;
            long amount = charges.chargeRequest(r.targetKind(), r.targetId(), r.roomId(),
                    r.bedId() == null ? 0 : r.bedId(),
                    "MISSING".equals(r.kind()) ? "MISSING" : "NEEDS_REPAIR", r.reportedAt(), found ? r.confirmBy() : 0,
                    r.handoverId() == null ? 0 : r.handoverId(), r.id(), r.code());
            charged = amount > 0 ? " · charged " + amount : "";
        }
        logThing(r, "Request " + r.code() + " done", user.userId());
        requests.event(r.id(), user.userId(), user.role().name(), "Done: "
                + (cause.equals("WEAR") ? "wear" : "damaged by students" + charged), text, false, now);
        audience.notify(r, RequestStore.statusLabel(status), text);
    }

    /** The student confirms the fix. */
    @Transactional
    public void confirm(String idOrCode) {
        long me = currentUser.require(Role.STUDENT).userId();
        RequestStore.Request r = requests.find(idOrCode, true).filter(x -> Objects.equals(x.confirmBy(), me))
                .orElseThrow(() -> ApiException.notFound("This Maintenance Request does not exist."));
        if (!r.status().equals("AWAITING_CONFIRMATION")) {
            throw wrongStatus();
        }
        complete(r, me, "STUDENT", "Fix confirmed by the student");
    }

    /** A Manager closes a request its student did not confirm. */
    @Transactional
    public void close(String idOrCode) {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        RequestStore.Request r = load(idOrCode);
        requireBlock(r.buildingId());
        if (!manager(user)) {
            throw ApiException.forbidden("MANAGER_ONLY", "Only a Manager closes a request.");
        }
        if (!r.status().equals("AWAITING_CONFIRMATION")) {
            throw wrongStatus();
        }
        complete(r, user.userId(), user.role().name(), "Closed by the Manager");
    }

    private void complete(RequestStore.Request r, long by, String role, String text) {
        Instant now = Instant.now(clock);
        jdbc.sql("UPDATE mnt_request SET status = 'COMPLETED', completed_at = :now, version = version + 1 WHERE id = :id")
                .param("now", Timestamp.from(now)).param("id", r.id()).update();
        requests.event(r.id(), by, role, text, null, false, now);
    }

    /**
     * Cancels with a reason. Draft and Created: who wrote it or a Manager; In progress: who is in charge or a Manager
     * (never a student). The thing goes back to what it was before the request.
     */
    @Transactional
    public void cancel(String idOrCode, String reason) {
        AuthenticatedUser user = currentUser.get();
        String why = reason == null ? "" : reason.trim();
        if (why.isEmpty() || why.length() > 300) {
            throw FieldErrors.single("reason", "Give the reason, under 300 characters.");
        }
        RequestStore.Request r;
        if (user.role() == Role.STUDENT) {
            r = requests.find(idOrCode, true).filter(x -> x.reporterId() == user.userId()
                    || Objects.equals(x.confirmBy(), user.userId()))
                    .orElseThrow(() -> ApiException.notFound("This Maintenance Request does not exist."));
        } else {
            currentUser.require(Permission.PROCESS_MAINTENANCE);
            r = load(idOrCode);
            requireBlock(r.buildingId());
        }
        boolean allowed = switch (r.status()) {
            case "DRAFT", "SUBMITTED" -> r.reporterId() == user.userId() || manager(user);
            case "IN_PROGRESS" -> user.role() != Role.STUDENT
                    && (Objects.equals(r.assigneeId(), user.userId()) || manager(user));
            default -> throw wrongStatus();
        };
        if (!allowed) {
            throw ApiException.forbidden("CANNOT_CANCEL", "You cannot cancel this request.");
        }
        supplies.release(r);
        Instant now = Instant.now(clock);
        jdbc.sql("""
                UPDATE mnt_request SET status = 'CANCELLED', cancel_reason = :why, cancelled_at = :now,
                       version = version + 1
                WHERE id = :id
                """).param("why", why).param("now", Timestamp.from(now)).param("id", r.id()).update();
        if (!r.status().equals("DRAFT") && r.prevCondition() != null) {
            things.setCondition(r.targetKind(), r.targetId(), r.prevCondition(), "Cancelled: " + r.code(), r.id(),
                    user.userId());
            logThing(r, "Request " + r.code() + " cancelled", user.userId());
        }
        requests.event(r.id(), user.userId(), user.role().name(), "Cancelled", why, false, now);
        if (!r.status().equals("DRAFT")) {
            audience.notify(r, RequestStore.statusLabel("CANCELLED"), why);
        }
    }

    /**
     * Requests waiting for a student's confirmation that a Manager may close: older than
     * {@code maintenance.confirm_wait_days}, or whose student no longer lives in the Room.
     */
    @Transactional(readOnly = true)
    public List<Awaiting> awaitingConfirmation(String block) {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        if (!manager(user)) {
            throw ApiException.forbidden("MANAGER_ONLY", "Only a Manager closes requests.");
        }
        Instant before = Instant.now(clock).minus(Duration.ofDays(parameters.intValue("maintenance.confirm_wait_days")));
        List<RequestStore.Request> rows = jdbc.sql("""
                SELECT * FROM mnt_request WHERE status = 'AWAITING_CONFIRMATION' AND building_id IN (:scope)
                ORDER BY resolved_at, id
                """).param("scope", List.copyOf(blockScope.resolve(block).ids())).query(RequestStore::request).list();
        Map<Long, Residences.Residence> homes = residences.current(rows.stream().map(RequestStore.Request::confirmBy)
                .filter(Objects::nonNull).toList());
        Map<Long, String> names = users.displayNames(rows.stream().map(RequestStore.Request::confirmBy)
                .filter(Objects::nonNull).toList());
        return rows.stream().map(r -> {
            Residences.Residence home = homes.get(r.confirmBy());
            boolean left = home == null || !home.resident() || home.roomId() != r.roomId();
            return left || r.resolvedAt() == null || r.resolvedAt().isBefore(before)
                    ? new Awaiting(r.code(), r.roomCode(), r.title(), r.resolvedAt(), names.get(r.confirmBy()), left)
                    : null;
        }).filter(Objects::nonNull).toList();
    }

    // ---------------------------------------------------------------- helpers

    /** A Staff member who handles maintenance in the Block (the MAINTENANCE handle). */
    boolean handlesMaintenance(long userId, long buildingId) {
        return users.staffOf(List.of(buildingId)).stream()
                .anyMatch(m -> m.userId() == userId && m.handles().contains(MaintenanceService.MAINTENANCE));
    }

    /** Staff see the Created requests of their Blocks on a day they work and handle maintenance. */
    boolean seesQueue(long userId) {
        return shifts.nowOf(userId).today() != null && users.staffOf(blockScope.resolve(null).ids()).stream()
                .anyMatch(m -> m.userId() == userId && m.handles().contains(MaintenanceService.MAINTENANCE));
    }

    private static boolean manager(AuthenticatedUser user) {
        return user.role() == Role.MANAGER || user.role() == Role.ADMIN;
    }

    private RequestStore.Request load(String idOrCode) {
        return requests.find(idOrCode, true)
                .orElseThrow(() -> ApiException.notFound("This Maintenance Request does not exist."));
    }

    private void requireBlock(long buildingId) {
        if (!blockScope.resolve(null).ids().contains(buildingId)) {
            throw ApiException.forbidden("BLOCK_OUT_OF_SCOPE", "You do not have access to this Block.");
        }
    }

    private boolean locked(String kind, Long id) {
        return jdbc.sql("SELECT count(*) FROM mnt_request WHERE status IN ('SUBMITTED', 'IN_PROGRESS') AND "
                + (RoomThings.FIXTURE.equals(kind) ? "room_fixture_id" : "furniture_item_id") + " = :id")
                .param("id", id).query(Long.class).single() > 0;
    }

    private void logThing(RequestStore.Request r, String text, long by) {
        if (r.roomId() > 0) {
            things.logRoom(r.roomId(), r.roomFixtureId(), "REQUEST", text, null, r.id(), by);
        }
    }

    private String roomCode(long roomId) {
        return jdbc.sql("SELECT code FROM inv_room WHERE id = :id").param("id", roomId).query(String.class).single();
    }

    private String storeCode(long buildingId) {
        return "Store " + jdbc.sql("SELECT code FROM inv_building WHERE id = :id").param("id", buildingId)
                .query(String.class).single();
    }

    private static String title(RoomThings.Thing thing) {
        String label = thing.label();
        return label.length() > 150 ? label.substring(0, 150) : label;
    }

    private static Long number(String value) {
        String v = value == null ? "" : value.trim();
        return !v.isEmpty() && v.length() < 19 && v.chars().allMatch(Character::isDigit) ? Long.parseLong(v) : null;
    }

    private static ApiException alreadyOpen() {
        return ApiException.conflict("REQUEST_ALREADY_OPEN", "A maintenance request is already open for this.");
    }

    private static ApiException wrongStatus() {
        return ApiException.conflict("WRONG_STATUS", "This request cannot do that in its current status.");
    }
}
