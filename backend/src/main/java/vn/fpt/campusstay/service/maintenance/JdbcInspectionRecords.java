package vn.fpt.campusstay.service.maintenance;

import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.service.assignment.InspectionRecords;

/** ASG's {@link InspectionRecords}: the latest conditions and meters inspections recorded in a Room. */
@Component
@Transactional(readOnly = true)
class JdbcInspectionRecords implements InspectionRecords {

    private final JdbcClient jdbc;

    JdbcInspectionRecords(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    public Optional<Condition> latest(String kind, long id, java.time.Instant before) {
        String column = "FIXTURE".equals(kind) ? "room_fixture_id" : "furniture_item_id";
        return jdbc.sql("""
                SELECT condition, at, source FROM (
                    SELECT f.condition, ir.inspected_at AS at, 'INSPECTION' AS source
                    FROM mnt_inspection_finding f JOIN mnt_inspection_room ir ON ir.id = f.inspection_room_id
                    WHERE f.%1$s = :id AND ir.status = 'INSPECTED' AND ir.inspected_at < :before
                    UNION ALL
                    SELECT CAST(:fine AS VARCHAR), resolved_at, 'REQUEST' FROM mnt_request
                    WHERE %1$s = :id AND status IN ('AWAITING_CONFIRMATION', 'COMPLETED')
                      AND resolved_at < :before AND coalesce(supply_status, '') <> 'RECEIVED'
                ) x ORDER BY at DESC LIMIT 1
                """.formatted(column)).param("id", id).param("before", java.sql.Timestamp.from(before))
                .param("fine", "FIXTURE".equals(kind) ? "OK" : "USABLE")
                .query((rs, i) -> new Condition(rs.getString("condition"), rs.getTimestamp("at").toInstant(),
                        rs.getString("source")))
                .optional();
    }

    @Override
    public Map<Long, String> latestNotes(long roomId) {
        Map<Long, String> result = new HashMap<>();
        jdbc.sql("""
                SELECT DISTINCT ON (f.furniture_item_id) f.furniture_item_id, f.note
                FROM mnt_inspection_finding f JOIN mnt_inspection_room ir ON ir.id = f.inspection_room_id
                WHERE ir.room_id = :room AND ir.status = 'INSPECTED' AND f.furniture_item_id IS NOT NULL
                ORDER BY f.furniture_item_id, ir.inspected_at DESC
                """).param("room", roomId)
                .query((rs, i) -> {
                    String note = rs.getString("note");
                    if (note != null && !note.isBlank()) {
                        result.put(rs.getLong("furniture_item_id"), note);
                    }
                    return null;
                }).list();
        return result;
    }

    @Override
    public List<Photo> latestPhotos(long roomId) {
        Optional<Long> latestRoom = jdbc.sql("""
                SELECT id FROM mnt_inspection_room
                WHERE room_id = :room AND status = 'INSPECTED'
                ORDER BY inspected_at DESC NULLS LAST, id DESC LIMIT 1
                """).param("room", roomId).query(Long.class).optional();
        if (latestRoom.isEmpty()) {
            return List.of();
        }
        return jdbc.sql("""
                SELECT id, check_key, file_id FROM mnt_inspection_photo
                WHERE inspection_room_id = :ir ORDER BY id
                """).param("ir", latestRoom.get())
                .query((rs, i) -> {
                    String key = rs.getString("check_key");
                    Long itemId = key != null && key.startsWith("FURNITURE:")
                            ? Long.parseLong(key.substring("FURNITURE:".length()))
                            : null;
                    return new Photo(rs.getLong("id"), itemId, rs.getLong("file_id"));
                }).list();
    }


    @Override
    public Optional<Meters> latestMeters(long roomId) {
        return jdbc.sql("""
                SELECT electricity, water, inspected_at FROM mnt_inspection_room
                WHERE room_id = :room AND status = 'INSPECTED' AND electricity IS NOT NULL AND water IS NOT NULL
                ORDER BY inspected_at DESC LIMIT 1
                """).param("room", roomId)
                .query((rs, i) -> new Meters(rs.getBigDecimal("electricity"), rs.getBigDecimal("water"),
                        rs.getTimestamp("inspected_at").toInstant()))
                .optional();
    }
}
