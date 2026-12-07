package vn.fpt.campusstay.service.inventory;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Clock;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.service.setting.Parameters;

@Component
class JdbcRoomThings implements RoomThings {

    private static final Set<String> ITEM_CONDITIONS = Set.of("USABLE", "NEEDS_REPAIR", "MISSING");
    private static final Set<String> FIXTURE_CONDITIONS = Set.of("OK", "NEEDS_REPAIR");

    private static final String ITEMS = """
            SELECT i.id, i.room_id, i.bed_id, COALESCE(r.building_id, i.store_building_id) AS building_id,
                   t.use_scope = 'PERSONAL' AS personal, t.code, t.name || ' ' || i.asset_code AS label,
                   t.name_vi || ' ' || i.asset_code AS label_vi, i.condition, COALESCE(t.repair_fee, 0) AS repair_fee,
                   COALESCE(t.unit_price, 0) AS value
            FROM inv_furniture_item i JOIN inv_furniture_type t ON t.id = i.furniture_type_id
            LEFT JOIN inv_room r ON r.id = i.room_id LEFT JOIN inv_bed b ON b.id = i.bed_id
            """;

    private static final String FIXTURES = """
            SELECT f.id, f.room_id, r.building_id, k.code, k.name, k.name_vi, f.condition,
                   COALESCE(fee.repair_fee, :fallback) AS repair_fee
            FROM inv_room_fixture f JOIN inv_room r ON r.id = f.room_id JOIN inv_fixture_kind k ON k.code = f.kind
            LEFT JOIN inv_fixture_fee fee ON fee.kind = f.kind AND fee.room_class_id = r.room_class_id
            """;

    private final JdbcClient jdbc;
    private final MaintenanceLocks locks;
    private final Parameters parameters;
    private final Clock clock;

    JdbcRoomThings(JdbcClient jdbc, MaintenanceLocks locks, Parameters parameters, Clock clock) {
        this.jdbc = jdbc;
        this.locks = locks;
        this.parameters = parameters;
        this.clock = clock;
    }

    @Override
    @Transactional(readOnly = true)
    public Thing thing(String kind, long id) {
        return find(kind, id, " AND i.status = 'ACTIVE'");
    }

    @Override
    @Transactional(readOnly = true)
    public Thing recorded(String kind, long id) {
        return find(kind, id, "");
    }

    private Thing find(String kind, long id, String active) {
        var found = FIXTURE.equals(kind)
                ? jdbc.sql(FIXTURES + " WHERE f.id = :id").param("fallback", fallbackFee()).param("id", id)
                        .query(JdbcRoomThings::fixture).optional()
                : jdbc.sql(ITEMS + " WHERE i.id = :id" + active).param("id", id)
                        .query(JdbcRoomThings::item).optional();
        return found.orElseThrow(() -> ApiException.notFound("This furniture item or fixture does not exist."));
    }

    @Override
    @Transactional(readOnly = true)
    public List<Thing> thingsOf(long roomId) {
        List<Thing> things = new ArrayList<>(jdbc.sql(ITEMS + """
                 WHERE i.room_id = :room AND i.status = 'ACTIVE'
                ORDER BY (t.use_scope = 'PERSONAL'), b.label NULLS FIRST, t.sort_order, i.asset_code
                """).param("room", roomId).query(JdbcRoomThings::item).list());
        things.addAll(jdbc.sql(FIXTURES + " WHERE f.room_id = :room ORDER BY k.sort_order").param("room", roomId)
                .param("fallback", fallbackFee()).query(JdbcRoomThings::fixture).list());
        return things;
    }

    @Override
    @Transactional
    public void setCondition(String kind, long id, String condition, String reason, Long requestId, long by) {
        boolean fixture = FIXTURE.equals(kind);
        if (!(fixture ? FIXTURE_CONDITIONS : ITEM_CONDITIONS).contains(condition)) {
            throw ApiException.badRequest("BAD_CONDITION", "Choose a condition from the list.");
        }
        String before = jdbc.sql(fixture ? "SELECT condition FROM inv_room_fixture WHERE id = :id FOR UPDATE"
                : "SELECT condition FROM inv_furniture_item WHERE id = :id AND status = 'ACTIVE' FOR UPDATE")
                .param("id", id).query(String.class).optional()
                .orElseThrow(() -> ApiException.notFound("This furniture item or fixture does not exist."));
        if (requestId == null && locks.isLocked(kind, id)) {
            throw ApiException.conflict("THING_LOCKED",
                    "A maintenance request is open on it: its condition changes only with that request.");
        }
        if (before.equals(condition)) {
            return;
        }
        Timestamp now = Timestamp.from(clock.instant());
        String why = reason == null ? null : reason.length() > 500 ? reason.substring(0, 500) : reason;
        if (fixture) {
            long roomId = jdbc.sql("""
                    UPDATE inv_room_fixture SET condition = :c, updated_at = :now, version = version + 1 WHERE id = :id
                    RETURNING room_id
                    """).param("c", condition).param("now", now).param("id", id).query(Long.class).single();
            jdbc.sql("""
                    INSERT INTO inv_room_event (room_id, room_fixture_id, kind, from_value, to_value, reason, request_id,
                                                by_user, at)
                    VALUES (:room, :f, 'STATE', :from, :to, :why, :req, :by, :now)
                    """).param("room", roomId).param("f", id).param("from", before).param("to", condition)
                    .param("why", why).param("req", requestId).param("by", by).param("now", now).update();
            return;
        }
        jdbc.sql("UPDATE inv_furniture_item SET condition = :c, updated_at = :now, version = version + 1 WHERE id = :id")
                .param("c", condition).param("now", now).param("id", id).update();
        jdbc.sql("""
                INSERT INTO inv_furniture_event (item_id, kind, from_value, to_value, reason, request_id, by_user, at)
                VALUES (:id, 'CONDITION', :from, :to, :why, :req, :by, :now)
                """).param("id", id).param("from", before).param("to", condition).param("why", why)
                .param("req", requestId).param("by", by).param("now", now).update();
    }

    @Override
    @Transactional
    public void logRoom(long roomId, Long fixtureId, String kind, String to, String reason, Long requestId, long by) {
        jdbc.sql("""
                INSERT INTO inv_room_event (room_id, room_fixture_id, kind, to_value, reason, request_id, by_user, at)
                VALUES (:room, :f, :kind, :to, :why, :req, :by, :now)
                """).param("room", roomId).param("f", fixtureId).param("kind", kind)
                .param("to", to.length() > 40 ? to.substring(0, 40) : to)
                .param("why", reason == null || reason.length() <= 500 ? reason : reason.substring(0, 500))
                .param("req", requestId).param("by", by).param("now", Timestamp.from(clock.instant())).update();
    }

    private long fallbackFee() {
        return parameters.intValue("maintenance.fixture_default_fee");
    }

    private static Thing item(ResultSet rs, int n) throws SQLException {
        return new Thing(ITEM, rs.getLong("id"), rs.getObject("room_id", Long.class), rs.getObject("bed_id", Long.class),
                rs.getLong("building_id"), rs.getBoolean("personal"), rs.getString("code"), rs.getString("label"), rs.getString("label_vi"),
                rs.getString("condition"), rs.getLong("repair_fee"), rs.getLong("value"));
    }

    private static Thing fixture(ResultSet rs, int n) throws SQLException {
        return new Thing(FIXTURE, rs.getLong("id"), rs.getLong("room_id"), null, rs.getLong("building_id"), false,
                rs.getString("code"), rs.getString("name"), rs.getString("name_vi"), rs.getString("condition"), rs.getLong("repair_fee"), 0);
    }
}
