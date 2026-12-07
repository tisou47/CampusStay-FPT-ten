package vn.fpt.campusstay.service.assignment;

import java.util.Optional;

/**
 * Assignment's answer to "did this check-in report find this thing broken" (spec 2026-12-07 §4): Staff may open a
 * Maintenance Request in an occupied Room only from such a line, and the student of that report confirms the fix.
 */
public interface CheckInFindings {

    /** The report's student and the condition the line found ({@code NEEDS_REPAIR} or {@code MISSING}). */
    record Finding(long studentId, String condition) {
    }

    /**
     * The line of check-in report {@code handoverId} about the thing, when it says NEEDS_REPAIR or MISSING (the
     * verified answer when Staff gave one).
     *
     * @param kind {@code ITEM} or {@code FIXTURE}
     */
    Optional<Finding> find(long handoverId, String kind, long thingId);
}
