-- =====================================================================
-- CampusStay FPT — V195: Maintenance and furniture redesign (spec 2026-12-07)
-- Three furniture conditions, room fixtures with their own state and fees, a room log, one open request per thing,
-- the new request life cycle and supply step, inspections without checklists, and conditions in the handover,
-- check-out and charge tables mapped to the new vocabulary.
-- =====================================================================

-- ---------- views on columns changed below ----------
DROP VIEW IF EXISTS rpt_v_maintenance;
DROP VIEW IF EXISTS rpt_v_checklist;

-- ---------- furniture: conditions USABLE / NEEDS_REPAIR / MISSING, life ACTIVE / LOST / DISPOSED ----------
ALTER TABLE inv_furniture_item DROP CONSTRAINT IF EXISTS inv_furniture_item_condition_check;
ALTER TABLE inv_furniture_item DROP CONSTRAINT IF EXISTS inv_furniture_item_status_check;
ALTER TABLE inv_furniture_item DROP CONSTRAINT IF EXISTS ck_furniture_in_store;
ALTER TABLE inv_furniture_item DROP CONSTRAINT IF EXISTS ck_furniture_in_use;
ALTER TABLE inv_furniture_item ALTER COLUMN condition TYPE VARCHAR(12);
UPDATE inv_furniture_item SET condition = 'DAMAGED' WHERE status IN ('BROKEN', 'IN_REPAIR') AND condition <> 'MISSING';
UPDATE inv_furniture_item SET condition = CASE condition WHEN 'DAMAGED' THEN 'NEEDS_REPAIR'
                                                         WHEN 'MISSING' THEN 'MISSING' ELSE 'USABLE' END;
UPDATE inv_furniture_item SET status = CASE status WHEN 'DISPOSED' THEN 'DISPOSED' ELSE 'ACTIVE' END;
-- a disposed item still in a Room goes to its Block's store (disposal is for stored items only)
UPDATE inv_furniture_item f SET store_building_id = r.building_id, room_id = NULL, bed_id = NULL
FROM inv_room r WHERE r.id = f.room_id AND f.status = 'DISPOSED';
ALTER TABLE inv_furniture_item
    ALTER COLUMN condition SET DEFAULT 'USABLE',
    ALTER COLUMN status SET DEFAULT 'ACTIVE',
    ADD CONSTRAINT inv_furniture_item_condition_check CHECK (condition IN ('USABLE', 'NEEDS_REPAIR', 'MISSING')),
    ADD CONSTRAINT inv_furniture_item_status_check CHECK (status IN ('ACTIVE', 'LOST', 'DISPOSED')),
    ADD CONSTRAINT ck_furniture_disposed CHECK (status <> 'DISPOSED' OR store_building_id IS NOT NULL);

ALTER TABLE inv_furniture_event DROP CONSTRAINT inv_furniture_event_kind_check;
ALTER TABLE inv_furniture_event ADD CONSTRAINT inv_furniture_event_kind_check
    CHECK (kind IN ('REGISTERED', 'STATUS', 'MOVED', 'REPAIR', 'CONDITION', 'REQUEST'));
ALTER TABLE inv_furniture_event ADD COLUMN request_id BIGINT;

-- unit_price is the item's value (charged when it is missing); repair_fee is charged when it needs repair.
ALTER TABLE inv_furniture_type
    ADD COLUMN repair_fee BIGINT CHECK (repair_fee IS NULL OR repair_fee BETWEEN 0 AND 1000000000);
UPDATE inv_furniture_type SET repair_fee = unit_price / 2 WHERE unit_price IS NOT NULL;

DROP TABLE inv_furniture_condition;

-- ---------- room fixtures: fixed systems of every Room ----------
CREATE TABLE inv_fixture_kind (
    code       VARCHAR(16) PRIMARY KEY,
    system     VARCHAR(10) NOT NULL CHECK (system IN ('ELECTRICAL', 'SANITARY')),
    name       VARCHAR(60) NOT NULL,
    name_vi    VARCHAR(60) NOT NULL,
    sort_order SMALLINT    NOT NULL
);
INSERT INTO inv_fixture_kind (code, system, name, name_vi, sort_order) VALUES
    ('WATER_PIPES',    'ELECTRICAL', 'Water pipes',    'Ống nước',  1),
    ('WIRING',         'ELECTRICAL', 'Wiring',         'Dây điện',  2),
    ('SOCKETS',        'ELECTRICAL', 'Sockets',        'Ổ điện',    3),
    ('CEILING_LIGHTS', 'ELECTRICAL', 'Ceiling lights', 'Đèn trần',  4),
    ('TOILET',         'SANITARY',   'Toilet',         'Bồn cầu',   5),
    ('WASHBASIN',      'SANITARY',   'Washbasin',      'Lavabo',    6);

CREATE TABLE inv_room_fixture (
    id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    room_id    BIGINT      NOT NULL REFERENCES inv_room (id) ON DELETE CASCADE,
    kind       VARCHAR(16) NOT NULL REFERENCES inv_fixture_kind (code),
    condition  VARCHAR(12) NOT NULL DEFAULT 'OK' CHECK (condition IN ('OK', 'NEEDS_REPAIR')),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT app_now(),
    version    BIGINT      NOT NULL DEFAULT 0,
    CONSTRAINT ux_room_fixture UNIQUE (room_id, kind)
);
INSERT INTO inv_room_fixture (room_id, kind) SELECT r.id, k.code FROM inv_room r CROSS JOIN inv_fixture_kind k;

-- Every new Room gets its six fixtures, whoever creates it (Admin, seeds, tests).
CREATE FUNCTION inv_room_fixtures_on_insert() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO inv_room_fixture (room_id, kind) SELECT NEW.id, code FROM inv_fixture_kind ON CONFLICT DO NOTHING;
    RETURN NEW;
END $$;
CREATE TRIGGER tg_room_fixtures AFTER INSERT ON inv_room FOR EACH ROW EXECUTE FUNCTION inv_room_fixtures_on_insert();

-- Repair fee of a fixture per Room Class; a class without a row uses maintenance.fixture_default_fee.
CREATE TABLE inv_fixture_fee (
    room_class_id BIGINT      NOT NULL REFERENCES cfg_room_class (id) ON DELETE CASCADE,
    kind          VARCHAR(16) NOT NULL REFERENCES inv_fixture_kind (code),
    repair_fee    BIGINT      NOT NULL CHECK (repair_fee BETWEEN 0 AND 1000000000),
    PRIMARY KEY (room_class_id, kind)
);

-- Room log: fixture changes, inspections and requests of the Room.
CREATE TABLE inv_room_event (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    room_id         BIGINT       NOT NULL REFERENCES inv_room (id) ON DELETE CASCADE,
    room_fixture_id BIGINT       REFERENCES inv_room_fixture (id) ON DELETE CASCADE,
    kind            VARCHAR(12)  NOT NULL CHECK (kind IN ('INSPECTION', 'STATE', 'REQUEST')),
    from_value      VARCHAR(40),
    to_value        VARCHAR(40)  NOT NULL,
    reason          VARCHAR(500),
    request_id      BIGINT,
    by_user         BIGINT       NOT NULL REFERENCES auth_user (id),
    at              TIMESTAMPTZ  NOT NULL DEFAULT app_now()
);
CREATE INDEX ix_room_event_room ON inv_room_event (room_id, at DESC);

-- ---------- Maintenance Requests: new life cycle ----------
DROP INDEX IF EXISTS ix_mnt_assignee;
DROP INDEX IF EXISTS ix_mnt_sla;
DROP INDEX IF EXISTS ix_mnt_status;
ALTER TABLE mnt_request DROP CONSTRAINT IF EXISTS mnt_request_status_check;
ALTER TABLE mnt_request DROP CONSTRAINT IF EXISTS mnt_request_source_check;
ALTER TABLE mnt_request DROP CONSTRAINT IF EXISTS ck_mnt_assigned;
ALTER TABLE mnt_request ALTER COLUMN status TYPE VARCHAR(24), ALTER COLUMN source TYPE VARCHAR(12);
-- a request on an item in a Block store has no Room
ALTER TABLE mnt_request ALTER COLUMN room_id DROP NOT NULL;

ALTER TABLE mnt_request
    ADD COLUMN room_fixture_id BIGINT      REFERENCES inv_room_fixture (id),
    ADD COLUMN kind            VARCHAR(8)  NOT NULL DEFAULT 'REPAIR' CHECK (kind IN ('REPAIR', 'MISSING')),
    ADD COLUMN cause           VARCHAR(16) CHECK (cause IN ('STUDENT_DAMAGE', 'WEAR')),
    ADD COLUMN cancel_reason   VARCHAR(300),
    ADD COLUMN prev_condition  VARCHAR(12),
    ADD COLUMN supply_status   VARCHAR(10) CHECK (supply_status IN ('REQUESTED', 'DELIVERED', 'RECEIVED')),
    ADD COLUMN supply_item_id  BIGINT      REFERENCES inv_furniture_item (id),
    ADD COLUMN handover_id     BIGINT,
    ADD COLUMN confirm_by      BIGINT      REFERENCES auth_user (id),
    ADD COLUMN cancelled_at    TIMESTAMPTZ,
    ADD COLUMN completed_at    TIMESTAMPTZ;

UPDATE mnt_request m SET status = 'CANCELLED', cancelled_at = m.closed_at, cancel_reason = 'Withdrawn by the student'
WHERE m.status = 'CLOSED'
  AND EXISTS (SELECT 1 FROM mnt_request_event e WHERE e.request_id = m.id AND e.text = 'Withdrawn by the student');
UPDATE mnt_request SET status = CASE status WHEN 'ASSIGNED' THEN 'IN_PROGRESS'
                                            WHEN 'RESOLVED' THEN 'AWAITING_CONFIRMATION'
                                            WHEN 'CLOSED' THEN 'COMPLETED' ELSE status END,
                       completed_at = CASE WHEN status = 'CLOSED' THEN closed_at END
WHERE status IN ('ASSIGNED', 'RESOLVED', 'CLOSED');
-- a resolved student request is confirmed by its reporter
UPDATE mnt_request SET confirm_by = reporter_id WHERE status = 'AWAITING_CONFIRMATION' AND source = 'STUDENT';
UPDATE mnt_request SET status = 'COMPLETED', completed_at = coalesce(resolved_at, now())
WHERE status = 'AWAITING_CONFIRMATION' AND confirm_by IS NULL;
-- an assigned-state row without an assignee cannot stay in progress
UPDATE mnt_request SET status = 'SUBMITTED' WHERE status = 'IN_PROGRESS' AND assignee_id IS NULL;
-- older duplicates of one open item are closed, so the one-open-request index can be built
UPDATE mnt_request m SET status = 'COMPLETED', completed_at = now()
WHERE m.status IN ('SUBMITTED', 'IN_PROGRESS') AND m.furniture_item_id IS NOT NULL
  AND EXISTS (SELECT 1 FROM mnt_request o WHERE o.furniture_item_id = m.furniture_item_id AND o.id > m.id
              AND o.status IN ('SUBMITTED', 'IN_PROGRESS'));

ALTER TABLE mnt_request
    ADD CONSTRAINT mnt_request_status_check CHECK (status IN ('DRAFT', 'SUBMITTED', 'IN_PROGRESS',
        'AWAITING_CONFIRMATION', 'COMPLETED', 'CANCELLED')),
    ADD CONSTRAINT mnt_request_source_check CHECK (source IN ('STUDENT', 'STAFF', 'CHECK_IN', 'INSPECTION')),
    ADD CONSTRAINT ck_mnt_assigned CHECK (status NOT IN ('IN_PROGRESS', 'AWAITING_CONFIRMATION')
        OR assignee_id IS NOT NULL),
    ADD CONSTRAINT ck_mnt_target CHECK (furniture_item_id IS NULL OR room_fixture_id IS NULL);

CREATE UNIQUE INDEX ux_mnt_open_item ON mnt_request (furniture_item_id)
    WHERE status IN ('SUBMITTED', 'IN_PROGRESS') AND furniture_item_id IS NOT NULL;
CREATE UNIQUE INDEX ux_mnt_open_fixture ON mnt_request (room_fixture_id)
    WHERE status IN ('SUBMITTED', 'IN_PROGRESS') AND room_fixture_id IS NOT NULL;
CREATE INDEX ix_mnt_status ON mnt_request (status, priority);
CREATE INDEX ix_mnt_assignee ON mnt_request (assignee_id) WHERE status IN ('IN_PROGRESS', 'AWAITING_CONFIRMATION');
CREATE INDEX ix_mnt_sla ON mnt_request (sla_due_at) WHERE status IN ('SUBMITTED', 'IN_PROGRESS');
CREATE INDEX ix_mnt_fixture ON mnt_request (room_fixture_id) WHERE room_fixture_id IS NOT NULL;

CREATE VIEW rpt_v_maintenance AS
SELECT id, code, term_id, building_id, room_code, category, priority, urgency, source, status, assignee_id,
       reported_at, resolved_at, coalesce(completed_at, closed_at) AS closed_at, sla_due_at
FROM mnt_request;

-- ---------- inspections: fixed content (furniture items and fixtures), no checklists ----------
CREATE TABLE mnt_inspection_finding (
    id                 BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    inspection_room_id BIGINT      NOT NULL REFERENCES mnt_inspection_room (id) ON DELETE CASCADE,
    furniture_item_id  BIGINT      REFERENCES inv_furniture_item (id),
    room_fixture_id    BIGINT      REFERENCES inv_room_fixture (id) ON DELETE CASCADE,
    condition          VARCHAR(12) NOT NULL CHECK (condition IN ('USABLE', 'NEEDS_REPAIR', 'MISSING', 'OK')),
    before_condition   VARCHAR(12),
    cause              VARCHAR(16) CHECK (cause IN ('STUDENT_DAMAGE', 'WEAR')),
    note               VARCHAR(500),
    CONSTRAINT ck_finding_target CHECK ((furniture_item_id IS NULL) <> (room_fixture_id IS NULL))
);
CREATE UNIQUE INDEX ux_finding_item ON mnt_inspection_finding (inspection_room_id, furniture_item_id)
    WHERE furniture_item_id IS NOT NULL;
CREATE UNIQUE INDEX ux_finding_fixture ON mnt_inspection_finding (inspection_room_id, room_fixture_id)
    WHERE room_fixture_id IS NOT NULL;
CREATE INDEX ix_finding_item ON mnt_inspection_finding (furniture_item_id) WHERE furniture_item_id IS NOT NULL;
CREATE INDEX ix_finding_fixture ON mnt_inspection_finding (room_fixture_id) WHERE room_fixture_id IS NOT NULL;

-- what earlier inspections recorded about furniture stays as findings
INSERT INTO mnt_inspection_finding (inspection_room_id, furniture_item_id, condition, note)
SELECT c.inspection_room_id, substring(c.check_key FROM 11)::bigint,
       CASE c.condition WHEN 'DAMAGED' THEN 'NEEDS_REPAIR' WHEN 'MISSING' THEN 'MISSING' ELSE 'USABLE' END, c.note
FROM mnt_inspection_room_check c
WHERE c.check_key LIKE 'FURNITURE:%' AND c.condition IS NOT NULL
  AND EXISTS (SELECT 1 FROM inv_furniture_item i WHERE i.id = substring(c.check_key FROM 11)::bigint);

DROP TABLE mnt_inspection_room_check;
DROP TABLE mnt_inspection_result;
ALTER TABLE mnt_inspection_run DROP COLUMN checklist_id;
ALTER TABLE mnt_inspection_schedule DROP COLUMN checklist_family, DROP COLUMN create_requests;
DROP TABLE mnt_checklist_item;
DROP TABLE mnt_checklist;

-- ---------- handover and check-out lines: the new vocabulary ----------
ALTER TABLE asg_handover_item DROP CONSTRAINT IF EXISTS asg_handover_item_condition_check;
ALTER TABLE asg_handover_item DROP CONSTRAINT IF EXISTS asg_handover_item_baseline_condition_check;
ALTER TABLE asg_handover_item DROP CONSTRAINT IF EXISTS asg_handover_item_verified_condition_check;
ALTER TABLE asg_handover_item ALTER COLUMN condition TYPE VARCHAR(12), ALTER COLUMN baseline_condition TYPE VARCHAR(12),
    ALTER COLUMN verified_condition TYPE VARCHAR(12);
UPDATE asg_handover_item SET
    condition = CASE condition WHEN 'DAMAGED' THEN 'NEEDS_REPAIR' WHEN 'MISSING' THEN 'MISSING'
                               WHEN 'GOOD' THEN 'USABLE' WHEN 'WORN' THEN 'USABLE' END,
    baseline_condition = CASE baseline_condition WHEN 'DAMAGED' THEN 'NEEDS_REPAIR' WHEN 'MISSING' THEN 'MISSING'
                               WHEN 'GOOD' THEN 'USABLE' WHEN 'WORN' THEN 'USABLE' END,
    verified_condition = CASE verified_condition WHEN 'DAMAGED' THEN 'NEEDS_REPAIR' WHEN 'MISSING' THEN 'MISSING'
                               WHEN 'GOOD' THEN 'USABLE' WHEN 'WORN' THEN 'USABLE' END;
ALTER TABLE asg_handover_item
    ADD CONSTRAINT asg_handover_item_condition_check CHECK (condition IN ('USABLE', 'NEEDS_REPAIR', 'MISSING')),
    ADD CONSTRAINT asg_handover_item_baseline_condition_check
        CHECK (baseline_condition IN ('USABLE', 'NEEDS_REPAIR', 'MISSING')),
    ADD CONSTRAINT asg_handover_item_verified_condition_check
        CHECK (verified_condition IN ('USABLE', 'NEEDS_REPAIR', 'MISSING'));
-- a request done on an item is a record too (spec 2026-12-07 §5)
ALTER TABLE asg_handover_item DROP CONSTRAINT asg_handover_item_baseline_source_check,
    ADD CONSTRAINT asg_handover_item_baseline_source_check
        CHECK (baseline_source IN ('INSPECTION', 'HANDOVER', 'CHECK_OUT', 'REQUEST'));

-- the six fixtures of the Room in a check-in report
CREATE TABLE asg_handover_fixture (
    handover_id        BIGINT       NOT NULL REFERENCES asg_handover (id) ON DELETE CASCADE,
    room_fixture_id    BIGINT       NOT NULL REFERENCES inv_room_fixture (id),
    condition          VARCHAR(12)  CHECK (condition IN ('OK', 'NEEDS_REPAIR')),
    note               VARCHAR(300),
    baseline_condition VARCHAR(12)  CHECK (baseline_condition IN ('OK', 'NEEDS_REPAIR')),
    baseline_at        TIMESTAMPTZ,
    baseline_source    VARCHAR(12)  CHECK (baseline_source IN ('INSPECTION', 'HANDOVER', 'CHECK_OUT', 'REQUEST')),
    verified_condition VARCHAR(12)  CHECK (verified_condition IN ('OK', 'NEEDS_REPAIR')),
    verified_note      VARCHAR(300),
    pre_existing       BOOLEAN      NOT NULL DEFAULT FALSE,
    PRIMARY KEY (handover_id, room_fixture_id)
);

ALTER TABLE asg_check_out_damage DROP CONSTRAINT IF EXISTS asg_check_out_damage_condition_check;
ALTER TABLE asg_check_out_damage DROP CONSTRAINT IF EXISTS asg_check_out_damage_baseline_condition_check;
ALTER TABLE asg_check_out_damage ALTER COLUMN condition TYPE VARCHAR(12),
    ALTER COLUMN baseline_condition TYPE VARCHAR(12);
UPDATE asg_check_out_damage SET
    condition = CASE condition WHEN 'DAMAGED' THEN 'NEEDS_REPAIR' WHEN 'MISSING' THEN 'MISSING'
                               WHEN 'GOOD' THEN 'USABLE' WHEN 'WORN' THEN 'USABLE' END,
    baseline_condition = CASE baseline_condition WHEN 'DAMAGED' THEN 'NEEDS_REPAIR' WHEN 'MISSING' THEN 'MISSING'
                               WHEN 'GOOD' THEN 'USABLE' WHEN 'WORN' THEN 'USABLE' END;
ALTER TABLE asg_check_out_damage
    ADD CONSTRAINT asg_check_out_damage_condition_check CHECK (condition IN ('USABLE', 'NEEDS_REPAIR', 'MISSING')),
    ADD CONSTRAINT asg_check_out_damage_baseline_condition_check
        CHECK (baseline_condition IN ('USABLE', 'NEEDS_REPAIR', 'MISSING')),
    ADD COLUMN cause VARCHAR(16) CHECK (cause IN ('STUDENT_DAMAGE', 'WEAR'));

-- the six fixtures of the Room at check-out
CREATE TABLE asg_check_out_fixture (
    check_out_id       BIGINT       NOT NULL REFERENCES asg_check_out (id) ON DELETE CASCADE,
    room_fixture_id    BIGINT       NOT NULL REFERENCES inv_room_fixture (id),
    condition          VARCHAR(12)  NOT NULL CHECK (condition IN ('OK', 'NEEDS_REPAIR')),
    baseline_condition VARCHAR(12)  CHECK (baseline_condition IN ('OK', 'NEEDS_REPAIR')),
    cause              VARCHAR(16)  CHECK (cause IN ('STUDENT_DAMAGE', 'WEAR')),
    amount             BIGINT       NOT NULL DEFAULT 0 CHECK (amount >= 0),
    full_amount        BIGINT       CHECK (full_amount >= 0),
    shared_with        INT          CHECK (shared_with >= 1),
    note               VARCHAR(300),
    PRIMARY KEY (check_out_id, room_fixture_id)
);

ALTER TABLE asg_damage_claim DROP CONSTRAINT IF EXISTS asg_damage_claim_condition_check;
ALTER TABLE asg_damage_claim ALTER COLUMN condition TYPE VARCHAR(12);
UPDATE asg_damage_claim SET condition = 'NEEDS_REPAIR' WHERE condition = 'DAMAGED';
ALTER TABLE asg_damage_claim ADD CONSTRAINT asg_damage_claim_condition_check
    CHECK (condition IN ('NEEDS_REPAIR', 'MISSING'));

ALTER TABLE asg_furniture_report DROP CONSTRAINT IF EXISTS asg_furniture_report_condition_check;
ALTER TABLE asg_furniture_report ALTER COLUMN condition TYPE VARCHAR(12);
DELETE FROM asg_furniture_report WHERE condition = 'WORN';
UPDATE asg_furniture_report SET condition = 'NEEDS_REPAIR' WHERE condition = 'DAMAGED';
ALTER TABLE asg_furniture_report ADD CONSTRAINT asg_furniture_report_condition_check
    CHECK (condition IN ('NEEDS_REPAIR', 'MISSING'));

-- ---------- one charge per record, for items and fixtures ----------
ALTER TABLE asg_item_charge DROP CONSTRAINT IF EXISTS asg_item_charge_source_check;
ALTER TABLE asg_item_charge ALTER COLUMN condition TYPE VARCHAR(12), ALTER COLUMN furniture_item_id DROP NOT NULL;
UPDATE asg_item_charge SET condition = CASE condition WHEN 'DAMAGED' THEN 'NEEDS_REPAIR' WHEN 'MISSING' THEN 'MISSING'
                                                      ELSE 'USABLE' END;
ALTER TABLE asg_item_charge
    ADD COLUMN room_fixture_id BIGINT,
    ADD CONSTRAINT asg_item_charge_source_check
        CHECK (source IN ('CHECK_IN', 'MAINTENANCE', 'INSPECTION', 'CHECK_OUT')),
    ADD CONSTRAINT ck_item_charge_target CHECK ((furniture_item_id IS NULL) <> (room_fixture_id IS NULL));
CREATE UNIQUE INDEX ux_fixture_charge ON asg_item_charge (room_fixture_id, baseline_at) WHERE room_fixture_id IS NOT NULL;

-- ---------- parameters ----------
INSERT INTO cfg_parameter (key, section, label, value_type, value, helper, sort_order, settings_group, used_in) VALUES
  ('maintenance.confirm_wait_days', 'Deadlines and reminders',
     'Managers see a fixed request the student has not confirmed after (days)', 'INT', '3', NULL, 49, 'DEADLINES',
     'Maintenance'),
  ('maintenance.fixture_default_fee', 'Deadlines and reminders',
     'Repair fee of a room fixture when its Room Class sets none (VND)', 'INT', '100000', NULL, 50, 'DEADLINES',
     'Maintenance')
ON CONFLICT (key) DO NOTHING;

-- ---------- notifications of the new request life cycle ----------
INSERT INTO ntf_template (key, event, push, title_en, title_vi, body, body_vi, variables) VALUES
  ('MAINTENANCE_ASSIGNED', 'A Manager assigned a Maintenance Request to a Staff member', TRUE,
     'Maintenance request assigned · {{code}}',
     'Được giao yêu cầu bảo trì · {{code}}',
     'You are in charge of {{code}}: {{title}}.',
     'Bạn phụ trách yêu cầu {{code}}: {{title}}.',
     '{code,title}'),
  ('SUPPLY_REQUESTED', 'Staff asked a Manager for a replacement item', TRUE,
     'Replacement needed · {{code}}',
     'Cần đồ thay thế · {{code}}',
     '{{code}} ({{title}}) needs a replacement item from a store or an empty Room.',
     'Yêu cầu {{code}} ({{title}}) cần một món đồ thay thế từ kho hoặc phòng trống.',
     '{code,title}'),
  ('SUPPLY_DELIVERED', 'A Manager sent a replacement item for a Maintenance Request', TRUE,
     'Replacement on its way · {{code}}',
     'Đồ thay thế đang được chuyển · {{code}}',
     'A replacement for {{code}} ({{title}}) is on its way: receive it when it arrives.',
     'Đồ thay thế cho yêu cầu {{code}} ({{title}}) đang được chuyển: hãy xác nhận khi nhận được.',
     '{code,title}')
ON CONFLICT (key) DO NOTHING;
