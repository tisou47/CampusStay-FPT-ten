package vn.fpt.campusstay.service.assignment;

import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Comparator;
import java.util.Optional;
import java.util.stream.Stream;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;

import vn.fpt.campusstay.service.setting.Parameters;

/**
 * The latest record of a thing (spec 2026-12-07 §5): an inspection, a student's final check-in report (a late one
 * too), a student's check-out report once Staff verified it or its verification window passed, or a request done on
 * it. A charge is measured from it.
 */
@Component
class ThingRecords {

    /**
     * @param source    {@code INSPECTION}, {@code REQUEST}, {@code HANDOVER} (check-in report) or {@code CHECK_OUT}
     * @param studentId the student whose report it is (0: an inspection or a request)
     */
    record Record(Instant at, String condition, String source, long studentId) {
    }

    private final JdbcClient jdbc;
    private final InspectionRecords maintenance;
    private final Parameters parameters;
    private final Clock clock;

    ThingRecords(JdbcClient jdbc, InspectionRecords maintenance, Parameters parameters, Clock clock) {
        this.jdbc = jdbc;
        this.maintenance = maintenance;
        this.parameters = parameters;
        this.clock = clock;
    }

    /**
     * The newest record before {@code before}.
     *
     * @param kind           {@code ITEM} or {@code FIXTURE}
     * @param exceptHandover a check-in report that is not a record here (the one that found the damage; 0: none)
     */
    Optional<Record> latest(String kind, long id, Instant before, long exceptHandover) {
        boolean fixture = "FIXTURE".equals(kind);
        Optional<Record> checkIn = jdbc.sql("""
                SELECT coalesce(l.verified_condition, l.condition) AS c, h.finalized_at, a.student_id
                FROM %s l JOIN asg_handover h ON h.id = l.handover_id JOIN asg_allocation a ON a.id = h.allocation_id
                WHERE l.%s = :id AND h.status = 'FINAL' AND h.id <> :except AND h.finalized_at < :before
                  AND coalesce(l.verified_condition, l.condition) IS NOT NULL
                ORDER BY h.finalized_at DESC LIMIT 1
                """.formatted(fixture ? "asg_handover_fixture" : "asg_handover_item",
                        fixture ? "room_fixture_id" : "furniture_item_id"))
                .param("id", id).param("except", exceptHandover).param("before", Timestamp.from(before))
                .query((rs, i) -> new Record(rs.getTimestamp("finalized_at").toInstant(), rs.getString("c"),
                        "HANDOVER", rs.getLong("student_id")))
                .optional();
        Instant settled = Instant.now(clock).minus(Duration.ofDays(parameters.intValue("checkout.verify_limit_days")));
        Optional<Record> checkOut = jdbc.sql("""
                SELECT l.condition, c.completed_at, a.student_id
                FROM %s l JOIN asg_check_out c ON c.id = l.check_out_id JOIN asg_allocation a ON a.id = c.allocation_id
                WHERE l.%s = :id AND c.status = 'COMPLETED' AND l.condition IS NOT NULL AND c.completed_at < :before
                  AND (c.verified_at IS NOT NULL OR c.completed_at < :settled)
                ORDER BY c.completed_at DESC LIMIT 1
                """.formatted(fixture ? "asg_check_out_fixture" : "asg_check_out_damage",
                        fixture ? "room_fixture_id" : "furniture_item_id"))
                .param("id", id).param("before", Timestamp.from(before)).param("settled", Timestamp.from(settled))
                .query((rs, i) -> new Record(rs.getTimestamp("completed_at").toInstant(), rs.getString("condition"),
                        "CHECK_OUT", rs.getLong("student_id")))
                .optional();
        Optional<Record> recorded = maintenance.latest(kind, id, before)
                .map(c -> new Record(c.at(), c.condition(), c.source(), 0));
        return Stream.of(checkIn, checkOut, recorded).flatMap(Optional::stream).max(Comparator.comparing(Record::at));
    }
}
