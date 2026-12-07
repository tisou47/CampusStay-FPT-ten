package vn.fpt.campusstay;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.everyItem;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.not;
import static org.hamcrest.Matchers.startsWith;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;
import static vn.fpt.campusstay.TestAuth.MANAGER_B;
import static vn.fpt.campusstay.TestAuth.STAFF_A;
import static vn.fpt.campusstay.TestAuth.bearer;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;

import vn.fpt.campusstay.config.TimeConfig;

/** Maintenance Requests from the report to the completed fix (spec 2026-12-07 §3; TC-MNT-001…008). */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(PostgresTestcontainer.class)
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
class MaintenanceIT extends MaintenanceTestBase {

    /**
     * TC-MNT-001: a checked-in student reports a shared item of their Room: Created, the item is held at Needs repair;
     * the form is validated; another Room's item is refused; a second request on the item is refused.
     */
    @Test
    void studentReportsASharedItem() throws Exception {
        String auth = bearer(mvc, student(30));
        long ac = item("A-302");
        mvc.perform(create(auth, "ITEM", ac)).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("NOT_CHECKED_IN"));
        livesIn(30, "A-302", "A");
        getAs("/maintenance-requests/options?for=student", auth)
                .andExpect(jsonPath("$.things[*].label", hasItem("Washbasin")))
                .andExpect(jsonPath("$.staff").isEmpty());
        mvc.perform(create(auth, "FIXTURE", fixture("A-302", "WASHBASIN")).param("kind", "MISSING"))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.details.fields.kind").isString());
        mvc.perform(create(auth, "ITEM", item("A-303"))).andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("NOT_YOUR_ROOM"));

        String id = created(create(auth, "ITEM", ac));
        assertThat(id).startsWith("MR-");
        assertThat(condition("ITEM", ac)).isEqualTo("NEEDS_REPAIR");
        getAs("/maintenance-requests/" + id, auth).andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("Created"))
                .andExpect(jsonPath("$.room").value("A-302"))
                .andExpect(jsonPath("$.category").value("Furniture"));
        getAs("/students/me/requests", auth).andExpect(jsonPath("$.items[0].id").value(id));
        mvc.perform(create(auth, "ITEM", ac)).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("REQUEST_ALREADY_OPEN"));
        getAs("/maintenance-requests/" + id, bearer(mvc, student(31))).andExpect(status().isNotFound());
    }

    /**
     * TC-MNT-002: maintenance Staff working today take the request; done with wear sets the item Usable, charges
     * nobody and waits for the student, who confirms: Completed.
     */
    @Test
    void takeDoneAndConfirm() throws Exception {
        livesIn(32, "A-303", "A");
        String auth = bearer(mvc, student(32));
        long ac = item("A-303");
        String id = created(create(auth, "ITEM", ac));
        String staff = bearer(mvc, STAFF_A2);
        getAs("/maintenance-requests?status=Created", staff).andExpect(jsonPath("$.items[*].id", hasItem(id)));
        postJson("/maintenance-requests/" + id + "/take", staff, "{}").andExpect(status().isNoContent());
        getAs("/maintenance-requests/" + id, staff).andExpect(jsonPath("$.statusCode").value("IN_PROGRESS"))
                .andExpect(jsonPath("$.assignee.id").value(String.valueOf(userId(STAFF_A2))));
        postJson("/maintenance-requests/" + id + "/done", staff, "{}").andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details.fields.cause").isString());
        postJson("/maintenance-requests/" + id + "/done", staff, "{\"cause\":\"WEAR\",\"note\":\"Old capacitor\"}")
                .andExpect(status().isNoContent());
        assertThat(statusOf(id)).isEqualTo("AWAITING_CONFIRMATION");
        assertThat(condition("ITEM", ac)).isEqualTo("USABLE");
        assertThat(jdbc.sql("SELECT count(*) FROM bil_invoice WHERE student_id = :s AND type = 'DAMAGE'")
                .param("s", userId(student(32))).query(Long.class).single()).isZero();
        getAs("/maintenance-requests/" + id, auth).andExpect(jsonPath("$.toConfirm").value(true));
        postJson("/maintenance-requests/" + id + "/confirm", auth, "{}").andExpect(status().isNoContent());
        assertThat(statusOf(id)).isEqualTo("COMPLETED");
    }

    /** TC-MNT-003: Staff open a request in an empty Room; a Manager assigns it; done completes it (nobody confirms). */
    @Test
    void emptyRoomRequestCompletesDirectly() throws Exception {
        String staff = bearer(mvc, STAFF_A2);
        long toilet = fixture("A-309", "TOILET");
        String id = created(create(staff, "FIXTURE", toilet));
        assertThat(condition("FIXTURE", toilet)).isEqualTo("NEEDS_REPAIR");
        postJson("/maintenance-requests/" + id + "/assign", bearer(mvc, MANAGER_B),
                "{\"staffId\":%d}".formatted(userId(STAFF_A2))).andExpect(status().isNoContent());
        postJson("/maintenance-requests/" + id + "/done", staff, "{\"cause\":\"WEAR\"}").andExpect(status().isNoContent());
        assertThat(statusOf(id)).isEqualTo("COMPLETED");
        assertThat(condition("FIXTURE", toilet)).isEqualTo("OK");
        assertThat(jdbc.sql("SELECT count(*) FROM inv_room_event WHERE room_fixture_id = :f AND kind = 'REQUEST'")
                .param("f", toilet).query(Long.class).single()).isGreaterThanOrEqualTo(2L);
    }

    /** TC-MNT-004: cancelling needs a reason and puts the thing back to its condition before the request. */
    @Test
    void cancelRestoresTheCondition() throws Exception {
        livesIn(33, "A-304", "A");
        String auth = bearer(mvc, student(33));
        long ac = item("A-304");
        String id = created(create(auth, "ITEM", ac));
        postJson("/maintenance-requests/" + id + "/cancel", auth, "{}").andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details.fields.reason").isString());
        postJson("/maintenance-requests/" + id + "/cancel", auth, "{\"reason\":\"It works again\"}")
                .andExpect(status().isNoContent());
        assertThat(statusOf(id)).isEqualTo("CANCELLED");
        assertThat(condition("ITEM", ac)).isEqualTo("USABLE");
        getAs("/maintenance-requests/" + id, auth).andExpect(jsonPath("$.cancelReason").value("It works again"));
    }

    /** TC-MNT-005: a student cannot cancel a request in progress; who is in charge can. */
    @Test
    void studentCannotCancelInProgress() throws Exception {
        livesIn(34, "A-306", "A");
        String auth = bearer(mvc, student(34));
        long sockets = fixture("A-306", "SOCKETS");
        String id = created(create(auth, "FIXTURE", sockets));
        postJson("/maintenance-requests/" + id + "/assign", bearer(mvc, MANAGER_B),
                "{\"staffId\":%d}".formatted(userId(STAFF_A2))).andExpect(status().isNoContent());
        postJson("/maintenance-requests/" + id + "/cancel", auth, "{\"reason\":\"No longer needed\"}")
                .andExpect(status().isForbidden());
        postJson("/maintenance-requests/" + id + "/cancel", bearer(mvc, STAFF_A2), "{\"reason\":\"Duplicate\"}")
                .andExpect(status().isNoContent());
        assertThat(condition("FIXTURE", sockets)).isEqualTo("OK");
    }

    /** TC-MNT-006: a Manager closes a request waiting for confirmation; Staff cannot. */
    @Test
    void managerClosesAwaiting() throws Exception {
        livesIn(35, "A-307", "A");
        String id = created(create(bearer(mvc, student(35)), "ITEM", item("A-307")));
        String staff = bearer(mvc, STAFF_A2);
        postJson("/maintenance-requests/" + id + "/take", staff, "{}").andExpect(status().isNoContent());
        postJson("/maintenance-requests/" + id + "/done", staff, "{\"cause\":\"WEAR\"}").andExpect(status().isNoContent());
        postJson("/maintenance-requests/" + id + "/close", staff, "{}").andExpect(status().isForbidden());
        postJson("/maintenance-requests/" + id + "/close", bearer(mvc, MANAGER_B), "{}").andExpect(status().isNoContent());
        assertThat(statusOf(id)).isEqualTo("COMPLETED");
    }

    /**
     * TC-MNT-007: Staff draft a request on a store item: only they see the draft, edit it and send it; then the item
     * is held at Needs repair.
     */
    @Test
    void draftOfAStoreItem() throws Exception {
        String staff = bearer(mvc, STAFF_A2);
        long store = jdbc.sql("SELECT id FROM inv_furniture_item WHERE asset_code = 'FRG-ASTORE-2'").query(Long.class)
                .single();
        String id = created(create(staff, "ITEM", store).param("draft", "true"));
        assertThat(statusOf(id)).isEqualTo("DRAFT");
        assertThat(condition("ITEM", store)).isEqualTo("USABLE");
        getAs("/maintenance-requests?q=" + id, bearer(mvc, MANAGER_B)).andExpect(jsonPath("$.total").value(0));
        patchAs("/maintenance-requests/" + id, staff, "{\"description\":\"Door seal torn\"}")
                .andExpect(status().isNoContent());
        postJson("/maintenance-requests/" + id + "/submit", staff, "{}").andExpect(status().isNoContent());
        assertThat(statusOf(id)).isEqualTo("SUBMITTED");
        assertThat(condition("ITEM", store)).isEqualTo("NEEDS_REPAIR");
        getAs("/maintenance-requests/" + id, staff).andExpect(jsonPath("$.room").value("Store A"))
                .andExpect(jsonPath("$.description").value("Door seal torn"));
    }

    /**
     * TC-MNT-008: the queue is scoped to the Block; a new visit window keeps to the Block's desk hours (07:30 – 21:00
     * in the test seed) and is never in the past; the PATCH no longer changes status or assignee.
     */
    @Test
    void queueScopeAndVisitWindow() throws Exception {
        livesIn(36, "A-308", "A");
        String id = created(create(bearer(mvc, student(36)), "ITEM", item("A-308")));
        String staffB = bearer(mvc, TestAuth.STAFF_B2);
        getAs("/maintenance-requests?status=open", staffB).andExpect(status().isOk())
                .andExpect(jsonPath("$.items[*].id", not(hasItem(id))))
                .andExpect(jsonPath("$.items[*].room", everyItem(startsWith("B-"))));
        getAs("/maintenance-requests?block=A", staffB).andExpect(status().isForbidden());
        getAs("/maintenance-requests?q=" + id, bearer(mvc, STAFF_A)).andExpect(jsonPath("$.total").value(0));
        String path = "/maintenance-requests/" + id;
        String staff = bearer(mvc, STAFF_A2);
        postJson(path + "/take", staff, "{}").andExpect(status().isNoContent());
        patchAs(path, staff, "{\"status\":\"Completed\"}").andExpect(status().isBadRequest());

        DateTimeFormatter dmy = DateTimeFormatter.ofPattern("dd/MM/yyyy");
        LocalDate today = LocalDate.now(TimeConfig.CAMPUS_ZONE);
        patchAs(path, staff, "{\"visitWindow\":\"%s 09:00 - 10:00\"}".formatted(today.minusDays(1).format(dmy)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details.fields.visitWindow").value("Choose a visit window that has not ended yet."));
        patchAs(path, staff, "{\"visitWindow\":\"%s 06:00 - 08:00\"}".formatted(today.plusDays(1).format(dmy)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details.fields.visitWindow")
                        .value("Plan the visit within the Block's hours, 07:30 – 21:00."));
        patchAs(path, staff, "{\"visitWindow\":\"%s 07:30 - 09:00\",\"priority\":\"Low\"}"
                .formatted(today.plusDays(1).format(dmy))).andExpect(status().isNoContent());
        getAs(path, staff).andExpect(jsonPath("$.visitHours.from").value("07:30"))
                .andExpect(jsonPath("$.priority").value("Low"));
    }
}
