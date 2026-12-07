package vn.fpt.campusstay.service.maintenance;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.stream.Collectors;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

import vn.fpt.campusstay.security.BlockScope;
import vn.fpt.campusstay.security.CurrentUser;
import vn.fpt.campusstay.security.Permission;
import vn.fpt.campusstay.security.Role;
import vn.fpt.campusstay.dto.setting.TermSummary;
import vn.fpt.campusstay.service.assignment.Residences;
import vn.fpt.campusstay.service.setting.TermCatalog;
import vn.fpt.campusstay.service.inventory.Inventory;
import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.service.maintenance.InspectionRunService.Meters;

/** Reads the inspection screens share. */
@Component
class InspectionRunStore {

    record Run(long id, Long scheduleId, long buildingId, LocalDate date, Instant dueAt,
            Long inspectorId, String status) {
    }

    record RoomRow(long id, long roomId, String status, Meters meters) {
    }

    /** A finding of the run: {@code key} is the thing's kind and id ({@code ITEM12}). */
    record StoredFinding(long id, String key, String condition, String cause, String note) {
    }

    private final JdbcClient jdbc;
    private final CurrentUser currentUser;
    private final BlockScope blockScope;
    private final Inventory inventory;
    private final TermCatalog terms;
    private final Residences residences;

    InspectionRunStore(JdbcClient jdbc, CurrentUser currentUser, BlockScope blockScope, Inventory inventory,
            TermCatalog terms, Residences residences) {
        this.jdbc = jdbc;
        this.currentUser = currentUser;
        this.blockScope = blockScope;
        this.inventory = inventory;
        this.terms = terms;
        this.residences = residences;
    }

    /** Students live in the Room now. */
    boolean occupied(long roomId) {
        return !residences.residentsOfBeds(inventory.bedsOfRoom(roomId).stream().map(Inventory.BedSlot::bedId).toList())
                .isEmpty();
    }

    /** The ids a photo may name: {@code furniture-<id>} of each item of the Room. */
    java.util.Set<String> photoItems(long roomId) {
        return inventory.furnitureLines(roomId).stream().map(f -> "furniture-" + f.id())
                .collect(Collectors.toSet());
    }

    /** A photo's item id ({@code furniture-<id>}) from its stored key. */
    static String checkId(String key) {
        return key.equals("PEOPLE") ? "people" : "furniture-" + key.substring("FURNITURE:".length());
    }

    /** The run belongs to a pre-arrival schedule: its Rooms need their meters read. */
    boolean preArrival(Run run) {
        return run.scheduleId() != null && jdbc.sql("SELECT kind FROM mnt_inspection_schedule WHERE id = :id")
                .param("id", run.scheduleId()).query(String.class).optional().map("PRE_ARRIVAL"::equals).orElse(false);
    }

    /**
     * A run nobody holds (its inspector left or was disabled) is open to the Block's Staff (the scope was checked):
     * reading it is allowed, and the first one to change it takes it.
     */
    void requireAssigned(Run run, boolean lock) {
        if (run.inspectorId() == null && currentUser.require(Permission.PROCESS_MAINTENANCE).role() == Role.STAFF) {
            if (lock) {
                jdbc.sql("UPDATE mnt_inspection_run SET inspector_id = :me WHERE id = :id AND inspector_id IS NULL")
                        .param("me", currentUser.id()).param("id", run.id()).update();
            }
            return;
        }
        if (run.inspectorId() == null || run.inspectorId() != currentUser.id()) {
            throw ApiException.forbidden("INSPECTION_NOT_ASSIGNED",
                    "This inspection run is assigned to another staff member.");
        }
    }

    static void open(Run run) {
        if (run.status().equals("SUBMITTED")) {
            throw ApiException.conflict("RUN_SUBMITTED", "This inspection run is already submitted.");
        }
    }

    Run run(String id, boolean lock) {
        String value = id == null ? "" : id.trim().toUpperCase(Locale.ROOT).replaceFirst("^INS-", "");
        Run run = InspectionScheduleService.parse(value).flatMap(n -> jdbc.sql("SELECT * FROM mnt_inspection_run WHERE id = :id"
                + (lock ? " FOR UPDATE" : "")).param("id", n).query((rs, i) -> runRow(rs)).optional())
                .orElseThrow(() -> ApiException.notFound("This inspection run does not exist."));
        blockScope.check(run.buildingId());
        if (lock || currentUser.require(Permission.PROCESS_MAINTENANCE).role() == Role.STAFF) {
            requireAssigned(run, lock);
        }
        return run;
    }

    RoomRow room(Run run, String roomCode) {
        String code = roomCode == null ? "" : roomCode.trim();
        Map<Long, Inventory.BedSlot> info = roomInfo(run.buildingId());
        return roomRows(run.id()).stream()
                .filter(r -> info.containsKey(r.roomId()) && info.get(r.roomId()).roomCode().equalsIgnoreCase(code))
                .findFirst().orElseThrow(() -> ApiException.notFound("Room " + code + " is not in this run."));
    }

    List<RoomRow> roomRows(long runId) {
        return jdbc.sql("""
                SELECT id, room_id, status, electricity, water, meter_replaced FROM mnt_inspection_room
                WHERE run_id = :run ORDER BY id
                """).param("run", runId)
                .query((rs, i) -> new RoomRow(rs.getLong("id"), rs.getLong("room_id"), rs.getString("status"),
                        rs.getBigDecimal("electricity") == null ? null : new Meters(rs.getBigDecimal("electricity"),
                                rs.getBigDecimal("water"), rs.getBoolean("meter_replaced"))))
                .list();
    }

    Map<Long, List<StoredFinding>> findings(List<Long> roomIds) {
        if (roomIds.isEmpty()) {
            return Map.of();
        }
        return jdbc.sql("""
                SELECT id, inspection_room_id, furniture_item_id, room_fixture_id, condition, cause, note
                FROM mnt_inspection_finding WHERE inspection_room_id IN (:rooms) ORDER BY id
                """).param("rooms", roomIds)
                .query((rs, i) -> Map.entry(rs.getLong("inspection_room_id"), new StoredFinding(rs.getLong("id"),
                        rs.getObject("room_fixture_id") != null ? "FIXTURE" + rs.getLong("room_fixture_id")
                                : "ITEM" + rs.getLong("furniture_item_id"),
                        rs.getString("condition"), rs.getString("cause"), rs.getString("note"))))
                .list().stream().collect(Collectors.groupingBy(Map.Entry::getKey, LinkedHashMap::new,
                        Collectors.mapping(Map.Entry::getValue, Collectors.toList())));
    }

    /** Room id → one of its Beds (Room code, floor, Room Type and Class). */
    Map<Long, Inventory.BedSlot> roomInfo(long buildingId) {
        Map<Long, Inventory.BedSlot> rooms = new HashMap<>();
        inventory.bedsOfBuilding(buildingId).forEach(b -> rooms.putIfAbsent(b.roomId(), b));
        return rooms;
    }

    static Run runRow(ResultSet rs) throws SQLException {
        return new Run(rs.getLong("id"), rs.getObject("schedule_id", Long.class), rs.getLong("building_id"),
                rs.getObject("run_date", LocalDate.class),
                rs.getTimestamp("due_at").toInstant(), rs.getObject("inspector_id", Long.class), rs.getString("status"));
    }
}
