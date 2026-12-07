package vn.fpt.campusstay;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

/**
 * Damage found at a check-out charged to who lived with the item since its record (spec 2026-12-07 §5): TC-ASG-780.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(PostgresTestcontainer.class)
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
class CheckInDamageIT {

    @Autowired
    MockMvc mvc;

    @Autowired
    JdbcClient jdbc;

    SelfCheckOutFlow flow;

    @BeforeEach
    void setUp() {
        flow = new SelfCheckOutFlow(mvc, jdbc);
    }

    private long sharedItem(String room) {
        return jdbc.sql("""
                SELECT i.id FROM inv_furniture_item i JOIN inv_room r ON r.id = i.room_id
                WHERE r.code = :room AND i.bed_id IS NULL AND i.status <> 'DISPOSED' ORDER BY i.id LIMIT 1
                """).param("room", room).query(Long.class).single();
    }

    /** The item's latest record: an inspection a month ago found it Usable (no record, no charge). */
    private void recordedUsable(long item) {
        long run = jdbc.sql("""
                INSERT INTO mnt_inspection_run (building_id, run_date, due_at, status, submitted_at)
                SELECT building_id, CURRENT_DATE - 30, now() - interval '30 days', 'SUBMITTED', now() - interval '30 days'
                FROM inv_furniture_item i JOIN inv_room r ON r.id = i.room_id WHERE i.id = :i RETURNING id
                """).param("i", item).query(Long.class).single();
        jdbc.sql("""
                WITH ir AS (INSERT INTO mnt_inspection_room (run_id, room_id, status, inspected_at)
                            SELECT :run, room_id, 'INSPECTED', now() - interval '30 days' FROM inv_furniture_item
                            WHERE id = :i RETURNING id)
                INSERT INTO mnt_inspection_finding (inspection_room_id, furniture_item_id, condition)
                SELECT id, :i, 'USABLE' FROM ir
                """).param("run", run).param("i", item).update();
    }

    /**
     * TC-ASG-780: shared damage found at a check-out is split among everyone who held a Bed in the Room that Term,
     * including a roommate who checked out earlier: they get their share as a DAMAGE Invoice.
     */
    @Test
    void sharedDamageReachesAnEarlierLeaver() throws Exception {
        String early = flow.resident(1, "A-101", "A");
        String late = flow.resident(2, "A-101", "B");
        flow.submit(early, 1000, 40).andExpect(status().isOk());
        long earlyAllocation = flow.allocationOf(1);
        long lateAllocation = flow.allocationOf(2);
        long item = sharedItem("A-101");
        recordedUsable(item);
        jdbc.sql("""
                INSERT INTO asg_furniture_report (allocation_id, furniture_item_id, condition, note, updated_at)
                VALUES (:a, :i, 'NEEDS_REPAIR', 'Broken', now())
                """).param("a", lateAllocation).param("i", item).update();

        flow.submit(late, 1010, 41).andExpect(status().isOk());

        assertThat(jdbc.sql("""
                SELECT coalesce(d.shared_with, 1) FROM asg_check_out_damage d JOIN asg_check_out c ON c.id = d.check_out_id
                WHERE c.allocation_id = :a AND d.furniture_item_id = :i
                """).param("a", lateAllocation).param("i", item).query(Integer.class).single()).isEqualTo(2);
        assertThat(jdbc.sql("""
                SELECT count(*) FROM bil_invoice WHERE allocation_id = :a AND type = 'DAMAGE'
                  AND reference LIKE :ref
                """).param("a", earlyAllocation).param("ref", "ITEM-CHECK_OUT-%-ITEM" + item + "-" + earlyAllocation)
                .query(Long.class).single()).isOne();
    }
}
