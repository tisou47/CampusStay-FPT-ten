package vn.fpt.campusstay.service.inventory;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;

import org.springframework.context.event.EventListener;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.common.audit.AuditLog;
import vn.fpt.campusstay.event.FurnitureDamaged;
import vn.fpt.campusstay.dto.PageQuery;
import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.exception.FieldErrors;
import vn.fpt.campusstay.security.BlockScope;
import vn.fpt.campusstay.security.BlockSelection;
import vn.fpt.campusstay.security.CurrentUser;
import vn.fpt.campusstay.security.Permission;
import vn.fpt.campusstay.service.auth.BlockDirectory;
import vn.fpt.campusstay.service.auth.UserDirectory;
import vn.fpt.campusstay.service.inventory.FurnitureStore.Item;
import vn.fpt.campusstay.service.inventory.FurnitureStore.Place;

/**
 * Furniture items (ADR-24, spec D-21, §6.19): every piece with its asset code, status and location (a Room or
 * the store of a Block), and its history. Staff and Managers change the status and move items inside their
 * Blocks, now or as a planned move (a task); Managers register new items and move them between Blocks.
 */
@Service
public class FurnitureService {

    /** {@code kind}: Room or Store; {@code room} null in a store. */
    public record Location(String kind, String room, String block) {
    }

    public record PlannedMove(String id, Location to, String reason) {
    }

    public record FurnitureItem(String id, String assetCode, String typeId, String type, String typeVi, String category,
            String status, String condition, Location location, String note, PlannedMove plannedMove,
            Instant updatedAt) {
    }

    public record TypeOption(String id, String name, String nameVi) {
    }

    public record Options(List<TypeOption> types, List<String> statuses, List<String> conditions, List<String> blocks) {
    }

    public record FurniturePage(List<FurnitureItem> items, long total, Map<String, Long> counts, Options options) {
    }

    /**
     * One furniture type in one Block: items in the Block's store, in its Rooms, broken or in repair (wherever they
     * are) and waiting in a planned move; {@code unitPrice} is the real price of Admin › Furniture types (null: not
     * set) and {@code storeValue} the store's items at that price.
     */
    public record StockRow(String block, String typeId, String type, String typeVi, String category, String use,
            Long unitPrice, long inStore, long inRooms, long broken, long plannedMoves, long storeValue) {
    }

    /** Totals over the rows; {@code unpriced}: types that have items but no real price yet. */
    public record StockTotals(long inStore, long inRooms, long broken, long plannedMoves, long storeValue,
            long unpriced) {
    }

    public record StockPage(List<StockRow> rows, StockTotals totals, List<String> blocks) {
    }

    /** {@code kind}: Registered, Status changed or Moved; {@code from} / {@code to} are statuses or locations. */
    public record HistoryEntry(Instant at, String kind, String from, String to, String reason, String by) {
    }

    public record FurnitureDetail(FurnitureItem item, List<HistoryEntry> history) {
    }

    public record Registered(List<String> assetCodes) {
    }

    public record MoveRow(String id, String itemId, String assetCode, String type, String typeVi, Location from,
            Location to, String reason, String status, String createdBy, Instant createdAt, String closedBy,
            Instant closedAt) {
    }

    public record MovePage(List<MoveRow> items, long total, List<String> statuses) {
    }

    public record Moved(int moved, int planned) {
    }

    /** A student's view of an item of their Room, with the photos of their declaration. */
    public record RoomItem(String itemId, String assetCode, String type, String typeVi, String status, String bed,
            boolean personal, boolean reportable, String reportedCondition, String reportedNote, Instant reportedAt,
            List<ReportPhoto> reportedPhotos) {
    }

    /** A photo of a student's furniture declaration. */
    public record ReportPhoto(String id, String url) {
    }

    public record MyFurniture(String room, List<RoomItem> items) {
    }

    static final Map<String, String> STATUSES = FurnitureStore.statuses();
    static final Map<String, String> CONDITIONS = Map.of("USABLE", "Usable", "NEEDS_REPAIR", "Needs repair", "MISSING",
            "Missing");
    private static final List<String> CONDITION_ORDER = List.of("USABLE", "NEEDS_REPAIR", "MISSING");
    private static final Map<String, String> EVENT_KINDS = Map.of("REGISTERED", "Registered", "STATUS", "Status changed",
            "MOVED", "Moved", "REPAIR", "Repair", "CONDITION", "Condition changed", "REQUEST", "Maintenance request");
    private static final int MAX_REGISTER = 100;
    private static final String ITEM = """
            SELECT i.id, i.asset_code, i.furniture_type_id, t.name, t.name_vi, t.category, i.status, i.condition, i.note,
                   i.updated_at, i.room_id, r.code AS room, COALESCE(r.building_id, i.store_building_id) AS building_id,
                   COALESCE(rb.code, sb.code) AS block,
                   m.id AS move_id, m.reason AS move_reason, mr.code AS move_room, COALESCE(mrb.code, msb.code) AS move_block,
                   count(*) OVER () AS total
            FROM inv_furniture_item i JOIN inv_furniture_type t ON t.id = i.furniture_type_id
            LEFT JOIN inv_room r ON r.id = i.room_id LEFT JOIN inv_building rb ON rb.id = r.building_id
            LEFT JOIN inv_floor rf ON rf.id = r.floor_id
            LEFT JOIN inv_building sb ON sb.id = i.store_building_id
            LEFT JOIN inv_furniture_move m ON m.item_id = i.id AND m.status = 'PLANNED'
            LEFT JOIN inv_room mr ON mr.id = m.to_room_id LEFT JOIN inv_building mrb ON mrb.id = mr.building_id
            LEFT JOIN inv_building msb ON msb.id = m.to_store_building_id
            """;

    private final JdbcClient jdbc;
    private final CurrentUser currentUser;
    private final BlockScope blockScope;
    private final BlockDirectory blocks;
    private final UserDirectory users;
    private final AuditLog audit;
    private final Clock clock;
    private final FurnitureBeds beds;
    private final Inventory inventory;
    private final FurnitureStore store;
    private final RoomThings things;
    private final MaintenanceLocks locks;

    public FurnitureService(JdbcClient jdbc, CurrentUser currentUser, BlockScope blockScope, BlockDirectory blocks,
            UserDirectory users, AuditLog audit, Clock clock, FurnitureBeds beds, Inventory inventory,
            FurnitureStore store, RoomThings things, MaintenanceLocks locks) {
        this.things = things;
        this.locks = locks;
        this.jdbc = jdbc;
        this.currentUser = currentUser;
        this.blockScope = blockScope;
        this.blocks = blocks;
        this.users = users;
        this.audit = audit;
        this.clock = clock;
        this.beds = beds;
        this.inventory = inventory;
        this.store = store;
    }

    // ---------------------------------------------------------------- items

    /**
     * @param location {@code room} (in Rooms) or {@code store} (in the Block stores); blank = both
     * @param status   a status label; disposed items are listed only when asked for
     */
    @Transactional(readOnly = true)
    public FurniturePage list(String block, String room, String location, Long typeId, String status, String condition,
            String q,
            PageQuery page) {
        currentUser.require(Permission.VIEW_INVENTORY);
        BlockSelection scope = blockScope.resolve(block);
        StringBuilder where = new StringBuilder(" WHERE COALESCE(r.building_id, i.store_building_id) IN (:b)");
        Map<String, Object> params = new HashMap<>();
        params.put("b", List.copyOf(scope.ids()));
        if (room != null && !room.isBlank()) {
            where.append(" AND upper(r.code) = :room");
            params.put("room", room.trim().toUpperCase(Locale.ROOT));
        }
        if ("room".equalsIgnoreCase(location)) {
            where.append(" AND i.room_id IS NOT NULL");
        } else if ("store".equalsIgnoreCase(location)) {
            where.append(" AND i.store_building_id IS NOT NULL");
        }
        if (typeId != null) {
            where.append(" AND i.furniture_type_id = :type");
            params.put("type", typeId);
        }
        String conditionCode = condition == null || condition.isBlank() ? null : CONDITIONS.entrySet().stream()
                .filter(e -> e.getKey().equalsIgnoreCase(condition.trim()) || e.getValue().equalsIgnoreCase(condition.trim()))
                .map(Map.Entry::getKey).findFirst().orElse("NONE");
        if (conditionCode != null) {
            where.append(" AND i.condition = :condition");
            params.put("condition", conditionCode);
        }
        if (q != null && !q.isBlank()) {
            where.append(" AND (upper(i.asset_code) LIKE :q OR upper(r.code) LIKE :q OR upper(t.name) LIKE :q"
                    + " OR upper(t.name_vi) LIKE :q)");
            params.put("q", "%" + q.trim().toUpperCase(Locale.ROOT) + "%");
        }
        Map<String, Long> counts = new LinkedHashMap<>();
        STATUSES.values().forEach(s -> counts.put(s, 0L));
        jdbc.sql("""
                SELECT i.status, count(*) AS n FROM inv_furniture_item i JOIN inv_furniture_type t ON t.id = i.furniture_type_id
                LEFT JOIN inv_room r ON r.id = i.room_id""" + where + " GROUP BY i.status")
                .params(params)
                .query((rs, i) -> Map.entry(rs.getString("status"), rs.getLong("n"))).list()
                .forEach(e -> counts.put(STATUSES.get(e.getKey()), e.getValue()));
        String code = status == null || status.isBlank() ? null : statusCode(status);
        if (code != null) {
            where.append(" AND i.status = :status");
            params.put("status", code);
        } else {
            where.append(" AND i.status <> 'DISPOSED'");
        }
        params.put("limit", page.limit());
        params.put("offset", page.offset());
        List<Object[]> rows = jdbc.sql(ITEM + where + """
                 ORDER BY COALESCE(rb.code, sb.code), (r.code IS NULL), rf.floor_no, r.code, t.sort_order, i.asset_code
                LIMIT :limit OFFSET :offset
                """)
                .params(params)
                .query((rs, i) -> new Object[] { item(rs), rs.getLong("total") }).list();
        List<FurnitureItem> items = rows.stream().map(r -> (FurnitureItem) r[0]).toList();
        long total = rows.isEmpty() ? 0 : (long) rows.getFirst()[1];
        List<TypeOption> types = jdbc.sql("""
                SELECT id, name, name_vi FROM inv_furniture_type WHERE status = 'ACTIVE' ORDER BY sort_order, name
                """).query((rs, i) -> new TypeOption(String.valueOf(rs.getLong("id")), rs.getString("name"),
                rs.getString("name_vi"))).list();
        List<String> blockCodes = blocks.codesByIds(scope.ids()).values().stream().sorted().toList();
        return new FurniturePage(items, total, counts,
                new Options(types, List.copyOf(STATUSES.values()),
                        CONDITION_ORDER.stream().map(CONDITIONS::get).toList(), blockCodes));
    }

    /**
     * The stock of every furniture type per Block (Staff: their Blocks; Managers: every Block), with what the store
     * is worth at the types' real prices. Disposed items are left out.
     */
    @Transactional(readOnly = true)
    public StockPage stock(String block) {
        currentUser.require(Permission.VIEW_INVENTORY);
        BlockSelection scope = blockScope.resolve(block);
        List<StockRow> rows = jdbc.sql("""
                SELECT b.code AS block, t.id AS type_id, t.name, t.name_vi, t.category, t.use_scope, t.unit_price,
                       count(*) FILTER (WHERE i.status = 'ACTIVE' AND i.store_building_id IS NOT NULL) AS in_store,
                       count(*) FILTER (WHERE i.status = 'ACTIVE' AND i.room_id IS NOT NULL) AS in_rooms,
                       count(*) FILTER (WHERE i.status = 'ACTIVE' AND i.condition <> 'USABLE') AS broken,
                       count(m.id) AS planned
                FROM inv_furniture_item i
                JOIN inv_furniture_type t ON t.id = i.furniture_type_id
                LEFT JOIN inv_room r ON r.id = i.room_id
                JOIN inv_building b ON b.id = COALESCE(r.building_id, i.store_building_id)
                LEFT JOIN inv_furniture_move m ON m.item_id = i.id AND m.status = 'PLANNED'
                WHERE i.status = 'ACTIVE' AND b.id IN (:b)
                GROUP BY b.code, t.id, t.name, t.name_vi, t.category, t.use_scope, t.unit_price, t.sort_order
                ORDER BY b.code, t.sort_order, t.name
                """).param("b", List.copyOf(scope.ids()))
                .query((rs, i) -> {
                    Long price = rs.getObject("unit_price", Long.class);
                    long inStore = rs.getLong("in_store");
                    return new StockRow(rs.getString("block"), String.valueOf(rs.getLong("type_id")), rs.getString("name"),
                            rs.getString("name_vi"), AdminFurnitureService.CATEGORIES.get(rs.getString("category")),
                            AdminFurnitureService.USES.get(rs.getString("use_scope")), price, inStore,
                            rs.getLong("in_rooms"), rs.getLong("broken"), rs.getLong("planned"),
                            price == null ? 0 : price * inStore);
                }).list();
        StockTotals totals = new StockTotals(rows.stream().mapToLong(StockRow::inStore).sum(),
                rows.stream().mapToLong(StockRow::inRooms).sum(), rows.stream().mapToLong(StockRow::broken).sum(),
                rows.stream().mapToLong(StockRow::plannedMoves).sum(), rows.stream().mapToLong(StockRow::storeValue).sum(),
                rows.stream().filter(r -> r.unitPrice() == null).map(StockRow::typeId).distinct().count());
        List<String> blockCodes = blocks.codesByIds(scope.ids()).values().stream().sorted().toList();
        return new StockPage(rows, totals, blockCodes);
    }

    @Transactional(readOnly = true)
    public FurnitureDetail detail(long id) {
        currentUser.require(Permission.VIEW_INVENTORY);
        FurnitureItem item = jdbc.sql(ITEM + " WHERE i.id = :id").param("id", id).query((rs, i) -> item(rs)).optional()
                .orElseThrow(() -> ApiException.notFound("This furniture item does not exist."));
        long building = buildingOf(id);
        blockScope.check(building);
        record Event(Instant at, String kind, String from, String to, String reason, long by) {
        }
        List<Event> events = jdbc.sql("""
                SELECT at, kind, from_value, to_value, reason, by_user FROM inv_furniture_event WHERE item_id = :id
                ORDER BY at DESC, id DESC
                """).param("id", id)
                .query((rs, i) -> new Event(rs.getTimestamp("at").toInstant(), rs.getString("kind"),
                        rs.getString("from_value"), rs.getString("to_value"), rs.getString("reason"), rs.getLong("by_user")))
                .list();
        Map<Long, String> names = users.displayNames(events.stream().map(Event::by).collect(Collectors.toSet()));
        List<HistoryEntry> history = events.stream()
                .map(e -> new HistoryEntry(e.at(), EVENT_KINDS.get(e.kind()), e.from(), e.to(), e.reason(), names.get(e.by())))
                .toList();
        return new FurnitureDetail(item, history);
    }

    /** Registers new items of a type in a Room or in the store of a Block (Managers: the catalogue). */
    @Transactional
    public Registered register(Long typeId, String block, String room, Integer quantity, String note) {
        currentUser.require(Permission.MANAGE_FURNITURE_CATALOGUE);
        FieldErrors errors = new FieldErrors();
        record Type(long id, String code, String name) {
        }
        Optional<Type> type = typeId == null ? Optional.empty() : jdbc.sql("""
                SELECT id, code, name FROM inv_furniture_type WHERE id = :id AND status = 'ACTIVE'
                """).param("id", typeId).query((rs, i) -> new Type(rs.getLong("id"), rs.getString("code"),
                rs.getString("name"))).optional();
        errors.check(type.isPresent(), "typeId", "Choose an active furniture type.");
        errors.check(quantity != null && quantity >= 1 && quantity <= MAX_REGISTER, "quantity",
                "Enter a quantity from 1 to " + MAX_REGISTER + ".");
        String trimmedNote = note == null || note.isBlank() ? null : note.trim();
        errors.check(trimmedNote == null || trimmedNote.length() <= 500, "note", "Keep the note under 500 characters.");
        errors.check(block != null && !block.isBlank(), "block", "Choose a Block.");
        errors.throwIfAny();
        Place place = store.target(room, block);
        blockScope.check(place.buildingId());
        Timestamp now = Timestamp.from(Instant.now(clock));
        List<String> codes = new ArrayList<>();
        for (int k = 0; k < quantity; k++) {
            Optional<Long> id = Optional.empty();
            String assetCode = null;
            while (id.isEmpty()) {
                long seq = jdbc.sql("SELECT nextval('inv_asset_seq')").query(Long.class).single();
                assetCode = type.get().code() + "-" + String.format("%06d", seq);
                id = jdbc.sql("""
                        INSERT INTO inv_furniture_item (asset_code, furniture_type_id, status, room_id, store_building_id,
                                                        note, created_at, updated_at)
                        VALUES (:code, :type, :status, :room, :store, :note, :now, :now)
                        ON CONFLICT (asset_code) DO NOTHING RETURNING id
                        """)
                        .param("code", assetCode).param("type", type.get().id())
                        .param("status", "ACTIVE")
                        .param("room", place.roomId()).param("store", place.roomId() == null ? place.buildingId() : null)
                        .param("note", trimmedNote).param("now", now)
                        .query(Long.class).optional();
            }
            store.event(id.get(), "REGISTERED", null, place.label(), trimmedNote);
            codes.add(assetCode);
        }
        if (place.roomId() != null) {
            beds.relink(place.roomId());
        }
        audit.record("FURNITURE_REGISTERED", AuditLog.Tone.INFO, "Furniture type", type.get().id(), type.get().name(),
                Map.of("items", codes.size(), "location", place.label()));
        return new Registered(codes);
    }

    /**
     * Changes an item's condition, note or status (spec 2026-12-07 §2): the condition through {@link RoomThings}
     * (refused while a maintenance request is open on it); the only status set by hand is Disposed, for an item in a
     * store, and it is final. Lost is set by the supply step of a request.
     */
    @Transactional
    public FurnitureItem update(long id, String status, String condition, String note, String reason) {
        currentUser.require(Permission.MANAGE_FURNITURE);
        Item item = store.lock(List.of(id)).getFirst();
        blockScope.check(item.place().buildingId());
        if (!"ACTIVE".equals(item.status())) {
            throw ApiException.conflict("ITEM_DISPOSED", "Item " + item.assetCode() + " is "
                    + STATUSES.get(item.status()).toLowerCase(Locale.ROOT) + " and cannot change.");
        }
        FieldErrors errors = new FieldErrors();
        String code = status == null || status.isBlank() ? item.status() : statusCode(status);
        errors.check(code != null && !"LOST".equals(code), "status", "Choose Active or Disposed.");
        String conditionCode = condition == null || condition.isBlank() ? null : CONDITIONS.entrySet().stream()
                .filter(e -> e.getKey().equalsIgnoreCase(condition.trim()) || e.getValue().equalsIgnoreCase(condition.trim()))
                .map(Map.Entry::getKey).findFirst().orElse("");
        errors.check(conditionCode == null || !conditionCode.isEmpty(), "condition", "Choose a condition from the list.");
        String trimmedReason = reason == null || reason.isBlank() ? null : reason.trim();
        errors.check(trimmedReason == null || trimmedReason.length() <= 500, "reason", "Keep the reason under 500 characters.");
        errors.check(!"DISPOSED".equals(code) || trimmedReason != null, "reason", "Write why this item is disposed.");
        errors.check(note == null || note.trim().length() <= 500, "note", "Keep the note under 500 characters.");
        errors.throwIfAny();
        if ("DISPOSED".equals(code) && item.place().roomId() != null) {
            throw ApiException.conflict("DISPOSE_IN_STORE_ONLY",
                    "Move item " + item.assetCode() + " to a store before disposing of it.");
        }
        if ("DISPOSED".equals(code) && locks.isLocked(RoomThings.ITEM, id)) {
            throw ApiException.conflict("THING_LOCKED", "Item " + item.assetCode() + " has an open maintenance request.");
        }
        if (conditionCode != null) {
            things.setCondition(RoomThings.ITEM, id, conditionCode, trimmedReason, null, currentUser.id());
        }
        Timestamp now = Timestamp.from(Instant.now(clock));
        if (note != null) {
            // An empty note clears it.
            jdbc.sql("UPDATE inv_furniture_item SET note = :note, updated_at = :now WHERE id = :id")
                    .param("note", note.isBlank() ? null : note.trim()).param("now", now).param("id", id).update();
        }
        if ("DISPOSED".equals(code)) {
            jdbc.sql("UPDATE inv_furniture_item SET status = 'DISPOSED', updated_at = :now, version = version + 1 WHERE id = :id")
                    .param("now", now).param("id", id).update();
            store.event(id, "STATUS", STATUSES.get(item.status()), STATUSES.get(code), trimmedReason);
            jdbc.sql("""
                    UPDATE inv_furniture_move SET status = 'CANCELLED', closed_by = :by, closed_at = :now
                    WHERE item_id = :id AND status = 'PLANNED'
                    """).param("by", currentUser.id()).param("now", now).param("id", id).update();
            audit.record("FURNITURE_STATUS_CHANGED", AuditLog.Tone.WARNING, "Furniture item", id, item.assetCode(),
                    Map.of("status", List.of(STATUSES.get(item.status()), STATUSES.get(code)), "reason", trimmedReason));
        }
        return jdbc.sql(ITEM + " WHERE i.id = :id").param("id", id).query((rs, i) -> item(rs)).single();
    }

    // ---------------------------------------------------------------- Rooms and the student

    /** Items in the Room (not disposed), for the Room hub. */
    @Transactional(readOnly = true)
    public List<FurnitureItem> ofRoom(long roomId) {
        return jdbc.sql(ITEM + " WHERE i.room_id = :room AND i.status <> 'DISPOSED' ORDER BY t.sort_order, i.asset_code")
                .param("room", roomId).query((rs, i) -> item(rs)).list();
    }

    private long buildingOf(long itemId) {
        return jdbc.sql("""
                SELECT COALESCE(r.building_id, i.store_building_id) FROM inv_furniture_item i
                LEFT JOIN inv_room r ON r.id = i.room_id WHERE i.id = :id
                """).param("id", itemId).query(Long.class).single();
    }

    /**
     * A check-out records the item's condition (spec 2026-12-07 §5: a verified check-out is a record): the item takes
     * it, unless a maintenance request owns its condition now.
     */
    // Same transaction: the item's condition follows the recorded check-out.
    @EventListener
    void on(FurnitureDamaged damaged) {
        String cond = damaged.condition() == null ? "NEEDS_REPAIR" : switch (damaged.condition().trim().toUpperCase(Locale.ROOT)) {
            case "GOOD", "WORN", "USABLE" -> "USABLE";
            case "MISSING" -> "MISSING";
            default -> "NEEDS_REPAIR";
        };
        boolean active = jdbc.sql("SELECT count(*) FROM inv_furniture_item WHERE id = :id AND status = 'ACTIVE'")
                .param("id", damaged.itemId()).query(Long.class).single() > 0;
        if (active && !locks.isLocked(RoomThings.ITEM, damaged.itemId())) {
            things.setCondition(RoomThings.ITEM, damaged.itemId(), cond, damaged.reason(), null, damaged.byUserId());
        }
    }

    private static FurnitureItem item(ResultSet rs) throws SQLException {
        long moveId = rs.getLong("move_id");
        PlannedMove move = rs.wasNull() ? null : new PlannedMove(String.valueOf(moveId),
                FurnitureStore.location(rs.getString("move_room"), rs.getString("move_block")), rs.getString("move_reason"));
        return new FurnitureItem(String.valueOf(rs.getLong("id")), rs.getString("asset_code"),
                String.valueOf(rs.getLong("furniture_type_id")), rs.getString("name"), rs.getString("name_vi"),
                AdminFurnitureService.CATEGORIES.get(rs.getString("category")), STATUSES.get(rs.getString("status")),
                conditionLabel(rs.getString("condition")), FurnitureStore.location(rs.getString("room"), rs.getString("block")),
                rs.getString("note"), move, rs.getTimestamp("updated_at").toInstant());
    }

    private static String conditionLabel(String code) {
        return CONDITIONS.getOrDefault(code, "Usable");
    }

    private static String statusCode(String label) {
        return STATUSES.entrySet().stream()
                .filter(e -> e.getValue().equalsIgnoreCase(label.trim()) || e.getKey().equalsIgnoreCase(label.trim()))
                .map(Map.Entry::getKey).findFirst().orElse(null);
    }
}
