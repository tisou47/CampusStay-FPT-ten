package vn.fpt.campusstay.service.assignment;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

import vn.fpt.campusstay.common.audit.AuditLog;
import vn.fpt.campusstay.service.billing.Billing;
import vn.fpt.campusstay.service.inventory.Inventory;
import vn.fpt.campusstay.service.inventory.RoomThings;
import vn.fpt.campusstay.service.setting.Parameters;

/**
 * The one damage charge engine (spec 2026-12-07 §5): a thing found worse than its latest record, by student damage,
 * is charged to who lived with it since that record: a personal item to its Bed's residents, a shared item or a
 * fixture to the Room's residents. Needs repair costs the repair fee, Missing the value; split evenly, the remainder
 * to the first payer. Once per (thing, record) ({@code asg_item_charge}). Store items are never charged.
 */
@Component
class ItemDamageCharges {

    /** Who pays and how much: {@code full} split among {@code payers} (the leaver first when there is one). */
    record Assessment(RoomThings.Thing thing, ThingRecords.Record record, String found, long full,
            List<Occupant> payers) {
    }

    record Occupant(long allocationId, long studentId, long termId, long bedId) {
    }

    private final JdbcClient jdbc;
    private final Inventory inventory;
    private final ThingRecords records;
    private final Billing billing;
    private final Parameters parameters;
    private final AuditLog audit;
    private final Clock clock;

    ItemDamageCharges(JdbcClient jdbc, Inventory inventory, ThingRecords records, Billing billing,
            Parameters parameters, AuditLog audit, Clock clock) {
        this.jdbc = jdbc;
        this.inventory = inventory;
        this.records = records;
        this.billing = billing;
        this.parameters = parameters;
        this.audit = audit;
        this.clock = clock;
    }

    /**
     * Who would pay for the thing found {@code found} at {@code until}; empty when nobody does: no record, not worse
     * than it, no fee, a store item, or nobody lived with it but the people left out.
     *
     * @param roomId         the Room the thing was in when found (0: where it is now)
     * @param exceptStudent  the student whose check-in report found it, never charged (0: nobody)
     * @param exceptHandover that check-in report, which is not a record here (0: none)
     * @param leaver         the Allocation listed first among the payers (0: none)
     */
    Optional<Assessment> assess(RoomThings.Thing thing, long roomId, String found, Instant until, long exceptStudent,
            long exceptHandover, long leaver) {
        Long room = roomId > 0 ? Long.valueOf(roomId) : thing.roomId();
        if (room == null) {
            return Optional.empty();
        }
        Optional<ThingRecords.Record> record = records.latest(thing.kind(), thing.id(), until, exceptHandover);
        if (record.isEmpty() || RoomThings.rank(found) <= RoomThings.rank(record.get().condition())) {
            return Optional.empty();
        }
        long full = "MISSING".equals(found) ? thing.value() : thing.repairFee();
        if (full <= 0 || charged(thing, record.get().at(), leaver)) {
            return Optional.empty();
        }
        List<Long> beds = thing.personal() && thing.bedId() != null && room.equals(thing.roomId())
                ? List.of(thing.bedId())
                : inventory.bedsOfRoom(room).stream().map(Inventory.BedSlot::bedId).toList();
        // a resident released by their own check-out record is not charged for later damage
        long released = "CHECK_OUT".equals(record.get().source()) ? record.get().studentId() : 0;
        List<Occupant> payers = new ArrayList<>(occupants(beds, record.get().at(), until).stream()
                .filter(o -> o.studentId() != exceptStudent && o.studentId() != released).toList());
        payers.sort((x, y) -> Boolean.compare(y.allocationId() == leaver, x.allocationId() == leaver));
        return payers.isEmpty() ? Optional.empty()
                : Optional.of(new Assessment(thing, record.get(), found, full, List.copyOf(payers)));
    }

    /**
     * Charges the assessment once per record: a DAMAGE Invoice to every payer but the leaver.
     *
     * @param leaver the Allocation whose share is settled at its check-out, not invoiced (0: none)
     * @return the leaver's share when there is a leaver, else the whole amount (0: already charged)
     */
    long charge(Assessment a, String source, long sourceId, String label, long leaver) {
        RoomThings.Thing thing = a.thing();
        boolean fixture = RoomThings.FIXTURE.equals(thing.kind());
        if (jdbc.sql("""
                INSERT INTO asg_item_charge (furniture_item_id, room_fixture_id, baseline_at, condition, source,
                                             source_id, amount)
                VALUES (:item, :fixture, :since, :found, :source, :sid, :amount) ON CONFLICT DO NOTHING
                """).param("item", fixture ? null : thing.id()).param("fixture", fixture ? thing.id() : null)
                .param("since", Timestamp.from(a.record().at())).param("found", a.found()).param("source", source)
                .param("sid", sourceId).param("amount", a.full()).update() == 0) {
            return 0;
        }
        int n = a.payers().size();
        Map<Long, Inventory.BedSlot> slots = inventory.beds(a.payers().stream().map(Occupant::bedId).toList());
        Instant due = Instant.now(clock).plus(Duration.ofDays(parameters.intValue("checkout.damage_due_days")));
        String what = thing.label() + " · " + ("MISSING".equals(a.found()) ? "Missing" : "Needs repair")
                + (n > 1 ? " ÷ " + n : "");
        long leaverShare = 0;
        for (int i = 0; i < n; i++) {
            Occupant o = a.payers().get(i);
            long share = i == 0 ? CheckOutCharges.leaverShare(a.full(), n) : CheckOutCharges.roommateShare(a.full(), n);
            if (o.allocationId() == leaver) {
                leaverShare = share;
                continue;
            }
            Inventory.BedSlot slot = slots.get(o.bedId());
            billing.issueCharge(new Billing.ChargeRequest(o.termId(), o.studentId(), o.allocationId(),
                    thing.buildingId(), "DAMAGE", label + (slot == null ? "" : " · Room " + slot.roomCode()), share,
                    List.of(new Billing.ChargeLine(what, share)), due,
                    "ITEM-" + source + "-" + sourceId + "-" + thing.kind() + thing.id() + "-" + o.allocationId()));
        }
        audit.record("ITEM_DAMAGE_CHARGED", AuditLog.Tone.INFO, fixture ? "Room fixture" : "Furniture item",
                thing.id(), thing.label(), Map.of("source", source, "amount", a.full(), "payers", n));
        return leaver > 0 ? leaverShare : a.full();
    }

    /**
     * The damage since this record was charged already (once per thing and record), other than by the leaver's own
     * check-out (its verification recomputes it).
     */
    private boolean charged(RoomThings.Thing thing, Instant since, long leaver) {
        return jdbc.sql("""
                SELECT count(*) FROM asg_item_charge WHERE %s = :id AND baseline_at = :since
                  AND NOT (source = 'CHECK_OUT' AND source_id IN (SELECT id FROM asg_check_out WHERE allocation_id = :leaver))
                """.formatted(RoomThings.FIXTURE.equals(thing.kind()) ? "room_fixture_id" : "furniture_item_id"))
                .param("id", thing.id()).param("since", Timestamp.from(since)).param("leaver", leaver)
                .query(Long.class).single() > 0;
    }

    /** Who lived on the Beds between the record and {@code until}: one Allocation per student, the latest. */
    private List<Occupant> occupants(List<Long> beds, Instant since, Instant until) {
        if (beds.isEmpty()) {
            return List.of();
        }
        return jdbc.sql("""
                SELECT DISTINCT ON (student_id) id, student_id, term_id, bed_id FROM asg_allocation
                WHERE bed_id IN (:beds) AND status IN ('ACTIVE', 'ENDED')
                  AND resident_at IS NOT NULL AND resident_at < :until AND (ended_at IS NULL OR ended_at > :since)
                ORDER BY student_id, id DESC
                """).param("beds", beds).param("until", Timestamp.from(until)).param("since", Timestamp.from(since))
                .query((rs, i) -> new Occupant(rs.getLong("id"), rs.getLong("student_id"), rs.getLong("term_id"),
                        rs.getLong("bed_id")))
                .list();
    }
}
