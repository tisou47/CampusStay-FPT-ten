package vn.fpt.campusstay.service.inventory;

import java.util.List;

/**
 * The things a Room holds (spec 2026-12-07 §2): its furniture items and its six fixtures, each with a condition, the
 * fees charged for it and a log. Every condition change goes through {@link #setCondition}.
 */
public interface RoomThings {

    String ITEM = "ITEM";
    String FIXTURE = "FIXTURE";

    /**
     * One thing; code: the furniture type code (AC) or the fixture kind (WASHBASIN). {@code roomId} null for an item in a store; {@code personal}: an item of one Bed ({@code bedId});
     * {@code repairFee}/{@code value} VND, 0 when not set ({@code value} is 0 for a fixture).
     */
    record Thing(String kind, long id, Long roomId, Long bedId, long buildingId, boolean personal, String code,
            String label, String labelVi, String condition, long repairFee, long value) {

        public boolean inStore() {
            return roomId == null;
        }

        /** The condition that needs nothing: Usable for an item, OK for a fixture. */
        public String fine() {
            return FIXTURE.equals(kind) ? "OK" : "USABLE";
        }
    }

    /** @throws vn.fpt.campusstay.exception.ApiException 404 when it does not exist */
    Thing thing(String kind, long id);

    /** Like {@link #thing}, also an item no longer active (Lost, disposed): what a charge for it reads. */
    Thing recorded(String kind, long id);

    /** The Room's active items (shared first, then by Bed) and then its six fixtures. */
    List<Thing> thingsOf(long roomId);

    /**
     * Sets the condition and writes the thing's log (item log or room log). Refused with 409 THING_LOCKED while a
     * Maintenance Request is open on it, unless {@code requestId} names the request doing the change.
     */
    void setCondition(String kind, long id, String condition, String reason, Long requestId, long by);

    /** One line in the Room's log ({@code kind} INSPECTION, STATE or REQUEST). */
    void logRoom(long roomId, Long fixtureId, String kind, String to, String reason, Long requestId, long by);

    /** Severity order of conditions: Usable/OK 0, Needs repair 1, Missing 2. */
    static int rank(String condition) {
        return condition == null ? 0 : switch (condition) {
            case "NEEDS_REPAIR" -> 1;
            case "MISSING" -> 2;
            default -> 0;
        };
    }
}
