package vn.fpt.campusstay.service.maintenance;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.DayOfWeek;
import java.time.Instant;
import java.time.LocalDate;
import java.time.temporal.TemporalAdjusters;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.stream.Collectors;

import org.springframework.context.ApplicationEventPublisher;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.service.assignment.Residences;
import vn.fpt.campusstay.security.AuthenticatedUser;
import vn.fpt.campusstay.security.BlockScope;
import vn.fpt.campusstay.security.CurrentUser;
import vn.fpt.campusstay.security.Permission;
import vn.fpt.campusstay.security.Role;
import vn.fpt.campusstay.service.auth.UserDirectory;
import vn.fpt.campusstay.service.setting.BlockSettings;
import vn.fpt.campusstay.service.setting.Lookups;
import vn.fpt.campusstay.service.inventory.Inventory;
import vn.fpt.campusstay.common.audit.AuditLog;
import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.exception.FieldErrors;
import vn.fpt.campusstay.common.file.FileLinks;
import vn.fpt.campusstay.common.file.FileStore;
import vn.fpt.campusstay.config.TimeConfig;
import vn.fpt.campusstay.dto.PageQuery;
import vn.fpt.campusstay.repository.maintenance.RequestStore;

/**
 * The Maintenance queue of Staff and Managers: scoped by the request's Block,
 * assignment, priority, visit window, status and updates. Internal notes are
 * never shown to the student; every other change notifies the reporter.
 */
@Service
public class MaintenanceDeskService {

    public record Assignee(String id, String name) {
    }

    /** {@code slaDueAt}: when the request must be finished (the Block's timer), null for older requests. */
    public record QueueItem(String id, String room, String title, String category, String priority,
            Instant reportedAt, Assignee assignee, String status, Instant slaDueAt) {
    }

    /** What the request is about: {@code kind} ITEM or FIXTURE, its label and condition now. */
    public record Target(String kind, String id, String label, String labelVi, String condition) {

        /** The thing the request is about; an item no longer active (lost, disposed) shows by id only. */
        static Target of(vn.fpt.campusstay.service.inventory.RoomThings things, RequestStore.Request r) {
            if (r.targetId() == null) {
                return null;
            }
            try {
                var t = things.thing(r.targetKind(), r.targetId());
                return new Target(t.kind(), String.valueOf(t.id()), t.label(), t.labelVi(), t.condition());
            } catch (ApiException gone) {
                return new Target(r.targetKind(), String.valueOf(r.targetId()), r.title(), null, null);
            }
        }
    }

    public record Summary(long open, long urgent, long urgentUnassigned, long unassigned, Instant oldestUnassignedAt,
            long resolvedThisWeek, long waitingConfirmation) {
    }

    public record QueuePage(List<QueueItem> items, long total, Summary summary) {
    }

    /** {@code status}: {@code open} or labels, comma-separated; {@code assigneeId}: an id or {@code none}. */
    public record Filter(Long termId, String block, String q, String status, String priority, String category,
            String assigneeId) {
    }

    public record Reporter(String name, String role) {
    }

    public record PhotoLink(String url, String name) {
    }

    public record DeskEvent(String who, String role, Instant at, String text, String message, boolean internal) {
    }

    public record RoomSummary(int residents, int capacity, long otherOpen, long pastThisTerm) {
    }

    /**
     * {@code staff}: who a Manager may assign, the staff of the request's own Block. {@code statusCode} the status
     * code (DRAFT … CANCELLED); {@code kind} REPAIR or MISSING; {@code cause} STUDENT_DAMAGE or WEAR once done;
     * {@code confirmBy} the student who confirms the fix, or null.
     */
    public record Detail(String id, String title, String status, String statusCode, String room, String bed,
            String category, String location, Instant reportedAt, Reporter reporter, String urgency, String priority,
            boolean staffMayEnter, String description, List<PhotoLink> photos, Assignee assignee,
            String suggestedAssigneeId, String visitWindow, List<DeskEvent> events, RoomSummary roomSummary,
            Instant slaDueAt, Target target, String kind, String cause, String confirmBy, String supplyStatus,
            String cancelReason, List<MaintenanceService.StaffOption> staff, VisitHours visitHours) {
    }

    /** The hours a visit may be planned in: the Block's desk hours ("HH:mm"), or null when the Block has none set. */
    public record VisitHours(String from, String until) {
    }

    private static final java.time.format.DateTimeFormatter HH_MM = java.time.format.DateTimeFormatter.ofPattern("HH:mm");

    private static final Map<String, String> ROLES = Map.of("STUDENT", "Student", "STAFF", "Staff", "MANAGER",
            "Manager", "ADMIN", "Admin");
    private static final Map<String, String> SOURCES = Map.of("STUDENT", "Student", "STAFF", "Staff", "INSPECTION",
            "Inspection", "CHECK_IN", "Check-in report");

    private final JdbcClient jdbc;
    private final RequestStore requests;
    private final MaintenanceService labels;
    private final CurrentUser currentUser;
    private final BlockScope blockScope;
    private final Residences residences;
    private final Inventory inventory;
    private final UserDirectory users;
    private final Lookups lookups;
    private final FileStore files;
    private final FileLinks links;
    private final ApplicationEventPublisher events;
    private final AuditLog audit;
    private final Clock clock;
    private final RequestAudience audience;
    private final BlockSettings blockSettings;
    private final MaintenanceActions actions;
    private final vn.fpt.campusstay.service.inventory.RoomThings things;

    public MaintenanceDeskService(JdbcClient jdbc, RequestStore requests, MaintenanceService labels,
            CurrentUser currentUser, BlockScope blockScope, Residences residences, Inventory inventory,
            UserDirectory users, Lookups lookups, FileStore files, FileLinks links, ApplicationEventPublisher events,
            AuditLog audit, Clock clock, RequestAudience audience, BlockSettings blockSettings,
            MaintenanceActions actions, vn.fpt.campusstay.service.inventory.RoomThings things) {
        this.actions = actions;
        this.things = things;
        this.audience = audience;
        this.blockSettings = blockSettings;
        this.jdbc = jdbc;
        this.requests = requests;
        this.labels = labels;
        this.currentUser = currentUser;
        this.blockScope = blockScope;
        this.residences = residences;
        this.inventory = inventory;
        this.users = users;
        this.lookups = lookups;
        this.files = files;
        this.links = links;
        this.events = events;
        this.audit = audit;
        this.clock = clock;
    }

    // ---------------------------------------------------------------- queue

    @Transactional(readOnly = true)
    public QueuePage queue(Filter f, PageQuery page) {
        currentUser.require(Permission.PROCESS_MAINTENANCE); // BE-OPS-10: Block scope alone let the Admin read it
        Set<Long> scope = blockScope.resolve(f.block()).ids();
        Map<String, Object> params = new HashMap<>();
        params.put("scope", List.copyOf(scope));
        StringBuilder base = new StringBuilder(" WHERE building_id IN (:scope)");
        // Drafts belong to who wrote them; Staff see their own work and, on a day they work, the Created queue.
        long me = currentUser.get().userId();
        params.put("me", me);
        base.append(staffOwnOnly().isEmpty() ? " AND (status <> 'DRAFT' OR reporter_id = :me)"
                : " AND (assignee_id = :me OR status = 'DRAFT' AND reporter_id = :me"
                        + (actions.seesQueue(me) ? " OR status = 'SUBMITTED')" : ")"));
        if (f.termId() != null) {
            base.append(" AND (term_id = :term OR term_id IS NULL)");
            params.put("term", f.termId());
        }
        StringBuilder where = new StringBuilder(base);
        if (f.q() != null && !f.q().isBlank()) {
            where.append(" AND (title ILIKE :q OR code ILIKE :q OR room_code ILIKE :q)");
            params.put("q", "%" + f.q().trim().replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%");
        }
        if (f.status() != null && !f.status().isBlank()) {
            List<String> statuses = new ArrayList<>();
            for (String part : f.status().split(",")) {
                if (part.trim().equalsIgnoreCase("open")) {
                    statuses.addAll(RequestStore.OPEN);
                } else if (!part.isBlank()) {
                    statuses.add(RequestStore.statusCode(part)
                            .orElseThrow(() -> FieldErrors.single("status", "Choose a valid status.")));
                }
            }
            where.append(" AND status IN (:statuses)");
            params.put("statuses", statuses);
        }
        if (f.priority() != null && !f.priority().isBlank()) {
            where.append(" AND priority = :priority");
            params.put("priority", RequestStore.priorityCode(f.priority())
                    .orElseThrow(() -> FieldErrors.single("priority", "Choose High, Medium or Low.")));
        }
        if (f.category() != null && !f.category().isBlank()) {
            where.append(" AND category = :category");
            params.put("category", lookups.find("MAINTENANCE_CATEGORY", f.category().trim()).map(Lookups.Lookup::code)
                    .orElseThrow(() -> FieldErrors.single("category", "Choose a category from the list.")));
        }
        if (f.assigneeId() != null && !f.assigneeId().isBlank()) {
            String a = f.assigneeId().trim();
            if (a.equalsIgnoreCase("none")) {
                where.append(" AND assignee_id IS NULL");
            } else if (a.length() < 19 && a.chars().allMatch(Character::isDigit)) {
                where.append(" AND assignee_id = :assignee");
                params.put("assignee", Long.parseLong(a));
            } else {
                throw FieldErrors.single("assigneeId", "Choose a staff member or none.");
            }
        }
        long total = jdbc.sql("SELECT count(*) FROM mnt_request" + where).params(params).query(Long.class).single();
        params.put("limit", page.limit());
        params.put("offset", page.offset());
        List<RequestStore.Request> rows = jdbc.sql("SELECT * FROM mnt_request" + where + """
                 ORDER BY (status IN ('DRAFT', 'SUBMITTED', 'IN_PROGRESS')) DESC,
                          CASE priority WHEN 'HIGH' THEN 0 WHEN 'MEDIUM' THEN 1 ELSE 2 END, reported_at DESC, id DESC
                 LIMIT :limit OFFSET :offset
                """).params(params).query(RequestStore::request).list();
        Map<Long, String> names = users.displayNames(rows.stream().map(RequestStore.Request::assigneeId)
                .filter(Objects::nonNull).collect(Collectors.toSet()));
        List<QueueItem> items = rows.stream().map(r -> new QueueItem(r.code(), r.roomCode(), r.title(),
                labels.label("MAINTENANCE_CATEGORY", r.category()), RequestStore.priorityLabel(r.priority()),
                r.reportedAt(), assignee(r.assigneeId(), names), RequestStore.statusLabel(r.status()), r.slaDueAt()))
                .toList();
        return new QueuePage(items, total, summary(base.toString(), params));
    }

    private Summary summary(String where, Map<String, Object> params) {
        Instant weekStart = LocalDate.now(clock.withZone(TimeConfig.CAMPUS_ZONE))
                .with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)).atStartOfDay(TimeConfig.CAMPUS_ZONE)
                .toInstant();
        Map<String, Object> p = new HashMap<>(params);
        p.put("weekStart", Timestamp.from(weekStart));
        return jdbc.sql("""
                SELECT count(*) FILTER (WHERE status IN ('SUBMITTED', 'IN_PROGRESS')) AS open,
                       count(*) FILTER (WHERE status IN ('SUBMITTED', 'IN_PROGRESS') AND priority = 'HIGH') AS urgent,
                       count(*) FILTER (WHERE status IN ('SUBMITTED', 'IN_PROGRESS') AND priority = 'HIGH'
                                          AND assignee_id IS NULL) AS urgent_unassigned,
                       count(*) FILTER (WHERE status = 'SUBMITTED' AND assignee_id IS NULL) AS unassigned,
                       min(reported_at) FILTER (WHERE status = 'SUBMITTED' AND assignee_id IS NULL) AS oldest,
                       count(*) FILTER (WHERE resolved_at >= :weekStart) AS resolved_week,
                       count(*) FILTER (WHERE status = 'AWAITING_CONFIRMATION') AS waiting
                FROM mnt_request""" + where)
                .params(p)
                .query((rs, i) -> new Summary(rs.getLong("open"), rs.getLong("urgent"), rs.getLong("urgent_unassigned"),
                        rs.getLong("unassigned"), RequestStore.instant(rs, "oldest"), rs.getLong("resolved_week"),
                        rs.getLong("waiting")))
                .single();
    }

    // ---------------------------------------------------------------- detail

    @Transactional(readOnly = true)
    public Detail detail(String idOrCode) {
        currentUser.require(Permission.PROCESS_MAINTENANCE);
        RequestStore.Request r = inScope(idOrCode, false);
        List<RequestStore.Event> history = requests.events(r.id());
        List<Long> people = new ArrayList<>(history.stream().map(RequestStore.Event::actorId).filter(Objects::nonNull)
                .toList());
        people.add(r.reporterId());
        if (r.confirmBy() != null) {
            people.add(r.confirmBy());
        }
        if (r.assigneeId() != null) {
            people.add(r.assigneeId());
        }
        Map<Long, String> names = users.displayNames(Set.copyOf(people));
        String bed = r.bedId() == null ? null : Optional.ofNullable(inventory.beds(List.of(r.bedId())).get(r.bedId()))
                .map(Inventory.BedSlot::bedLabel).orElse(null);
        List<PhotoLink> photos = jdbc.sql("SELECT file_id FROM mnt_request_photo WHERE request_id = :id ORDER BY file_id")
                .param("id", r.id()).query(Long.class).list().stream()
                .map(id -> files.info(id).map(f -> new PhotoLink(links.link(f.id()), f.name())).orElse(null))
                .filter(Objects::nonNull).toList();
        long otherOpen = jdbc.sql("""
                SELECT count(*) FROM mnt_request
                WHERE room_id = :room AND id <> :id AND status IN ('SUBMITTED', 'IN_PROGRESS')
                """).param("room", r.roomId()).param("id", r.id()).query(Long.class).single();
        long pastThisTerm = r.termId() == null ? 0 : jdbc.sql("""
                SELECT count(*) FROM mnt_request WHERE room_id = :room AND id <> :id AND term_id = :term
                """).param("room", r.roomId()).param("id", r.id()).param("term", r.termId()).query(Long.class).single();
        RoomSummary room = new RoomSummary(r.termId() == null ? 0 : residences.residents(r.roomId(), r.termId()),
                inventory.bedsOfRoom(r.roomId()).size(), otherOpen, pastThisTerm);
        return new Detail(r.code(), r.title(), RequestStore.statusLabel(r.status()), r.status(), r.roomCode(), bed,
                labels.label("MAINTENANCE_CATEGORY", r.category()), labels.label("MAINTENANCE_LOCATION", r.location()),
                r.reportedAt(), new Reporter(names.get(r.reporterId()), SOURCES.get(r.source())),
                RequestStore.urgencyLabel(r.urgency()), RequestStore.priorityLabel(r.priority()), r.staffMayEnter(),
                r.description(), photos, assignee(r.assigneeId(), names),
                r.assigneeId() == null ? suggestedAssignee(r.buildingId()).map(String::valueOf).orElse(null) : null,
                RequestStore.visitWindow(r.visitStart(), r.visitEnd()),
                history.stream().map(e -> new DeskEvent(e.actorId() == null ? "CampusStay" : names.get(e.actorId()),
                        e.actorRole() == null ? "System" : ROLES.getOrDefault(e.actorRole(), e.actorRole()), e.at(),
                        e.text(), e.message(), e.internal())).toList(),
                room, r.slaDueAt(), target(r), r.kind(), r.cause(),
                r.confirmBy() == null ? null : names.get(r.confirmBy()), r.supplyStatus(), r.cancelReason(),
                labels.staffOptions(List.of(r.buildingId())), visitHours(r.buildingId()));
    }

    private Target target(RequestStore.Request r) {
        return Target.of(things, r);
    }

    /** The Block's maintenance staff member with the fewest open requests (ties: by name). */
    private Optional<Long> suggestedAssignee(long buildingId) {
        List<UserDirectory.StaffMember> staff = users.staffOf(List.of(buildingId)).stream()
                .filter(m -> m.handles().contains(MaintenanceService.MAINTENANCE)).toList();
        if (staff.isEmpty()) {
            return Optional.empty();
        }
        Map<Long, Long> load = new HashMap<>();
        jdbc.sql("""
                SELECT assignee_id, count(*) AS n FROM mnt_request
                WHERE assignee_id IN (:ids) AND status = 'IN_PROGRESS' GROUP BY assignee_id
                """).param("ids", staff.stream().map(UserDirectory.StaffMember::userId).toList())
                .query((rs, i) -> Map.entry(rs.getLong("assignee_id"), rs.getLong("n"))).list()
                .forEach(e -> load.put(e.getKey(), e.getValue()));
        return staff.stream().min(Comparator.comparing((UserDirectory.StaffMember m) -> load.getOrDefault(m.userId(), 0L))
                .thenComparing(UserDirectory.StaffMember::name)).map(UserDirectory.StaffMember::userId);
    }

    // ---------------------------------------------------------------- changes

    /**
     * Applies the fields present in the body: {@code priority}, {@code visitWindow} (null = clear) and, on a Draft, by
     * who wrote it, {@code description} and {@code urgency}. Status and assignee change through the request's actions.
     */
    @Transactional
    public void update(String idOrCode, Map<String, Object> body) {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        RequestStore.Request r = inScope(idOrCode, true);
        if (body.containsKey("status") || body.containsKey("assigneeId") || body.containsKey("furnitureItemId")) {
            throw FieldErrors.single("status", "Use the request's actions to change its status or who is in charge.");
        }
        if (r.status().equals("COMPLETED") || r.status().equals("CANCELLED")) {
            throw ApiException.conflict("REQUEST_CLOSED", "This request is closed and cannot change.");
        }
        Instant now = Instant.now(clock);
        String role = user.role().name();
        Map<String, Object> changes = new LinkedHashMap<>();
        boolean studentVisible = false;
        String visitText = null;

        if (body.containsKey("description") || body.containsKey("urgency")) {
            if (!r.status().equals("DRAFT") || r.reporterId() != user.userId()) {
                throw ApiException.conflict("NOT_A_DRAFT", "Only a draft changes its description, by who wrote it.");
            }
            String description = body.get("description") == null ? r.description()
                    : String.valueOf(body.get("description")).trim();
            if (description.isEmpty() || description.length() > 2000) {
                throw FieldErrors.single("description", "Describe the problem, under 2,000 characters.");
            }
            String urgency = body.get("urgency") == null ? r.urgency()
                    : RequestStore.urgencyCode(String.valueOf(body.get("urgency")))
                            .orElseThrow(() -> FieldErrors.single("urgency", "Choose Normal or Urgent."));
            jdbc.sql("UPDATE mnt_request SET description = :d, urgency = :u WHERE id = :id").param("d", description)
                    .param("u", urgency).param("id", r.id()).update();
            changes.put("draft", "edited");
        }
        if (body.containsKey("priority") && body.get("priority") != null) {
            String priority = RequestStore.priorityCode(String.valueOf(body.get("priority")))
                    .orElseThrow(() -> FieldErrors.single("priority", "Choose High, Medium or Low."));
            if (!priority.equals(r.priority())) {
                jdbc.sql("UPDATE mnt_request SET priority = :p WHERE id = :id").param("p", priority).param("id", r.id())
                        .update();
                requests.event(r.id(), user.userId(), role, "Priority set to " + RequestStore.priorityLabel(priority),
                        null, true, now);
                changes.put("priority", RequestStore.priorityLabel(priority));
            }
        }
        if (body.containsKey("visitWindow")) {
            Object value = body.get("visitWindow");
            Instant[] window = null;
            if (value != null && !String.valueOf(value).isBlank()) {
                window = RequestStore.parseVisitWindow(String.valueOf(value))
                        .orElseThrow(() -> FieldErrors.single("visitWindow",
                                "Use dd/mm/yyyy hh:mm – hh:mm, with the end after the start."));
            }
            // Only a new or changed window is checked: one planned earlier stays as is when other fields change.
            if (window != null && !Objects.equals(RequestStore.visitWindow(window[0], window[1]),
                    RequestStore.visitWindow(r.visitStart(), r.visitEnd()))) {
                if (window[1].isBefore(now)) {
                    throw FieldErrors.single("visitWindow", "Choose a visit window that has not ended yet.");
                }
                checkVisitWindow(window, r.buildingId(), now);
            }
            jdbc.sql("UPDATE mnt_request SET visit_window_start = :s, visit_window_end = :e WHERE id = :id")
                    .param("s", window == null ? null : Timestamp.from(window[0]))
                    .param("e", window == null ? null : Timestamp.from(window[1])).param("id", r.id()).update();
            visitText = window == null ? null : RequestStore.visitWindow(window[0], window[1]);
            if (!Objects.equals(visitText, RequestStore.visitWindow(r.visitStart(), r.visitEnd()))) {
                requests.event(r.id(), user.userId(), role, visitText == null ? "Visit window removed"
                        : "Visit planned " + visitText, null, false, now);
                changes.put("visitWindow", visitText == null ? "none" : visitText);
                studentVisible = true;
            }
        }
        jdbc.sql("UPDATE mnt_request SET version = version + 1 WHERE id = :id").param("id", r.id()).update();
        if (!changes.isEmpty()) {
            audit.record("MAINTENANCE_UPDATED", AuditLog.Tone.INFO, "Maintenance Request", r.id(), r.code(), changes);
        }
        if (studentVisible) {
            audience.notify(r, RequestStore.statusLabel(r.status()), visitText == null ? null : "Visit planned " + visitText);
        }
    }

    /** A Staff update: public ones reach the student, internal notes stay in the back office. */
    @Transactional
    public void addUpdate(String idOrCode, String message, boolean internal) {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        if (message == null || message.isBlank()) {
            throw FieldErrors.single("message", "Write the update.");
        }
        RequestStore.Request r = inScope(idOrCode, true);
        boolean privateNote = internal; // inspection requests reach the Room's residents too (RequestAudience)
        if (!privateNote && (r.status().equals("COMPLETED") || r.status().equals("CANCELLED"))) { // the student can no longer answer (BE-OPS-14)
            throw ApiException.conflict("REQUEST_CLOSED", "This request is closed: only internal notes can be added.");
        }
        requests.event(r.id(), user.userId(), user.role().name(), null, message.trim(), privateNote,
                Instant.now(clock));
        if (!privateNote) {
            audience.notify(r, RequestStore.statusLabel(r.status()), message.trim());
        }
    }

    // ---------------------------------------------------------------- helpers

    private VisitHours visitHours(long buildingId) {
        return blockSettings.forBlock(buildingId)
                .map(s -> new VisitHours(HH_MM.format(s.deskOpens()), HH_MM.format(s.deskCloses()))).orElse(null);
    }

    /**
     * A new visit window starts from now on, within one day and inside the Block's desk hours: the students of the
     * Room are told the time, so it must be one Staff can still keep.
     */
    private void checkVisitWindow(Instant[] window, long buildingId, Instant now) {
        java.time.ZonedDateTime start = window[0].atZone(TimeConfig.CAMPUS_ZONE);
        java.time.ZonedDateTime end = window[1].atZone(TimeConfig.CAMPUS_ZONE);
        if (window[0].isBefore(now)) {
            throw FieldErrors.single("visitWindow", "The visit cannot start in the past. Choose a later time.");
        }
        if (!start.toLocalDate().equals(end.toLocalDate())) {
            throw FieldErrors.single("visitWindow", "The visit starts and ends on the same day.");
        }
        blockSettings.forBlock(buildingId).ifPresent(s -> {
            if (start.toLocalTime().isBefore(s.deskOpens()) || end.toLocalTime().isAfter(s.deskCloses())) {
                throw FieldErrors.single("visitWindow", "Plan the visit within the Block's hours, "
                        + HH_MM.format(s.deskOpens()) + " – " + HH_MM.format(s.deskCloses()) + ".");
            }
        });
    }

    private RequestStore.Request inScope(String idOrCode, boolean lock) {
        Set<Long> scope = blockScope.resolve(null).ids();
        RequestStore.Request r = requests.find(idOrCode, lock)
                .orElseThrow(() -> ApiException.notFound("This Maintenance Request does not exist."));
        if (!scope.contains(r.buildingId())) {
            throw ApiException.forbidden("BLOCK_OUT_OF_SCOPE", "You do not have access to this Block.");
        }
        long me = currentUser.get().userId();
        boolean draftOfOther = r.status().equals("DRAFT") && r.reporterId() != me;
        boolean staffMayNot = staffOwnOnly().isPresent() && !Objects.equals(r.assigneeId(), me)
                && !(r.status().equals("SUBMITTED") && actions.seesQueue(me)) && !(r.status().equals("DRAFT") && !draftOfOther);
        if (draftOfOther || staffMayNot) {
            throw ApiException.notFound("This Maintenance Request does not exist.");
        }
        return r;
    }

    /** Staff see their own work and the Created queue (spec 2026-12-07 §3); empty for Managers and Admins. */
    private Optional<Long> staffOwnOnly() {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        return user.role() == Role.STAFF ? Optional.of(user.userId()) : Optional.empty();
    }

    private static Assignee assignee(Long id, Map<Long, String> names) {
        return id == null ? null : new Assignee(String.valueOf(id), names.get(id));
    }

}
