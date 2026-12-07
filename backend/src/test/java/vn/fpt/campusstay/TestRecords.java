package vn.fpt.campusstay;

import org.springframework.jdbc.core.simple.JdbcClient;

/**
 * Records charges are measured from (spec 2026-12-07 §5): without one nobody pays for damage, so tests of check-out
 * charges first record the Room as inspected.
 */
public final class TestRecords {

    private TestRecords() {
    }

    /** An inspection {@code days} ago found every active item of the Room Usable and every fixture No problem. */
    public static void inspected(JdbcClient jdbc, String room, int days) {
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
        jdbc.sql("""
                INSERT INTO mnt_inspection_finding (inspection_room_id, furniture_item_id, condition)
                SELECT :ir, i.id, 'USABLE' FROM inv_furniture_item i JOIN inv_room r ON r.id = i.room_id
                WHERE r.code = :r AND i.status = 'ACTIVE'
                """).param("ir", inspected).param("r", room).update();
        jdbc.sql("""
                INSERT INTO mnt_inspection_finding (inspection_room_id, room_fixture_id, condition)
                SELECT :ir, f.id, 'OK' FROM inv_room_fixture f JOIN inv_room r ON r.id = f.room_id WHERE r.code = :r
                """).param("ir", inspected).param("r", room).update();
    }

    /** A fixture of the student's current Room with no open request (one open request per thing). */
    public static long freeFixture(JdbcClient jdbc, String email) {
        return jdbc.sql("""
                SELECT f.id FROM inv_room_fixture f JOIN inv_bed b ON b.room_id = f.room_id
                JOIN asg_allocation a ON a.bed_id = b.id JOIN auth_user u ON u.id = a.student_id
                WHERE u.email = :e AND a.status = 'ACTIVE'
                  AND NOT EXISTS (SELECT 1 FROM mnt_request m WHERE m.room_fixture_id = f.id
                                  AND m.status IN ('SUBMITTED', 'IN_PROGRESS'))
                ORDER BY a.id DESC, f.id LIMIT 1
                """).param("e", email).query(Long.class).single();
    }
}
