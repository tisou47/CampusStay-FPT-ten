package vn.fpt.campusstay.event;

import java.util.List;

/**
 * Staff or Managers hear about a Maintenance Request: {@code template} is {@code MAINTENANCE_ASSIGNED},
 * {@code SUPPLY_REQUESTED} or {@code SUPPLY_DELIVERED}.
 */
public record MaintenanceStaffNotice(List<Long> userIds, String template, String code, String title) {
}
