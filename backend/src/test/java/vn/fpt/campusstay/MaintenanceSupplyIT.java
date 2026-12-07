package vn.fpt.campusstay;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasItem;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;
import static vn.fpt.campusstay.TestAuth.MANAGER_B;
import static vn.fpt.campusstay.TestAuth.bearer;

import java.util.List;
import java.util.Map;

import com.jayway.jsonpath.JsonPath;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;

/** The supply step of furniture requests (spec 2026-12-07 §3, plan Review Focus 2; TC-MNT-201…205). */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(PostgresTestcontainer.class)
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
class MaintenanceSupplyIT extends MaintenanceTestBase {

    long typed(String room, String type) {
        return jdbc.sql("""
                SELECT i.id FROM inv_furniture_item i JOIN inv_room r ON r.id = i.room_id
                JOIN inv_furniture_type t ON t.id = i.furniture_type_id
                WHERE r.code = :r AND t.code = :t AND i.status = 'ACTIVE' ORDER BY i.id LIMIT 1
                """).param("r", room).param("t", type).query(Long.class).single();
    }

    Map<String, Object> item(long id) {
        return jdbc.sql("""
                SELECT i.status, i.condition, COALESCE(r.code, 'Store') AS place FROM inv_furniture_item i
                LEFT JOIN inv_room r ON r.id = i.room_id WHERE i.id = :id
                """).param("id", id).query().singleRow();
    }

    /** Takes the request, asks for a replacement and returns the Manager's candidates. */
    List<Map<String, Object>> askForSupply(String id) throws Exception {
        String staff = bearer(mvc, STAFF_A2);
        postJson("/maintenance-requests/" + id + "/take", staff, "{}").andExpect(status().isNoContent());
        postJson("/maintenance-requests/" + id + "/supply/request", staff, "{}").andExpect(status().isBadRequest());
        postJson("/maintenance-requests/" + id + "/supply/request", staff, "{\"reason\":\"Beyond repair\"}")
                .andExpect(status().isNoContent());
        getAs("/maintenance-requests/supply", bearer(mvc, MANAGER_B)).andExpect(jsonPath("$[*].id", hasItem(id)));
        return JsonPath.read(getAs("/maintenance-requests/" + id + "/supply/candidates", bearer(mvc, MANAGER_B))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString(), "$");
    }

    void deliver(String id, long itemId) throws Exception {
        postJson("/maintenance-requests/" + id + "/supply/deliver", bearer(mvc, MANAGER_B),
                "{\"itemId\":%d}".formatted(itemId)).andExpect(status().isNoContent());
    }

    /**
     * TC-MNT-201: a missing air conditioner is replaced from the Block store: received, the new one is in the Room and
     * Usable, the old one Lost; then done, the student confirms.
     */
    @Test
    void missingItemReplacedFromTheStore() throws Exception {
        livesIn(47, "A-310", "A");
        long ac = typed("A-310", "AC");
        String id = created(create(bearer(mvc, student(47)), "ITEM", ac).param("kind", "MISSING"));
        assertThat(condition("ITEM", ac)).isEqualTo("MISSING");
        // the student sees it is a Missing request on their item, and counts it open on Home
        String me = bearer(mvc, student(47));
        getAs("/maintenance-requests/" + id, me).andExpect(jsonPath("$.kind").value("MISSING"))
                .andExpect(jsonPath("$.target.kind").value("ITEM")).andExpect(jsonPath("$.target.labelVi").isNotEmpty());
        getAs("/students/me/requests", me).andExpect(jsonPath("$.items[0].kind").value("MISSING"))
                .andExpect(jsonPath("$.items[0].target.id").value(String.valueOf(ac)));
        getAs("/students/me/home", me).andExpect(jsonPath("$.openRequests").value(1));
        List<Map<String, Object>> candidates = askForSupply(id);
        Map<String, Object> fromStore = candidates.stream().filter(c -> "Store A".equals(c.get("place"))).findFirst()
                .orElseThrow();
        assertThat(fromStore.get("emptiesRoom")).isEqualTo(false);
        long spare = ((Number) fromStore.get("itemId")).longValue();
        deliver(id, spare);
        String staff = bearer(mvc, STAFF_A2);
        postJson("/maintenance-requests/" + id + "/supply/receive", staff, "{}").andExpect(status().isNoContent());
        assertThat(item(spare)).containsEntry("place", "A-310").containsEntry("condition", "USABLE")
                .containsEntry("status", "ACTIVE");
        assertThat(item(ac)).containsEntry("status", "LOST").containsEntry("place", "Store");
        postJson("/maintenance-requests/" + id + "/done", staff, "{\"cause\":\"WEAR\"}").andExpect(status().isNoContent());
        assertThat(statusOf(id)).isEqualTo("AWAITING_CONFIRMATION");
        // the old item is Lost now: the student's list and both details still read it (before: 500, rollback-only)
        getAs("/students/me/requests", me).andExpect(status().isOk()).andExpect(jsonPath("$.items[0].target.id").value(String.valueOf(ac)));
        getAs("/maintenance-requests/" + id, me).andExpect(status().isOk());
        getAs("/maintenance-requests/" + id, staff).andExpect(status().isOk()).andExpect(jsonPath("$.target.condition").value("MISSING"));
    }

    /**
     * TC-MNT-202/203/205: a water heater beyond repair in an empty Room is replaced by one from another empty Room
     * (flagged: that Room falls short of its class); done waits until it is received; the old one goes to the store
     * still Needs repair, and the request stays a repair.
     */
    @Test
    void brokenItemReplacedFromAnEmptyRoom() throws Exception {
        long heater = typed("A-410", "WH");
        String id = created(create(bearer(mvc, STAFF_A2), "ITEM", heater));
        Map<String, Object> fromRoom = askForSupply(id).stream().filter(c -> "Room A-409".equals(c.get("place")))
                .findFirst().orElseThrow();
        assertThat(fromRoom.get("emptiesRoom")).isEqualTo(true);
        long other = ((Number) fromRoom.get("itemId")).longValue();
        deliver(id, other);
        String staff = bearer(mvc, STAFF_A2);
        postJson("/maintenance-requests/" + id + "/done", staff, "{\"cause\":\"WEAR\"}").andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("SUPPLY_PENDING"));
        postJson("/maintenance-requests/" + id + "/supply/receive", staff, "{}").andExpect(status().isNoContent());
        assertThat(item(other)).containsEntry("place", "A-410");
        assertThat(item(heater)).containsEntry("place", "Store").containsEntry("condition", "NEEDS_REPAIR")
                .containsEntry("status", "ACTIVE");
        postJson("/maintenance-requests/" + id + "/done", staff, "{\"cause\":\"WEAR\"}").andExpect(status().isNoContent());
        assertThat(statusOf(id)).isEqualTo("COMPLETED");
        assertThat(jdbc.sql("SELECT kind FROM mnt_request WHERE code = :c").param("c", id).query(String.class).single())
                .isEqualTo("REPAIR");
    }

    /** A Missing item is done only once its replacement is received; found again, the request is cancelled. */
    @Test
    void missingItemIsNotDoneWithoutAReplacement() throws Exception {
        long fan = typed("A-210", "FAN");
        String staff = bearer(mvc, STAFF_A2);
        String id = created(create(staff, "ITEM", fan).param("kind", "MISSING"));
        postJson("/maintenance-requests/" + id + "/take", staff, "{}").andExpect(status().isNoContent());
        postJson("/maintenance-requests/" + id + "/done", staff, "{\"cause\":\"STUDENT_DAMAGE\"}")
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("SUPPLY_NEEDED"));
        postJson("/maintenance-requests/" + id + "/cancel", staff, "{\"reason\":\"Found it\"}")
                .andExpect(status().isNoContent());
    }

    /**
     * TC-MNT-204 (Review Focus 2): cancelling after the Manager sent a replacement cancels its move: it stays where it
     * was, and the old item goes back to its condition.
     */
    @Test
    void cancelAfterDeliveryGivesTheReplacementBack() throws Exception {
        long fan = typed("A-210", "FAN");
        String id = created(create(bearer(mvc, STAFF_A2), "ITEM", fan));
        Map<String, Object> candidate = askForSupply(id).getFirst();
        long other = ((Number) candidate.get("itemId")).longValue();
        String place = String.valueOf(item(other).get("place"));
        deliver(id, other);
        postJson("/maintenance-requests/" + id + "/cancel", bearer(mvc, STAFF_A2), "{\"reason\":\"Fixed after all\"}")
                .andExpect(status().isNoContent());
        assertThat(item(other)).containsEntry("place", place);
        assertThat(jdbc.sql("SELECT status FROM inv_furniture_move WHERE item_id = :i ORDER BY id DESC LIMIT 1")
                .param("i", other).query(String.class).single()).isEqualTo("CANCELLED");
        assertThat(condition("ITEM", fan)).isEqualTo("USABLE");
        assertThat(jdbc.sql("SELECT count(*) FROM mnt_request WHERE code = :c AND supply_status IS NULL")
                .param("c", id).query(Long.class).single()).isEqualTo(1L);
    }
}
