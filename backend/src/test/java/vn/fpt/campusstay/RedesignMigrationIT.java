package vn.fpt.campusstay;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.test.context.ActiveProfiles;

/** V195: the Maintenance and furniture redesign schema (spec 2026-12-07; TC-MNT-101). */
@SpringBootTest
@ActiveProfiles("test")
@Import(PostgresTestcontainer.class)
class RedesignMigrationIT {

    @Autowired
    JdbcClient jdbc;

    private long anyRoomItem() {
        return jdbc.sql("SELECT id FROM inv_furniture_item WHERE room_id IS NOT NULL ORDER BY id LIMIT 1")
                .query(Long.class).single();
    }

    private void request(long itemId, String status) {
        jdbc.sql("""
                INSERT INTO mnt_request (code, room_id, reporter_id, title, description, category, location, urgency,
                    priority, status, assignee_id, building_id, room_code, furniture_item_id)
                SELECT 'MR-T' || nextval('inv_asset_seq'), r.id, (SELECT min(id) FROM auth_user), 't', 'd', 'OTHER',
                    'ROOM', 'NORMAL', 'LOW', :status, (SELECT min(id) FROM auth_user), r.building_id, r.code, i.id
                FROM inv_furniture_item i JOIN inv_room r ON r.id = i.room_id WHERE i.id = :item
                """).param("status", status).param("item", itemId).update();
    }

    @Test
    void everyRoomHasSixFixtures() {
        assertThat(jdbc.sql("""
                SELECT count(*) FROM inv_room r
                WHERE (SELECT count(*) FROM inv_room_fixture f WHERE f.room_id = r.id) <> 6
                """).query(Long.class).single()).isZero();
        assertThat(jdbc.sql("SELECT count(*) FROM inv_fixture_kind").query(Long.class).single()).isEqualTo(6);
    }

    @Test
    void oldVocabularyIsGone() {
        long item = anyRoomItem();
        assertThatThrownBy(() -> jdbc.sql("UPDATE inv_furniture_item SET condition = 'GOOD' WHERE id = :id")
                .param("id", item).update()).isInstanceOf(DataIntegrityViolationException.class);
        assertThatThrownBy(() -> request(item, "RESOLVED")).isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void oneOpenRequestPerItem() {
        long item = jdbc.sql("""
                SELECT id FROM inv_furniture_item i WHERE room_id IS NOT NULL
                  AND NOT EXISTS (SELECT 1 FROM mnt_request m WHERE m.furniture_item_id = i.id)
                ORDER BY id DESC LIMIT 1
                """).query(Long.class).single();
        request(item, "COMPLETED");
        request(item, "SUBMITTED");
        assertThatThrownBy(() -> request(item, "IN_PROGRESS")).isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void disposedOnlyInStore() {
        long item = anyRoomItem();
        assertThatThrownBy(() -> jdbc.sql("UPDATE inv_furniture_item SET status = 'DISPOSED' WHERE id = :id")
                .param("id", item).update()).isInstanceOf(DataIntegrityViolationException.class);
    }
}
