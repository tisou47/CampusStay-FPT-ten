package vn.fpt.campusstay;

import static org.hamcrest.Matchers.hasItem;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;
import static vn.fpt.campusstay.TestAuth.MANAGER_A;
import static vn.fpt.campusstay.TestAuth.STAFF_B2;
import static vn.fpt.campusstay.TestAuth.bearer;

import java.util.List;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

import com.jayway.jsonpath.JsonPath;

/**
 * Change Specification v2 phase 7 "Operations": SLA deadlines and furniture on Maintenance Requests, the Room hub,
 * the Term hub's requests window and staff workload next to the routing rules.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(PostgresTestcontainer.class)
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
class OperationsIT {

    private static final String STAFF_A2 = "staff.a2@campusstay.test";

    @Autowired
    MockMvc mvc;

    @Autowired
    JdbcClient jdbc;

    long termId;
    StayFlow stay;

    @BeforeEach
    void openTerm() {
        ApplyFlow flow = new ApplyFlow(mvc, jdbc);
        termId = flow.openTerm();
        stay = new StayFlow(mvc, jdbc, flow, termId);
    }

    private ResultActions getAs(String path, String auth) throws Exception {
        return mvc.perform(get(path).header(HttpHeaders.AUTHORIZATION, auth));
    }

    private boolean livesNowhere(int n) {
        return jdbc.sql("""
                SELECT count(*) FROM asg_allocation a JOIN auth_user u ON u.id = a.student_id
                WHERE u.email = :e AND a.status = 'ACTIVE'
                """).param("e", StayFlow.student(n)).query(Long.class).single() == 0;
    }

    private String report(String auth, int n) throws Exception {
        var request = multipart("/maintenance-requests");
        request.header(HttpHeaders.AUTHORIZATION, auth);
        request.param("targetKind", "FIXTURE")
                .param("targetId", String.valueOf(TestRecords.freeFixture(jdbc, StayFlow.student(n))))
                .param("description", "Water drips from the unit at night.").param("urgency", "Normal");
        return JsonPath.read(mvc.perform(request).andExpect(status().isCreated()).andReturn().getResponse()
                .getContentAsString(), "$.id");
    }

    /**
     * TC-INV-024: the Room hub lists the Room's residents, Maintenance Requests, meter readings and inspections next
     * to its class, furniture and door code; Staff of another Block may not open it.
     */
    @Test
    void roomHub() throws Exception {
        if (livesNowhere(32)) {
            stay.livesIn(32, "A-503", "B", true);
        }
        String code = report(bearer(mvc, StayFlow.student(32)), 32);
        String manager = bearer(mvc, MANAGER_A);
        getAs("/inventory/rooms/A-503/hub", manager).andExpect(status().isOk())
                .andExpect(jsonPath("$.details.room").value("A-503"))
                .andExpect(jsonPath("$.details.furniture").isArray())
                .andExpect(jsonPath("$.sections.residents[*].detail", hasItem("Bed B · " + ApplyFlow.TERM_NAME)))
                .andExpect(jsonPath("$.sections.residents[0].kind").value("student"))
                .andExpect(jsonPath("$.sections.maintenance[*].id", hasItem(code)))
                .andExpect(jsonPath("$.sections.meterReadings").isArray())
                .andExpect(jsonPath("$.sections.inspections").isArray());
        getAs("/inventory/rooms/A-503/hub", bearer(mvc, STAFF_B2)).andExpect(status().isForbidden());
        getAs("/inventory/rooms/Z-999/hub", manager).andExpect(status().isNotFound());
    }

    /** TC-REQ-022: the routing rules page lists the Block's staff with their open and finished work. */
    @Test
    void routingShowsWorkload() throws Exception {
        if (livesNowhere(34)) {
            stay.livesIn(34, "A-505", "A", true);
        }
        String code = report(bearer(mvc, StayFlow.student(34)), 34);
        long a2 = stay.userId(STAFF_A2);
        stay.postJson("/maintenance-requests/" + code + "/assign", bearer(mvc, MANAGER_A), "{\"staffId\":%d}".formatted(a2))
                .andExpect(status().isNoContent());
        String page = getAs("/routing-rules?block=A", bearer(mvc, MANAGER_A)).andExpect(status().isOk())
                .andExpect(jsonPath("$.staff[*].name", hasItem("Vo Thanh Tung")))
                .andReturn().getResponse().getContentAsString();
        List<Integer> open = JsonPath.read(page, "$.staff[?(@.id == '%d')].open".formatted(a2));
        org.assertj.core.api.Assertions.assertThat(open.getFirst()).isGreaterThanOrEqualTo(1);
    }

    /**
     * TC-RPT-014: the Term hub shows the requests window once it opened (open requests, Continuing residents,
     * next-Term fees issued and paid, Beds released) and nothing before.
     */
    @Test
    void termHubTransition() throws Exception {
        String manager = bearer(mvc, MANAGER_A);
        getAs("/dashboards/term?termId=" + termId, manager).andExpect(status().isOk())
                .andExpect(jsonPath("$.transition").doesNotExist());
        RenewalFlow renewal = new RenewalFlow(jdbc, stay);
        long next = renewal.openNextTerm();
        jdbc.sql("""
                INSERT INTO asg_renewal (term_id, previous_term_id, opened_at) VALUES (:next, :term, now())
                ON CONFLICT (term_id) DO NOTHING
                """).param("next", next).param("term", termId).update();
        getAs("/dashboards/term?termId=" + next, manager).andExpect(status().isOk())
                .andExpect(jsonPath("$.transition.requestsOpen").isNumber())
                .andExpect(jsonPath("$.transition.feesIssued").value(0))
                .andExpect(jsonPath("$.transition.released").value(0));
        jdbc.sql("DELETE FROM asg_renewal WHERE term_id = :next").param("next", next).update();
    }

}
