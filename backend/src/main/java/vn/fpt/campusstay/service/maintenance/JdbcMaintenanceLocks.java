package vn.fpt.campusstay.service.maintenance;

import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

import vn.fpt.campusstay.service.inventory.MaintenanceLocks;
import vn.fpt.campusstay.service.inventory.RoomThings;

/** A thing is locked while a request on it is Created or In progress (spec 2026-12-07 §3). */
@Component
class JdbcMaintenanceLocks implements MaintenanceLocks {

    private final JdbcClient jdbc;

    JdbcMaintenanceLocks(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    public boolean isLocked(String kind, long id) {
        String column = RoomThings.FIXTURE.equals(kind) ? "room_fixture_id" : "furniture_item_id";
        // A replacement on its way to a request is held for it too.
        String supply = RoomThings.FIXTURE.equals(kind) ? "" : " OR supply_item_id = :id AND supply_status = 'DELIVERED'";
        return jdbc.sql("SELECT count(*) FROM mnt_request WHERE (" + column + " = :id AND status IN ('SUBMITTED', 'IN_PROGRESS')"
                + supply + ")")
                .param("id", id).query(Long.class).single() > 0;
    }

    @Override
    public Map<String, String> openInRoom(long roomId) {
        Map<String, String> open = new HashMap<>();
        jdbc.sql("""
                SELECT code, furniture_item_id, room_fixture_id FROM mnt_request
                WHERE room_id = :room AND status IN ('SUBMITTED', 'IN_PROGRESS')
                """).param("room", roomId).query((rs, i) -> {
                    long item = rs.getLong("furniture_item_id");
                    if (!rs.wasNull()) {
                        open.put(RoomThings.ITEM + item, rs.getString("code"));
                    }
                    long fixture = rs.getLong("room_fixture_id");
                    if (!rs.wasNull()) {
                        open.put(RoomThings.FIXTURE + fixture, rs.getString("code"));
                    }
                    return null;
                }).list();
        return open;
    }

    @Override
    public Map<Long, String> codes(Collection<Long> requestIds) {
        Map<Long, String> codes = new HashMap<>();
        if (!requestIds.isEmpty()) {
            jdbc.sql("SELECT id, code FROM mnt_request WHERE id IN (:ids)").param("ids", List.copyOf(requestIds))
                    .query((rs, i) -> codes.put(rs.getLong("id"), rs.getString("code"))).list();
        }
        return codes;
    }
}
