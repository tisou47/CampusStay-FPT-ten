package vn.fpt.campusstay.service.maintenance;

import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

import vn.fpt.campusstay.repository.maintenance.RequestStore;
import vn.fpt.campusstay.service.assignment.CheckInRequests;

/** {@link CheckInRequests} from {@code mnt_request.handover_id}. */
@Component
class JdbcCheckInRequests implements CheckInRequests {

    private final JdbcClient jdbc;

    JdbcCheckInRequests(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    public Map<String, Line> ofReport(long handoverId) {
        Map<String, Line> lines = new LinkedHashMap<>();
        jdbc.sql("""
                SELECT code, status, furniture_item_id, room_fixture_id FROM mnt_request
                WHERE handover_id = :h AND status <> 'CANCELLED' ORDER BY id
                """).param("h", handoverId).query((rs, i) -> {
                    Long item = rs.getObject("furniture_item_id", Long.class);
                    String key = item != null ? "furniture-" + item : "fixture-" + rs.getLong("room_fixture_id");
                    return Map.entry(key, new Line(rs.getString("code"), RequestStore.statusLabel(rs.getString("status"))));
                }).list().forEach(e -> lines.put(e.getKey(), e.getValue()));
        return lines;
    }
}
