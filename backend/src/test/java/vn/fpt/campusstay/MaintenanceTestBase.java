package vn.fpt.campusstay;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.MockMultipartHttpServletRequestBuilder;

/** Shared setup of the Maintenance Request ITs: a Term, maintenance Staff working today, Rooms, things. */
abstract class MaintenanceTestBase {

    /** Block A, the MAINTENANCE handle in the test seed. */
    static final String STAFF_A2 = "staff.a2@campusstay.test";

    @Autowired
    MockMvc mvc;

    @Autowired
    JdbcClient jdbc;

    long termId;

    @BeforeEach
    void openTermAndShift() {
        termId = new ApplyFlow(mvc, jdbc).openTerm();
        shift(STAFF_A2, true);
    }

    @AfterEach
    void endShift() {
        shift(STAFF_A2, false);
    }

    /** Gives the person a shift every day (or takes their shifts away). */
    void shift(String email, boolean on) {
        jdbc.sql("DELETE FROM auth_staff_shift WHERE user_id = (SELECT id FROM auth_user WHERE email = :e)")
                .param("e", email).update();
        if (on) {
            jdbc.sql("""
                    INSERT INTO auth_staff_shift (user_id, weekday, start_time, end_time)
                    SELECT u.id, d, '00:00', '23:30' FROM auth_user u, generate_series(1, 7) AS d WHERE u.email = :e
                    """).param("e", email).update();
        }
    }

    static String student(int n) {
        return "se19%04d@student.campusstay.test".formatted(n);
    }

    /** The student holds the Bed and has checked in (the desk is tested in DeskIT). */
    long livesIn(int n, String room, String bed) {
        return jdbc.sql("""
                INSERT INTO asg_allocation (term_id, student_id, bed_id, source, allocated_at, checked_in_at, resident_at)
                SELECT :term, u.id, b.id, 'MANUAL', now(), now(), now()
                FROM auth_user u, inv_bed b JOIN inv_room r ON r.id = b.room_id
                WHERE u.email = :email AND r.code = :room AND b.label = :bed
                RETURNING id
                """).param("term", termId).param("email", student(n)).param("room", room).param("bed", bed)
                .query(Long.class).single();
    }

    long userId(String email) {
        return jdbc.sql("SELECT id FROM auth_user WHERE email = :e").param("e", email).query(Long.class).single();
    }

    /** The Room's first shared furniture item (an air conditioner or a fan in Block A). */
    long item(String room) {
        return jdbc.sql("""
                SELECT i.id FROM inv_furniture_item i JOIN inv_room r ON r.id = i.room_id
                JOIN inv_furniture_type t ON t.id = i.furniture_type_id
                WHERE r.code = :r AND t.use_scope = 'SHARED' AND i.status = 'ACTIVE' ORDER BY i.id LIMIT 1
                """).param("r", room).query(Long.class).single();
    }

    long fixture(String room, String kind) {
        return jdbc.sql("""
                SELECT f.id FROM inv_room_fixture f JOIN inv_room r ON r.id = f.room_id WHERE r.code = :r AND f.kind = :k
                """).param("r", room).param("k", kind).query(Long.class).single();
    }

    String condition(String kind, long id) {
        return jdbc.sql("FIXTURE".equals(kind) ? "SELECT condition FROM inv_room_fixture WHERE id = :id"
                : "SELECT condition FROM inv_furniture_item WHERE id = :id").param("id", id).query(String.class).single();
    }

    String statusOf(String code) {
        return jdbc.sql("SELECT status FROM mnt_request WHERE code = :c").param("c", code).query(String.class).single();
    }

    MockMultipartHttpServletRequestBuilder create(String auth, String kind, long id) {
        MockMultipartHttpServletRequestBuilder request = multipart("/maintenance-requests");
        request.header(HttpHeaders.AUTHORIZATION, auth);
        request.param("targetKind", kind).param("targetId", String.valueOf(id))
                .param("description", "It does not work.").param("urgency", "Normal");
        return request;
    }

    String created(MockMultipartHttpServletRequestBuilder request) throws Exception {
        return JsonPath.read(mvc.perform(request).andExpect(status().isCreated()).andReturn().getResponse()
                .getContentAsString(), "$.id");
    }

    ResultActions getAs(String path, String auth) throws Exception {
        return mvc.perform(get(path).header(HttpHeaders.AUTHORIZATION, auth));
    }

    ResultActions postJson(String path, String auth, String body) throws Exception {
        return mvc.perform(post(path).header(HttpHeaders.AUTHORIZATION, auth).contentType(MediaType.APPLICATION_JSON)
                .content(body));
    }

    ResultActions patchAs(String path, String auth, String body) throws Exception {
        return mvc.perform(patch(path).header(HttpHeaders.AUTHORIZATION, auth).contentType(MediaType.APPLICATION_JSON)
                .content(body));
    }
}
