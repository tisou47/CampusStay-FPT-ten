package vn.fpt.campusstay.service.maintenance;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

import org.springframework.context.ApplicationEventPublisher;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.common.audit.AuditLog;
import vn.fpt.campusstay.config.TimeConfig;
import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.exception.FieldErrors;
import vn.fpt.campusstay.security.AuthenticatedUser;
import vn.fpt.campusstay.security.CurrentUser;
import vn.fpt.campusstay.security.Permission;
import vn.fpt.campusstay.service.assignment.ThingCharges;
import vn.fpt.campusstay.service.billing.Billing;
import vn.fpt.campusstay.service.inventory.MaintenanceLocks;
import vn.fpt.campusstay.service.inventory.RoomThings;
import vn.fpt.campusstay.service.maintenance.InspectionRunStore.RoomRow;
import vn.fpt.campusstay.service.maintenance.InspectionRunStore.Run;

/**
 * Staff › Inspections: the run of the day, Room by Room, with fixed content (spec 2026-12-07 §4): the Room's furniture
 * items and its six fixtures, each found Usable / Needs repair / Missing (fixtures OK / Needs repair). A thing an open
 * request answers for is read only. When a Room is done its findings become the things' conditions and one line of the
 * Room's log; in an occupied Room a thing found worse needs a cause, and Student damage is charged at once (§5).
 * Inspections never open Maintenance Requests.
 */
@Service
public class InspectionRunService {

    /**
     * @param status Open (Staff fill it in) or Submitted (read only); {@code mine}: assigned to the user;
     *               {@code failed}: things found Needs repair or Missing
     */
    public record RunView(String id, LocalDate date, Instant dueAt, String scheduleName, String scope, int rooms,
            int inspected, int failed, int unreachable, String inspectorName, String status, String block, boolean mine,
            boolean overdue) {
    }

    /** The runs of the Blocks: open ones (the user's first) and the ones sent in the last days. */
    public record RunsPage(List<RunView> items) {
    }

    /** A photo of the inspection: of a furniture item ({@code itemId} {@code furniture-<id>}) or of the meters (null). */
    public record Photo(String id, String itemId, String url) {
    }

    public record Current(RunView run) {
    }

    /**
     * A thing of the Room to inspect.
     *
     * @param kind      {@code ITEM} or {@code FIXTURE}
     * @param bed       for a personal item: the label of its Bed
     * @param condition its condition now
     * @param locked    an open request answers for it: read only, its finding is ignored
     * @param finding   what this run found (null: not yet)
     */
    public record Thing(String kind, String id, String code, String label, String labelVi, String bed,
            String condition, boolean locked, String finding, String cause, String note) {
    }

    /** One finding sent: {@code cause} {@code STUDENT_DAMAGE} or {@code WEAR}, needed for worse in an occupied Room. */
    public record Finding(String kind, String id, String condition, String cause, String note) {
    }

    /** The Room's meters read in the inspection; {@code replaced}: a new meter (the reading may be lower). */
    public record Meters(java.math.BigDecimal electricity, java.math.BigDecimal water, Boolean replaced) {
    }

    /** The Room's latest recorded meters before this inspection, shown to Staff as a reference note. */
    public record PreviousMeters(java.math.BigDecimal electricity, java.math.BigDecimal water, LocalDate date) {
    }

    /**
     * @param status         To do, In progress, Done or Not reachable
     * @param occupied       students live there: a thing found worse needs a cause
     * @param meters         the readings recorded, null before
     * @param metersNeeded   a pre-arrival inspection: the Room is done only with its meters
     * @param previousMeters the Room's latest reading and date, for Staff comparison
     */
    public record RoomItem(String room, String roomTypeName, String roomClassName, String status, boolean occupied,
            List<Thing> things, Meters meters, boolean metersNeeded, PreviousMeters previousMeters, List<Photo> photos,
            java.time.Instant inspectedAt) {
    }

    public record RoomsPage(List<RoomItem> items, long total) {
    }

    /** @param charged the damage charged when the Room was done (VND) */
    public record Saved(int findings, long charged) {
    }

    public record Upcoming(String id, LocalDate date, String scope, String scheduleName) {
    }

    public record UpcomingPage(List<Upcoming> items) {
    }

    private static final Set<String> CAUSES = Set.of("STUDENT_DAMAGE", "WEAR");

    private static final java.math.BigDecimal READING_MAX = new java.math.BigDecimal("99999999");
    private static final int NOTE_MAX = 500;

    /** Days to inspect the Rooms a run left out. */
    private static final int FOLLOW_UP_DAYS = 3;

    private final JdbcClient jdbc;
    private final CurrentUser currentUser;
    private final RoomThings things;
    private final MaintenanceLocks locks;
    private final ThingCharges charges;
    private final Billing billing;
    private final ApplicationEventPublisher events;
    private final AuditLog audit;
    private final Clock clock;
    private final InspectionRunStore store;

    public InspectionRunService(JdbcClient jdbc, CurrentUser currentUser, RoomThings things, MaintenanceLocks locks,
            ThingCharges charges, Billing billing, ApplicationEventPublisher events, AuditLog audit, Clock clock,
            InspectionRunStore store) {
        this.jdbc = jdbc;
        this.currentUser = currentUser;
        this.things = things;
        this.locks = locks;
        this.charges = charges;
        this.billing = billing;
        this.events = events;
        this.audit = audit;
        this.clock = clock;
        this.store = store;
    }

    /**
     * Saves the Room's findings and, optionally, its meters. A Room is done once every thing not locked has a finding
     * (and, in a pre-arrival inspection, its meters are read); then the findings take effect.
     */
    @Transactional
    public Saved saveRoom(String id, String roomCode, List<Finding> input, Meters meters) {
        AuthenticatedUser me = currentUser.require(Permission.PROCESS_MAINTENANCE);
        Run run = store.run(id, true);
        InspectionRunStore.open(run);
        RoomRow room = store.room(run, roomCode);
        if (!room.status().equals("PENDING")) {
            throw ApiException.conflict("ROOM_DONE", "This Room is already "
                    + (room.status().equals("INSPECTED") ? "inspected." : "marked not reachable."));
        }
        Map<String, RoomThings.Thing> all = new LinkedHashMap<>();
        things.thingsOf(room.roomId()).forEach(t -> all.put(t.kind() + t.id(), t));
        Set<String> locked = locks.openInRoom(room.roomId()).keySet();
        boolean occupied = store.occupied(room.roomId());
        int saved = 0;
        for (Finding f : input == null ? List.<Finding>of() : input) {
            String key = f == null || f.kind() == null || f.id() == null ? ""
                    : f.kind().trim().toUpperCase(java.util.Locale.ROOT) + f.id().trim();
            RoomThings.Thing thing = all.get(key);
            if (thing == null) {
                throw FieldErrors.single("findings", "Send findings only for the things of this Room.");
            }
            if (locked.contains(key)) {
                continue; // an open request answers for it
            }
            String condition = f.condition() == null ? "" : f.condition().trim().toUpperCase(java.util.Locale.ROOT);
            boolean fixture = RoomThings.FIXTURE.equals(thing.kind());
            if (!(fixture ? Set.of("OK", "NEEDS_REPAIR") : Set.of("USABLE", "NEEDS_REPAIR", "MISSING"))
                    .contains(condition)) {
                throw FieldErrors.single("findings", fixture ? "Choose OK or Needs repair."
                        : "Choose Usable, Needs repair or Missing.");
            }
            String cause = f.cause() == null || f.cause().isBlank() ? null
                    : f.cause().trim().toUpperCase(java.util.Locale.ROOT);
            if (cause != null && !CAUSES.contains(cause)) {
                throw FieldErrors.single("findings", "Choose Student damage or Wear.");
            }
            boolean worse = RoomThings.rank(condition) > RoomThings.rank(thing.condition());
            if (occupied && worse && cause == null) {
                throw ApiException.badRequest("CAUSE_REQUIRED",
                        "Students live in this Room: say whether " + thing.label() + " was damaged by them or worn.");
            }
            String note = f.note() == null || f.note().isBlank() ? null : f.note().trim();
            if (note != null && note.length() > NOTE_MAX) {
                throw FieldErrors.single("findings", "Keep each note under " + NOTE_MAX + " characters.");
            }
            String column = fixture ? "room_fixture_id" : "furniture_item_id";
            jdbc.sql("""
                    INSERT INTO mnt_inspection_finding (inspection_room_id, %1$s, condition, before_condition, cause, note)
                    VALUES (:room, :thing, :condition, :before, :cause, :note)
                    ON CONFLICT (inspection_room_id, %1$s) WHERE %1$s IS NOT NULL DO UPDATE SET
                        condition = EXCLUDED.condition, before_condition = EXCLUDED.before_condition,
                        cause = EXCLUDED.cause, note = EXCLUDED.note
                    """.formatted(column)).param("room", room.id()).param("thing", thing.id())
                    .param("condition", condition).param("before", thing.condition())
                    .param("cause", worse ? cause : null).param("note", note).update();
            saved++;
        }
        Meters read = meters(room, meters);
        if (read != null) {
            jdbc.sql("""
                    UPDATE mnt_inspection_room SET electricity = :e, water = :w, meter_replaced = :replaced,
                           inspected_by = :by WHERE id = :id
                    """).param("e", read.electricity()).param("w", read.water())
                    .param("replaced", Boolean.TRUE.equals(read.replaced())).param("by", me.userId())
                    .param("id", room.id()).update();
        }
        Map<String, InspectionRunStore.StoredFinding> found = new LinkedHashMap<>();
        store.findings(List.of(room.id())).getOrDefault(room.id(), List.of()).forEach(s -> found.put(s.key(), s));
        boolean metersRead = read != null || room.meters() != null;
        boolean done = all.keySet().stream().allMatch(k -> locked.contains(k) || found.containsKey(k))
                && (metersRead || !store.preArrival(run));
        long charged = 0;
        if (done) {
            Instant now = Instant.now(clock);
            jdbc.sql("""
                    UPDATE mnt_inspection_room SET status = 'INSPECTED', inspected_at = :now,
                           inspected_by = coalesce(inspected_by, :by) WHERE id = :id
                    """).param("now", Timestamp.from(now)).param("by", me.userId()).param("id", room.id()).update();
            charged = takeEffect(run, room, all, locked, found.values(), me.userId(), now);
        }
        started(run);
        return new Saved(saved, charged);
    }

    /**
     * The Room's findings become the things' conditions, one line of the Room's log, and the student damage found is
     * charged to who lived with each thing since its record. @return the damage charged
     */
    private long takeEffect(Run run, RoomRow room, Map<String, RoomThings.Thing> all, Set<String> locked,
            java.util.Collection<InspectionRunStore.StoredFinding> found, long by, Instant now) {
        String code = InspectionScheduleService.code(run.id());
        int bad = 0;
        long charged = 0;
        for (InspectionRunStore.StoredFinding f : found) {
            RoomThings.Thing thing = all.get(f.key());
            if (thing == null || locked.contains(f.key())) {
                continue;
            }
            if (RoomThings.rank(f.condition()) > 0) {
                bad++;
            }
            if (!f.condition().equals(thing.condition())) {
                things.setCondition(thing.kind(), thing.id(), f.condition(), "Inspection " + code
                        + (f.note() == null ? "" : ": " + f.note()), null, by);
            }
            if ("STUDENT_DAMAGE".equals(f.cause())) {
                charged += charges.chargeInspection(thing.kind(), thing.id(), f.condition(), now, f.id(),
                        "Damage found in inspection " + code);
            }
        }
        things.logRoom(room.roomId(), null, "INSPECTION", "Inspected", code + (bad == 0 ? ": all fine"
                : ": " + bad + (bad == 1 ? " thing needs" : " things need") + " attention"), null, by);
        return charged;
    }

    @Transactional
    public void unreachable(String id, String roomCode) {
        currentUser.require(Permission.PROCESS_MAINTENANCE);
        Run run = store.run(id, true);
        InspectionRunStore.open(run);
        RoomRow room = store.room(run, roomCode);
        if (room.status().equals("INSPECTED")) {
            throw ApiException.conflict("ROOM_DONE", "This Room is already inspected.");
        }
        jdbc.sql("UPDATE mnt_inspection_room SET status = 'UNREACHABLE', inspected_at = :now WHERE id = :id")
                .param("now", Timestamp.from(Instant.now(clock))).param("id", room.id()).update();
        started(run);
    }

    /** Sends the results to the Block Manager; Rooms not visited stay as they are. */
    @Transactional
    public void submit(String id) {
        submit(id, false);
    }

    /**
     * Sends the results; {@code confirmed}: the inspector reviewed them and commits to them. The Audit Log keeps the
     * commitment and how many Rooms were left unfinished.
     */
    @Transactional
    public void submit(String id, boolean confirmed) {
        currentUser.require(Permission.PROCESS_MAINTENANCE);
        Run run = store.run(id, true);
        InspectionRunStore.open(run);
        List<RoomRow> rows = store.roomRows(run.id());
        long inspected = rows.stream().filter(r -> r.status().equals("INSPECTED")).count();
        long unfinished = rows.stream().filter(r -> r.status().equals("PENDING")).count();
        if (unfinished > 0 && !confirmed) { // BE-OPS-16: the commitment the Audit Log records is asked for
            throw ApiException.conflict("SUBMIT_NOT_CONFIRMED",
                    "Some Rooms are not finished. Confirm to send the results anyway.");
        }
        jdbc.sql("UPDATE mnt_inspection_run SET status = 'SUBMITTED', submitted_at = :now WHERE id = :id")
                .param("now", Timestamp.from(Instant.now(clock))).param("id", run.id()).update();
        audit.record("INSPECTION_SUBMITTED", unfinished > 0 ? AuditLog.Tone.WARNING : AuditLog.Tone.SUCCESS,
                "Inspection run", run.id(), InspectionScheduleService.code(run.id()),
                Map.of("inspected", inspected, "unfinished", unfinished, "confirmed", confirmed));
        followUp(run, rows.stream().filter(r -> !r.status().equals("INSPECTED")).map(RoomRow::roomId).toList());
    }

    /** The Rooms left out become one more run of the same inspector (R13); a follow-up is never followed up itself. */
    private void followUp(Run run, List<Long> rooms) {
        boolean again = jdbc.sql("SELECT follow_up_of IS NOT NULL FROM mnt_inspection_run WHERE id = :id")
                .param("id", run.id()).query(Boolean.class).single();
        if (rooms.isEmpty() || again) {
            return;
        }
        Instant now = Instant.now(clock);
        LocalDate today = LocalDate.ofInstant(now, TimeConfig.CAMPUS_ZONE);
        Instant dueAt = today.plusDays(FOLLOW_UP_DAYS + 1L).atStartOfDay(TimeConfig.CAMPUS_ZONE).toInstant();
        long id = jdbc.sql("""
                INSERT INTO mnt_inspection_run (schedule_id, building_id, run_date, due_at, inspector_id,
                                                follow_up_of, created_at)
                SELECT schedule_id, building_id, :day, :due, inspector_id, id, :now
                FROM mnt_inspection_run WHERE id = :run RETURNING id
                """).param("day", today).param("due", Timestamp.from(dueAt)).param("now", Timestamp.from(now))
                .param("run", run.id()).query(Long.class).single();
        rooms.forEach(room -> jdbc.sql("INSERT INTO mnt_inspection_room (run_id, room_id) VALUES (:run, :room)")
                .param("run", id).param("room", room).update());
        if (run.inspectorId() != null) {
            events.publishEvent(new vn.fpt.campusstay.event.InspectionAssigned(run.inspectorId(),
                    "Rooms left from " + InspectionScheduleService.code(run.id()), InspectionScheduleService.code(id), dueAt));
        }
    }

    /** A Room saved or marked not reachable by mistake opens again until the run is sent (FU1). */
    @Transactional
    public void reopenRoom(String id, String roomCode) {
        currentUser.require(Permission.PROCESS_MAINTENANCE);
        Run run = store.run(id, true);
        InspectionRunStore.open(run);
        RoomRow room = store.room(run, roomCode);
        if (room.status().equals("PENDING")) {
            throw ApiException.conflict("ROOM_OPEN", "This Room is still open.");
        }
        jdbc.sql("UPDATE mnt_inspection_room SET status = 'PENDING', inspected_at = NULL WHERE id = :id")
                .param("id", room.id()).update();
        audit.record("INSPECTION_ROOM_REOPENED", AuditLog.Tone.INFO, "Inspection run", run.id(),
                InspectionScheduleService.code(run.id()) + " · " + roomCode.trim(), null);
    }

    /**
     * Checks the meters sent: both readings, not negative, and not lower than the Room's latest reading unless the
     * meter was replaced. @return null when none were sent
     */
    private Meters meters(RoomRow room, Meters meters) {
        if (meters == null || meters.electricity() == null && meters.water() == null) {
            return null;
        }
        FieldErrors errors = new FieldErrors();
        errors.check(meters.electricity() != null && meters.electricity().signum() >= 0, "electricity",
                "Enter the electricity reading (kWh).");
        errors.check(meters.water() != null && meters.water().signum() >= 0, "water", "Enter the water reading (m³).");
        errors.throwIfAny();
        errors.check(meters.electricity().compareTo(READING_MAX) <= 0, "electricity", "Enter a valid reading.");
        errors.check(meters.water().compareTo(READING_MAX) <= 0, "water", "Enter a valid reading.");
        errors.throwIfAny();
        if (!Boolean.TRUE.equals(meters.replaced())) {
            java.time.format.DateTimeFormatter dayFmt = java.time.format.DateTimeFormatter.ofPattern("dd/MM/yyyy");
            billing.lastReading(room.roomId()).ifPresent(last -> {
                String day = last.date() == null ? "" : dayFmt.format(last.date());
                errors.check(meters.electricity().compareTo(last.electricity()) >= 0, "electricity",
                        "The reading is lower than the last one (" + last.electricity().toPlainString() + " kWh on "
                                + day + "). Tick \"Meter replaced\" if it is a new meter.");
                errors.check(meters.water().compareTo(last.water()) >= 0, "water",
                        "The reading is lower than the last one (" + last.water().toPlainString() + " m³ on "
                                + day + "). Tick \"Meter replaced\" if it is a new meter.");
            });
            errors.throwIfAny();
            billing.readingProblem(room.roomId(), meters.electricity(), meters.water()).ifPresent(message -> {
                throw FieldErrors.single(message.contains(" m³ ") ? "water" : "electricity", message);
            });
        }
        return meters;
    }

    private void started(Run run) {
        if (run.status().equals("SCHEDULED")) {
            jdbc.sql("UPDATE mnt_inspection_run SET status = 'IN_PROGRESS' WHERE id = :id").param("id", run.id()).update();
        }
    }
}
