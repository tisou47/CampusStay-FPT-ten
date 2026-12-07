-- =====================================================================
-- Demo data — Maintenance (MNT): S28's urgent request (air conditioner,
-- named on the request) is in progress an hour from its SLA deadline,
-- S29's (the bathroom ceiling lights, a fixture) is a day overdue and
-- not taken; a Staff draft waits on a washbasin, a fixed request waits
-- for its student's confirmation for four days, and a replacement air
-- conditioner is on its way from the Block A store. Residents of every
-- Block reported and completed requests during Term N, and a few are open.
-- =====================================================================

INSERT INTO mnt_request (code, term_id, room_id, bed_id, building_id, room_code, reporter_id, source, title, description,
                         category, location, urgency, priority, staff_may_enter, status, assignee_id, sla_due_at,
                         reported_at, furniture_item_id, room_fixture_id, prev_condition)
SELECT 'MR-DEMO-S' || v.n, t.n_id, d.room_id, d.bed_id, d.building_id, d.room_code, d.student_id, 'STUDENT', v.title,
       v.description, v.category, v.location, v.urgency, CASE v.urgency WHEN 'URGENT' THEN 'HIGH' ELSE 'MEDIUM' END,
       TRUE, v.status, (SELECT id FROM demo_staff WHERE account = v.assignee), t.now + v.due, t.now - v.ago,
       CASE WHEN v.thing = 'AC' THEN (SELECT i.id FROM inv_furniture_item i JOIN inv_furniture_type ft
                                        ON ft.id = i.furniture_type_id
                                      WHERE i.room_id = d.room_id AND ft.code = 'AC' ORDER BY i.asset_code LIMIT 1) END,
       CASE WHEN v.thing <> 'AC' THEN (SELECT f.id FROM inv_room_fixture f WHERE f.room_id = d.room_id AND f.kind = v.thing) END,
       CASE WHEN v.thing = 'AC' THEN 'USABLE' ELSE 'OK' END
FROM (VALUES (1, 'S28', 'Air conditioner leaks water onto the desk',
              'Water drips from the indoor unit since last night; we put a bucket under it.', 'AIR_CONDITIONING',
              'ROOM', 'URGENT', 'IN_PROGRESS', 'staffa02', interval '7 hours', interval '1 hour', 'AC'),
             (2, 'S29', 'Bathroom light flickers and goes off',
              'The light over the mirror flickers for a few minutes and then goes off.', 'ELECTRICAL', 'BATHROOM',
              'NORMAL', 'SUBMITTED', NULL, interval '4 days', interval '-1 day', 'CEILING_LIGHTS')) v
     (n, scenario, title, description, category, location, urgency, status, assignee, ago, due, thing)
JOIN demo_res d ON d.scenario = v.scenario CROSS JOIN demo_t t;

-- History of Term N in every Block (completed), and six still open: the first fixed four days ago and waiting for
-- its student's confirmation (Managers see it after maintenance.confirm_wait_days), five in progress.
INSERT INTO mnt_request (code, term_id, room_id, bed_id, building_id, room_code, reporter_id, source, title, description,
                         category, location, urgency, priority, staff_may_enter, status, assignee_id, sla_due_at,
                         reported_at, resolved_at, completed_at, confirm_by, confirmed_fixed)
SELECT 'MR-DEMO-H' || x.n, t.n_id, x.room_id, x.bed_id, x.building_id, x.room_code, x.student_id, 'STUDENT', p.title,
       p.description, p.category, p.location, 'NORMAL', 'MEDIUM', TRUE,
       CASE WHEN x.n = 1 THEN 'AWAITING_CONFIRMATION' WHEN x.n <= 6 THEN 'IN_PROGRESS' ELSE 'COMPLETED' END,
       (SELECT id FROM demo_staff WHERE account = 'staff' || lower(x.block) || '02'),
       x.reported + interval '72 hours', x.reported,
       CASE WHEN x.n = 1 THEN t.now - interval '4 days' WHEN x.n > 6 THEN x.reported + interval '1 day' END,
       CASE WHEN x.n > 6 THEN x.reported + interval '2 days' END,
       CASE WHEN x.n = 1 THEN x.student_id END,
       CASE WHEN x.n > 6 THEN TRUE END
FROM (SELECT d.*, row_number() OVER (ORDER BY d.h, d.student_id) AS n,
             CASE WHEN row_number() OVER (ORDER BY d.h, d.student_id) = 1 THEN t.now - interval '5 days'
                  WHEN row_number() OVER (ORDER BY d.h, d.student_id) <= 6
                  THEN t.now - interval '1 hour' * (5 + d.h % 40)
                  ELSE least(t.n_start + interval '1 day' * (3 + d.h % 90), t.now - interval '3 days') END AS reported
      FROM demo_res d CROSS JOIN demo_t t WHERE d.scenario IS NULL AND d.h % 37 = 0) x
CROSS JOIN demo_t t
JOIN (VALUES (0, 'Desk lamp does not turn on', 'The lamp on the desk of Bed A stopped working.', 'ELECTRICAL', 'ROOM'),
             (1, 'Shower drains slowly', 'Water stays in the shower for a long time.', 'PLUMBING', 'BATHROOM'),
             (2, 'Wardrobe door hinge broken', 'The left door of the wardrobe hangs loose.', 'FURNITURE', 'ROOM'),
             (3, 'Wi-Fi drops every evening', 'The connection drops between 20:00 and 23:00.', 'INTERNET', 'ROOM'),
             (4, 'Air conditioner is noisy', 'The unit makes a loud rattling noise at night.', 'AIR_CONDITIONING', 'ROOM'),
             (5, 'Balcony door does not lock', 'The lock of the balcony door does not catch.', 'OTHER', 'BALCONY'))
     p (k, title, description, category, location) ON p.k = x.n % 6
LIMIT 40;

-- A Staff draft on the washbasin of A-902 (not sent yet), and an air conditioner of Block A that needed replacing:
-- the Manager sent one from the Block A store yesterday, Staff have not received it yet.
INSERT INTO mnt_request (code, term_id, room_id, building_id, room_code, reporter_id, source, title, description,
                         category, location, urgency, priority, staff_may_enter, status, assignee_id, sla_due_at,
                         reported_at, furniture_item_id, room_fixture_id, prev_condition, supply_status, supply_item_id)
SELECT 'MR-DEMO-' || v.tag, t.n_id, r.id, r.building_id, r.code, st.id, 'STAFF', v.title, v.description, v.category,
       v.location, 'NORMAL', 'MEDIUM', TRUE, v.status, CASE WHEN v.status = 'IN_PROGRESS' THEN st.id END,
       t.now + interval '2 days', t.now - v.ago,
       CASE WHEN v.tag = 'SUP' THEN ac.id END,
       CASE WHEN v.tag = 'DRAFT' THEN (SELECT f.id FROM inv_room_fixture f WHERE f.room_id = r.id AND f.kind = 'WASHBASIN') END,
       CASE WHEN v.tag = 'SUP' THEN 'USABLE' ELSE 'OK' END,
       CASE WHEN v.tag = 'SUP' THEN 'DELIVERED' END,
       CASE WHEN v.tag = 'SUP' THEN (SELECT s.id FROM inv_furniture_item s JOIN inv_furniture_type ft
                                       ON ft.id = s.furniture_type_id AND ft.code = 'AC'
                                     WHERE s.store_building_id = r.building_id AND s.status = 'ACTIVE'
                                     ORDER BY s.asset_code LIMIT 1) END
FROM (VALUES ('DRAFT', 'Washbasin tap leaks', 'The tap of the washbasin drips when closed.', 'PLUMBING', 'BATHROOM',
              'DRAFT', 'staffa01', interval '2 hours'),
             ('SUP', 'Air conditioner does not cool', 'The compressor does not start; the unit needs replacing.',
              'AIR_CONDITIONING', 'ROOM', 'IN_PROGRESS', 'staffa02', interval '2 days')) v
     (tag, title, description, category, location, status, staff, ago)
CROSS JOIN demo_t t
JOIN demo_staff st ON st.account = v.staff
CROSS JOIN LATERAL (
    SELECT i.id, i.room_id FROM inv_furniture_item i JOIN inv_furniture_type ft ON ft.id = i.furniture_type_id
    JOIN inv_room ro ON ro.id = i.room_id JOIN inv_building b ON b.id = ro.building_id AND b.code = 'A'
    WHERE ft.code = 'AC' AND i.status = 'ACTIVE'
      AND i.room_id NOT IN (SELECT room_id FROM demo_res WHERE scenario = 'S28')
    ORDER BY i.asset_code LIMIT 1) ac
JOIN inv_room r ON r.id = CASE WHEN v.tag = 'SUP' THEN ac.room_id ELSE (SELECT id FROM inv_room WHERE code = 'A-902') END;

INSERT INTO inv_furniture_move (item_id, from_store_building_id, to_room_id, reason, status, created_by, created_at)
SELECT m.supply_item_id, m.building_id, m.room_id, 'Replacement for ' || m.code, 'PLANNED',
       (SELECT id FROM demo_staff WHERE account = 'manager01'), t.now - interval '1 day'
FROM mnt_request m CROSS JOIN demo_t t WHERE m.code = 'MR-DEMO-SUP' AND m.supply_item_id IS NOT NULL;

-- What the open requests found: the items and fixtures need repair until the requests are done.
UPDATE inv_furniture_item i SET condition = 'NEEDS_REPAIR', version = i.version + 1
FROM mnt_request m WHERE m.furniture_item_id = i.id AND m.status IN ('SUBMITTED', 'IN_PROGRESS');
UPDATE inv_room_fixture f SET condition = 'NEEDS_REPAIR', version = f.version + 1
FROM mnt_request m WHERE m.room_fixture_id = f.id AND m.status IN ('DRAFT', 'SUBMITTED', 'IN_PROGRESS');

UPDATE mnt_request SET code = 'MR-' || lpad(id::text, greatest(6, length(id::text)), '0') WHERE code LIKE 'MR-DEMO-%';

INSERT INTO mnt_request_event (request_id, actor_id, actor_role, text, internal, at)
SELECT id, reporter_id, source, 'Request submitted', FALSE, reported_at FROM mnt_request WHERE status <> 'DRAFT';

INSERT INTO mnt_request_event (request_id, actor_id, actor_role, text, internal, at)
SELECT r.id, (SELECT id FROM demo_staff WHERE account = 'manager01'), 'MANAGER',
       'Assigned to ' || u.display_name, FALSE, r.reported_at + interval '5 minutes'
FROM mnt_request r JOIN auth_user u ON u.id = r.assignee_id;

INSERT INTO mnt_request_event (request_id, actor_id, actor_role, text, internal, at)
SELECT r.id, r.assignee_id, 'STAFF', 'Status: In progress', FALSE, r.reported_at + interval '2 hours'
FROM mnt_request r WHERE r.assignee_id IS NOT NULL;

INSERT INTO mnt_request_event (request_id, actor_id, actor_role, text, internal, at)
SELECT r.id, r.assignee_id, 'STAFF', 'Status: Awaiting confirmation', FALSE, r.resolved_at
FROM mnt_request r WHERE r.resolved_at IS NOT NULL;

INSERT INTO mnt_request_event (request_id, actor_id, actor_role, text, message, internal, at)
SELECT r.id, r.reporter_id, 'STUDENT', 'Status: Completed', 'Fixed, thank you!', FALSE, r.completed_at
FROM mnt_request r WHERE r.completed_at IS NOT NULL;

-- ---------- pre-arrival inspection of Block A, floor 9 (S40–S45) ----------
-- A pre-arrival schedule of manager01 for Block A; its run is assigned to staffa02: A-902 … A-905 were inspected three
-- days ago (every item Usable, every fixture No problem, meters read), A-901 (S40's Room) is still to do. The meters
-- are the record the students' inventories are compared with.
INSERT INTO mnt_inspection_schedule (building_id, name, scope, repeat, assignee_id, due_within_days, notify_residents,
                                     next_run_at, status, created_at, kind)
SELECT b.id, 'Kiểm tra phòng trước nhận phòng · Tòa A', 'INCOMING', 'ONCE',
       (SELECT id FROM demo_staff WHERE account = 'staffa02'), 4, FALSE, NULL, 'ACTIVE', t.now - interval '3 days',
       'PRE_ARRIVAL'
FROM inv_building b CROSS JOIN demo_t t WHERE b.code = 'A' AND t.stage <> 'D';

INSERT INTO mnt_inspection_run (schedule_id, building_id, run_date, due_at, inspector_id, status, created_at)
SELECT s.id, s.building_id, t.today - 3, ((t.today + 2) + TIME '00:00') AT TIME ZONE 'Asia/Ho_Chi_Minh',
       s.assignee_id, 'IN_PROGRESS', t.now - interval '3 days'
FROM mnt_inspection_schedule s CROSS JOIN demo_t t
WHERE s.name = 'Kiểm tra phòng trước nhận phòng · Tòa A';

INSERT INTO mnt_inspection_room (run_id, room_id, status, inspected_at, electricity, water, inspected_by)
SELECT ru.id, r.room_id, CASE WHEN r.code = 'A-901' THEN 'PENDING' ELSE 'INSPECTED' END,
       CASE WHEN r.code <> 'A-901' THEN t.now - interval '3 days' END,
       CASE WHEN r.code <> 'A-901' THEN h.meter_e END, CASE WHEN r.code <> 'A-901' THEN h.meter_w END,
       CASE WHEN r.code <> 'A-901' THEN ru.inspector_id END
FROM mnt_inspection_run ru JOIN mnt_inspection_schedule s ON s.id = ru.schedule_id
CROSS JOIN demo_t t
JOIN demo_rooms r ON r.code IN ('A-901', 'A-902', 'A-903', 'A-904', 'A-905')
JOIN (SELECT DISTINCT room_id, meter_e, meter_w FROM demo_handover) h ON h.room_id = r.room_id
WHERE s.name = 'Kiểm tra phòng trước nhận phòng · Tòa A';

-- ---------- check-in week (D): the pre-arrival inspection of every Block ----------
-- Between Term N's check-out deadline and Term N+1's check-in start, each Block's Maintenance Technician (staff<block>02)
-- inspected the Rooms new residents receive (Managers scheduled it once, scope "Rooms new residents will receive") and sent
-- the results the day before check-in opened. The Room of D9 was not reachable: its new residents have no record.
INSERT INTO mnt_inspection_schedule (building_id, name, scope, repeat, assignee_id, due_within_days, notify_residents,
                                     next_run_at, status, created_at, kind)
SELECT b.id, 'Kiểm tra phòng trước nhận phòng · Tòa ' || b.code, 'INCOMING', 'ONCE',
       CASE WHEN b.code = 'A' THEN NULL
            ELSE (SELECT id FROM demo_staff WHERE account = 'staff' || lower(b.code) || '02') END,
       2, FALSE, NULL, 'ACTIVE',
       ((t.n_end - 5) + TIME '10:00') AT TIME ZONE 'Asia/Ho_Chi_Minh', 'PRE_ARRIVAL'
FROM inv_building b CROSS JOIN demo_t t
WHERE t.stage = 'D' AND b.id IN (SELECT DISTINCT building_id FROM demo_checkin);

-- Recurring monthly inspection of the occupied Rooms of every Block (assigned to the second Maintenance Technician,
-- staff<block>04), so the "Next run" (Đợt tới) column always shows the upcoming scheduled date.
INSERT INTO mnt_inspection_schedule (building_id, name, scope, repeat, assignee_id, due_within_days, notify_residents,
                                     next_run_at, status, created_at, kind)
SELECT b.id, 'Kiểm tra định kỳ điện nước & PCCC · Tòa ' || b.code, 'OCCUPIED', 'MONTHLY',
       (SELECT id FROM demo_staff WHERE account = 'staff' || lower(b.code) || '04'), 5, TRUE,
       ((t.today + 7) + TIME '06:00') AT TIME ZONE 'Asia/Ho_Chi_Minh', 'ACTIVE', t.now - interval '2 days', 'PERIODIC'
FROM inv_building b CROSS JOIN demo_t t
WHERE b.code BETWEEN 'A' AND 'H';

INSERT INTO mnt_inspection_run (schedule_id, building_id, run_date, due_at, inspector_id, status, submitted_at,
                                created_at)
SELECT s.id, s.building_id, t.n_end + 1, ((t.today + 2) + TIME '17:00') AT TIME ZONE 'Asia/Ho_Chi_Minh',
       s.assignee_id, 'IN_PROGRESS', NULL,
       ((t.n_end + 1) + TIME '06:00') AT TIME ZONE 'Asia/Ho_Chi_Minh'
FROM mnt_inspection_schedule s CROSS JOIN demo_t t
WHERE t.stage = 'D' AND s.name LIKE 'Kiểm tra phòng trước nhận phòng · Tòa %';

-- Rooms still to inspect: the named check-ins, S12's and one more READY Room of Block A.
CREATE TEMP TABLE demo_pending_room ON COMMIT DROP AS
SELECT room_id FROM demo_checkin WHERE named = 1 OR scenario = 'S12'
UNION
(SELECT room_id FROM demo_checkin
 WHERE block = 'A' AND state = 'READY' AND named IS DISTINCT FROM 1 AND scenario IS DISTINCT FROM 'S12'
 ORDER BY room_code LIMIT 1);

INSERT INTO mnt_inspection_room (run_id, room_id, status, inspected_at, electricity, water, inspected_by)
SELECT ru.id, r.room_id, CASE WHEN p.room_id IS NULL THEN 'INSPECTED' ELSE 'PENDING' END,
       CASE WHEN p.room_id IS NULL
            THEN ((t.n_end + 1 + abs(hashtext('day' || r.room_id)) % 2) + TIME '09:00') AT TIME ZONE 'Asia/Ho_Chi_Minh'
                 + interval '4 minutes' * (abs(hashtext('min' || r.room_id)) % 120) END,
       CASE WHEN p.room_id IS NULL THEN m.e END,
       CASE WHEN p.room_id IS NULL THEN m.w END,
       CASE WHEN p.room_id IS NULL
            THEN coalesce(ru.inspector_id,
                 (SELECT id FROM demo_staff WHERE account = 'staff' || lower((SELECT code FROM inv_building WHERE id = ru.building_id)) || '02')) END
FROM (SELECT DISTINCT room_id, building_id FROM demo_checkin) r CROSS JOIN demo_t t
JOIN mnt_inspection_run ru ON ru.building_id = r.building_id AND ru.run_date = t.n_end + 1
JOIN mnt_inspection_schedule s ON s.id = ru.schedule_id AND s.name LIKE 'Kiểm tra phòng trước nhận phòng · Tòa %'
JOIN demo_room_meter m ON m.room_id = r.room_id
LEFT JOIN demo_pending_room p ON p.room_id = r.room_id
WHERE t.stage = 'D';

-- What the check-in week inspection found: the conditions of demo_checkin_item (the record asg.sql compares with).
INSERT INTO mnt_inspection_finding (inspection_room_id, furniture_item_id, condition, note)
SELECT ir.id, i.item_id, i.condition,
       CASE i.condition WHEN 'NEEDS_REPAIR' THEN 'Đã báo sửa trước khi nhận phòng.' END
FROM mnt_inspection_room ir JOIN mnt_inspection_run ru ON ru.id = ir.run_id
JOIN mnt_inspection_schedule s ON s.id = ru.schedule_id AND s.name LIKE 'Kiểm tra phòng trước nhận phòng · Tòa %'
JOIN demo_checkin_item i ON i.room_id = ir.room_id
CROSS JOIN demo_t t
WHERE ir.status = 'INSPECTED' AND t.stage = 'D';

-- ---------- open runs of the Block's first Staff (every stage) ----------
-- Two weekly checks started by the Managers and assigned to staff<block>01, still in progress, so the Staff page lists
-- several runs to switch between (started today and yesterday). Six occupied Rooms each, the first two already
-- inspected (every item Usable, every fixture No problem).
INSERT INTO mnt_inspection_schedule (building_id, name, scope, repeat, assignee_id, due_within_days, notify_residents,
                                     next_run_at, status, created_at, kind)
SELECT b.id, v.name || ' · Tòa ' || b.code, 'OCCUPIED', 'WEEKLY',
       (SELECT id FROM demo_staff WHERE account = 'staff' || lower(b.code) || '01'), v.due, FALSE,
       ((t.today + 7 - v.started) + TIME '07:00') AT TIME ZONE 'Asia/Ho_Chi_Minh', 'ACTIVE',
       t.now - interval '10 days', 'PERIODIC'
FROM inv_building b CROSS JOIN demo_t t
CROSS JOIN (VALUES ('Kiểm tra an ninh & khóa mã cửa', 3, 0),
                   ('Kiểm tra nhà vệ sinh & nhà tắm', 4, 1)) v (name, due, started)
WHERE b.code BETWEEN 'A' AND 'H'
  AND EXISTS (SELECT 1 FROM demo_staff WHERE account = 'staff' || lower(b.code) || '01');

INSERT INTO mnt_inspection_run (schedule_id, building_id, run_date, due_at, inspector_id, status, created_at)
SELECT s.id, s.building_id, t.today - v.started,
       ((t.today - v.started + s.due_within_days) + TIME '23:59') AT TIME ZONE 'Asia/Ho_Chi_Minh',
       s.assignee_id, 'IN_PROGRESS', t.now - interval '1 hour' * (1 + 24 * v.started)
FROM mnt_inspection_schedule s CROSS JOIN demo_t t
JOIN (VALUES ('Kiểm tra an ninh & khóa mã cửa', 0),
             ('Kiểm tra nhà vệ sinh & nhà tắm', 1)) v (name, started)
  ON s.name LIKE v.name || ' · Tòa %';

INSERT INTO mnt_inspection_room (run_id, room_id, status, inspected_at, inspected_by)
SELECT x.run_id, x.room_id, CASE WHEN x.n <= 2 THEN 'INSPECTED' ELSE 'PENDING' END,
       CASE WHEN x.n <= 2 THEN t.now - interval '30 minutes' * x.n END,
       CASE WHEN x.n <= 2 THEN x.inspector_id END
FROM demo_t t CROSS JOIN LATERAL (
    SELECT ru.id AS run_id, ru.inspector_id, r.id AS room_id,
           row_number() OVER (PARTITION BY ru.id ORDER BY r.code) AS n
    FROM mnt_inspection_run ru JOIN mnt_inspection_schedule s ON s.id = ru.schedule_id
    JOIN inv_room r ON r.building_id = ru.building_id AND r.status = 'IN_SERVICE'
    WHERE s.name LIKE 'Kiểm tra an ninh & khóa mã cửa · Tòa %' OR s.name LIKE 'Kiểm tra nhà vệ sinh & nhà tắm · Tòa %') x
WHERE x.n <= 6;

-- ---------- findings of every other inspected Room: items Usable, fixtures No problem ----------
INSERT INTO mnt_inspection_finding (inspection_room_id, furniture_item_id, condition)
SELECT ir.id, i.id, 'USABLE'
FROM mnt_inspection_room ir JOIN inv_furniture_item i ON i.room_id = ir.room_id AND i.status = 'ACTIVE'
WHERE ir.status = 'INSPECTED'
  AND NOT EXISTS (SELECT 1 FROM mnt_inspection_finding f WHERE f.inspection_room_id = ir.id);

INSERT INTO mnt_inspection_finding (inspection_room_id, room_fixture_id, condition)
SELECT ir.id, f.id, 'OK'
FROM mnt_inspection_room ir JOIN inv_room_fixture f ON f.room_id = ir.room_id
WHERE ir.status = 'INSPECTED';
