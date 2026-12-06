**Refund rules** (setting table cfg_refund_rule: the percentage of the money paid that is refunded, and who approves)

| Trigger | Rule | Refund | Approver |
|---|---|---|---|
| CANCEL_BEFORE_RESULTS | Application cancelled before results are published | 100 % | SYSTEM |
| CANCEL_BY_STUDENT | Application cancelled by the student while registration is open | 0 % | SYSTEM |
| CANCEL_AFTER_RESULTS | Application cancelled after results, before Check-in | 50 % | MANAGER |
| EARLY_CHECK_OUT | Check-out before the end of the Term (unused days) | 30 % | MANAGER |
| UTILITY_DEPOSIT | Utility Deposit at Check-out, minus unpaid Utility and damage | 100 % | STAFF |
| BALANCE_NOT_PAID | Balance not paid by its deadline (the Deposit is kept) | 0 % | SYSTEM |
| NOT_ENROLLED | Stay ended because the student is no longer enrolled (unused room fee) | 30 % | MANAGER |
| TERMINATION | Stay terminated for Utility debt or by a Manager (unused room fee) | 0 % | SYSTEM |
| APPLICATION_REJECTED | Application not approved by the dormitory office (the whole Deposit) | 100 % | SYSTEM |

**Settings** (cfg_parameter, 78 values the Administrator changes; the value shown is the base value)

| Setting | Section | Meaning | Type | Base value |
|---|---|---|---|---|
| `application.roommate_check_attempts` | Applications | Roommate code checks per Term | INT | 5 |
| `round2.max_options` | Assignment | Beds offered in one Round-2 offer, at most | INT | 3 |
| `round2.offer_hours` | Assignment | Round-2 offer valid for (hours) | INT | 48 |
| `audit.retention_months` | Audit | Audit Log retention (months) | INT | 24 |
| `block.quiet_from_latest` | Blocks | Quiet hours start by (latest) | CHOICE | 23:30 |
| `block.visit_from_earliest` | Blocks | Visitors may come from (earliest) | CHOICE | 07:00 |
| `block.visit_until_latest` | Blocks | Visitors must leave by (latest) | CHOICE | 22:00 |
| `assignment.publish_warn_hours` | Deadlines and reminders | Warn Managers about unpublished round results before the deadline (hours) | INT | 48 |
| `debt.mark_days` | Deadlines and reminders | Managers see debtors from this many days before that date | INT | 14 |
| `debt.pay_by_months` | Deadlines and reminders | Debts are paid by the next-Term fee deadline minus (months) | INT | 1 |
| `family_day.adult_age` | Deadlines and reminders | Age from which a Family Day guest counts as an adult | INT | 18 |
| `family_day.close_hour` | Deadlines and reminders | Latest hour of a Family Day time slot | INT | 22 |
| `family_day.early_minutes` | Deadlines and reminders | Minutes before a Family Day time slot when guests may be checked in | INT | 15 |
| `family_day.open_hour` | Deadlines and reminders | Earliest hour of a Family Day time slot | INT | 6 |
| `family_day.overdue_remind_minutes` | Deadlines and reminders | Minutes after a Family Day time slot when students are reminded of guests still inside | INT | 15 |
| `payment.claim_decide_hours` | Deadlines and reminders | Payment claims are overdue for Managers after (hours) | INT | 48 |
| `payment.rejected_claim_min_hours` | Deadlines and reminders | Time left after a rejected payment claim, at least (hours) | INT | 12 |
| `payment.rejections_to_cancel` | Deadlines and reminders | Rejected claims that cancel the Invoice | INT | 2 |
| `payment.rejections_to_office` | Deadlines and reminders | Rejected claims after which only a Manager records the payment (Utility, damage, room change) | INT | 3 |
| `payment.reminder_first_days` | Deadlines and reminders | First payment reminder (days before the deadline) | INT | 3 |
| `payment.reminder_second_days` | Deadlines and reminders | Second payment reminder (days before the deadline) | INT | 1 |
| `renewal.fee_min_hours` | Deadlines and reminders | Time to pay a Balance or next-Term fee issued late, at least (hours) | INT | 72 |
| `round2.reminder_first_days` | Deadlines and reminders | First reminder to Not-placed students (days before Round 2 registration closes) | INT | 3 |
| `round2.reminder_second_days` | Deadlines and reminders | Second reminder to Not-placed students (days before Round 2 registration closes) | INT | 1 |
| `utility.close_before_month_end` | Deadlines and reminders | Allow closing a meter period before its month ends | BOOL | false |
| `utility.close_days` | Deadlines and reminders | Days after a month ends to close its meter period | INT | 3 |
| `inventory.max_floor` | Inventory | Highest Floor for bulk Room generation | INT | 10 |
| `maintenance.auto_close_days` | Maintenance | Close resolved requests after (days) | INT | 7 |
| `maintenance.sla_target_percent` | Maintenance | SLA target (%) | INT | 90 |
| `payment.bank_simulator` | Payments | Bank simulator (SePay): a reported transfer is paid at once | BOOL | false |
| `payment.qr_minutes` | Payments | VietQR code valid for (minutes) | INT | 15 |
| `pricing.rounding_vnd` | Pricing | Round term prices to (VND) | INT | 1000 |
| `privacy.bank_account_retention_days` | Privacy | Keep refund bank accounts for (days) | INT | 90 |
| `privacy.notice_version` | Privacy | Privacy notice version | TEXT | 2026-11 |
| `late_check_in.max_days` | Refunds, penalties and terminations | Longest late check-in after the check-in end (days) | INT | 14 |
| `refund.separate_payer` | Refunds, penalties and terminations | The Manager who decides a refund may not record its transfer | BOOL | false |
| `termination.days_after_final_warning` | Refunds, penalties and terminations | Days between the final warning and the termination | INT | 3 |
| `termination.debt_reaches_deposit` | Refunds, penalties and terminations | End a stay when the Utility debt reaches the Utility Deposit | BOOL | true |
| `termination.move_out_days` | Refunds, penalties and terminations | Days to move out after a termination notice | INT | 3 |
| `termination.overdue_months` | Refunds, penalties and terminations | Overdue Utility months that end a stay | INT | 2 |
| `sla.normal_max_hours` | Requests | Longest escalation timer for normal requests (hours) | INT | 72 |
| `sla.room_change_max_hours` | Requests | Longest decision time for Room-Change Requests (hours) | INT | 96 |
| `sla.unassigned_max_hours` | Requests | Escalate a Maintenance Request still unassigned after (hours) | INT | 1 |
| `sla.urgent_max_hours` | Requests | Longest escalation timer for urgent requests (hours) | INT | 8 |
| `checkout.damage_due_days` | Room handover | Days to pay a furniture damage charge from a check-out | INT | 7 |
| `checkout.flag_days` | Room handover | Days Staff may flag the check-out of an ended stay (its refund is paid after) | INT | 7 |
| `checkout.photos_required` | Room handover | Photos are required for a declared item and the meter readings at check-out | BOOL | true |
| `checkout.verify_limit_days` | Room handover | Days Staff have to verify a flagged check-out report (after them the report stands) | INT | 30 |
| `handover.acknowledge_hours` | Room handover | Hours a student has to acknowledge damage to a shared item | INT | 48 |
| `handover.electricity_below_tolerance` | Room handover | Electricity reading lower than the Room's record still accepted (kWh) | DECIMAL | 0.5 |
| `handover.electricity_max_above` | Room handover | Electricity above the accepted use refused as a typo, beyond (kWh) | DECIMAL | 200 |
| `handover.electricity_per_person_hour` | Room handover | Electricity use accepted per resident and hour (kWh) | DECIMAL | 0.25 |
| `handover.electricity_tolerance` | Room handover | Electricity difference always accepted (kWh) | DECIMAL | 2 |
| `handover.major_mismatches` | Room handover | Items that differ from the record before the inventory needs a visit | INT | 3 |
| `handover.max_photos` | Room handover | Photos per item or meter, at most | INT | 3 |
| `handover.photos_required` | Room handover | Photos are required for Damaged and Missing items and the meters | BOOL | false |
| `handover.remind_hours` | Room handover | First check-in inventory reminder (hours before the deadline) | INT | 24 |
| `handover.remind_last_hours` | Room handover | Last check-in inventory reminder (hours before the deadline) | INT | 4 |
| `handover.required` | Room handover | New residents file a check-in inventory before they receive the door code | BOOL | true |
| `handover.submit_hours` | Room handover | Hours to file the check-in inventory after receiving the door code | INT | 48 |
| `handover.visit_from_hour` | Room handover | Room visits start at (hour, 1–24) | INT | 8 |
| `handover.visit_to_hour` | Room handover | Room visits end at (hour, 1–24) | INT | 17 |
| `handover.visit_within_days` | Room handover | A Room visit is set within (days) | INT | 3 |
| `handover.water_below_tolerance` | Room handover | Water reading lower than the Room's record still accepted (m³) | DECIMAL | 0.05 |
| `handover.water_max_above` | Room handover | Water above the accepted use refused as a typo, beyond (m³) | DECIMAL | 20 |
| `handover.water_per_person_hour` | Room handover | Water use accepted per resident and hour (m³) | DECIMAL | 0.01 |
| `handover.water_tolerance` | Room handover | Water difference always accepted (m³) | DECIMAL | 0.2 |
| `utility.max_kwh_per_day` | Room handover | Electricity one Room can use per day (kWh) | DECIMAL | 100 |
| `utility.max_m3_per_day` | Room handover | Water one Room can use per day (m³) | DECIMAL | 10 |
| `workload.duty_idle_minutes` | Staff | Minutes without using the app before a staff member goes off duty | INT | 30 |
| `workload.max_open_per_staff` | Staff | Open items a staff member may hold before they show as overloaded | INT | 8 |
| `workload.schedule_reminder_day` | Staff | Day Managers are reminded to send next week's schedule | CHOICE | 7 |
| `workload.schedule_reminder_hour` | Staff | Hour Managers are reminded to send next week's schedule | CHOICE | 9 |
| `student.emergency_contacts_max` | Stay | Emergency contacts a student may keep | INT | 3 |
| `stay.escalate_before_hours` | Stay and renewal | Alert Managers about undecided requests before the decision deadline (hours) | INT | 48 |
| `stay.reserved_new_percent` | Stay and renewal | Share of Beds kept for new students in new Terms (%) | INT | 0 |
| `upload.max_photo_mb` | Uploads | Max photo size (MB) | INT | 5 |
| `upload.max_photos` | Uploads | Max photos per Maintenance Request | INT | 5 |
