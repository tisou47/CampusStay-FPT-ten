**Public pages** (11 pages)

| # | Screen | Route | Page title | Feature | Fields | Transactions |
|---|---|---|---|---|---|---|
| 1 | Checkin Overview | `/check-in/inventories` |  | Assignment and residence | 0 | 0 |
| 2 | Checkin Overview | `/check-in/inventories/bulk` |  | Assignment and residence | 0 | 0 |
| 3 | Checkin Student Reports | `/check-in/inventories/:id` |  | Assignment and residence | 0 | 0 |
| 4 | Checkin Report Detail | `/check-in/inventories/:id/report/:n` |  | Assignment and residence | 0 | 0 |
| 5 | Checkin Compare | `/check-in/inventories/:id/compare` |  | Assignment and residence | 0 | 0 |
| 6 | Checkin Evidence | `/check-in/inventories/:id/evidence` |  | Assignment and residence | 0 | 0 |
| 7 | Sign In | `/signin` |  | Accounts | 1 | 0 |
| 8 | Forgot Password | `/forgot-password` |  | Accounts | 0 | 1 |
| 9 | Reset Password | `/reset-password` |  | Accounts | 0 | 1 |
| 10 | Reset Password | `/set-password` |  | Accounts | 0 | 1 |
| 11 | First Password | `/account/password` |  | Accounts | 0 | 1 |

**Student portal** (28 pages)

| # | Screen | Route | Page title | Feature | Fields | Transactions |
|---|---|---|---|---|---|---|
| 1 | Student Home | `/student` |  | Reports and dashboards | 0 | 0 |
| 2 | Apply Term | `/student/apply/term` |  | Applications | 0 | 0 |
| 3 | Apply Room | `/student/apply/room` |  | Assignment and residence | 0 | 0 |
| 4 | Apply Roommate | `/student/apply/roommate` |  | Applications | 8 | 1 |
| 5 | Apply Personal | `/student/apply/personal` |  | Applications | 2 | 0 |
| 6 | Apply Review | `/student/apply/review` |  | Applications | 1 | 1 |
| 7 | My Applications | `/student/applications` |  | Applications | 0 | 0 |
| 8 | Application Detail | `/student/applications/:id` |  | Applications | 1 | 2 |
| 9 | Round2 Choice | `/student/applications/:id/round2` |  | Assignment and residence | 2 | 1 |
| 10 | Roommate Invitation | `/student/roommate-invitation` |  | Applications | 2 | 1 |
| 11 | Round2 Offer | `/student/round-2-offer` |  | Assignment and residence | 1 | 1 |
| 12 | My Invoices | `/student/invoices` |  | Billing | 0 | 0 |
| 13 | Invoice Detail | `/student/invoices/:id` |  | Billing | 0 | 1 |
| 14 | Invoice Payment | `/student/invoices/:id/pay` |  | Billing | 2 | 2 |
| 15 | My Room | `/student/room` |  | Assignment and residence | 0 | 0 |
| 16 | Check In Inventory | `/student/room/inventory` |  | Assignment and residence | 8 | 6 |
| 17 | Check Out | `/student/room/check-out` |  | Assignment and residence | 2 | 1 |
| 18 | My Requests | `/student/requests` |  | Requests and Term transition | 1 | 3 |
| 19 | New Maintenance Request | `/student/requests/maintenance/new` |  | Requests and Term transition | 12 | 1 |
| 20 | New Room Change Request | `/student/requests/room-change/new` |  | Requests and Term transition | 9 | 1 |
| 21 | Swap Specific | `/student/requests/swap/new` |  | Requests and Term transition | 4 | 1 |
| 22 | Swap Invitation | `/student/requests/swap/invitations/:id` |  | Requests and Term transition | 0 | 1 |
| 23 | Notifications | `/student/notifications` |  | Notifications | 0 | 2 |
| 24 | Verification | `/student/verification` |  | Accounts | 14 | 1 |
| 25 | My Data | `/student/my-data` |  | Accounts | 1 | 3 |
| 26 | Registration Period | `/student/registration-periods/:termId` |  | Terms and settings | 0 | 0 |
| 27 | My Family Days | `/student/family-days` |  | Family Day | 0 | 0 |
| 28 | My Family Day | `/student/family-days/:id` |  | Family Day | 0 | 0 |

**Staff portal** (28 pages)

| # | Screen | Route | Page title | Feature | Fields | Transactions |
|---|---|---|---|---|---|---|
| 1 | Staff Dashboard | `/staff` |  | Reports and dashboards | 0 | 1 |
| 2 | My Schedule | `/staff/schedule` | My schedule | Accounts | 0 | 0 |
| 3 | Inventory | `/staff/inventory` |  | Inventory | 4 | 3 |
| 4 | Room Hub | `/staff/rooms/:code` |  | Inventory | 0 | 0 |
| 5 | Door Codes | `/staff/door-codes` | Door codes | Inventory | 3 | 6 |
| 6 | Furniture | `/staff/furniture` | Furniture | Inventory | 21 | 5 |
| 7 | Meter Readings | `/staff/meter-readings` | Meter readings | Billing | 9 | 5 |
| 8 | Maintenance Queue | `/staff/maintenance` | Maintenance | Maintenance and inspections | 0 | 1 |
| 9 | Maintenance Detail | `/staff/maintenance/:id` |  | Maintenance and inspections | 8 | 5 |
| 10 | Inspection Checklist | `/staff/inspections` | Inspections | Maintenance and inspections | 0 | 1 |
| 11 | Inspection Room Page | `/staff/inspections/:runId/rooms/:roomCode` |  | Maintenance and inspections | 7 | 2 |
| 12 | Room Change Queue | `/staff/room-changes` | Next-term room changes | Requests and Term transition | 3 | 3 |
| 13 | Swap Requests | `/staff/room-changes/swaps` | Next-term swaps | Requests and Term transition | 1 | 1 |
| 14 | Term Transition | `/staff/next-term` |  | Requests and Term transition | 1 | 0 |
| 15 | Term Transition | `/staff/next-term/:tab` |  | Requests and Term transition | 1 | 0 |
| 16 | Check In Desk | `/staff/check-in` | Check-in | Assignment and residence | 2 | 2 |
| 17 | Final Reports | `/staff/final-reports` |  | Reports and dashboards | 0 | 0 |
| 18 | Check Out Overview | `/staff/check-out` |  | Assignment and residence | 0 | 0 |
| 19 | Check Out Turnover | `/staff/check-out/turnover` |  | Assignment and residence | 0 | 0 |
| 20 | Check Out Student | `/staff/check-out/:id` |  | Assignment and residence | 0 | 0 |
| 21 | Students | `/staff/students` | Students | Accounts | 6 | 0 |
| 22 | Student Hub | `/staff/students/:id` |  | Accounts | 24 | 4 |
| 23 | Family Days | `/staff/family-days` | Family Days | Family Day | 1 | 1 |
| 24 | Family Day Detail | `/staff/family-days/:id` |  | Family Day | 3 | 5 |
| 25 | Visitor Desk | `/staff/family-days/:id/desk` |  | Family Day | 4 | 4 |
| 26 | Family Day Stats | `/staff/family-day-stats` | Family Day statistics | Family Day | 0 | 0 |
| 27 | Family Day Stats Detail | `/staff/family-day-stats/:id` |  | Family Day | 0 | 0 |
| 28 | Announcements | `/staff/announcements` | Announcements | Notifications | 14 | 2 |

**Manager portal** (45 pages)

| # | Screen | Route | Page title | Feature | Fields | Transactions |
|---|---|---|---|---|---|---|
| 1 | Manager Dashboard | `/manager` |  | Reports and dashboards | 0 | 0 |
| 2 | Application Queue | `/manager/applications` | Applications | Applications | 2 | 2 |
| 3 | Application Review | `/manager/applications/:id` |  | Applications | 0 | 2 |
| 4 | Assignment Runs | `/manager/assignment` | Assignment | Assignment and residence | 0 | 2 |
| 5 | Proposal Review | `/manager/assignment/:runId` |  | Assignment and residence | 3 | 3 |
| 6 | Payments | `/manager/payments` | Payments | Billing | 5 | 2 |
| 7 | Payment Claims | `/manager/payment-claims` | Payment confirmations | Billing | 6 | 3 |
| 8 | Terminations | `/manager/terminations` | Terminations | Assignment and residence | 7 | 2 |
| 9 | Family Days | `/manager/family-days` | Family Days | Family Day | 1 | 1 |
| 10 | Family Day Detail | `/manager/family-days/:id` |  | Family Day | 3 | 5 |
| 11 | Visitor Desk | `/manager/family-days/:id/desk` |  | Family Day | 4 | 4 |
| 12 | Family Day Stats | `/manager/family-day-stats` | Family Day statistics | Family Day | 0 | 0 |
| 13 | Family Day Stats Detail | `/manager/family-day-stats/:id` |  | Family Day | 0 | 0 |
| 14 | Room Change Queue | `/manager/room-changes` | Next-term room changes | Requests and Term transition | 3 | 3 |
| 15 | Swap Requests | `/manager/room-changes/swaps` | Next-term swaps | Requests and Term transition | 1 | 1 |
| 16 | Term Transition | `/manager/next-term` |  | Requests and Term transition | 1 | 0 |
| 17 | Term Transition | `/manager/next-term/:tab` |  | Requests and Term transition | 1 | 0 |
| 18 | Reconciliation | `/manager/reconciliation` | Reconciliation | Assignment and residence | 4 | 3 |
| 19 | Inventory | `/manager/inventory` |  | Inventory | 4 | 3 |
| 20 | Room Hub | `/manager/rooms/:code` |  | Inventory | 0 | 0 |
| 21 | Room Classes By Term | `/manager/room-classes` | Room tiers by term | Assignment and residence | 7 | 1 |
| 22 | Door Codes | `/manager/door-codes` | Door codes | Inventory | 3 | 6 |
| 23 | Furniture | `/manager/furniture` | Furniture | Inventory | 21 | 5 |
| 24 | Maintenance Queue | `/manager/maintenance` | Maintenance | Maintenance and inspections | 0 | 1 |
| 25 | Maintenance Detail | `/manager/maintenance/:id` |  | Maintenance and inspections | 8 | 5 |
| 26 | Inspection Schedule | `/manager/inspections` |  | Maintenance and inspections | 15 | 4 |
| 27 | Block Finance | `/manager/finance` |  | Billing | 6 | 5 |
| 28 | Block Staff | `/manager/staff` |  | Accounts | 7 | 3 |
| 29 | Routing Rules | `/manager/routing-rules` |  | Maintenance and inspections | 11 | 3 |
| 30 | Escalations | `/manager/escalations` |  | Maintenance and inspections | 2 | 1 |
| 31 | Block Reports | `/manager/reports` |  | Reports and dashboards | 0 | 1 |
| 32 | Occupancy Report | `/manager/reports/occupancy` | Occupancy report | Reports and dashboards | 0 | 1 |
| 33 | Financial Report | `/manager/reports/financial` | Financial report | Reports and dashboards | 0 | 1 |
| 34 | Block Settings | `/manager/block-settings` |  | Terms and settings | 3 | 1 |
| 35 | Students | `/manager/students` | Students | Accounts | 6 | 0 |
| 36 | Student Hub | `/manager/students/:id` |  | Accounts | 24 | 4 |
| 37 | Student Import | `/manager/student-import` | Import student list | Accounts | 2 | 3 |
| 38 | Erasure Requests | `/manager/erasure-requests` | Erasure requests | Requests and Term transition | 2 | 1 |
| 39 | Staff Accounts | `/manager/staff-accounts` | Staff accounts | Accounts | 10 | 2 |
| 40 | Staff Activity | `/manager/staff-activity` | Staff activity | Accounts | 6 | 0 |
| 41 | Staff Schedule | `/manager/staff-schedule` | Work schedule | Accounts | 2 | 7 |
| 42 | Term Requests | `/manager/term-requests` | Registration-period requests | Terms and settings | 23 | 5 |
| 43 | Term Dashboard | `/manager/terms` |  | Terms and settings | 0 | 0 |
| 44 | Term Dashboard | `/manager/terms/:id` |  | Terms and settings | 0 | 0 |
| 45 | Announcements | `/manager/announcements` | Announcements | Notifications | 14 | 2 |

**Admin portal** (24 pages)

| # | Screen | Route | Page title | Feature | Fields | Transactions |
|---|---|---|---|---|---|---|
| 1 | Admin Dashboard | `/admin` | System overview | Reports and dashboards | 0 | 0 |
| 2 | Terms | `/admin/terms` | Terms | Terms and settings | 0 | 0 |
| 3 | New Term | `/admin/terms/new` | New term | Terms and settings | 4 | 1 |
| 4 | Term Wizard | `/admin/terms/:id` |  | Terms and settings | 14 | 2 |
| 5 | Term Requests | `/admin/term-requests` | Registration-period requests | Terms and settings | 23 | 5 |
| 6 | Refunds Terminations | `/admin/refunds` |  | Billing | 6 | 0 |
| 7 | Announcements | `/admin/announcements` | Announcements | Notifications | 14 | 2 |
| 8 | Room Types | `/admin/room-types` | Room types | Assignment and residence | 10 | 1 |
| 9 | Room Classes | `/admin/room-classes` | Room tiers | Assignment and residence | 10 | 2 |
| 10 | Eligibility Rules | `/admin/eligibility` |  | Terms and settings | 4 | 0 |
| 11 | Matching Criteria | `/admin/matching` |  | Terms and settings | 2 | 1 |
| 12 | Inspection Checklists | `/admin/inspection-checklists` | Inspection checklists | Maintenance and inspections | 10 | 6 |
| 13 | Notification Templates | `/admin/notifications` | Notification Templates | Notifications | 8 | 2 |
| 14 | Send Email | `/admin/notifications/send` |  | Notifications | 18 | 1 |
| 15 | System Parameters | `/admin/system-parameters` |  | Terms and settings | 9 | 0 |
| 16 | Demo Data | `/admin/demo` | Demo data | Terms and settings | 0 | 0 |
| 17 | Buildings | `/admin/buildings` | Buildings | Inventory | 12 | 2 |
| 18 | Furniture Types | `/admin/furniture-types` | Furniture types | Inventory | 18 | 2 |
| 19 | Users Roles | `/admin/users` | Users and Roles | Accounts | 15 | 1 |
| 20 | Audit Log | `/admin/audit-log` | Audit log | Accounts | 4 | 1 |
| 21 | System Health | `/admin/system-health` | System health | Common | 0 | 0 |
| 22 | Students | `/admin/students` | Students | Accounts | 6 | 0 |
| 23 | Student Hub | `/admin/students/:id` |  | Accounts | 24 | 4 |
| 24 | Student Import | `/admin/student-import` | Import student list | Accounts | 2 | 3 |

**Student mobile app** (32 screens)

| # | Screen | File |
|---|---|---|
| 1 | Verification | `screens/account.dart` |
| 2 | Change Password | `screens/account.dart` |
| 3 | Account | `screens/account.dart` |
| 4 | Applications Page | `screens/activity.dart` |
| 5 | Requests Page | `screens/activity.dart` |
| 6 | Payments Page | `screens/activity.dart` |
| 7 | Application | `screens/applications.dart` |
| 8 | Roommate Invitation | `screens/applications.dart` |
| 9 | Round2 Offer | `screens/applications.dart` |
| 10 | Round2 Choice | `screens/applications.dart` |
| 11 | Apply | `screens/apply.dart` |
| 12 | Assistant | `screens/assistant.dart` |
| 13 | Check Out | `screens/checkout.dart` |
| 14 | Family Days | `screens/family_day.dart` |
| 15 | Family Day | `screens/family_day.dart` |
| 16 | Handover | `screens/handover.dart` |
| 17 | Home | `screens/home.dart` |
| 18 | Board | `screens/home.dart` |
| 19 | Notifications | `screens/notifications.dart` |
| 20 | Payments | `screens/payments.dart` |
| 21 | Invoice Detail | `screens/payments.dart` |
| 22 | Invoice | `screens/payments.dart` |
| 23 | My Data | `screens/privacy.dart` |
| 24 | Registration Period | `screens/registration.dart` |
| 25 | Maintenance | `screens/requests.dart` |
| 26 | New Maintenance | `screens/requests.dart` |
| 27 | New Room Change | `screens/requests.dart` |
| 28 | Swap | `screens/requests.dart` |
| 29 | Swap Invitation | `screens/requests.dart` |
| 30 | Room | `screens/room.dart` |
| 31 | Sign In | `screens/sign_in.dart` |
| 32 | Set Password | `screens/sign_in.dart` |
