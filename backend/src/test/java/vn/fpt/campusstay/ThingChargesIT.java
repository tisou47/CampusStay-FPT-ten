package vn.fpt.campusstay;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Duration;
import java.time.Instant;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;

import vn.fpt.campusstay.service.assignment.ThingCharges;

/** The record rule of damage charges (spec 2026-12-07 §5, plan Review Focus 4; TC-ASG-301…307). */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(PostgresTestcontainer.class)
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
class ThingChargesIT extends MaintenanceTestBase {

    @Autowired
    ThingCharges charges;

    /** A student who moved in {@code since} days ago and left {@code left} days ago (null: still there). */
    long lived(int n, String room, String bed, int since, Integer left) {
        return jdbc.sql("""
                INSERT INTO asg_allocation (term_id, student_id, bed_id, source, allocated_at, checked_in_at,
                                            resident_at, status, ended_at, end_reason)
                SELECT :term, u.id, b.id, 'MANUAL', now() - make_interval(days => :since),
                       now() - make_interval(days => :since), now() - make_interval(days => :since),
                       CASE WHEN CAST(:left AS INT) IS NULL THEN 'ACTIVE' ELSE 'ENDED' END,
                       now() - make_interval(days => CAST(:left AS INT)),
                       CASE WHEN CAST(:left AS INT) IS NULL THEN NULL ELSE 'CHECK_OUT' END
                FROM auth_user u, inv_bed b JOIN inv_room r ON r.id = b.room_id
                WHERE u.email = :email AND r.code = :room AND b.label = :bed
                RETURNING id
                """).param("term", termId).param("email", student(n)).param("room", room).param("bed", bed)
                .param("since", since).param("left", left).query(Long.class).single();
    }

    /** A submitted inspection of the Room {@code days} ago that found the thing in {@code condition}. */
    void inspected(String room, String kind, long id, String condition, int days) {
        long run = jdbc.sql("""
                INSERT INTO mnt_inspection_run (building_id, run_date, due_at, status, submitted_at)
                SELECT building_id, CURRENT_DATE - :d, now() - make_interval(days => :d), 'SUBMITTED',
                       now() - make_interval(days => :d)
                FROM inv_room WHERE code = :r RETURNING id
                """).param("d", days).param("r", room).query(Long.class).single();
        long inspected = jdbc.sql("""
                INSERT INTO mnt_inspection_room (run_id, room_id, status, inspected_at)
                SELECT :run, id, 'INSPECTED', now() - make_interval(days => :d) FROM inv_room WHERE code = :r
                RETURNING id
                """).param("run", run).param("d", days).param("r", room).query(Long.class).single();
        jdbc.sql("INSERT INTO mnt_inspection_finding (inspection_room_id, " + ("FIXTURE".equals(kind)
                ? "room_fixture_id" : "furniture_item_id") + ", condition) VALUES (:ir, :id, :c)")
                .param("ir", inspected).param("id", id).param("c", condition).update();
    }

    /** A FINAL check-in report of the Allocation {@code days} ago with one fixture line. @return its id */
    long checkInReport(long allocation, long fixture, String condition, int days) {
        long handover = jdbc.sql("""
                INSERT INTO asg_handover (allocation_id, room_id, status, source, opened_at, due_at, submitted_at,
                                          finalized_at)
                SELECT a.id, b.room_id, 'FINAL', 'STUDENT', now() - make_interval(days => :d),
                       now() - make_interval(days => :d) + interval '1 day', now() - make_interval(days => :d),
                       now() - make_interval(days => :d)
                FROM asg_allocation a JOIN inv_bed b ON b.id = a.bed_id WHERE a.id = :a RETURNING id
                """).param("a", allocation).param("d", days).query(Long.class).single();
        jdbc.sql("INSERT INTO asg_handover_fixture (handover_id, room_fixture_id, condition) VALUES (:h, :f, :c)")
                .param("h", handover).param("f", fixture).param("c", condition).update();
        return handover;
    }

    /** A verified check-out of the Allocation {@code days} ago with one fixture line. */
    void checkedOut(long allocation, long fixture, String condition, int days) {
        long checkOut = jdbc.sql("""
                INSERT INTO asg_check_out (allocation_id, reason, status, electricity, water, condition_good,
                                           key_returned, completed_at, flagged_at, verified_at)
                VALUES (:a, 'TERM_END', 'COMPLETED', 1, 1, true, true, now() - make_interval(days => :d),
                        now() - make_interval(days => :d), now() - make_interval(days => :d))
                RETURNING id
                """).param("a", allocation).param("d", days).query(Long.class).single();
        jdbc.sql("INSERT INTO asg_check_out_fixture (check_out_id, room_fixture_id, condition) VALUES (:c, :f, :s)")
                .param("c", checkOut).param("f", fixture).param("s", condition).update();
    }

    void fixtureFee(String room, String kind, long fee) {
        jdbc.sql("""
                INSERT INTO inv_fixture_fee (room_class_id, kind, repair_fee)
                SELECT room_class_id, :k, :fee FROM inv_room WHERE code = :r
                ON CONFLICT (room_class_id, kind) DO UPDATE SET repair_fee = EXCLUDED.repair_fee
                """).param("k", kind).param("fee", fee).param("r", room).update();
    }

    /** The DAMAGE Invoice amounts of the Allocation. */
    java.util.List<Long> damage(long allocation) {
        return jdbc.sql("SELECT amount FROM bil_invoice WHERE allocation_id = :a AND type = 'DAMAGE' ORDER BY id")
                .param("a", allocation).query(Long.class).list();
    }

    /** Staff open a request from the check-in report, take it and mark it done with the cause. */
    void fixFromCheckIn(long fixture, long handover, String cause) throws Exception {
        String staff = bearer(STAFF_A2);
        String id = created(create(staff, "FIXTURE", fixture).param("handoverId", String.valueOf(handover)));
        postJson("/maintenance-requests/" + id + "/take", staff, "{}").andExpect(status().isNoContent());
        postJson("/maintenance-requests/" + id + "/done", staff, "{\"cause\":\"" + cause + "\"}")
                .andExpect(status().isNoContent());
    }

    long room(String code) {
        return jdbc.sql("SELECT id FROM inv_room WHERE code = :c").param("c", code).query(Long.class).single();
    }

    String bearer(String email) throws Exception {
        return TestAuth.bearer(mvc, email);
    }

    /**
     * TC-ASG-301/307 (the agreed example): the washbasin's record is an inspection; D leaves with it fine (verified);
     * C moves in and finds it broken; the request is done as student damage → A and B pay half the Room Class's
     * fixture fee each, C and D nothing.
     */
    @Test
    void agreedExampleChargesWhoLivedWithIt() throws Exception {
        long basin = fixture("A-105", "WASHBASIN");
        fixtureFee("A-105", "WASHBASIN", 200_000);
        long a = lived(30, "A-105", "A", 120, null);
        long b = lived(31, "A-105", "B", 120, null);
        long d = lived(32, "A-105", "C", 120, 60);
        inspected("A-105", "FIXTURE", basin, "OK", 90);
        checkedOut(d, basin, "OK", 60);
        long c = lived(33, "A-105", "D", 30, null);
        long report = checkInReport(c, basin, "NEEDS_REPAIR", 29);

        fixFromCheckIn(basin, report, "STUDENT_DAMAGE");

        assertThat(damage(a)).containsExactly(100_000L);
        assertThat(damage(b)).containsExactly(100_000L);
        assertThat(damage(c)).isEmpty();
        assertThat(damage(d)).isEmpty();
    }

    /** TC-ASG-302 (Review Focus 4): only the student whose check-in report found it lived there → nobody pays. */
    @Test
    void onlyTheFinderLivedThere() throws Exception {
        long basin = fixture("A-106", "WASHBASIN");
        inspected("A-106", "FIXTURE", basin, "OK", 60);
        long c = lived(34, "A-106", "A", 30, null);
        long report = checkInReport(c, basin, "NEEDS_REPAIR", 29);

        fixFromCheckIn(basin, report, "STUDENT_DAMAGE");

        assertThat(damage(c)).isEmpty();
        assertThat(jdbc.sql("SELECT count(*) FROM asg_item_charge WHERE room_fixture_id = :f").param("f", basin)
                .query(Long.class).single()).isZero();
    }

    /** TC-ASG-303: a second charge measured from the same record charges nothing. */
    @Test
    void oneChargePerRecord() {
        long ac = item("A-107");
        inspected("A-107", "ITEM", ac, "USABLE", 60);
        long a = lived(35, "A-107", "A", 90, null);
        Instant until = Instant.now().minus(Duration.ofDays(1));

        long first = charges.chargeRequest("ITEM", ac, room("A-107"), 0, "NEEDS_REPAIR", until, 0, 0, 900_001L, "MR-T303A");
        long second = charges.chargeRequest("ITEM", ac, room("A-107"), 0, "NEEDS_REPAIR", until, 0, 0, 900_002L, "MR-T303B");

        assertThat(first).isPositive();
        assertThat(second).isZero();
        assertThat(damage(a)).hasSize(1);
    }

    /** TC-ASG-304: a request done as wear charges nobody. */
    @Test
    void wearIsFree() throws Exception {
        long ac = item("A-108");
        inspected("A-108", "ITEM", ac, "USABLE", 60);
        long a = lived(36, "A-108", "A", 90, null);
        String id = created(create(bearer(student(36)), "ITEM", ac));
        String staff = bearer(STAFF_A2);
        postJson("/maintenance-requests/" + id + "/take", staff, "{}").andExpect(status().isNoContent());
        postJson("/maintenance-requests/" + id + "/done", staff, "{\"cause\":\"WEAR\"}").andExpect(status().isNoContent());

        assertThat(damage(a)).isEmpty();
    }

    /** TC-ASG-305: an item in a Block store is never charged. */
    @Test
    void storeItemIsFree() {
        long spare = jdbc.sql("SELECT id FROM inv_furniture_item WHERE asset_code = 'FRG-ASTORE-1'").query(Long.class)
                .single();
        assertThat(charges.chargeRequest("ITEM", spare, room("A-101"), 0, "NEEDS_REPAIR", Instant.now(), 0, 0, 900_003L, "MR-T305"))
                .isZero();
    }

    /** TC-ASG-306: a missing item costs its type's value, split among the Room's residents. */
    @Test
    void missingCostsTheValue() {
        long ac = item("A-109");
        long value = jdbc.sql("""
                SELECT t.unit_price FROM inv_furniture_item i JOIN inv_furniture_type t ON t.id = i.furniture_type_id
                WHERE i.id = :i
                """).param("i", ac).query(Long.class).single();
        inspected("A-109", "ITEM", ac, "USABLE", 60);
        long a = lived(37, "A-109", "A", 90, null);
        long b = lived(38, "A-109", "B", 90, null);

        long full = charges.chargeRequest("ITEM", ac, room("A-109"), 0, "MISSING", Instant.now(), 0, 0, 900_004L, "MR-T306");

        assertThat(full).isEqualTo(value);
        assertThat(damage(a).getFirst() + damage(b).getFirst()).isEqualTo(value);
    }

    /**
     * A personal item replaced after it went missing (Lost, out of its Room and Bed) is charged where the request
     * found it, to its Bed's student only: before, the lookup failed (404) or split it among the roommates.
     */
    @Test
    void replacedPersonalItemIsChargedToItsBed() {
        long bed = jdbc.sql("SELECT b.id FROM inv_bed b JOIN inv_room r ON r.id = b.room_id WHERE r.code = 'A-104' AND b.label = 'A'")
                .query(Long.class).single();
        long desk = jdbc.sql("""
                INSERT INTO inv_furniture_item (asset_code, furniture_type_id, room_id, bed_id)
                SELECT 'DESK-T104A', t.id, b.room_id, b.id FROM inv_furniture_type t, inv_bed b
                WHERE t.code = 'DESK' AND b.id = :bed RETURNING id
                """).param("bed", bed).query(Long.class).single();
        inspected("A-104", "ITEM", desk, "USABLE", 60);
        long a = lived(40, "A-104", "A", 90, null);
        long b = lived(41, "A-104", "B", 90, null);
        jdbc.sql("""
                UPDATE inv_furniture_item SET room_id = NULL, bed_id = NULL, status = 'LOST', condition = 'MISSING',
                       store_building_id = (SELECT building_id FROM inv_room WHERE code = 'A-104')
                WHERE id = :id
                """).param("id", desk).update();

        long full = charges.chargeRequest("ITEM", desk, room("A-104"), bed, "MISSING", Instant.now(), 0, 0, 900_006L,
                "MR-T309");

        assertThat(full).isEqualTo(1_500_000L);
        assertThat(damage(a)).containsExactly(1_500_000L);
        assertThat(damage(b)).isEmpty();
    }

    /** No record at all → no charge (nothing to measure from). */
    @Test
    void noRecordNoCharge() {
        long ac = item("A-110");
        lived(39, "A-110", "A", 90, null);
        assertThat(charges.chargeRequest("ITEM", ac, room("A-110"), 0, "NEEDS_REPAIR", Instant.now(), 0, 0, 900_005L, "MR-T308"))
                .isZero();
    }
}
