package vn.fpt.campusstay.service.inventory;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Set;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.security.CurrentUser;
import vn.fpt.campusstay.service.inventory.FurnitureStore.Item;
import vn.fpt.campusstay.service.inventory.FurnitureStore.Place;

/** {@link FurnitureSupply} on {@code inv_furniture_move}; the request's checks are Maintenance's. */
@Component
@Transactional(propagation = Propagation.MANDATORY)
class JdbcFurnitureSupply implements FurnitureSupply {

    private final JdbcClient jdbc;
    private final FurnitureStore store;
    private final FurnitureMoves moves;
    private final FurnitureBeds beds;
    private final BedOccupancy occupancy;
    private final MaintenanceLocks locks;
    private final CurrentUser currentUser;
    private final Clock clock;

    JdbcFurnitureSupply(JdbcClient jdbc, FurnitureStore store, FurnitureMoves moves, FurnitureBeds beds,
            BedOccupancy occupancy, MaintenanceLocks locks, CurrentUser currentUser, Clock clock) {
        this.jdbc = jdbc;
        this.store = store;
        this.moves = moves;
        this.beds = beds;
        this.occupancy = occupancy;
        this.locks = locks;
        this.currentUser = currentUser;
        this.clock = clock;
    }

    @Override
    @Transactional(readOnly = true)
    public List<Candidate> candidates(long forItemId) {
        record Row(long id, String asset, Long roomId, String room, String block, long have, long need) {
        }
        List<Row> rows = jdbc.sql("""
                SELECT i.id, i.asset_code, i.room_id, r.code AS room, b.code AS block,
                       (SELECT count(*) FROM inv_furniture_item x WHERE x.room_id = i.room_id AND x.status = 'ACTIVE'
                          AND x.furniture_type_id = i.furniture_type_id) AS have,
                       COALESCE((SELECT q.quantity FROM inv_room_class_requirement q
                                 WHERE q.room_class_id = r.room_class_id AND q.furniture_type_id = i.furniture_type_id), 0)
                           AS need
                FROM inv_furniture_item o
                JOIN inv_furniture_item i ON i.furniture_type_id = o.furniture_type_id AND i.id <> o.id
                LEFT JOIN inv_room orr ON orr.id = o.room_id
                LEFT JOIN inv_room r ON r.id = i.room_id
                JOIN inv_building b ON b.id = COALESCE(r.building_id, i.store_building_id)
                WHERE o.id = :item AND i.status = 'ACTIVE' AND i.condition = 'USABLE'
                  AND COALESCE(r.building_id, i.store_building_id) = COALESCE(orr.building_id, o.store_building_id)
                  AND (r.id IS NULL OR r.status <> 'RETIRED')
                  AND NOT EXISTS (SELECT 1 FROM inv_furniture_move m WHERE m.item_id = i.id AND m.status = 'PLANNED')
                ORDER BY i.room_id NULLS FIRST, r.code, i.asset_code
                """).param("item", forItemId)
                .query((rs, n) -> new Row(rs.getLong("id"), rs.getString("asset_code"), rs.getObject("room_id", Long.class),
                        rs.getString("room"), rs.getString("block"), rs.getLong("have"), rs.getLong("need")))
                .list();
        List<Long> roomIds = rows.stream().map(Row::roomId).filter(java.util.Objects::nonNull).distinct().toList();
        Set<Long> occupied = occupiedRooms(roomIds);
        return rows.stream()
                .filter(r -> r.roomId() == null || !occupied.contains(r.roomId()))
                .filter(r -> !locks.isLocked(RoomThings.ITEM, r.id()))
                .map(r -> new Candidate(r.id(), r.asset(), r.roomId() == null ? "Store " + r.block() : "Room " + r.room(),
                        r.roomId() != null && r.have() - 1 < r.need()))
                .toList();
    }

    @Override
    public void plan(long itemId, long forItemId, String reason) {
        if (candidates(forItemId).stream().noneMatch(c -> c.itemId() == itemId)) {
            throw ApiException.conflict("NOT_A_CANDIDATE", "This item cannot replace the one of the request.");
        }
        List<Item> items = store.lock(List.of(itemId, forItemId));
        Item item = items.stream().filter(i -> i.id() == itemId).findFirst().orElseThrow();
        Place to = items.stream().filter(i -> i.id() == forItemId).findFirst().orElseThrow().place();
        jdbc.sql("""
                INSERT INTO inv_furniture_move (item_id, from_room_id, from_store_building_id, to_room_id,
                                                to_store_building_id, reason, status, created_by, created_at)
                VALUES (:item, :fromRoom, :fromStore, :toRoom, :toStore, :reason, 'PLANNED', :by, :now)
                """)
                .param("item", itemId).param("fromRoom", item.place().roomId())
                .param("fromStore", item.place().roomId() == null ? item.place().buildingId() : null)
                .param("toRoom", to.roomId()).param("toStore", to.roomId() == null ? to.buildingId() : null)
                .param("reason", reason).param("by", currentUser.id()).param("now", now()).update();
    }

    @Override
    public void receive(long itemId, long forItemId, boolean missing, String reason) {
        long moveId = plannedMove(itemId);
        List<Item> items = store.lock(List.of(itemId, forItemId));
        Item item = items.stream().filter(i -> i.id() == itemId).findFirst().orElseThrow();
        Item old = items.stream().filter(i -> i.id() == forItemId).findFirst().orElseThrow();
        Timestamp now = now();
        Place storePlace = store.storePlace(old.place().buildingId());
        // The old item leaves first, so the new one takes its Bed.
        jdbc.sql("""
                UPDATE inv_furniture_item SET room_id = NULL, store_building_id = :store, status = :status,
                       updated_at = :now, version = version + 1
                WHERE id = :id
                """).param("store", old.place().buildingId()).param("status", missing ? "LOST" : "ACTIVE")
                .param("now", now).param("id", old.id()).update();
        store.event(old.id(), missing ? "STATUS" : "MOVED", missing ? "ACTIVE" : old.place().label(),
                missing ? "LOST" : storePlace.label(), reason);
        if (old.place().roomId() != null) {
            beds.relink(old.place().roomId());
        }
        jdbc.sql("UPDATE inv_furniture_move SET status = 'DONE', closed_by = :by, closed_at = :now WHERE id = :id")
                .param("by", currentUser.id()).param("now", now).param("id", moveId).update();
        Place to = old.place().roomId() != null ? moves.roomPlace(old.place().roomId()) : storePlace;
        moves.apply(item, to, reason, now);
    }

    @Override
    public void cancel(long itemId) {
        jdbc.sql("""
                UPDATE inv_furniture_move SET status = 'CANCELLED', closed_by = :by, closed_at = :now
                WHERE item_id = :item AND status = 'PLANNED'
                """).param("by", currentUser.id()).param("now", now()).param("item", itemId).update();
    }

    private long plannedMove(long itemId) {
        return jdbc.sql("SELECT id FROM inv_furniture_move WHERE item_id = :item AND status = 'PLANNED' FOR UPDATE")
                .param("item", itemId).query(Long.class).optional()
                .orElseThrow(() -> ApiException.conflict("NO_PLANNED_MOVE", "This replacement is not on its way."));
    }

    private Set<Long> occupiedRooms(List<Long> roomIds) {
        if (roomIds.isEmpty()) {
            return Set.of();
        }
        List<Long> bedIds = jdbc.sql("SELECT id FROM inv_bed WHERE room_id IN (:rooms)").param("rooms", roomIds)
                .query(Long.class).list();
        Set<Long> inUse = occupancy.bedsInUse(bedIds);
        return Set.copyOf(jdbc.sql("SELECT DISTINCT room_id FROM inv_bed WHERE id IN (:beds)")
                .param("beds", inUse.isEmpty() ? List.of(-1L) : List.copyOf(inUse)).query(Long.class).list());
    }

    private Timestamp now() {
        return Timestamp.from(Instant.now(clock));
    }
}
