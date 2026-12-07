package vn.fpt.campusstay.service.assignment;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * What Maintenance recorded about a Room and its things (implemented by MNT, which already uses ASG's
 * {@link Residences}): records of the charge rule and the baseline of a check-in report. Students never read these
 * through any endpoint.
 */
public interface InspectionRecords {

    /**
     * @param condition {@code USABLE}, {@code NEEDS_REPAIR}, {@code MISSING} (items) or {@code OK} (fixtures)
     * @param source    {@code INSPECTION} (a finished inspection) or {@code REQUEST} (a request done on it)
     */
    record Condition(String condition, Instant at, String source) {
    }

    record Meters(BigDecimal electricity, BigDecimal water, Instant at) {
    }

    /** A photo from the Room's latest inspection: {@code itemId} is null for meter photos. */
    record Photo(long id, Long itemId, long fileId) {
    }

    /**
     * The thing's latest record Maintenance holds before {@code before} (spec 2026-12-07 §5): a finding of a finished
     * inspection, or a request done on it (the thing Usable/OK again; a replaced item is not).
     *
     * @param kind {@code ITEM} or {@code FIXTURE}
     */
    Optional<Condition> latest(String kind, long id, Instant before);

    /** Furniture item id → its latest note recorded in a finished inspection of the Room. */
    default Map<Long, String> latestNotes(long roomId) {
        return Map.of();
    }

    /** Photos recorded in the latest finished inspection of the Room. */
    default List<Photo> latestPhotos(long roomId) {
        return List.of();
    }

    /** The Room's latest meters read in an inspection. */
    Optional<Meters> latestMeters(long roomId);
}
