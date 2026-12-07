package vn.fpt.campusstay.service.inventory;

import java.util.List;

/**
 * Inventory's side of a Maintenance Request's supply step (spec 2026-12-07 §3): a Manager sends a working item of the
 * same type from a store or an empty Room as a planned move; the Staff member in charge receives it, and the old item
 * leaves the Room (Lost when it was missing, to the Block store when it needs repair).
 */
public interface FurnitureSupply {

    /**
     * An item that could replace another.
     *
     * @param place       {@code Store A} or {@code Room A-409}
     * @param emptiesRoom taking it leaves its Room short of what the Room Class requires
     */
    record Candidate(long itemId, String assetCode, String place, boolean emptiesRoom) {
    }

    /** Usable, active items of the same type, free of requests and moves, in the Block's store or its empty Rooms. */
    List<Candidate> candidates(long forItemId);

    /** Plans the move of {@code itemId} to where {@code forItemId} is; refused when it is not a candidate. */
    void plan(long itemId, long forItemId, String reason);

    /**
     * The replacement arrived: its planned move is done, and the old item is Lost ({@code missing}) or moved to the
     * Block store.
     */
    void receive(long itemId, long forItemId, boolean missing, String reason);

    /** The planned move of {@code itemId} is cancelled: it stays where it is. */
    void cancel(long itemId);
}
