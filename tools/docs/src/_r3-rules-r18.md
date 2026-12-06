The table below lists the deadline, money, Bed and operations rules added on 04/12/2026. Each rule names the setting an Administrator may change (if any) and the test cases that check it.

Table: Deadline, money, Bed and operations rules
| Rule | What the system does | Setting | Test cases |
|---|---|---|---|
| Fee deadline of a fee issued late | A next-Term fee is due at the later of its milestone and 72 hours after it is issued, also when it is issued after check-in opened. Managers are reminded when the issue date passed. | `renewal.fee_min_hours` | TC-REG-701 |
| Releasing a Bed | Only an Allocation nobody lives in is cancelled. A resident's Allocation ends only at check-out (by the student or at the desk) or at the Term transition. | — | TC-REG-700, TC-REG-702 |
| Overdue money waiting for confirmation | An overdue Invoice only claimed as paid is still a debt. A claim made before the deadline is not. After 3 rejected claims only a Manager records the payment. A claim waiting over 48 hours is escalated. | `payment.rejections_to_office`, `payment.claim_decide_hours` | TC-REG-703, TC-REG-704, TC-REG-705 |
| Money confirmed for a released Bed | The payment is recorded and a full refund is created. | — | TC-REG-706, TC-REG-707 |
| Applications without a Bed | When check-in starts, an Application still without a Bed closes and its Deposit is refunded in full. Managers are reminded 3 days before. | — | TC-REG-708 |
| Refund at check-out | The refund waits while a payment claim of the student waits. An unpaid damage Invoice is taken from it. The student may still leave. | — | TC-REG-711 |
| Late residents and the next Term | Who becomes a resident, or whose termination is cancelled, before filing closes receives a next-Term Bed when one is free. | — | TC-REG-709, TC-REG-710 |
| Running an assignment | A round is run only after its registration closed and once every Application of the round is settled (no Deposit, roommate or decision waiting); Round 2 runs only after Round 1 is published. | — | TC-ASG-730, TC-ASG-746, TC-ASG-731 |
| Family Day after leaving the Block | Leaving the Block cancels the student's future registrations and their passes. A guest already inside is not affected. | — | TC-OPS-700, TC-OPS-701 |
| Occupied Bed and separate payer | Nobody is checked in to a Bed somebody still lives in. The Manager who decides a refund may be forbidden to pay it. | `refund.separate_payer` | TC-REG-712 |
| Reasons and database refusals | A rejected Application always has a reason. A value the database refuses never becomes a server error. | — | TC-API-001 |
| Reopened Maintenance Request | Reopening starts a new deadline; from the third time it goes to a Manager. Only a student who still lives in the Room may reopen. The student may withdraw a request nobody started. | — | TC-OPS-704, TC-OPS-709 |
| Rooms left out of an inspection | They become a follow-up run due in 3 days. | — | TC-OPS-705 |
| Guests past their time slot | The student is reminded after 15 minutes, Managers are told after 30. | `family_day.overdue_remind_minutes` | TC-OPS-702 |
| Transfers nobody claimed, or of another amount | A Manager records them. The excess is refunded; a smaller amount is refunded or waits for the rest; a transfer for a void Invoice is refunded in full. | — | TC-REG-713 |
| Family Day time slots and names | A slot stays in one day within the opening hours. A name has only letters, spaces, apostrophes and hyphens. | `family_day.open_hour`, `family_day.close_hour` | TC-OPS-703 |
| Order of a Term's milestones | Registration closes, results, room-fee deadline, first and last check-in day follow in this order; check-out ends at most 14 days after the Term. | — | TC-CFG-040 |
| Meter readings | A reading lower than the last one, or beyond what one Room can use since then, is refused before it is billed. | `utility.max_kwh_per_day`, `utility.max_m3_per_day` | TC-BIL-620 |

The table below lists the rules added from 04/12 to 07/12/2026: the two assignment rounds, the simplified Term transition (ADR-34), the student's own check-out, damage attribution, debts and the free Utility allowance (ADR-30).

<!-- Code: RoundPublication, ApplicationService.toRound2, RenewalService, RoomChangeService, SwapService, MyCheckOut, CheckOutVerificationService.mover, CheckOutCharges, NextTermFeeService, UtilitySplit, LateCheckInService.latestDay -->
Table: Rules of the two rounds, the Term transition and check-out
| Rule | What the system does | Setting | Test cases |
|---|---|---|---|
| Two assignment rounds | Approving a Block holds its Beds; publishing the round makes them Allocations with Balance Invoices. A round is published once. After Round 1 the students without a Bed are Not placed and choose Round 2 or a refund of the whole Deposit; those who have not chosen when Round 2 closes are cancelled. After Round 2 the students left are cancelled and their Deposit refunded. | — | TC-ASG-737, TC-ASG-741, TC-APP-035, TC-APP-037, TC-APP-042, TC-ASG-740 |
| Keeping the Bed (ADR-34) | At M2 every resident keeps their Bed for the next Term; there is no extension and no early end of stay. Every Term uses every Room. Leaving at the end of the Term is the only way to leave. | — | TC-ASG-038, TC-REQ-019 |
| One room change or swap | A student files one room change or one swap per Term, from M2 to M3, never both live together. A room change may be edited or cancelled before M3 (a cancelled one counts). A swap is a direct invitation; there is no swap board. | — | TC-REQ-524, TC-REQ-525, TC-REQ-526 |
| The student's own check-out | A leaver checks out in the app: meter photos, the furniture and a declaration. The settlement is computed at once; a refund is paid only after the check-in end, and Staff may flag the report for a check before then. | — | TC-ASG-750, TC-BIL-637, TC-BIL-641 |
| Movers | A student whose next-Term Bed is in another Room checks out of the old Room like a leaver, but the settlement is damage only: the Utility Deposit carries over and both Rooms are billed by time. A mover who does not check out leaves the old Room at the deadline. | — | TC-ASG-771, TC-ASG-773 |
| Damage found at check-in | Damage a verified check-in report finds, worse than the Room's last record, is charged to everyone who lived in the Room since that record (a shared item split among them, a personal item to the occupants of that Bed). | — | TC-ASG-781 |
| Next-Term debtors | A resident with an overdue Invoice is listed as a debtor. A Manager reminds them; after the pay-by date a Manager may end their next-Term stay, but not while a payment claim of theirs waits. | — | TC-ASG-787, TC-ASG-788, TC-ASG-789, TC-ASG-792 |
| Free Utility allowance (ADR-30) | Each resident gets free electricity and water per month, prorated by the time lived in the Room and netted apart; only the rest is priced. The check-out settlement applies it to the days since the last reading. | Admin › Utility: free kWh and m³ per person | TC-BIL-610, TC-BIL-615, TC-BIL-616 |
| Late check-in | The last day of a late check-in is set by the rule: the Term's check-in end plus the allowed days; a request after it is refused. | `late_check_in.max_days` | TC-ASG-790 |
