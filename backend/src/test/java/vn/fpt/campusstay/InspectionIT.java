package vn.fpt.campusstay;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.not;
import static org.hamcrest.Matchers.startsWith;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;
import static vn.fpt.campusstay.TestAuth.MANAGER_A;
import static vn.fpt.campusstay.TestAuth.MANAGER_B;
import static vn.fpt.campusstay.TestAuth.STAFF_A;
import static vn.fpt.campusstay.TestAuth.bearer;

import java.util.List;
import java.util.Map;

import com.jayway.jsonpath.JsonPath;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

import vn.fpt.campusstay.service.maintenance.InspectionScheduleService;

/** Inspections: schedules (Managers) and runs (Staff) with fixed content (TC-MNT-005…010, 301…305). */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(PostgresTestcontainer.class)
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
class InspectionIT {

    private static final String STAFF_A2 = "staff.a2@campusstay.test";
    /** Only its id is used: AuthFlowIT locks this account. */
    private static final String STAFF_B1 = "staff.b1@campusstay.test";

    @Autowired
    MockMvc mvc;

    @Autowired
    JdbcClient jdbc;

    @Autowired
    InspectionScheduleService schedules;

    StayFlow stay;

    @BeforeEach
    void openTerm() {
        ApplyFlow flow = new ApplyFlow(mvc, jdbc);
        stay = new StayFlow(mvc, jdbc, flow, flow.openTerm());
    }

    private ResultActions getAs(String path, String auth) throws Exception {
        return mvc.perform(get(path).header(HttpHeaders.AUTHORIZATION, auth));
    }

    private ResultActions putAs(String path, String auth, String body) throws Exception {
        return mvc.perform(put(path).header(HttpHeaders.AUTHORIZATION, auth).contentType(MediaType.APPLICATION_JSON)
                .content(body));
    }

    private ResultActions patchAs(String path, String auth, String body) throws Exception {
        return mvc.perform(patch(path).header(HttpHeaders.AUTHORIZATION, auth).contentType(MediaType.APPLICATION_JSON)
                .content(body));
    }

    private String read(ResultActions result, String path) throws Exception {
        return JsonPath.read(result.andReturn().getResponse().getContentAsString(), path);
    }

    /**
     * TC-MNT-005: a schedule starts its first run at once and notifies residents; Staff record the Rooms with their own
     * checks (people, furniture), a failed item creates a Maintenance Request with the severity's priority (a failed
     * furniture item one that names it, which cannot change); each request goes to the Staff member who inspected the
     * Room, not to the routing rule; the run is submitted; the job starts the next.
     */
    @Test
    void scheduleAndRun() throws Exception {
        stay.livesIn(1, "A-401", "A", true);
        String manager = bearer(mvc, MANAGER_A);
        long a2 = stay.userId(STAFF_A2);
        getAs("/inspection-schedules?block=A", manager).andExpect(status().isOk())
                .andExpect(jsonPath("$.options.scopes[*].value").value(hasItem("FLOOR_4")))
                .andExpect(jsonPath("$.options.repeats[*].label").value(hasItem("Every week")))
                .andExpect(jsonPath("$.options.assignees[*].value").value(hasItem(String.valueOf(a2))));

        String body = """
                {"block":"A","name":"Floor 4 safety","scope":"%s","repeat":"WEEKLY",
                 "assignee":"%d","dueWithinDays":%d,"notifyResidents":true}""";
        stay.postJson("/inspection-schedules", manager, body.formatted("FLOOR_9", stay.userId(STAFF_B1), 0))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details.fields.scope").exists())
                .andExpect(jsonPath("$.details.fields.assignee").exists())
                .andExpect(jsonPath("$.details.fields.dueWithinDays").exists());
        String id = read(stay.postJson("/inspection-schedules", manager, body.formatted("FLOOR_4", a2, 3))
                .andExpect(status().isOk()), "$.id");
        String schedule = "$.items[?(@.id == '" + id + "')]";
        getAs("/inspection-schedules?block=A", manager)
                .andExpect(jsonPath(schedule + ".scopeLabel").value(hasItem("Floor 4")))
                .andExpect(jsonPath(schedule + ".repeatLabel").value(hasItem("Every week")))
                .andExpect(jsonPath(schedule + ".status").value(hasItem("Active")))
                .andExpect(jsonPath("$.runs[0].status").value("Planned"))
                .andExpect(jsonPath("$.runs[0].assigneeName").value("Vo Thanh Tung"));
        getAs("/notifications", bearer(mvc, StayFlow.student(1)))
                .andExpect(jsonPath("$.items[*].title").value(hasItem("Room inspection")));
        getAs("/inspection-runs/upcoming?block=A", bearer(mvc, STAFF_A2))
                .andExpect(jsonPath("$.items[*].scheduleName").value(hasItem("Floor 4 safety")));

        String staff = bearer(mvc, STAFF_A2);
        String current = getAs("/inspection-runs/current?block=A", staff).andExpect(status().isOk())
                .andExpect(jsonPath("$.run.scheduleName").value("Floor 4 safety"))
                .andExpect(jsonPath("$.run.scope").value("Floor 4"))
                .andExpect(jsonPath("$.run.inspectorName").value("Vo Thanh Tung"))
                .andReturn().getResponse().getContentAsString();
        String run = JsonPath.read(current, "$.run.id");
        assertThat(run).startsWith("INS-");
        getAs("/notifications", staff)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].link").value("/staff/inspections"));
        String otherStaff = bearer(mvc, STAFF_A);
        getAs("/inspection-runs?block=A", otherStaff)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[?(@.id == '" + run + "')]", hasSize(0)));
        getAs("/inspection-runs/" + run + "/rooms?pageSize=100", otherStaff)
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("INSPECTION_NOT_ASSIGNED"));
        putAs("/inspection-runs/" + run + "/rooms/A-401", otherStaff, "{\"findings\":[]}")
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("INSPECTION_NOT_ASSIGNED"));
        stay.postJson("/inspection-runs/" + run + "/submit", otherStaff, "{}")
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("INSPECTION_NOT_ASSIGNED"));
        String rooms = getAs("/inspection-runs/" + run + "/rooms?pageSize=100", staff).andExpect(status().isOk())
                .andExpect(jsonPath("$.items[?(@.room == 'A-401')].status").value(hasItem("To do")))
                .andExpect(jsonPath("$.items[?(@.room == 'A-401')].occupied").value(hasItem(true)))
                .andReturn().getResponse().getContentAsString();
        String wiring = fixtureId(rooms, "A-401", "WIRING");
        String broken = "{\"kind\":\"FIXTURE\",\"id\":\"" + wiring + "\",\"condition\":\"NEEDS_REPAIR\"}";
        // students live there: a thing found worse needs a cause (spec 2026-12-07 §4)
        putAs("/inspection-runs/" + run + "/rooms/A-401", staff, findings(rooms, "A-401", wiring, broken))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("CAUSE_REQUIRED"));
        String worn = broken.replace("}", ",\"cause\":\"WEAR\"}");
        putAs("/inspection-runs/" + run + "/rooms/A-401", staff, findings(rooms, "A-401", wiring, worn))
                .andExpect(status().isOk()).andExpect(jsonPath("$.charged").value(0));
        assertThat(jdbc.sql("SELECT condition FROM inv_room_fixture WHERE id = :f").param("f", Long.parseLong(wiring))
                .query(String.class).single()).isEqualTo("NEEDS_REPAIR");
        putAs("/inspection-runs/" + run + "/rooms/A-401", staff, findings(rooms, "A-401", wiring, worn))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.code").value("ROOM_DONE"));

        putAs("/inspection-runs/" + run + "/rooms/A-402", staff, "{\"findings\":[{\"kind\":\"FIXTURE\",\"id\":\""
                + fixtureId(rooms, "A-402", "TOILET") + "\",\"condition\":\"OK\"}]}").andExpect(status().isOk());
        putAs("/inspection-runs/" + run + "/rooms/A-402", staff,
                "{\"findings\":[{\"kind\":\"ITEM\",\"id\":\"999999\",\"condition\":\"USABLE\"}]}")
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.details.fields.findings").exists());
        stay.postJson("/inspection-runs/" + run + "/rooms/A-403/unreachable", staff, "{}").andExpect(status().isNoContent());
        getAs("/inspection-runs/" + run + "/rooms?pageSize=100", staff)
                .andExpect(jsonPath("$.items[?(@.room == 'A-401')].status").value(hasItem("Done")))
                .andExpect(jsonPath("$.items[?(@.room == 'A-402')].status").value(hasItem("In progress")))
                .andExpect(jsonPath("$.items[?(@.room == 'A-403')].status").value(hasItem("Not reachable")));
        getAs("/inspection-runs/current?block=A", staff)
                .andExpect(jsonPath("$.run.inspected").value(1))
                .andExpect(jsonPath("$.run.failed").value(1))
                .andExpect(jsonPath("$.run.unreachable").value(1));

        getAs("/inspection-runs/" + run + "/rooms", bearer(mvc, TestAuth.STAFF_B2)).andExpect(status().isForbidden());
        // Rooms are left unfinished: sending needs the inspector's confirmation (BE-OPS-16).
        stay.postJson("/inspection-runs/" + run + "/submit", staff, "{}").andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("SUBMIT_NOT_CONFIRMED"));
        stay.postJson("/inspection-runs/" + run + "/submit", staff, "{\"confirmed\":true}").andExpect(status().isNoContent());
        stay.postJson("/inspection-runs/" + run + "/submit", staff, "{}").andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("RUN_SUBMITTED"));
        getAs("/inspection-schedules?block=A", manager)
                .andExpect(jsonPath("$.runs[*].status").value(hasItem("Completed")))
                .andExpect(jsonPath("$.items[?(@.id == '" + id + "')].latestRunSubmitted").value(hasItem(true)));

        // The job starts the next run once its day comes.
        jdbc.sql("UPDATE mnt_inspection_schedule SET next_run_at = now() - interval '1 minute' WHERE id = :id")
                .param("id", Long.parseLong(id)).update();
        assertThat(schedules.startDue()).isEqualTo(1);
        getAs("/inspection-runs/current?block=A", staff).andExpect(jsonPath("$.run.id").value(startsWith("INS-")))
                .andExpect(jsonPath("$.run.inspected").value(0));

        // Manager marks the schedule Completed once finished.
        putAs("/inspection-schedules/" + id, manager, "{\"status\":\"Completed\"}")
                .andExpect(status().isNoContent());
        getAs("/inspection-schedules?block=A", manager)
                .andExpect(jsonPath("$.items[?(@.id == '" + id + "')].status").value(hasItem("Completed")));
    }

    /**
     * TC-MNT-010: Staff see every run assigned to them (not only the first), open one by its code, and add photos of a
     * furniture item and of the meters like a student's check-in inventory; Managers list every Block's schedules and
     * runs, each with its Block, without the editor options.
     */
    @Test
    void staffListTheirRunsWithPhotos() throws Exception {
        String manager = bearer(mvc, MANAGER_A);
        long a2 = stay.userId(STAFF_A2);
        String body = """
                {"block":"A","name":"%s","scope":"%s","repeat":"WEEKLY",
                 "assignee":"%d","dueWithinDays":3,"notifyResidents":false}""";
        stay.postJson("/inspection-schedules", manager, body.formatted("Floor 2 check", "FLOOR_2", a2)).andExpect(status().isOk());
        stay.postJson("/inspection-schedules", manager, body.formatted("Floor 3 check", "FLOOR_3", a2)).andExpect(status().isOk());

        String staff = bearer(mvc, STAFF_A2);
        String list = getAs("/inspection-runs?block=A", staff).andExpect(status().isOk())
                .andExpect(jsonPath("$.items[?(@.scheduleName == 'Floor 2 check')].status").value(hasItem("Open")))
                .andExpect(jsonPath("$.items[?(@.scheduleName == 'Floor 3 check')].mine").value(hasItem(true)))
                .andExpect(jsonPath("$.items[?(@.scheduleName == 'Floor 3 check')].block").value(hasItem("A")))
                .andReturn().getResponse().getContentAsString();
        List<String> floor3 = JsonPath.read(list, "$.items[?(@.scheduleName == 'Floor 3 check')].id");
        String run = floor3.getFirst();
        getAs("/inspection-runs/" + run, staff).andExpect(status().isOk())
                .andExpect(jsonPath("$.run.id").value(run)).andExpect(jsonPath("$.run.scope").value("Floor 3"));

        String rooms = getAs("/inspection-runs/" + run + "/rooms?pageSize=100", staff).andReturn().getResponse()
                .getContentAsString();
        String room = JsonPath.read(rooms, "$.items[0].room");
        List<String> furniture = JsonPath.<List<String>>read(rooms, "$.items[0].things[?(@.kind == 'ITEM')].id").stream()
                .map(i -> "furniture-" + i).toList();
        org.springframework.mock.web.MockMultipartFile photo = new org.springframework.mock.web.MockMultipartFile("photo",
                "item.png", "image/png", new byte[] { (byte) 0x89, 'P', 'N', 'G', 13, 10, 26, 10, 0, 0, 0, 13 });
        String added = mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                        .multipart("/inspection-runs/" + run + "/rooms/" + room + "/photos").file(photo)
                        .param("itemId", furniture.getFirst()).header(HttpHeaders.AUTHORIZATION, staff))
                .andExpect(status().isOk()).andExpect(jsonPath("$.itemId").value(furniture.getFirst()))
                .andReturn().getResponse().getContentAsString();
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                        .multipart("/inspection-runs/" + run + "/rooms/" + room + "/photos").file(photo)
                        .header(HttpHeaders.AUTHORIZATION, staff))
                .andExpect(status().isOk()).andExpect(jsonPath("$.itemId").value((Object) null));
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                        .multipart("/inspection-runs/" + run + "/rooms/" + room + "/photos").file(photo)
                        .param("itemId", "furniture-999999").header(HttpHeaders.AUTHORIZATION, staff))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.details.fields.itemId").exists());
        getAs("/inspection-runs/" + run + "/rooms?pageSize=100", staff)
                .andExpect(jsonPath("$.items[0].photos", hasSize(2)));
        String photoId = JsonPath.read(added, "$.id");
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                        .delete("/inspection-runs/" + run + "/rooms/" + room + "/photos/" + photoId)
                        .header(HttpHeaders.AUTHORIZATION, staff))
                .andExpect(status().isNoContent());
        getAs("/inspection-runs/" + run + "/rooms?pageSize=100", staff)
                .andExpect(jsonPath("$.items[0].photos", hasSize(1)));

        getAs("/inspection-schedules?block=all", manager).andExpect(status().isOk())
                .andExpect(jsonPath("$.options").value((Object) null))
                .andExpect(jsonPath("$.blocks").value(hasItem("A")))
                .andExpect(jsonPath("$.items[?(@.name == 'Floor 3 check')].block").value(hasItem("A")))
                .andExpect(jsonPath("$.runs[?(@.id == '" + run + "')].scheduleName").value(hasItem("Floor 3 check")));
        getAs("/inspection-runs?block=A", bearer(mvc, StayFlow.student(2))).andExpect(status().isForbidden());

        // The other tests of this class read the first open run of staff.a2: these runs go.
        String mine = "(SELECT id FROM mnt_inspection_schedule WHERE name IN ('Floor 2 check', 'Floor 3 check'))";
        jdbc.sql("DELETE FROM mnt_inspection_run WHERE schedule_id IN " + mine).update();
        jdbc.sql("DELETE FROM mnt_inspection_schedule WHERE id IN " + mine).update();
    }

    /** TC-MNT-007 (permission): schedules are the Managers', for every Block (ADR-19); runs need Staff. */
    @Test
    void permissions() throws Exception {
        getAs("/inspection-schedules?block=A", bearer(mvc, STAFF_A)).andExpect(status().isForbidden());
        getAs("/inspection-schedules?block=A", bearer(mvc, MANAGER_B)).andExpect(status().isOk());
        putAs("/inspection-schedules/999999", bearer(mvc, MANAGER_A), "{\"status\":\"Paused\"}")
                .andExpect(status().isNotFound());
        getAs("/inspection-runs/current", bearer(mvc, StayFlow.student(2))).andExpect(status().isForbidden());
    }

    /** The id of the Room's fixture of the kind, from a rooms page. */
    private static String fixtureId(String rooms, String room, String kind) {
        List<String> ids = JsonPath.read(rooms, "$.items[?(@.room == '" + room + "')].things[?(@.code == '" + kind + "')].id");
        return ids.getFirst();
    }

    /** Every thing of the Room found as it is (Usable / OK), but {@code exceptId} answered by {@code instead}. */
    private static String findings(String rooms, String room, String exceptId, String instead) {
        List<Map<String, Object>> things = JsonPath.read(rooms, "$.items[?(@.room == '" + room + "')].things[*]");
        StringBuilder body = new StringBuilder();
        for (Map<String, Object> t : things) {
            body.append(body.isEmpty() ? "" : ",").append(t.get("id").equals(exceptId) ? instead
                    : "{\"kind\":\"" + t.get("kind") + "\",\"id\":\"" + t.get("id") + "\",\"condition\":\""
                            + ("FIXTURE".equals(t.get("kind")) ? "OK" : "USABLE") + "\"}");
        }
        return "{\"findings\":[" + body + "]}";
    }

    /**
     * TC-MNT-301…305: a run lists every item and the six fixtures; an empty Room's fixture found Needs repair changes it
     * and writes one Room-log line; no Maintenance Request is opened; in an occupied Room student damage is charged to
     * who lived with the thing since its record; a thing an open request answers for is read only.
     */
    @Test
    void fixedContent() throws Exception {
        String manager = bearer(mvc, MANAGER_A);
        String staff = bearer(mvc, STAFF_A2);
        stay.livesIn(3, "A-102", "A", true);
        jdbc.sql("""
                UPDATE asg_allocation SET resident_at = now() - interval '60 days'
                WHERE student_id = (SELECT id FROM auth_user WHERE email = :e) AND status = 'ACTIVE'
                """).param("e", StayFlow.student(3)).update();
        long fan = jdbc.sql("""
                SELECT i.id FROM inv_furniture_item i JOIN inv_room r ON r.id = i.room_id WHERE r.code = 'A-102'
                """).query(Long.class).single();
        long earlier = jdbc.sql("""
                INSERT INTO mnt_inspection_run (building_id, run_date, due_at, status, submitted_at)
                SELECT id, current_date - 30, now() - interval '30 days', 'SUBMITTED', now() - interval '30 days'
                FROM inv_building WHERE code = 'A' RETURNING id
                """).query(Long.class).single();
        jdbc.sql("""
                WITH ir AS (INSERT INTO mnt_inspection_room (run_id, room_id, status, inspected_at)
                            SELECT :run, id, 'INSPECTED', now() - interval '30 days' FROM inv_room WHERE code = 'A-102'
                            RETURNING id)
                INSERT INTO mnt_inspection_finding (inspection_room_id, furniture_item_id, condition)
                SELECT id, :fan, 'USABLE' FROM ir
                """).param("run", earlier).param("fan", fan).update();
        long locked = jdbc.sql("""
                SELECT i.id FROM inv_furniture_item i JOIN inv_room r ON r.id = i.room_id WHERE r.code = 'A-103'
                """).query(Long.class).single();
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart("/maintenance-requests")
                .param("targetKind", "ITEM").param("targetId", String.valueOf(locked)).param("description", "Broken")
                .param("urgency", "Normal").header(HttpHeaders.AUTHORIZATION, staff)).andExpect(status().isCreated());

        stay.postJson("/inspection-schedules", manager, """
                {"block":"A","name":"Floor 1 things","scope":"FLOOR_1","repeat":"WEEKLY","assignee":"%d",
                 "dueWithinDays":3,"notifyResidents":false}""".formatted(stay.userId(STAFF_A2))).andExpect(status().isOk());
        String list = getAs("/inspection-runs?block=A", staff).andReturn().getResponse().getContentAsString();
        String run = JsonPath.<List<String>>read(list, "$.items[?(@.scheduleName == 'Floor 1 things')].id").getFirst();
        String rooms = getAs("/inspection-runs/" + run + "/rooms?pageSize=100", staff).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        List<String> kinds = JsonPath.read(rooms, "$.items[?(@.room == 'A-101')].things[?(@.kind == 'FIXTURE')].code");
        assertThat(kinds).containsExactlyInAnyOrder("WATER_PIPES", "WIRING", "SOCKETS", "CEILING_LIGHTS", "TOILET",
                "WASHBASIN");
        assertThat(JsonPath.<List<Object>>read(rooms, "$.items[?(@.room == 'A-101')].things[?(@.kind == 'ITEM')]"))
                .isNotEmpty();
        long requestsBefore = jdbc.sql("SELECT count(*) FROM mnt_request").query(Long.class).single();

        // TC-MNT-302/303: an empty Room
        String basin = fixtureId(rooms, "A-101", "WASHBASIN");
        putAs("/inspection-runs/" + run + "/rooms/A-101", staff, findings(rooms, "A-101", basin,
                "{\"kind\":\"FIXTURE\",\"id\":\"" + basin + "\",\"condition\":\"NEEDS_REPAIR\",\"note\":\"Cracked\"}"))
                .andExpect(status().isOk());
        assertThat(jdbc.sql("SELECT condition FROM inv_room_fixture WHERE id = :f").param("f", Long.parseLong(basin))
                .query(String.class).single()).isEqualTo("NEEDS_REPAIR");
        assertThat(jdbc.sql("""
                SELECT count(*) FROM inv_room_event e JOIN inv_room r ON r.id = e.room_id
                WHERE r.code = 'A-101' AND e.kind = 'INSPECTION'
                """).query(Long.class).single()).isOne();
        assertThat(jdbc.sql("SELECT count(*) FROM mnt_request").query(Long.class).single()).isEqualTo(requestsBefore);

        // TC-MNT-304: an occupied Room, student damage
        String fanId = String.valueOf(fan);
        String damaged = "{\"kind\":\"ITEM\",\"id\":\"" + fanId + "\",\"condition\":\"NEEDS_REPAIR\"}";
        putAs("/inspection-runs/" + run + "/rooms/A-102", staff, findings(rooms, "A-102", fanId, damaged))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("CAUSE_REQUIRED"));
        long fee = jdbc.sql("""
                SELECT t.repair_fee FROM inv_furniture_item i JOIN inv_furniture_type t ON t.id = i.furniture_type_id
                WHERE i.id = :i
                """).param("i", fan).query(Long.class).single();
        putAs("/inspection-runs/" + run + "/rooms/A-102", staff, findings(rooms, "A-102", fanId,
                damaged.replace("}", ",\"cause\":\"STUDENT_DAMAGE\"}"))).andExpect(status().isOk())
                .andExpect(jsonPath("$.charged").value(fee));
        assertThat(jdbc.sql("""
                SELECT count(*) FROM bil_invoice WHERE type = 'DAMAGE' AND amount = :fee
                  AND student_id = (SELECT id FROM auth_user WHERE email = :e)
                """).param("fee", fee).param("e", StayFlow.student(3)).query(Long.class).single()).isOne();

        // TC-MNT-305: a locked thing is read only, and the Room is done without it
        String lockedId = String.valueOf(locked);
        getAs("/inspection-runs/" + run + "/rooms?pageSize=100", staff)
                .andExpect(jsonPath("$.items[?(@.room == 'A-103')].things[?(@.id == '" + lockedId + "' && @.kind == 'ITEM')].locked")
                        .value(hasItem(true)));
        putAs("/inspection-runs/" + run + "/rooms/A-103", staff, findings(rooms, "A-103", lockedId,
                "{\"kind\":\"ITEM\",\"id\":\"" + lockedId + "\",\"condition\":\"MISSING\"}")).andExpect(status().isOk());
        assertThat(jdbc.sql("SELECT condition FROM inv_furniture_item WHERE id = :i").param("i", locked)
                .query(String.class).single()).isEqualTo("NEEDS_REPAIR");
        assertThat(jdbc.sql("SELECT count(*) FROM mnt_inspection_finding WHERE furniture_item_id = :i")
                .param("i", locked).query(Long.class).single()).isZero();
        getAs("/inspection-runs/" + run + "/rooms?pageSize=100", staff)
                .andExpect(jsonPath("$.items[?(@.room == 'A-103')].status").value(hasItem("Done")));

        // The other tests of this class read the first open run of staff.a2: this run goes.
        String mine = "(SELECT id FROM mnt_inspection_schedule WHERE name = 'Floor 1 things')";
        jdbc.sql("DELETE FROM mnt_inspection_run WHERE schedule_id IN " + mine).update();
        jdbc.sql("DELETE FROM mnt_inspection_schedule WHERE id IN " + mine).update();
    }
}
