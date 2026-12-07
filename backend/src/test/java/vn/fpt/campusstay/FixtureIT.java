package vn.fpt.campusstay;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;
import static vn.fpt.campusstay.TestAuth.STAFF_A;
import static vn.fpt.campusstay.TestAuth.STAFF_B2;
import static vn.fpt.campusstay.TestAuth.bearer;

import java.util.List;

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

import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.service.inventory.RoomThings;

/** Room fixtures: six fixed systems per Room, their condition, log and fees (spec 2026-12-07 §2; TC-INV-201, 204). */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(PostgresTestcontainer.class)
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_CLASS)
class FixtureIT {

    @Autowired
    MockMvc mvc;

    @Autowired
    JdbcClient jdbc;

    @Autowired
    RoomThings things;

    private long roomId(String code) {
        return jdbc.sql("SELECT id FROM inv_room WHERE code = :c").param("c", code).query(Long.class).single();
    }

    private long fixture(String room, String kind) {
        return jdbc.sql("SELECT f.id FROM inv_room_fixture f JOIN inv_room r ON r.id = f.room_id WHERE r.code = :r AND f.kind = :k")
                .param("r", room).param("k", kind).query(Long.class).single();
    }

    private long staffId() {
        return jdbc.sql("SELECT id FROM auth_user WHERE email = :e").param("e", STAFF_A).query(Long.class).single();
    }

    /**
     * TC-INV-201: every Room lists its items then its six fixtures; a fixture's condition change is written to the Room
     * log; its fee is the Room Class's, else the default 100,000 VND; an unknown condition is refused.
     */
    @Test
    void fixturesHaveConditionLogAndFee() {
        long room = roomId("A-401");
        List<RoomThings.Thing> list = things.thingsOf(room);
        assertThat(list.stream().filter(t -> RoomThings.FIXTURE.equals(t.kind())).map(RoomThings.Thing::label))
                .containsExactly("Water pipes", "Wiring", "Sockets", "Ceiling lights", "Toilet", "Washbasin");
        long basin = fixture("A-401", "WASHBASIN");
        assertThat(things.thing(RoomThings.FIXTURE, basin).repairFee()).isEqualTo(100_000L);
        things.setCondition(RoomThings.FIXTURE, basin, "NEEDS_REPAIR", "Leaks", null, staffId());
        assertThat(things.thing(RoomThings.FIXTURE, basin).condition()).isEqualTo("NEEDS_REPAIR");
        assertThat(jdbc.sql("""
                SELECT count(*) FROM inv_room_event WHERE room_fixture_id = :f AND kind = 'STATE'
                  AND from_value = 'OK' AND to_value = 'NEEDS_REPAIR' AND reason = 'Leaks'
                """).param("f", basin).query(Long.class).single()).isEqualTo(1L);
        jdbc.sql("""
                INSERT INTO inv_fixture_fee (room_class_id, kind, repair_fee)
                SELECT room_class_id, 'WASHBASIN', 250000 FROM inv_room WHERE id = :r
                """).param("r", room).update();
        assertThat(things.thing(RoomThings.FIXTURE, basin).repairFee()).isEqualTo(250_000L);
        org.assertj.core.api.Assertions.assertThatThrownBy(
                () -> things.setCondition(RoomThings.FIXTURE, basin, "MISSING", null, null, staffId()))
                .isInstanceOf(ApiException.class);
        things.setCondition(RoomThings.FIXTURE, basin, "OK", "Fixed", null, staffId());
    }

    /** TC-INV-204: the "needs repair" list shows Rooms of the caller's Blocks with a thing to repair, only those things. */
    @Test
    void needsRepairListInScope() throws Exception {
        things.setCondition(RoomThings.FIXTURE, fixture("A-402", "TOILET"), "NEEDS_REPAIR", "Blocked", null, staffId());
        mvc.perform(get("/inventory/needs-repair").header(HttpHeaders.AUTHORIZATION, bearer(mvc, STAFF_A)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[?(@.room == 'A-402')].things[*].label", contains("Toilet")))
                .andExpect(jsonPath("$[?(@.room == 'A-402')].occupied", contains(false)));
        mvc.perform(get("/inventory/needs-repair").header(HttpHeaders.AUTHORIZATION, bearer(mvc, STAFF_B2)))
                .andExpect(jsonPath("$[?(@.block == 'A')]", hasSize(0)));
        mvc.perform(get("/inventory/rooms/A-402/things").header(HttpHeaders.AUTHORIZATION, bearer(mvc, STAFF_A)))
                .andExpect(jsonPath("$.log[0].thing").value("Toilet"))
                .andExpect(jsonPath("$.log[0].to").value("NEEDS_REPAIR"));
    }
}
