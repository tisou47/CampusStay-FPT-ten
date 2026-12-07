package vn.fpt.campusstay.service.inventory;

import java.util.Collection;
import java.util.Map;

/** Maintenance's answers about open requests on things (spec 2026-12-07 §3), implemented by MNT. */
public interface MaintenanceLocks {

    /** @param kind {@link RoomThings#ITEM} or {@link RoomThings#FIXTURE} */
    boolean isLocked(String kind, long id);

    /** Open requests of the Room's things: {@code kind + id} (e.g. {@code ITEM12}) → request code. */
    Map<String, String> openInRoom(long roomId);

    /** Request id → code. */
    Map<Long, String> codes(Collection<Long> requestIds);
}
