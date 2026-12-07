package vn.fpt.campusstay.service.inventory;

import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.security.BlockScope;
import vn.fpt.campusstay.security.CurrentUser;
import vn.fpt.campusstay.security.Permission;

/** Staff and Manager screens on the things of Rooms: the "needs repair" list and one Room's things and log. */
@Service
public class RoomThingsService {

    /** One thing as the screens show it; {@code openRequest}: the code of the open request locking it, or null. */
    public record ThingRow(String kind, String id, String label, String labelVi, String condition, String bed,
            String openRequest) {
    }

    /** A Room with things that need repair or are missing (spec 2026-12-07 §4). */
    public record NeedsRepairRoom(String room, String block, boolean occupied, List<ThingRow> things) {
    }

    public record LogEntry(Instant at, String kind, String thing, String from, String to, String reason, String request) {
    }

    public record RoomThingsPage(String room, boolean occupied, List<ThingRow> things, List<LogEntry> log) {
    }

    private final JdbcClient jdbc;
    private final CurrentUser currentUser;
    private final BlockScope blockScope;
    private final RoomThings things;
    private final MaintenanceLocks locks;
    private final BedOccupancy occupancy;

    public RoomThingsService(JdbcClient jdbc, CurrentUser currentUser, BlockScope blockScope, RoomThings things,
            MaintenanceLocks locks, BedOccupancy occupancy) {
        this.locks = locks;
        this.occupancy = occupancy;
        this.jdbc = jdbc;
        this.currentUser = currentUser;
        this.blockScope = blockScope;
        this.things = things;
    }

    @Transactional(readOnly = true)
    public List<NeedsRepairRoom> needsRepair(String block) {
        currentUser.require(Permission.VIEW_INVENTORY);
        List<Long> blocks = List.copyOf(blockScope.resolve(block).ids());
        record Row(long roomId, String room, String block) {
        }
        List<Row> rooms = jdbc.sql("""
                SELECT r.id, r.code, b.code AS block FROM inv_room r JOIN inv_building b ON b.id = r.building_id
                WHERE r.building_id IN (:b) AND r.status <> 'RETIRED'
                  AND (EXISTS (SELECT 1 FROM inv_furniture_item i WHERE i.room_id = r.id AND i.status = 'ACTIVE'
                               AND i.condition <> 'USABLE')
                    OR EXISTS (SELECT 1 FROM inv_room_fixture f WHERE f.room_id = r.id AND f.condition <> 'OK'))
                ORDER BY b.code, r.code
                """).param("b", blocks)
                .query((rs, i) -> new Row(rs.getLong("id"), rs.getString("code"), rs.getString("block"))).list();
        List<NeedsRepairRoom> out = new ArrayList<>();
        for (Row r : rooms) {
            out.add(new NeedsRepairRoom(r.room(), r.block(), occupied(r.roomId()),
                    rows(r.roomId()).stream().filter(t -> !"USABLE".equals(t.condition()) && !"OK".equals(t.condition()))
                            .toList()));
        }
        return out;
    }

    @Transactional(readOnly = true)
    public RoomThingsPage room(String code) {
        currentUser.require(Permission.VIEW_INVENTORY);
        record Room(long id, long buildingId, String code) {
        }
        Room room = jdbc.sql("SELECT id, building_id, code FROM inv_room WHERE upper(code) = upper(:c)").param("c", code)
                .query((rs, i) -> new Room(rs.getLong("id"), rs.getLong("building_id"), rs.getString("code")))
                .optional().orElseThrow(() -> ApiException.notFound("Room " + code + " does not exist."));
        blockScope.check(room.buildingId());
        record Raw(Instant at, String kind, String thing, String from, String to, String reason, Long request) {
        }
        List<Raw> raw = jdbc.sql("""
                SELECT at, kind, thing, from_value, to_value, reason, request FROM (
                    SELECT e.at, e.kind, coalesce(k.name, 'Room') AS thing, e.from_value, e.to_value, e.reason,
                           e.request_id AS request, e.id
                    FROM inv_room_event e LEFT JOIN inv_room_fixture f ON f.id = e.room_fixture_id
                    LEFT JOIN inv_fixture_kind k ON k.code = f.kind
                    WHERE e.room_id = :room
                    UNION ALL
                    SELECT e.at, e.kind, t.name || ' ' || i.asset_code, e.from_value, e.to_value, e.reason, e.request_id, e.id
                    FROM inv_furniture_event e JOIN inv_furniture_item i ON i.id = e.item_id
                    JOIN inv_furniture_type t ON t.id = i.furniture_type_id
                    WHERE i.room_id = :room AND e.kind IN ('CONDITION', 'REQUEST')
                ) x ORDER BY at DESC, id DESC LIMIT 200
                """).param("room", room.id())
                .query((rs, i) -> new Raw(rs.getTimestamp("at").toInstant(), rs.getString("kind"),
                        rs.getString("thing"), rs.getString("from_value"), rs.getString("to_value"),
                        rs.getString("reason"), rs.getObject("request", Long.class)))
                .list();
        Map<Long, String> codes = locks.codes(raw.stream().map(Raw::request).filter(java.util.Objects::nonNull).toList());
        List<LogEntry> log = raw.stream().map(r -> new LogEntry(r.at(), r.kind(), r.thing(), r.from(), r.to(), r.reason(),
                r.request() == null ? null : codes.get(r.request()))).toList();
        return new RoomThingsPage(room.code(), occupied(room.id()), rows(room.id()), log);
    }

    private List<ThingRow> rows(long roomId) {
        Map<String, String> open = locks.openInRoom(roomId);
        Map<Long, String> beds = new LinkedHashMap<>();
        jdbc.sql("SELECT id, label FROM inv_bed WHERE room_id = :room").param("room", roomId)
                .query((rs, i) -> beds.put(rs.getLong("id"), rs.getString("label"))).list();
        return things.thingsOf(roomId).stream()
                .map(t -> new ThingRow(t.kind(), String.valueOf(t.id()), t.label(), t.labelVi(), t.condition(),
                        t.bedId() == null ? null : beds.get(t.bedId()), open.get(t.kind() + t.id())))
                .toList();
    }

    /** Somebody lives in the Room now: a resident Allocation that has not ended. */
    boolean occupied(long roomId) {
        List<Long> beds = jdbc.sql("SELECT id FROM inv_bed WHERE room_id = :room").param("room", roomId)
                .query(Long.class).list();
        return !beds.isEmpty() && !occupancy.residents(beds).isEmpty();
    }
}
