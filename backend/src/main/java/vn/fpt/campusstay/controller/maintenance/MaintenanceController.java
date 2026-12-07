package vn.fpt.campusstay.controller.maintenance;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.util.List;
import java.util.Map;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Size;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

import vn.fpt.campusstay.security.CurrentUser;
import vn.fpt.campusstay.service.maintenance.MaintenanceActions;
import vn.fpt.campusstay.service.maintenance.MaintenanceDeskService;
import vn.fpt.campusstay.service.maintenance.MaintenanceService;
import vn.fpt.campusstay.service.maintenance.MaintenanceSupply;
import vn.fpt.campusstay.service.inventory.FurnitureSupply;
import vn.fpt.campusstay.dto.PageQuery;

/**
 * Maintenance Requests. Students report and follow their own; Staff and
 * Managers work the queue of their Blocks. Requests are addressed by code
 * ({@code MR-000321}).
 */
@RestController
class MaintenanceController {

    record AssignRequest(Long staffId) {
    }

    record DoneRequest(String cause, String note) {
    }

    record CancelRequest(String reason) {
    }

    record SupplyRequest(String reason) {
    }

    record DeliverRequest(Long itemId) {
    }

    record UpdateRequest(@Size(max = 2000, message = "Keep the update under 2,000 characters.") String message,
            Boolean internal) {
    }

    private final MaintenanceService maintenance;
    private final MaintenanceDeskService desk;
    private final MaintenanceActions actions;
    private final MaintenanceSupply supply;
    private final CurrentUser currentUser;

    MaintenanceController(MaintenanceService maintenance, MaintenanceDeskService desk, MaintenanceActions actions,
            MaintenanceSupply supply, CurrentUser currentUser) {
        this.actions = actions;
        this.supply = supply;
        this.maintenance = maintenance;
        this.desk = desk;
        this.currentUser = currentUser;
    }

    @GetMapping("/maintenance-requests/options")
    MaintenanceService.Options options(@RequestParam(name = "for", required = false) String forWhom) {
        return maintenance.options(forWhom);
    }

    /** A student reports something of their Room; Staff open a request (or a draft) for an empty Room or a store. */
    @PostMapping(path = "/maintenance-requests", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    MaintenanceActions.Created report(@RequestParam(required = false) String targetKind,
            @RequestParam(required = false) String targetId, @RequestParam(required = false) String kind,
            @RequestParam(required = false) String description, @RequestParam(required = false) String urgency,
            @RequestParam(required = false) String draft, @RequestParam(required = false) String handoverId,
            @RequestParam(required = false) String staffMayEnter,
            @RequestPart(name = "photos", required = false) List<MultipartFile> photos) {
        return actions.create(new MaintenanceActions.CreateCommand(targetKind, targetId, kind, description, urgency,
                draft, handoverId, staffMayEnter, photos == null ? List.of() : photos.stream()
                        .map(p -> new MaintenanceService.Photo(p.getOriginalFilename(), bytes(p))).toList()));
    }

    @GetMapping("/maintenance-requests/awaiting-confirmation")
    List<MaintenanceActions.Awaiting> awaiting(@RequestParam(required = false) String block) {
        return actions.awaitingConfirmation(block);
    }

    @GetMapping("/maintenance-requests/supply")
    List<MaintenanceSupply.Waiting> supplyQueue(@RequestParam(required = false) String block) {
        return supply.queue(block);
    }

    @GetMapping("/maintenance-requests/{id}/supply/candidates")
    List<FurnitureSupply.Candidate> candidates(@PathVariable String id) {
        return supply.candidates(id);
    }

    @PostMapping("/maintenance-requests/{id}/supply/request")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void requestSupply(@PathVariable String id, @RequestBody SupplyRequest body) {
        supply.request(id, body.reason());
    }

    @PostMapping("/maintenance-requests/{id}/supply/deliver")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void deliver(@PathVariable String id, @RequestBody DeliverRequest body) {
        supply.deliver(id, body.itemId());
    }

    @PostMapping("/maintenance-requests/{id}/supply/receive")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void receive(@PathVariable String id) {
        supply.receive(id);
    }

    @GetMapping("/maintenance-requests")
    MaintenanceDeskService.QueuePage queue(@RequestParam(required = false) Long termId,
            @RequestParam(required = false) String block, @RequestParam(required = false) String q,
            @RequestParam(required = false) String status, @RequestParam(required = false) String priority,
            @RequestParam(required = false) String category, @RequestParam(required = false) String assigneeId,
            @RequestParam(required = false) Integer page, @RequestParam(required = false) Integer pageSize) {
        return desk.queue(new MaintenanceDeskService.Filter(termId, block, q, status, priority, category, assigneeId),
                PageQuery.of(page, pageSize));
    }

    /** Student: their own request (public updates only). Staff and Managers: the full view. */
    @GetMapping("/maintenance-requests/{id}")
    Object detail(@PathVariable String id) {
        return currentUser.get().role().isBackOffice() ? desk.detail(id) : maintenance.studentView(id);
    }

    /** Fields left out stay as they are; {@code "assigneeId": null} unassigns. */
    @PatchMapping("/maintenance-requests/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void update(@PathVariable String id, @RequestBody Map<String, Object> body) {
        desk.update(id, body);
    }

    @PostMapping("/maintenance-requests/{id}/updates")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void addUpdate(@PathVariable String id, @Valid @RequestBody UpdateRequest body) {
        desk.addUpdate(id, body.message(), Boolean.TRUE.equals(body.internal()));
    }

    @PostMapping("/maintenance-requests/{id}/submit")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void submit(@PathVariable String id) {
        actions.submitDraft(id);
    }

    @PostMapping("/maintenance-requests/{id}/take")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void take(@PathVariable String id) {
        actions.take(id);
    }

    @PostMapping("/maintenance-requests/{id}/assign")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void assign(@PathVariable String id, @RequestBody AssignRequest body) {
        actions.assign(id, body.staffId());
    }

    @PostMapping("/maintenance-requests/{id}/done")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void done(@PathVariable String id, @RequestBody DoneRequest body) {
        actions.done(id, body.cause(), body.note());
    }

    @PostMapping("/maintenance-requests/{id}/confirm")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void confirm(@PathVariable String id) {
        actions.confirm(id);
    }

    @PostMapping("/maintenance-requests/{id}/close")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void close(@PathVariable String id) {
        actions.close(id);
    }

    @PostMapping("/maintenance-requests/{id}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void cancel(@PathVariable String id, @RequestBody CancelRequest body) {
        actions.cancel(id, body.reason());
    }

    private static byte[] bytes(MultipartFile file) {
        try {
            return file.getBytes();
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }
}
