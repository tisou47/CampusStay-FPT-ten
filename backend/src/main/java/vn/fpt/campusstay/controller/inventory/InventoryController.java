package vn.fpt.campusstay.controller.inventory;


import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import vn.fpt.campusstay.service.inventory.InventoryService;
import vn.fpt.campusstay.service.inventory.RoomDetailService;
import vn.fpt.campusstay.service.inventory.RoomThingsService;

/** Staff and Manager › Inventory (Block-scoped). */
@RestController
@RequestMapping("/inventory")
class InventoryController {

    record OutOfServiceRequest(
            @NotBlank(message = "Choose a reason.") @Size(max = 150) String reason,
            @Size(max = 500, message = "Keep the note under 500 characters.") String note) {
    }

    private final InventoryService inventory;

    private final RoomDetailService details;

    private final RoomThingsService things;

    InventoryController(InventoryService inventory, RoomDetailService details, RoomThingsService things) {
        this.things = things;
        this.inventory = inventory;
        this.details = details;
    }

    /** Rooms of the caller's Blocks with a furniture item or fixture that needs repair or is missing. */
    @GetMapping("/needs-repair")
    java.util.List<RoomThingsService.NeedsRepairRoom> needsRepair(@RequestParam(required = false) String block) {
        return things.needsRepair(block);
    }

    /** A Room's furniture items and fixtures with their conditions, open requests and log. */
    @GetMapping("/rooms/{code}/things")
    RoomThingsService.RoomThingsPage roomThings(@PathVariable String code) {
        return things.room(code);
    }

    @GetMapping("/structure")
    InventoryService.Structure structure(@RequestParam(required = false) String block) {
        return inventory.structure(block);
    }

    @GetMapping("/rooms")
    InventoryService.FloorView rooms(@RequestParam(required = false) Long termId,
            @RequestParam(required = false) String block, @RequestParam int floor) {
        return inventory.floor(termId, block, floor);
    }

    @GetMapping("/floors")
    InventoryService.BlockView floors(@RequestParam(required = false) Long termId, @RequestParam String block) {
        return inventory.floors(termId, block);
    }

    @GetMapping("/rooms/{code}")
    InventoryService.RoomRef room(@PathVariable String code) {
        return inventory.room(code);
    }

    @GetMapping("/rooms/{code}/details")
    RoomDetailService.RoomDetails details(@PathVariable String code, @RequestParam(required = false) Long termId) {
        return details.details(code, termId);
    }

    @GetMapping("/rooms/{code}/hub")
    RoomDetailService.RoomHub hub(@PathVariable String code, @RequestParam(required = false) Long termId) {
        return details.hub(code, termId);
    }

    @PostMapping("/rooms/{code}/out-of-service")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void outOfService(@PathVariable String code, @Valid @RequestBody OutOfServiceRequest body) {
        inventory.setOutOfService(code, body.reason(), body.note());
    }

    @PostMapping("/rooms/{code}/back-in-service")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void backInService(@PathVariable String code) {
        inventory.backInService(code);
    }
}
