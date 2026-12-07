package vn.fpt.campusstay.service.maintenance;

import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Objects;

import org.springframework.context.ApplicationEventPublisher;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import vn.fpt.campusstay.event.MaintenanceStaffNotice;
import vn.fpt.campusstay.exception.ApiException;
import vn.fpt.campusstay.exception.FieldErrors;
import vn.fpt.campusstay.repository.maintenance.RequestStore;
import vn.fpt.campusstay.security.AuthenticatedUser;
import vn.fpt.campusstay.security.BlockScope;
import vn.fpt.campusstay.security.CurrentUser;
import vn.fpt.campusstay.security.Permission;
import vn.fpt.campusstay.security.Role;
import vn.fpt.campusstay.service.auth.UserDirectory;
import vn.fpt.campusstay.service.inventory.FurnitureSupply;

/**
 * The supply step of a furniture request (spec 2026-12-07 §3): the Staff member in charge asks for a replacement
 * (Requested), a Manager sends one from a store or an empty Room (Delivered), the Staff member receives it (Received)
 * and then finishes the request.
 */
@Service
public class MaintenanceSupply {

    /** A request waiting for a Manager's replacement, or for its Staff member to receive it. */
    public record Waiting(String id, String room, String item, String supplyStatus, String assignee) {
    }

    private final JdbcClient jdbc;
    private final RequestStore requests;
    private final CurrentUser currentUser;
    private final BlockScope blockScope;
    private final UserDirectory users;
    private final FurnitureSupply supply;
    private final ApplicationEventPublisher events;
    private final Clock clock;

    MaintenanceSupply(JdbcClient jdbc, RequestStore requests, CurrentUser currentUser, BlockScope blockScope,
            UserDirectory users, FurnitureSupply supply, ApplicationEventPublisher events, Clock clock) {
        this.jdbc = jdbc;
        this.requests = requests;
        this.currentUser = currentUser;
        this.blockScope = blockScope;
        this.users = users;
        this.supply = supply;
        this.events = events;
        this.clock = clock;
    }

    /** The Staff member in charge asks a Manager for a replacement item. */
    @Transactional
    public void request(String idOrCode, String reason) {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        RequestStore.Request r = load(idOrCode);
        String why = reason == null ? "" : reason.trim();
        if (why.isEmpty() || why.length() > 300) {
            throw FieldErrors.single("reason", "Say why a replacement is needed, under 300 characters.");
        }
        if (!r.status().equals("IN_PROGRESS") || r.furnitureItemId() == null || r.supplyStatus() != null) {
            throw ApiException.conflict("WRONG_STATUS", "A replacement is asked for a furniture request in progress, once.");
        }
        if (!Objects.equals(r.assigneeId(), user.userId())) {
            throw ApiException.forbidden("NOT_IN_CHARGE", "Only the person in charge asks for a replacement.");
        }
        setSupply(r.id(), "REQUESTED", null);
        requests.event(r.id(), user.userId(), user.role().name(), "Replacement requested", why, true, Instant.now(clock));
        events.publishEvent(new MaintenanceStaffNotice(users.managers(), "SUPPLY_REQUESTED", r.code(), r.title()));
    }

    /** A Manager's queue: requests waiting for a replacement or for it to be received. */
    @Transactional(readOnly = true)
    public List<Waiting> queue(String block) {
        requireManager();
        List<RequestStore.Request> rows = jdbc.sql("""
                SELECT * FROM mnt_request WHERE supply_status IN ('REQUESTED', 'DELIVERED') AND status = 'IN_PROGRESS'
                  AND building_id IN (:scope) ORDER BY reported_at, id
                """).param("scope", List.copyOf(blockScope.resolve(block).ids())).query(RequestStore::request).list();
        var names = users.displayNames(rows.stream().map(RequestStore.Request::assigneeId).filter(Objects::nonNull)
                .toList());
        return rows.stream().map(r -> new Waiting(r.code(), r.roomCode(), r.title(), r.supplyStatus(),
                names.get(r.assigneeId()))).toList();
    }

    @Transactional(readOnly = true)
    public List<FurnitureSupply.Candidate> candidates(String idOrCode) {
        requireManager();
        RequestStore.Request r = load(idOrCode, false);
        if (r.furnitureItemId() == null) {
            return List.of();
        }
        return supply.candidates(r.furnitureItemId());
    }

    /** A Manager sends an item: a planned move to the request's Room (or store). */
    @Transactional
    public void deliver(String idOrCode, Long itemId) {
        AuthenticatedUser user = requireManager();
        RequestStore.Request r = load(idOrCode);
        if (!"REQUESTED".equals(r.supplyStatus()) || !r.status().equals("IN_PROGRESS")) {
            throw ApiException.conflict("WRONG_STATUS", "This request is not waiting for a replacement.");
        }
        if (itemId == null) {
            throw FieldErrors.single("itemId", "Choose the item to send.");
        }
        supply.plan(itemId, r.furnitureItemId(), "Replacement for " + r.code());
        setSupply(r.id(), "DELIVERED", itemId);
        requests.event(r.id(), user.userId(), user.role().name(), "Replacement sent", null, true, Instant.now(clock));
        events.publishEvent(new MaintenanceStaffNotice(List.of(r.assigneeId()), "SUPPLY_DELIVERED", r.code(), r.title()));
    }

    /** The Staff member in charge received the replacement: it takes the old item's place. */
    @Transactional
    public void receive(String idOrCode) {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        RequestStore.Request r = load(idOrCode);
        if (!"DELIVERED".equals(r.supplyStatus()) || !r.status().equals("IN_PROGRESS")) {
            throw ApiException.conflict("WRONG_STATUS", "No replacement is on its way for this request.");
        }
        if (!Objects.equals(r.assigneeId(), user.userId())) {
            throw ApiException.forbidden("NOT_IN_CHARGE", "Only the person in charge receives the replacement.");
        }
        supply.receive(r.supplyItemId(), r.furnitureItemId(), "MISSING".equals(r.kind()), "Replaced by " + r.code());
        setSupply(r.id(), "RECEIVED", r.supplyItemId());
        requests.event(r.id(), user.userId(), user.role().name(), "Replacement received", null, false,
                Instant.now(clock));
    }

    /** A cancelled request gives its replacement back: the planned move is cancelled. */
    void release(RequestStore.Request r) {
        if ("RECEIVED".equals(r.supplyStatus())) {
            throw ApiException.conflict("SUPPLY_RECEIVED", "The replacement is already in place: finish the request.");
        }
        if ("DELIVERED".equals(r.supplyStatus()) && r.supplyItemId() != null) {
            supply.cancel(r.supplyItemId());
        }
        if (r.supplyStatus() != null) {
            setSupply(r.id(), null, null);
        }
    }

    private void setSupply(long requestId, String status, Long itemId) {
        jdbc.sql("""
                UPDATE mnt_request SET supply_status = :s, supply_item_id = :item, version = version + 1
                WHERE id = :id
                """).param("s", status).param("item", itemId).param("id", requestId).update();
    }

    private AuthenticatedUser requireManager() {
        AuthenticatedUser user = currentUser.require(Permission.PROCESS_MAINTENANCE);
        if (user.role() != Role.MANAGER && user.role() != Role.ADMIN) {
            throw ApiException.forbidden("MANAGER_ONLY", "Only a Manager sends replacements.");
        }
        return user;
    }

    private RequestStore.Request load(String idOrCode) {
        return load(idOrCode, true);
    }

    private RequestStore.Request load(String idOrCode, boolean lock) {
        RequestStore.Request r = requests.find(idOrCode, lock)
                .orElseThrow(() -> ApiException.notFound("This Maintenance Request does not exist."));
        if (!blockScope.resolve(null).ids().contains(r.buildingId())) {
            throw ApiException.forbidden("BLOCK_OUT_OF_SCOPE", "You do not have access to this Block.");
        }
        return r;
    }
}
