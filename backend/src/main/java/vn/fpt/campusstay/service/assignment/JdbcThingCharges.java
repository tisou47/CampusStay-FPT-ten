package vn.fpt.campusstay.service.assignment;

import java.time.Instant;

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
    public long chargeRequest(String kind, long thingId, long roomId, String found, Instant until, long exceptStudent,
            long exceptHandover, long requestId, String code) {
        if (roomId <= 0) {
            return 0;
        }
        return charges.assess(things.thing(kind, thingId), roomId, found, until, exceptStudent, exceptHandover, 0)
                .map(a -> charges.charge(a, "MAINTENANCE", requestId, "Repair " + code, 0)).orElse(0L);
    }

    @Override
    @Transactional
    public long chargeInspection(String kind, long thingId, String found, Instant until, long findingId, String label) {
        return charges.assess(things.thing(kind, thingId), 0, found, until, 0, 0, 0)
                .map(a -> charges.charge(a, "INSPECTION", findingId, label, 0)).orElse(0L);
    }
}
