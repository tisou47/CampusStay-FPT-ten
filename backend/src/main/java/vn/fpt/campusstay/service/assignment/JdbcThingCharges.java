package vn.fpt.campusstay.service.assignment;

import java.time.Instant;
import java.util.Objects;

import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.service.inventory.RoomThings;

/** {@link ThingCharges} through the one engine ({@link ItemDamageCharges}). */
@Component
class JdbcThingCharges implements ThingCharges {

    private final RoomThings things;
    private final ItemDamageCharges charges;

    JdbcThingCharges(RoomThings things, ItemDamageCharges charges) {
        this.things = things;
        this.charges = charges;
    }

    @Override
    @Transactional
    public long chargeRequest(String kind, long thingId, long roomId, long bedId, String found, Instant until, long exceptStudent,
            long exceptHandover, long requestId, String code) {
        if (roomId <= 0) {
            return 0;
        }
        RoomThings.Thing t = things.recorded(kind, thingId);
        if (!Objects.equals(t.roomId(), roomId)) {
            // replaced: the old item left the Room (Lost, or in the store); charge where the request found it
            t = new RoomThings.Thing(t.kind(), t.id(), roomId, bedId > 0 ? bedId : null, t.buildingId(), t.personal(),
                    t.code(), t.label(), t.labelVi(), t.condition(), t.repairFee(), t.value());
        }
        return charges.assess(t, roomId, found, until, exceptStudent, exceptHandover, 0)
                .map(a -> charges.charge(a, "MAINTENANCE", requestId, ("MISSING".equals(found) ? "Missing item " : "Repair ") + code, 0)).orElse(0L);
    }

    @Override
    @Transactional
    public long chargeInspection(String kind, long thingId, String found, Instant until, long findingId, String label) {
        return charges.assess(things.thing(kind, thingId), 0, found, until, 0, 0, 0)
                .map(a -> charges.charge(a, "INSPECTION", findingId, label, 0)).orElse(0L);
    }
}
