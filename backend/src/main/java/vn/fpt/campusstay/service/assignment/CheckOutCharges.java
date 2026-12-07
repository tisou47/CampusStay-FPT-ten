package vn.fpt.campusstay.service.assignment;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

import vn.fpt.campusstay.service.inventory.Inventory;
import vn.fpt.campusstay.service.inventory.MaintenanceLocks;
import vn.fpt.campusstay.service.inventory.RoomThings;

/**
 * Furniture and fixture charges at check-out (spec 2026-12-07 §5): a thing found worse than its latest record, with no open
 * request on it, is charged by the one engine ({@link ItemDamageCharges}) to who lived with it since that record. The
 * leaver's line carries their share (with the rounding remainder), settled when Staff confirm the check-out; the
 * others are invoiced when the check-out is completed ({@link CheckOutFurnitureService#chargeRoommates}).
 */
@Component
class CheckOutCharges {

    /** Staff's (or the student's) answer for a line: the condition found and its cause (null: Student damage). */
    record Found(String condition, String cause) {
    }

    /**
     * A line of the check-out: a furniture item ({@code kind} ITEM) or a fixture of the Room (FIXTURE, no asset code).
     *
     * @param cause      {@code STUDENT_DAMAGE} (charged) or {@code WEAR} (never charged)
     * @param start      the condition in the item's latest record (null: no record)
     * @param now        the condition at check-out (Staff's answer, else as in the record)
     * @param source     {@code PERSONAL} (the leaver pays a share) or {@code NONE} (not charged)
     * @param sharedWith the people the charge is split among (1: not split)
     * @param fullAmount the whole charge before the split
     */
    record Line(String kind, long itemId, String assetCode, String type, String typeVi, String bed, boolean personal, String start,
            String now, boolean preExisting, long unitPrice, int percent, long amount, String source, String note,
            int sharedWith, long fullAmount, String cause) {

        HandoverCore.Key key() {
            return new HandoverCore.Key(kind, itemId);
        }
    }

    /** The leaver's share of a charge split among {@code residents}: an even part plus the rounding remainder. */
    static long leaverShare(long full, int residents) {
        return residents <= 1 ? full : full - (residents - 1) * (full / residents);
    }

    /** A roommate's share of a charge split among {@code residents}. */
    static long roommateShare(long full, int residents) {
        return residents <= 1 ? 0 : full / residents;
    }

    /**
     * Everyone else who held a Bed in the Room in the Term by {@code at} (the check-out), one Allocation per student:
     * residents still there, and those who left before, checked out early or were terminated (spec 2026-12-06 R7).
     */
    List<Long> termOccupants(long allocationId, long termId, long roomId) {
        return termOccupants(allocationId, termId, roomId, Instant.now(clock));
    }

    List<Long> termOccupants(long allocationId, long termId, long roomId, Instant at) {
        List<Long> beds = inventory.bedsOfRoom(roomId).stream().map(Inventory.BedSlot::bedId).toList();
        if (beds.isEmpty()) {
            return List.of();
        }
        return jdbc.sql("""
                SELECT DISTINCT ON (o.student_id) o.id FROM asg_allocation o
                JOIN asg_allocation me ON me.id = :a
                WHERE o.term_id = :term AND o.status IN ('ACTIVE', 'ENDED') AND o.bed_id IN (:beds) AND o.id <> me.id
                  AND o.student_id <> me.student_id AND o.resident_at IS NOT NULL AND o.resident_at <= :at
                ORDER BY o.student_id, o.id DESC
                """).param("term", termId).param("beds", beds).param("a", allocationId)
                .param("at", java.sql.Timestamp.from(at)).query(Long.class).list();
    }

    private final JdbcClient jdbc;
    private final Inventory inventory;
    private final RoomThings things;
    private final ThingRecords records;
    private final ItemDamageCharges engine;
    private final MaintenanceLocks locks;
    private final java.time.Clock clock;

    CheckOutCharges(JdbcClient jdbc, Inventory inventory, RoomThings things, ThingRecords records,
            ItemDamageCharges engine, MaintenanceLocks locks, java.time.Clock clock) {
        this.jdbc = jdbc;
        this.inventory = inventory;
        this.things = things;
        this.records = records;
        this.engine = engine;
        this.locks = locks;
        this.clock = clock;
    }

    /**
     * The lines of the student's check-out: their Bed's items, the Room's shared items, then its six fixtures.
     *
     * @param answers line → what was found at check-out (lines not answered: as in their record)
     */
    List<Line> lines(long allocationId, long roomId, long bedId, Map<HandoverCore.Key, Found> answers) {
        Instant now = Instant.now(clock);
        Map<Long, RoomThings.Thing> items = new HashMap<>();
        List<RoomThings.Thing> fixtures = new ArrayList<>();
        for (RoomThings.Thing t : things.thingsOf(roomId)) {
            if (RoomThings.ITEM.equals(t.kind())) {
                items.put(t.id(), t);
            } else {
                fixtures.add(t);
            }
        }
        List<Line> lines = new ArrayList<>();
        for (Inventory.FurnitureLine f : inventory.furnitureLines(roomId)) {
            boolean personal = f.personal() && f.bedId() != null;
            if (personal && f.bedId() != bedId) {
                continue;
            }
            RoomThings.Thing thing = items.get(f.id());
            lines.add(line(thing, RoomThings.ITEM, f.id(), f.assetCode(), f.type(), f.typeVi(), personal ? f.bedLabel() : null,
                    personal, allocationId, answers, now));
        }
        for (RoomThings.Thing f : fixtures) {
            lines.add(line(f, RoomThings.FIXTURE, f.id(), null, f.label(), f.labelVi(), null, false, allocationId, answers,
                    now));
        }
        return lines;
    }

    private Line line(RoomThings.Thing thing, String kind, long id, String code, String type, String typeVi, String bed,
            boolean personal, long allocationId, Map<HandoverCore.Key, Found> answers, Instant now) {
        String start = records.latest(kind, id, now, 0).map(ThingRecords.Record::condition).orElse(null);
        Found answer = answers.get(new HandoverCore.Key(kind, id));
        String fine = RoomThings.FIXTURE.equals(kind) ? "OK" : "USABLE";
        String found = answer != null && answer.condition() != null ? answer.condition() : start == null ? fine : start;
        String cause = answer != null && "WEAR".equals(answer.cause()) ? "WEAR" : "STUDENT_DAMAGE";
        // an open request answers for it; wear is never charged; the leaver pays only if they lived with it since the record
        ItemDamageCharges.Assessment a = thing == null || "WEAR".equals(cause) || locks.isLocked(kind, id) ? null
                : engine.assess(thing, 0, found, now, 0, 0, allocationId)
                        .filter(x -> x.payers().getFirst().allocationId() == allocationId).orElse(null);
        int n = a == null ? 1 : a.payers().size();
        long full = a == null ? 0 : a.full();
        return new Line(kind, id, code, type, typeVi, bed, personal, start, found, false,
                thing == null ? 0 : thing.value(), 0, leaverShare(full, n), a == null ? "NONE" : "PERSONAL",
                n > 1 ? "Shared: split among " + n + " residents" : null, n, full, cause);
    }
}
