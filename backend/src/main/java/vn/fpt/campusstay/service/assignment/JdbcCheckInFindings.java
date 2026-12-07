package vn.fpt.campusstay.service.assignment;

import java.util.Optional;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/** {@link CheckInFindings} from {@code asg_handover_item} and {@code asg_handover_fixture}. */
@Component
class JdbcCheckInFindings implements CheckInFindings {

    private final JdbcClient jdbc;

    JdbcCheckInFindings(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    @Transactional(readOnly = true)
    public Optional<Finding> find(long handoverId, String kind, long thingId) {
        String lines = "FIXTURE".equals(kind)
                ? "asg_handover_fixture l ON l.handover_id = h.id AND l.room_fixture_id = :thing"
                : "asg_handover_item l ON l.handover_id = h.id AND l.furniture_item_id = :thing";
        return jdbc.sql("""
                SELECT a.student_id, COALESCE(l.verified_condition, l.condition) AS condition
                FROM asg_handover h JOIN asg_allocation a ON a.id = h.allocation_id JOIN %s
                WHERE h.id = :handover AND h.status <> 'CANCELLED'
                  AND COALESCE(l.verified_condition, l.condition) IN ('NEEDS_REPAIR', 'MISSING')
                """.formatted(lines)).param("handover", handoverId).param("thing", thingId)
                .query((rs, i) -> new Finding(rs.getLong("student_id"), rs.getString("condition"))).optional();
    }
}
