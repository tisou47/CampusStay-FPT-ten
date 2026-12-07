package vn.fpt.campusstay.service.assignment;

import java.time.Instant;

/**
 * Assignment's answer to "who pays for this damage" (spec 2026-12-07 §5), used by Maintenance: a thing found worse
 * than its latest record, by student damage, is charged to who lived with it since. Runs in the caller's transaction.
 */
public interface ThingCharges {

    /**
     * Charges the damage a request found, when it is marked done as student damage.
     *
     * @param kind           {@code ITEM} or {@code FIXTURE}
     * @param roomId         the request's Room (0: a store item, never charged)
     * @param bedId          the request's Bed for a personal item (0: none)
     * @param found          {@code NEEDS_REPAIR} or {@code MISSING}
     * @param until          when the request was created
     * @param exceptStudent  the student whose check-in report found it (0: none)
     * @param exceptHandover that check-in report (0: none)
     * @return the whole amount charged (0: nothing worse than the record, already charged, or nobody to charge)
     */
    long chargeRequest(String kind, long thingId, long roomId, long bedId, String found, Instant until, long exceptStudent,
            long exceptHandover, long requestId, String code);

    /**
     * Charges the damage an inspection of an occupied Room found, recorded as student damage.
     *
     * @param until when the inspection was submitted
     * @return the whole amount charged
     */
    long chargeInspection(String kind, long thingId, String found, Instant until, long findingId, String label);
}
