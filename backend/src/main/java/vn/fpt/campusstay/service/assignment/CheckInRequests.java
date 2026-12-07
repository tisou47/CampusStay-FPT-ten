package vn.fpt.campusstay.service.assignment;

import java.util.Map;

/**
 * The Maintenance Requests opened from lines of a check-in report (spec 2026-12-07 §3, origin Check-in), for Staff's
 * report screen. Implemented by Maintenance (ADR-17: Assignment never reads {@code mnt_*}).
 */
public interface CheckInRequests {

    /** @param status the request's status label */
    record Line(String code, String status) {
    }

    /** Line key ({@code furniture-12}, {@code fixture-3}) → the latest request opened from it (cancelled ones left out). */
    Map<String, Line> ofReport(long handoverId);
}
