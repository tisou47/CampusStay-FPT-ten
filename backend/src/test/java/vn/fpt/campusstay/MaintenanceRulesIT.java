package vn.fpt.campusstay;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.not;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;
import static vn.fpt.campusstay.TestAuth.MANAGER_B;
import static vn.fpt.campusstay.TestAuth.bearer;

import java.util.List;
import java.util.concurrent.CompletableFuture;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;

/** The rules around Maintenance Requests (spec 2026-12-07 §3, plan Review Focus 1, 3, 5; TC-MNT-101…107). */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(PostgresTestcontainer.class)
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
class MaintenanceRulesIT extends MaintenanceTestBase {

    /** TC-MNT-101 (Review Focus 1): two students of a Room report the same item at once: one is created, one is 409. */
    @Test
    void parallelReportsOpenOneRequest() throws Exception {
        livesIn(40, "A-402", "A");
        livesIn(41, "A-402", "B");
        long ac = item("A-402");
        String first = bearer(mvc, student(40));
        String second = bearer(mvc, student(41));
        List<Integer> codes = List.of(first, second).stream()
                .map(auth -> CompletableFuture.supplyAsync(() -> {
                    try {
                        return mvc.perform(create(auth, "ITEM", ac)).andReturn().getResponse().getStatus();
                    } catch (Exception e) {
                        throw new IllegalStateException(e);
                    }
                })).toList().stream().map(CompletableFuture::join).sorted().toList();
        assertThat(codes).containsExactly(201, 409);
        assertThat(jdbc.sql("SELECT count(*) FROM mnt_request WHERE furniture_item_id = :i AND status = 'SUBMITTED'")
                .param("i", ac).query(Long.class).single()).isEqualTo(1L);
    }

    /** TC-MNT-102 (Review Focus 3): a draft written for an empty Room is refused once a student lives there. */
    @Test
    void occupancyIsJudgedWhenSent() throws Exception {
        String staff = bearer(mvc, STAFF_A2);
        String id = created(create(staff, "FIXTURE", fixture("A-403", "WIRING")).param("draft", "true"));
        livesIn(42, "A-403", "A");
        postJson("/maintenance-requests/" + id + "/submit", staff, "{}").andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("ROOM_OCCUPIED"));
        assertThat(statusOf(id)).isEqualTo("DRAFT");
    }

    /**
     * TC-MNT-103 (Review Focus 5): a request waiting for a student who moved out is in the Manager's list at once;
     * one waiting for a student still there only after {@code maintenance.confirm_wait_days}.
     */
    @Test
    void awaitingListShowsLeaversAndOldOnes() throws Exception {
        long leaver = livesIn(43, "A-404", "A");
        livesIn(44, "A-405", "A");
        String staff = bearer(mvc, STAFF_A2);
        String gone = created(create(bearer(mvc, student(43)), "ITEM", item("A-404")));
        String stays = created(create(bearer(mvc, student(44)), "ITEM", item("A-405")));
        for (String id : List.of(gone, stays)) {
            postJson("/maintenance-requests/" + id + "/take", staff, "{}").andExpect(status().isNoContent());
            postJson("/maintenance-requests/" + id + "/done", staff, "{\"cause\":\"WEAR\"}")
                    .andExpect(status().isNoContent());
        }
        jdbc.sql("UPDATE asg_allocation SET status = 'ENDED', ended_at = now() WHERE id = :a").param("a", leaver).update();
        String manager = bearer(mvc, MANAGER_B);
        getAs("/maintenance-requests/awaiting-confirmation", manager)
                .andExpect(jsonPath("$[*].id", hasItem(gone)))
                .andExpect(jsonPath("$[*].id", not(hasItem(stays))));
        jdbc.sql("UPDATE mnt_request SET resolved_at = now() - interval '4 days' WHERE code = :c").param("c", stays)
                .update();
        getAs("/maintenance-requests/awaiting-confirmation", manager).andExpect(jsonPath("$[*].id", hasItem(stays)));
        getAs("/maintenance-requests/awaiting-confirmation", staff).andExpect(status().isForbidden());
    }

    /** TC-MNT-104: maintenance Staff with no shift today do not see Created requests, but see their own. */
    @Test
    void createdQueueNeedsAShiftToday() throws Exception {
        livesIn(45, "A-406", "A");
        String open = created(create(bearer(mvc, student(45)), "ITEM", item("A-406")));
        String mine = created(create(bearer(mvc, STAFF_A2), "FIXTURE", fixture("A-407", "SOCKETS")));
        postJson("/maintenance-requests/" + mine + "/assign", bearer(mvc, MANAGER_B),
                "{\"staffId\":%d}".formatted(userId(STAFF_A2))).andExpect(status().isNoContent());
        String staff = bearer(mvc, STAFF_A2);
        getAs("/maintenance-requests?status=open", staff).andExpect(jsonPath("$.items[*].id", hasItem(open)));
        shift(STAFF_A2, false);
        getAs("/maintenance-requests?status=open", staff)
                .andExpect(jsonPath("$.items[*].id", not(hasItem(open))))
                .andExpect(jsonPath("$.items[*].id", hasItem(mine)));
        getAs("/maintenance-requests/" + open, staff).andExpect(status().isNotFound());
    }

    /**
     * TC-MNT-105/106: Staff cannot open a request in an occupied Room on their own; from a check-in report line that
     * found the thing broken they can, and that report's student confirms the fix.
     */
    @Test
    void occupiedRoomNeedsACheckInLine() throws Exception {
        long allocation = livesIn(46, "A-408", "A");
        long basin = fixture("A-408", "WASHBASIN");
        String staff = bearer(mvc, STAFF_A2);
        mvc.perform(create(staff, "FIXTURE", basin)).andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("ROOM_OCCUPIED"));
        long handover = jdbc.sql("""
                INSERT INTO asg_handover (allocation_id, room_id, status, source, opened_at, due_at, submitted_at,
                                          finalized_at)
                SELECT a.id, b.room_id, 'FINAL', 'STUDENT', now(), now() + interval '1 day', now(), now()
                FROM asg_allocation a JOIN inv_bed b ON b.id = a.bed_id WHERE a.id = :a
                RETURNING id
                """).param("a", allocation).query(Long.class).single();
        jdbc.sql("INSERT INTO asg_handover_fixture (handover_id, room_fixture_id, condition) VALUES (:h, :f, 'OK')")
                .param("h", handover).param("f", basin).update();
        mvc.perform(create(staff, "FIXTURE", basin).param("handoverId", String.valueOf(handover)))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.details.fields.handoverId").isString());
        jdbc.sql("UPDATE asg_handover_fixture SET condition = 'NEEDS_REPAIR' WHERE handover_id = :h")
                .param("h", handover).update();
        String id = created(create(staff, "FIXTURE", basin).param("handoverId", String.valueOf(handover)));
        assertThat(jdbc.sql("SELECT confirm_by FROM mnt_request WHERE code = :c").param("c", id).query(Long.class)
                .single()).isEqualTo(userId(student(46)));
        assertThat(jdbc.sql("SELECT source FROM mnt_request WHERE code = :c").param("c", id).query(String.class)
                .single()).isEqualTo("CHECK_IN");
        getAs("/students/me/requests", bearer(mvc, student(46))).andExpect(jsonPath("$.items[*].id", hasItem(id)));
    }

    /** TC-MNT-107: an item with an open request keeps its condition: the furniture screen cannot change it. */
    @Test
    void openRequestLocksTheCondition() throws Exception {
        String staff = bearer(mvc, STAFF_A2);
        long ac = item("A-409");
        created(create(staff, "ITEM", ac));
        mvc.perform(put("/furniture/" + ac).header(HttpHeaders.AUTHORIZATION, bearer(mvc, MANAGER_B))
                .contentType(MediaType.APPLICATION_JSON).content("{\"condition\":\"USABLE\",\"reason\":\"Fixed\"}"))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("THING_LOCKED"));
        assertThat(condition("ITEM", ac)).isEqualTo("NEEDS_REPAIR");
    }
}
