--
-- PostgreSQL database dump
--

\restrict SZNkTMhUcQX8AAVaNuw2wMLVeU84ieQo9dIHoJRvrNYbj85UC7xL8vKXFysAZuf

-- Dumped from database version 17.12
-- Dumped by pg_dump version 17.12

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: app_now(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.app_now() RETURNS timestamp with time zone
    LANGUAGE sql STABLE
    AS $$
    SELECT now() + make_interval(secs => coalesce((SELECT offset_seconds FROM sys_demo_clock WHERE id = 1), 0))
$$;


--
-- Name: bil_invoice_fixed(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.bil_invoice_fixed() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NEW.amount <> OLD.amount OR NEW.lines IS DISTINCT FROM OLD.lines OR NEW.utility_deposit <> OLD.utility_deposit
       OR NEW.type <> OLD.type OR NEW.student_id <> OLD.student_id OR NEW.term_id <> OLD.term_id
       OR NEW.code <> OLD.code OR NEW.transfer_content <> OLD.transfer_content THEN
        RAISE EXCEPTION 'Invoice % cannot change its amount, lines, type or student once issued', OLD.code
            USING ERRCODE = 'check_violation';
    END IF;
    IF (OLD.status IN ('PAID', 'REFUNDED') AND NEW.status NOT IN ('PAID', 'REFUNDED'))
       OR (OLD.status = 'VOID' AND NEW.status <> 'VOID') THEN
        RAISE EXCEPTION 'Invoice % is % and cannot become %', OLD.code, OLD.status, NEW.status
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$;


--
-- Name: inv_room_building_matches_floor(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.inv_room_building_matches_floor() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM inv_floor f WHERE f.id = NEW.floor_id AND f.building_id = NEW.building_id) THEN
        RAISE EXCEPTION 'Room % floor % does not belong to building %', NEW.code, NEW.floor_id, NEW.building_id;
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: inv_room_class_in(bigint, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.inv_room_class_in(p_room bigint, p_term bigint) RETURNS bigint
    LANGUAGE sql STABLE
    AS $$
    SELECT COALESCE(
        (SELECT rc.room_class_id
         FROM inv_room_class_term rc
         JOIN cfg_term s ON s.id = rc.term_id
         JOIN cfg_term t ON t.id = p_term
         WHERE rc.room_id = p_room AND s.stay_start <= t.stay_start AND (s.status <> 'DRAFT' OR s.id = t.id)
         ORDER BY s.stay_start DESC, (s.id = t.id) DESC
         LIMIT 1),
        (SELECT r.room_class_id FROM inv_room r WHERE r.id = p_room))
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: app_application; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_application (
    id bigint NOT NULL,
    code character varying(24) NOT NULL,
    term_id bigint NOT NULL,
    student_id bigint NOT NULL,
    room_type_id bigint NOT NULL,
    room_class_id bigint NOT NULL,
    term_price bigint NOT NULL,
    surcharge_rate numeric(5,4) NOT NULL,
    deposit_amount bigint NOT NULL,
    status character varying(20) NOT NULL,
    roommate_mode character varying(6) DEFAULT 'NONE'::character varying NOT NULL,
    partner_application_id bigint,
    roommate_preferences jsonb,
    contact jsonb NOT NULL,
    consent_matching boolean NOT NULL,
    consent_rules boolean NOT NULL,
    consented_at timestamp with time zone NOT NULL,
    deposit_due_at timestamp with time zone,
    submitted_at timestamp with time zone,
    reviewed_by bigint,
    reviewed_at timestamp with time zone,
    decision_note character varying(500),
    cancelled_at timestamp with time zone,
    cancel_reason character varying(500),
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    student_name character varying(150) NOT NULL,
    student_code character varying(20) NOT NULL,
    gender character(1) NOT NULL,
    round smallint DEFAULT 1 NOT NULL,
    not_placed_reminders smallint DEFAULT 0 NOT NULL,
    CONSTRAINT app_application_deposit_amount_check CHECK ((deposit_amount >= 0)),
    CONSTRAINT app_application_gender_check CHECK ((gender = ANY (ARRAY['M'::bpchar, 'F'::bpchar]))),
    CONSTRAINT app_application_roommate_mode_check CHECK (((roommate_mode)::text = ANY ((ARRAY['NONE'::character varying, 'INVITE'::character varying, 'AUTO'::character varying])::text[]))),
    CONSTRAINT app_application_round_check CHECK ((round = ANY (ARRAY[1, 2]))),
    CONSTRAINT app_application_term_price_check CHECK ((term_price > 0)),
    CONSTRAINT ck_app_consent CHECK ((consent_matching AND consent_rules)),
    CONSTRAINT ck_app_partner CHECK (((partner_application_id IS NULL) OR ((roommate_mode)::text = 'INVITE'::text))),
    CONSTRAINT ck_app_pref CHECK (((roommate_preferences IS NULL) OR ((roommate_mode)::text = 'AUTO'::text))),
    CONSTRAINT ck_app_rejected CHECK ((((status)::text <> 'REJECTED'::text) OR (decision_note IS NOT NULL))),
    CONSTRAINT ck_app_status CHECK (((status)::text = ANY ((ARRAY['DRAFT'::character varying, 'AWAITING_ROOMMATE'::character varying, 'AWAITING_DEPOSIT'::character varying, 'SUBMITTED'::character varying, 'UNDER_REVIEW'::character varying, 'APPROVED'::character varying, 'WAITLISTED'::character varying, 'NOT_PLACED'::character varying, 'ALLOCATED'::character varying, 'REJECTED'::character varying, 'CANCELLED'::character varying, 'EXPIRED'::character varying, 'FORFEITED'::character varying])::text[])))
);


--
-- Name: app_application_event; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_application_event (
    id bigint NOT NULL,
    application_id bigint NOT NULL,
    status character varying(20) NOT NULL,
    text character varying(300) NOT NULL,
    note character varying(500),
    visible_to_student boolean DEFAULT true NOT NULL,
    actor_id bigint,
    at timestamp with time zone DEFAULT public.app_now() NOT NULL
);


--
-- Name: app_application_event_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.app_application_event ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.app_application_event_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: app_application_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.app_application ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.app_application_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: app_roommate_check; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_roommate_check (
    id bigint NOT NULL,
    term_id bigint NOT NULL,
    student_id bigint NOT NULL,
    valid boolean NOT NULL,
    at timestamp with time zone DEFAULT public.app_now() NOT NULL
);


--
-- Name: app_roommate_check_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.app_roommate_check ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.app_roommate_check_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: app_roommate_invitation; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_roommate_invitation (
    id bigint NOT NULL,
    term_id bigint NOT NULL,
    inviter_application_id bigint NOT NULL,
    invitee_student_id bigint NOT NULL,
    invitee_application_id bigint,
    status character varying(10) DEFAULT 'PENDING'::character varying NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    responded_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT app_roommate_invitation_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'ACCEPTED'::character varying, 'DECLINED'::character varying, 'EXPIRED'::character varying, 'CANCELLED'::character varying])::text[]))),
    CONSTRAINT ck_invite_accepted CHECK ((((status)::text <> 'ACCEPTED'::text) OR (invitee_application_id IS NOT NULL)))
);


--
-- Name: app_roommate_invitation_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.app_roommate_invitation ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.app_roommate_invitation_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: app_round2_offer; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_round2_offer (
    id bigint NOT NULL,
    application_id bigint NOT NULL,
    status character varying(10) DEFAULT 'PENDING'::character varying NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    responded_at timestamp with time zone,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT app_round2_offer_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'ACCEPTED'::character varying, 'DECLINED'::character varying, 'EXPIRED'::character varying, 'WITHDRAWN'::character varying])::text[])))
);


--
-- Name: app_round2_offer_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.app_round2_offer ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.app_round2_offer_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: app_round2_option; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_round2_option (
    id bigint NOT NULL,
    offer_id bigint NOT NULL,
    room_type_id bigint NOT NULL,
    room_class_id bigint NOT NULL,
    building_id bigint NOT NULL,
    bed_id bigint NOT NULL,
    note character varying(200),
    fill_rate numeric(5,4),
    term_price bigint NOT NULL,
    difference bigint NOT NULL,
    chosen boolean DEFAULT false NOT NULL,
    held boolean DEFAULT true NOT NULL,
    CONSTRAINT app_round2_option_term_price_check CHECK ((term_price > 0))
);


--
-- Name: app_round2_option_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.app_round2_option ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.app_round2_option_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_allocation; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_allocation (
    id bigint NOT NULL,
    term_id bigint NOT NULL,
    application_id bigint,
    student_id bigint NOT NULL,
    bed_id bigint NOT NULL,
    status character varying(10) DEFAULT 'ACTIVE'::character varying NOT NULL,
    source character varying(12) NOT NULL,
    run_id bigint,
    previous_allocation_id bigint,
    allocated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    allocated_by bigint,
    checked_in_at timestamp with time zone,
    checked_in_by bigint,
    hand_over_items text[] DEFAULT '{}'::text[] NOT NULL,
    check_in_note character varying(500),
    ended_at timestamp with time zone,
    end_reason character varying(20),
    version bigint DEFAULT 0 NOT NULL,
    resident_at timestamp with time zone,
    code_released_at timestamp with time zone,
    stay_id bigint,
    renewal character varying(18),
    fee_paid_at timestamp with time zone,
    utility_from timestamp with time zone,
    eligible_at timestamp with time zone,
    handover_needed boolean DEFAULT false NOT NULL,
    moved_to bigint,
    CONSTRAINT ck_alloc_code_resident CHECK (((code_released_at IS NULL) OR (resident_at IS NOT NULL))),
    CONSTRAINT ck_alloc_end_reason CHECK (((end_reason)::text = ANY ((ARRAY['CHECK_OUT'::character varying, 'ROOM_CHANGE'::character varying, 'SWAP'::character varying, 'CANCELLED'::character varying, 'TERM_END'::character varying, 'FORFEIT'::character varying, 'END_OF_STAY'::character varying, 'NOT_EXTENDED'::character varying, 'FEE_NOT_PAID'::character varying, 'NOT_ENROLLED'::character varying, 'TERMINATED'::character varying, 'MOVE'::character varying, 'TEMPORARY'::character varying, 'NO_CHECK_OUT'::character varying, 'DEBT'::character varying])::text[]))),
    CONSTRAINT ck_alloc_ended CHECK ((((status)::text = ANY ((ARRAY['HELD'::character varying, 'ACTIVE'::character varying])::text[])) = (ended_at IS NULL))),
    CONSTRAINT ck_alloc_fee_paid CHECK (((fee_paid_at IS NULL) OR ((renewal)::text = 'CONTINUING'::text))),
    CONSTRAINT ck_alloc_renewal CHECK (((renewal)::text = 'CONTINUING'::text)),
    CONSTRAINT ck_alloc_source CHECK (((source)::text = ANY ((ARRAY['ASSIGNMENT'::character varying, 'ROUND2'::character varying, 'ROOM_CHANGE'::character varying, 'SWAP'::character varying, 'TEMPORARY'::character varying, 'MANUAL'::character varying, 'RENEWAL'::character varying, 'MOVE'::character varying])::text[]))),
    CONSTRAINT ck_alloc_status CHECK (((status)::text = ANY ((ARRAY['HELD'::character varying, 'ACTIVE'::character varying, 'ENDED'::character varying, 'CANCELLED'::character varying])::text[])))
);


--
-- Name: asg_allocation_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_allocation ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_allocation_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_check_out; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_check_out (
    id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    reason character varying(40) NOT NULL,
    status character varying(10) DEFAULT 'PENDING'::character varying NOT NULL,
    electricity numeric(10,1),
    water numeric(10,1),
    condition_good boolean,
    key_returned boolean,
    damage_charge bigint DEFAULT 0 NOT NULL,
    refund_amount bigint,
    refund_status character varying(12),
    requested_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    completed_at timestamp with time zone,
    completed_by bigint,
    version bigint DEFAULT 0 NOT NULL,
    deposit_held bigint,
    utility_share bigint,
    unpaid_utility bigint,
    share_period character varying(40),
    settled_amount bigint,
    draft_by bigint,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    student_agreed_at timestamp with time zone,
    student_present boolean,
    previous_reason character varying(40),
    flagged_at timestamp with time zone,
    flagged_by bigint,
    flag_note character varying(500),
    verified_at timestamp with time zone,
    verified_by bigint,
    CONSTRAINT asg_check_out_damage_charge_check CHECK ((damage_charge >= 0)),
    CONSTRAINT asg_check_out_deposit_held_check CHECK ((deposit_held >= 0)),
    CONSTRAINT asg_check_out_refund_amount_check CHECK ((refund_amount >= 0)),
    CONSTRAINT asg_check_out_refund_status_check CHECK (((refund_status)::text = ANY ((ARRAY['NONE'::character varying, 'PENDING'::character varying, 'APPROVED'::character varying, 'PAID'::character varying, 'REJECTED'::character varying])::text[]))),
    CONSTRAINT asg_check_out_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'DRAFT'::character varying, 'COMPLETED'::character varying])::text[]))),
    CONSTRAINT asg_check_out_unpaid_utility_check CHECK ((unpaid_utility >= 0)),
    CONSTRAINT asg_check_out_utility_share_check CHECK ((utility_share >= 0)),
    CONSTRAINT ck_checkout_completed CHECK ((((status)::text <> 'COMPLETED'::text) OR ((completed_at IS NOT NULL) AND (electricity IS NOT NULL) AND (water IS NOT NULL) AND (condition_good IS NOT NULL) AND (key_returned IS NOT NULL)))),
    CONSTRAINT ck_checkout_verified CHECK (((verified_at IS NULL) OR (flagged_at IS NOT NULL)))
);


--
-- Name: asg_check_out_damage; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_check_out_damage (
    check_out_id bigint NOT NULL,
    furniture_item_id bigint NOT NULL,
    amount bigint NOT NULL,
    note character varying(300),
    condition character varying(10),
    baseline_condition character varying(10),
    unit_price bigint,
    percent smallint,
    source character varying(12),
    override_reason character varying(300),
    manager_review character varying(10),
    reviewed_by bigint,
    reviewed_at timestamp with time zone,
    review_note character varying(300),
    shared_with integer,
    full_amount bigint,
    CONSTRAINT asg_check_out_damage_amount_check CHECK ((amount >= 0)),
    CONSTRAINT asg_check_out_damage_baseline_condition_check CHECK (((baseline_condition)::text = ANY ((ARRAY['GOOD'::character varying, 'WORN'::character varying, 'DAMAGED'::character varying, 'MISSING'::character varying])::text[]))),
    CONSTRAINT asg_check_out_damage_condition_check CHECK (((condition)::text = ANY ((ARRAY['GOOD'::character varying, 'WORN'::character varying, 'DAMAGED'::character varying, 'MISSING'::character varying])::text[]))),
    CONSTRAINT asg_check_out_damage_full_amount_check CHECK ((full_amount >= 0)),
    CONSTRAINT asg_check_out_damage_manager_review_check CHECK (((manager_review)::text = ANY ((ARRAY['PENDING'::character varying, 'KEPT'::character varying, 'DROPPED'::character varying])::text[]))),
    CONSTRAINT asg_check_out_damage_percent_check CHECK (((percent >= 0) AND (percent <= 100))),
    CONSTRAINT asg_check_out_damage_shared_with_check CHECK ((shared_with >= 1)),
    CONSTRAINT asg_check_out_damage_source_check CHECK (((source)::text = ANY ((ARRAY['PERSONAL'::character varying, 'ACKNOWLEDGED'::character varying, 'OVERRIDE'::character varying])::text[]))),
    CONSTRAINT asg_check_out_damage_unit_price_check CHECK ((unit_price >= 0))
);


--
-- Name: asg_check_out_declaration; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_check_out_declaration (
    allocation_id bigint NOT NULL,
    submitted_at timestamp with time zone NOT NULL
);


--
-- Name: asg_check_out_dispute; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_check_out_dispute (
    id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    reason character varying(500) NOT NULL,
    status character varying(10) DEFAULT 'OPEN'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    answer character varying(500),
    answered_at timestamp with time zone,
    answered_by bigint,
    CONSTRAINT asg_check_out_dispute_status_check CHECK (((status)::text = ANY ((ARRAY['OPEN'::character varying, 'ANSWERED'::character varying])::text[])))
);


--
-- Name: asg_check_out_dispute_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_check_out_dispute ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_check_out_dispute_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_check_out_dispute_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_check_out_dispute_item (
    dispute_id bigint NOT NULL,
    furniture_item_id bigint NOT NULL
);


--
-- Name: asg_check_out_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_check_out ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_check_out_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_check_out_meter_report; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_check_out_meter_report (
    allocation_id bigint NOT NULL,
    electricity numeric(10,1),
    water numeric(10,1),
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT asg_check_out_meter_report_electricity_check CHECK ((electricity >= (0)::numeric)),
    CONSTRAINT asg_check_out_meter_report_water_check CHECK ((water >= (0)::numeric))
);


--
-- Name: asg_damage_claim; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_damage_claim (
    id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    furniture_item_id bigint NOT NULL,
    condition character varying(10) NOT NULL,
    note character varying(300),
    status character varying(12) DEFAULT 'PENDING'::character varying NOT NULL,
    amount bigint,
    created_by bigint NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    due_at timestamp with time zone NOT NULL,
    answered_at timestamp with time zone,
    manager_review character varying(10),
    reviewed_by bigint,
    reviewed_at timestamp with time zone,
    review_note character varying(300),
    CONSTRAINT asg_damage_claim_amount_check CHECK ((amount >= 0)),
    CONSTRAINT asg_damage_claim_condition_check CHECK (((condition)::text = ANY ((ARRAY['DAMAGED'::character varying, 'MISSING'::character varying])::text[]))),
    CONSTRAINT asg_damage_claim_manager_review_check CHECK (((manager_review)::text = ANY ((ARRAY['KEPT'::character varying, 'DROPPED'::character varying])::text[]))),
    CONSTRAINT asg_damage_claim_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'ACKNOWLEDGED'::character varying, 'DECLINED'::character varying, 'EXPIRED'::character varying, 'SETTLED'::character varying])::text[]))),
    CONSTRAINT ck_damage_claim_review CHECK (((manager_review IS NULL) OR ((status)::text = 'DECLINED'::text)))
);


--
-- Name: asg_damage_claim_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_damage_claim ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_damage_claim_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_furniture_report; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_furniture_report (
    id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    furniture_item_id bigint NOT NULL,
    condition character varying(10) NOT NULL,
    note character varying(300),
    reported_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT asg_furniture_report_condition_check CHECK (((condition)::text = ANY ((ARRAY['WORN'::character varying, 'DAMAGED'::character varying, 'MISSING'::character varying])::text[])))
);


--
-- Name: asg_furniture_report_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_furniture_report ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_furniture_report_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_furniture_report_photo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_furniture_report_photo (
    id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    furniture_item_id bigint,
    file_id bigint NOT NULL,
    taken_by bigint NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    meter character varying(16),
    CONSTRAINT ck_asg_furniture_report_photo_meter CHECK (((meter)::text = ANY ((ARRAY['ELECTRICITY'::character varying, 'WATER'::character varying])::text[]))),
    CONSTRAINT ck_asg_furniture_report_photo_meter_item CHECK (((meter IS NULL) OR (furniture_item_id IS NULL)))
);


--
-- Name: asg_furniture_report_photo_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_furniture_report_photo ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_furniture_report_photo_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_handover; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_handover (
    id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    room_id bigint NOT NULL,
    status character varying(10) DEFAULT 'DRAFT'::character varying NOT NULL,
    source character varying(10),
    opened_at timestamp with time zone NOT NULL,
    due_at timestamp with time zone NOT NULL,
    submitted_at timestamp with time zone,
    electricity numeric(10,1),
    water numeric(10,1),
    baseline_electricity numeric(10,1),
    baseline_water numeric(10,1),
    baseline_at timestamp with time zone,
    comparison character varying(8),
    comparison_note character varying(500),
    verify_requested_at timestamp with time zone,
    verify_requested_by bigint,
    visit_at timestamp with time zone,
    verified_at timestamp with time zone,
    verified_by bigint,
    verified_electricity numeric(10,1),
    verified_water numeric(10,1),
    student_comment character varying(500),
    confirm_reason character varying(500),
    finalized_at timestamp with time zone,
    finalized_by bigint,
    utility_from timestamp with time zone,
    cancelled_reason character varying(300),
    late_note character varying(500),
    late_submitted_at timestamp with time zone,
    reminders_sent smallint DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT asg_handover_comparison_check CHECK (((comparison)::text = ANY ((ARRAY['MATCHED'::character varying, 'MINOR'::character varying, 'MAJOR'::character varying])::text[]))),
    CONSTRAINT asg_handover_electricity_check CHECK ((electricity >= (0)::numeric)),
    CONSTRAINT asg_handover_source_check CHECK (((source)::text = ANY ((ARRAY['STUDENT'::character varying, 'VERIFIED'::character varying, 'AUTO'::character varying])::text[]))),
    CONSTRAINT asg_handover_status_check CHECK (((status)::text = ANY ((ARRAY['DRAFT'::character varying, 'SUBMITTED'::character varying, 'VERIFYING'::character varying, 'FINAL'::character varying, 'CANCELLED'::character varying])::text[]))),
    CONSTRAINT asg_handover_verified_electricity_check CHECK ((verified_electricity >= (0)::numeric)),
    CONSTRAINT asg_handover_verified_water_check CHECK ((verified_water >= (0)::numeric)),
    CONSTRAINT asg_handover_water_check CHECK ((water >= (0)::numeric)),
    CONSTRAINT ck_handover_final CHECK ((((status)::text <> 'FINAL'::text) OR ((finalized_at IS NOT NULL) AND (source IS NOT NULL))))
);


--
-- Name: asg_handover_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_handover ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_handover_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_handover_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_handover_item (
    handover_id bigint NOT NULL,
    furniture_item_id bigint NOT NULL,
    condition character varying(10),
    note character varying(300),
    baseline_condition character varying(10),
    baseline_source character varying(12),
    verified_condition character varying(10),
    verified_note character varying(300),
    pre_existing boolean DEFAULT false NOT NULL,
    baseline_at timestamp with time zone,
    CONSTRAINT asg_handover_item_baseline_condition_check CHECK (((baseline_condition)::text = ANY ((ARRAY['GOOD'::character varying, 'WORN'::character varying, 'DAMAGED'::character varying, 'MISSING'::character varying])::text[]))),
    CONSTRAINT asg_handover_item_baseline_source_check CHECK (((baseline_source)::text = ANY ((ARRAY['INSPECTION'::character varying, 'HANDOVER'::character varying, 'CHECK_OUT'::character varying])::text[]))),
    CONSTRAINT asg_handover_item_condition_check CHECK (((condition)::text = ANY ((ARRAY['GOOD'::character varying, 'WORN'::character varying, 'DAMAGED'::character varying, 'MISSING'::character varying])::text[]))),
    CONSTRAINT asg_handover_item_verified_condition_check CHECK (((verified_condition)::text = ANY ((ARRAY['GOOD'::character varying, 'WORN'::character varying, 'DAMAGED'::character varying, 'MISSING'::character varying])::text[])))
);


--
-- Name: asg_handover_photo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_handover_photo (
    id bigint NOT NULL,
    handover_id bigint NOT NULL,
    furniture_item_id bigint,
    file_id bigint NOT NULL,
    taken_by bigint NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL
);


--
-- Name: asg_handover_photo_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_handover_photo ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_handover_photo_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_item_charge; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_item_charge (
    id bigint NOT NULL,
    furniture_item_id bigint NOT NULL,
    baseline_at timestamp with time zone NOT NULL,
    condition character varying(10) NOT NULL,
    source character varying(12) NOT NULL,
    source_id bigint NOT NULL,
    amount bigint NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT asg_item_charge_amount_check CHECK ((amount >= 0)),
    CONSTRAINT asg_item_charge_source_check CHECK (((source)::text = ANY ((ARRAY['CHECK_IN'::character varying, 'MAINTENANCE'::character varying])::text[])))
);


--
-- Name: asg_item_charge_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_item_charge ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_item_charge_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_late_check_in; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_late_check_in (
    id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    reason character varying(500) NOT NULL,
    received_by bigint,
    requested_for date NOT NULL,
    evidence_file_id bigint,
    window_closed_at timestamp with time zone NOT NULL,
    suggested_deadline date,
    status character varying(10) DEFAULT 'PENDING'::character varying NOT NULL,
    deadline date,
    decision_reason character varying(500),
    decided_by bigint,
    decided_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    source character varying(6) DEFAULT 'DESK'::character varying NOT NULL,
    CONSTRAINT asg_late_check_in_source_check CHECK (((source)::text = ANY ((ARRAY['DESK'::character varying, 'ONLINE'::character varying])::text[]))),
    CONSTRAINT asg_late_check_in_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'APPROVED'::character varying, 'REJECTED'::character varying])::text[]))),
    CONSTRAINT ck_late_approved CHECK ((((status)::text <> 'APPROVED'::text) OR (deadline IS NOT NULL))),
    CONSTRAINT ck_late_rejected CHECK ((((status)::text <> 'REJECTED'::text) OR (decision_reason IS NOT NULL)))
);


--
-- Name: asg_late_check_in_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_late_check_in ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_late_check_in_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_proposal_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_proposal_item (
    id bigint NOT NULL,
    run_id bigint NOT NULL,
    application_id bigint NOT NULL,
    building_id bigint,
    bed_id bigint,
    fit numeric(5,4),
    issue_code character varying(40),
    issue_tone character varying(10),
    resolved boolean DEFAULT false NOT NULL,
    resolution_key character varying(40),
    waitlisted boolean DEFAULT false NOT NULL,
    reason character varying(500),
    CONSTRAINT asg_proposal_item_issue_tone_check CHECK (((issue_tone)::text = ANY ((ARRAY['INFO'::character varying, 'WARNING'::character varying, 'DANGER'::character varying])::text[]))),
    CONSTRAINT ck_proposal_waitlist CHECK (((NOT waitlisted) OR (bed_id IS NULL)))
);


--
-- Name: asg_proposal_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_proposal_item ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_proposal_item_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_renewal; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_renewal (
    term_id bigint NOT NULL,
    previous_term_id bigint NOT NULL,
    opened_at timestamp with time zone NOT NULL,
    continuing integer DEFAULT 0 NOT NULL,
    closed_at timestamp with time zone,
    escalated_at timestamp with time zone,
    fees_issued_at timestamp with time zone,
    fees_issued_by bigint,
    fees_closed_at timestamp with time zone,
    CONSTRAINT ck_renewal_fees CHECK (((fees_issued_at IS NULL) = (fees_issued_by IS NULL))),
    CONSTRAINT ck_renewal_terms CHECK ((term_id <> previous_term_id))
);


--
-- Name: asg_room_record; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_room_record (
    id bigint NOT NULL,
    room_id bigint NOT NULL,
    term_id bigint NOT NULL,
    recorded_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    recorded_by bigint NOT NULL
);


--
-- Name: asg_room_record_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_room_record ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_room_record_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_run; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_run (
    id bigint NOT NULL,
    term_id bigint NOT NULL,
    kind character varying(8) NOT NULL,
    status character varying(12) DEFAULT 'RUNNING'::character varying NOT NULL,
    stage smallint DEFAULT 0 NOT NULL,
    matching_snapshot_id bigint NOT NULL,
    started_by bigint NOT NULL,
    started_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    finished_at timestamp with time zone,
    input_count integer DEFAULT 0 NOT NULL,
    proposed_count integer DEFAULT 0 NOT NULL,
    conflict_count integer DEFAULT 0 NOT NULL,
    waitlisted_count integer DEFAULT 0 NOT NULL,
    average_fit numeric(5,4),
    error_message character varying(1000),
    version bigint DEFAULT 0 NOT NULL,
    round smallint DEFAULT 1 NOT NULL,
    CONSTRAINT asg_run_kind_check CHECK (((kind)::text = ANY ((ARRAY['DRY_RUN'::character varying, 'REAL'::character varying, 'ROUND2'::character varying])::text[]))),
    CONSTRAINT asg_run_round_check CHECK ((round = ANY (ARRAY[1, 2]))),
    CONSTRAINT asg_run_stage_check CHECK (((stage >= 0) AND (stage <= 5))),
    CONSTRAINT asg_run_status_check CHECK (((status)::text = ANY ((ARRAY['RUNNING'::character varying, 'PROPOSED'::character varying, 'IN_REVIEW'::character varying, 'COMMITTED'::character varying, 'FAILED'::character varying, 'DISCARDED'::character varying])::text[])))
);


--
-- Name: asg_run_block; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_run_block (
    run_id bigint NOT NULL,
    building_id bigint NOT NULL,
    status character varying(10) DEFAULT 'REVIEW'::character varying NOT NULL,
    submitted_by bigint,
    submitted_at timestamp with time zone,
    decided_by bigint,
    decided_at timestamp with time zone,
    comment character varying(1000),
    committed_at timestamp with time zone,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT asg_run_block_status_check CHECK (((status)::text = ANY ((ARRAY['REVIEW'::character varying, 'SUBMITTED'::character varying, 'APPROVED'::character varying, 'RETURNED'::character varying, 'COMMITTED'::character varying])::text[]))),
    CONSTRAINT ck_run_block_returned CHECK ((((status)::text <> 'RETURNED'::text) OR (comment IS NOT NULL)))
);


--
-- Name: asg_run_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_run ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_run_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_stay; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_stay (
    id bigint NOT NULL,
    student_id bigint NOT NULL,
    first_term_id bigint NOT NULL,
    last_term_id bigint NOT NULL,
    terms_used smallint DEFAULT 1 NOT NULL,
    status character varying(8) DEFAULT 'ACTIVE'::character varying NOT NULL,
    end_kind character varying(12),
    started_at timestamp with time zone NOT NULL,
    ended_at timestamp with time zone,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT asg_stay_end_kind_check CHECK (((end_kind)::text = ANY ((ARRAY['COMPLETED'::character varying, 'ENDED_EARLY'::character varying, 'TERMINATED'::character varying])::text[]))),
    CONSTRAINT asg_stay_status_check CHECK (((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'ENDED'::character varying])::text[]))),
    CONSTRAINT asg_stay_terms_used_check CHECK ((terms_used >= 0)),
    CONSTRAINT ck_stay_ended CHECK ((((status)::text = 'ENDED'::text) = ((ended_at IS NOT NULL) AND (end_kind IS NOT NULL))))
);


--
-- Name: asg_stay_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_stay ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_stay_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: asg_termination; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.asg_termination (
    id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    term_id bigint NOT NULL,
    student_id bigint NOT NULL,
    reason character varying(12) NOT NULL,
    note character varying(500),
    debt bigint,
    status character varying(12) DEFAULT 'NOTICE_SENT'::character varying NOT NULL,
    started_at timestamp with time zone NOT NULL,
    started_by bigint,
    move_out_by date NOT NULL,
    overdue_at timestamp with time zone,
    ended_at timestamp with time zone,
    ended_by bigint,
    cancel_reason character varying(500),
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT asg_termination_debt_check CHECK ((debt >= 0)),
    CONSTRAINT asg_termination_reason_check CHECK (((reason)::text = ANY ((ARRAY['UTILITY_DEBT'::character varying, 'NOT_ENROLLED'::character varying, 'MANAGER'::character varying])::text[]))),
    CONSTRAINT asg_termination_status_check CHECK (((status)::text = ANY ((ARRAY['NOTICE_SENT'::character varying, 'OVERDUE'::character varying, 'CHECKED_OUT'::character varying, 'CANCELLED'::character varying])::text[]))),
    CONSTRAINT ck_termination_cancel CHECK ((((status)::text <> 'CANCELLED'::text) OR (cancel_reason IS NOT NULL))),
    CONSTRAINT ck_termination_ended CHECK ((((status)::text = ANY ((ARRAY['CHECKED_OUT'::character varying, 'CANCELLED'::character varying])::text[])) = (ended_at IS NOT NULL))),
    CONSTRAINT ck_termination_note CHECK ((((reason)::text <> 'MANAGER'::text) OR (note IS NOT NULL))),
    CONSTRAINT ck_termination_overdue CHECK ((((status)::text <> 'OVERDUE'::text) OR (overdue_at IS NOT NULL)))
);


--
-- Name: asg_termination_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.asg_termination ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.asg_termination_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: ast_question; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ast_question (
    user_id bigint NOT NULL,
    asked_at timestamp with time zone NOT NULL
);


--
-- Name: auth_action_token; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_action_token (
    id bigint NOT NULL,
    token_hash character(64) NOT NULL,
    user_id bigint NOT NULL,
    purpose character varying(16) NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    used_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT auth_action_token_purpose_check CHECK (((purpose)::text = ANY ((ARRAY['INVITE'::character varying, 'PASSWORD_RESET'::character varying])::text[])))
);


--
-- Name: auth_action_token_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_action_token ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_action_token_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: auth_consent; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_consent (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    version character varying(20) NOT NULL,
    accepted_at timestamp with time zone DEFAULT public.app_now() NOT NULL
);


--
-- Name: auth_consent_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_consent ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_consent_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: auth_erasure_request; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_erasure_request (
    id bigint NOT NULL,
    student_id bigint NOT NULL,
    reason character varying(500),
    status character varying(10) DEFAULT 'PENDING'::character varying NOT NULL,
    requested_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    decided_at timestamp with time zone,
    decided_by bigint,
    note character varying(500),
    CONSTRAINT auth_erasure_request_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'REJECTED'::character varying, 'COMPLETED'::character varying])::text[]))),
    CONSTRAINT ck_erasure_note CHECK ((((status)::text <> 'REJECTED'::text) OR (note IS NOT NULL)))
);


--
-- Name: auth_erasure_request_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_erasure_request ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_erasure_request_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: auth_rate_event; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_rate_event (
    bucket character varying(24) NOT NULL,
    client character varying(100) NOT NULL,
    at timestamp with time zone NOT NULL
);


--
-- Name: auth_reconciliation; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_reconciliation (
    id bigint NOT NULL,
    term_id bigint NOT NULL,
    kind character varying(8) NOT NULL,
    file_name character varying(200) NOT NULL,
    rows_read integer NOT NULL,
    created_by bigint NOT NULL,
    created_at timestamp with time zone NOT NULL,
    CONSTRAINT auth_reconciliation_kind_check CHECK (((kind)::text = ANY ((ARRAY['ENROLLED'::character varying, 'LEAVERS'::character varying])::text[]))),
    CONSTRAINT auth_reconciliation_rows_read_check CHECK ((rows_read >= 0))
);


--
-- Name: auth_reconciliation_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_reconciliation ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_reconciliation_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: auth_reconciliation_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_reconciliation_item (
    id bigint NOT NULL,
    reconciliation_id bigint NOT NULL,
    grp smallint NOT NULL,
    student_id bigint,
    student_code character varying(20) NOT NULL,
    student_name character varying(150),
    roles character varying(60),
    file_status character varying(12),
    directory_status character varying(12),
    line_no integer,
    status character varying(8) NOT NULL,
    outcome character varying(12),
    note character varying(500),
    resolved_by bigint,
    resolved_at timestamp with time zone,
    CONSTRAINT auth_reconciliation_item_grp_check CHECK (((grp >= 1) AND (grp <= 4))),
    CONSTRAINT auth_reconciliation_item_outcome_check CHECK (((outcome)::text = ANY ((ARRAY['NOT_ENROLLED'::character varying, 'ENROLLED'::character varying, 'SUPERSEDED'::character varying])::text[]))),
    CONSTRAINT auth_reconciliation_item_status_check CHECK (((status)::text = ANY ((ARRAY['OPEN'::character varying, 'RESOLVED'::character varying, 'INFO'::character varying])::text[]))),
    CONSTRAINT ck_reconciliation_open CHECK ((((status)::text = 'OPEN'::text) = ((grp = ANY (ARRAY[1, 2])) AND (resolved_at IS NULL)))),
    CONSTRAINT ck_reconciliation_resolved CHECK ((((status)::text <> 'RESOLVED'::text) OR ((outcome IS NOT NULL) AND (note IS NOT NULL) AND (resolved_by IS NOT NULL))))
);


--
-- Name: auth_reconciliation_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_reconciliation_item ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_reconciliation_item_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: auth_schedule_send; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_schedule_send (
    week_start date NOT NULL,
    building_id bigint NOT NULL,
    sent_at timestamp with time zone NOT NULL,
    sent_by bigint NOT NULL
);


--
-- Name: auth_schedule_week; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_schedule_week (
    week_start date NOT NULL,
    reminded_at timestamp with time zone
);


--
-- Name: auth_session; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_session (
    id bigint NOT NULL,
    token_hash character(64) NOT NULL,
    user_id bigint NOT NULL,
    remember boolean DEFAULT false NOT NULL,
    sign_in_method character varying(10) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    last_used_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    revoked_at timestamp with time zone,
    user_agent character varying(300),
    ip_address character varying(45),
    CONSTRAINT auth_session_sign_in_method_check CHECK (((sign_in_method)::text = ANY ((ARRAY['PASSWORD'::character varying, 'GOOGLE'::character varying])::text[])))
);


--
-- Name: auth_session_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_session ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_session_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: auth_staff_account_request; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_staff_account_request (
    id bigint NOT NULL,
    building_id bigint NOT NULL,
    requested_by bigint NOT NULL,
    name character varying(150) NOT NULL,
    email character varying(254) NOT NULL,
    role character varying(10) NOT NULL,
    status character varying(10) DEFAULT 'PENDING'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    decided_by bigint,
    decided_at timestamp with time zone,
    CONSTRAINT auth_staff_account_request_role_check CHECK (((role)::text = ANY ((ARRAY['STAFF'::character varying, 'MANAGER'::character varying])::text[]))),
    CONSTRAINT auth_staff_account_request_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'APPROVED'::character varying, 'REJECTED'::character varying])::text[])))
);


--
-- Name: auth_staff_account_request_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_staff_account_request ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_staff_account_request_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: auth_staff_activity; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_staff_activity (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    at timestamp with time zone NOT NULL,
    method character varying(10) NOT NULL,
    pattern character varying(200) NOT NULL,
    object_id character varying(100),
    handle character varying(40),
    in_shift boolean NOT NULL,
    role_match boolean NOT NULL,
    acknowledged boolean DEFAULT false NOT NULL,
    status smallint NOT NULL
);


--
-- Name: auth_staff_activity_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.auth_staff_activity_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: auth_staff_activity_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.auth_staff_activity_id_seq OWNED BY public.auth_staff_activity.id;


--
-- Name: auth_staff_profile; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_staff_profile (
    user_id bigint NOT NULL,
    handles text[] DEFAULT '{}'::text[] NOT NULL,
    on_duty boolean DEFAULT false NOT NULL
);


--
-- Name: auth_staff_shift; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_staff_shift (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    weekday smallint NOT NULL,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    CONSTRAINT auth_staff_shift_check CHECK ((start_time <> end_time)),
    CONSTRAINT auth_staff_shift_weekday_check CHECK (((weekday >= 1) AND (weekday <= 7)))
);


--
-- Name: auth_staff_shift_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.auth_staff_shift_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: auth_staff_shift_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.auth_staff_shift_id_seq OWNED BY public.auth_staff_shift.id;


--
-- Name: auth_staff_week; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_staff_week (
    user_id bigint NOT NULL,
    week_start date NOT NULL,
    updated_at timestamp with time zone NOT NULL,
    updated_by bigint NOT NULL,
    CONSTRAINT auth_staff_week_week_start_check CHECK ((EXTRACT(isodow FROM week_start) = (1)::numeric))
);


--
-- Name: auth_staff_week_shift; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_staff_week_shift (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    week_start date NOT NULL,
    weekday smallint NOT NULL,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    CONSTRAINT auth_staff_week_shift_check CHECK ((start_time <> end_time)),
    CONSTRAINT auth_staff_week_shift_weekday_check CHECK (((weekday >= 1) AND (weekday <= 7)))
);


--
-- Name: auth_staff_week_shift_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.auth_staff_week_shift_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: auth_staff_week_shift_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.auth_staff_week_shift_id_seq OWNED BY public.auth_staff_week_shift.id;


--
-- Name: auth_student; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_student (
    user_id bigint NOT NULL,
    student_code character varying(20) NOT NULL,
    gender character(1) NOT NULL,
    date_of_birth date,
    major character varying(100) NOT NULL,
    cohort character varying(10) NOT NULL,
    semester_no smallint,
    hometown character varying(100),
    region character varying(50),
    enrollment_status character varying(12) DEFAULT 'ENROLLED'::character varying NOT NULL,
    priority_groups text[] DEFAULT '{}'::text[] NOT NULL,
    phone character varying(20),
    emergency_name character varying(150),
    emergency_relationship character varying(50),
    emergency_phone character varying(20),
    synced_at timestamp with time zone DEFAULT now() NOT NULL,
    verification character varying(10) DEFAULT 'VERIFIED'::character varying NOT NULL,
    verification_note character varying(500),
    verified_at timestamp with time zone,
    verified_by bigint,
    source character varying(10) DEFAULT 'DIRECTORY'::character varying NOT NULL,
    refund_account_holder character varying(100),
    refund_account_number character varying(30),
    refund_bank character varying(100),
    refund_account_at timestamp with time zone,
    refund_bank_bin character varying(8),
    refund_account_accepted_at timestamp with time zone,
    personal_email character varying(254),
    CONSTRAINT auth_student_gender_check CHECK ((gender = ANY (ARRAY['M'::bpchar, 'F'::bpchar]))),
    CONSTRAINT auth_student_semester_no_check CHECK (((semester_no >= 0) AND (semester_no <= 12))),
    CONSTRAINT ck_student_enrollment CHECK (((enrollment_status)::text = ANY ((ARRAY['ENROLLED'::character varying, 'SUSPENDED'::character varying, 'GRADUATED'::character varying, 'WITHDRAWN'::character varying, 'NOT_ENROLLED'::character varying])::text[]))),
    CONSTRAINT ck_student_source CHECK (((source)::text = ANY ((ARRAY['DIRECTORY'::character varying, 'IMPORT'::character varying, 'SIGN_UP'::character varying])::text[]))),
    CONSTRAINT ck_student_verification CHECK (((verification)::text = ANY ((ARRAY['VERIFIED'::character varying, 'PENDING'::character varying, 'REJECTED'::character varying])::text[])))
);


--
-- Name: auth_student_emergency_contact; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_student_emergency_contact (
    id bigint NOT NULL,
    student_id bigint NOT NULL,
    name character varying(150) NOT NULL,
    relationship character varying(50) NOT NULL,
    phone character varying(20) NOT NULL,
    "position" smallint NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL
);


--
-- Name: auth_student_emergency_contact_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_student_emergency_contact ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_student_emergency_contact_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: auth_student_import; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_student_import (
    id bigint NOT NULL,
    file_name character varying(255) NOT NULL,
    uploaded_by bigint NOT NULL,
    uploaded_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    status character varying(10) DEFAULT 'PREVIEW'::character varying NOT NULL,
    fields text[] NOT NULL,
    mark_missing boolean,
    applied_by bigint,
    applied_at timestamp with time zone,
    created_count integer,
    updated_count integer,
    unchanged_count integer,
    error_count integer,
    verified_count integer,
    marked_count integer,
    CONSTRAINT auth_student_import_status_check CHECK (((status)::text = ANY ((ARRAY['PREVIEW'::character varying, 'APPLIED'::character varying])::text[])))
);


--
-- Name: auth_student_import_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_student_import ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_student_import_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: auth_student_import_row; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_student_import_row (
    id bigint NOT NULL,
    import_id bigint NOT NULL,
    line_no integer NOT NULL,
    student_code character varying(20),
    data jsonb NOT NULL,
    outcome character varying(10) NOT NULL,
    message character varying(500),
    user_id bigint,
    CONSTRAINT auth_student_import_row_outcome_check CHECK (((outcome)::text = ANY ((ARRAY['NEW'::character varying, 'UPDATE'::character varying, 'UNCHANGED'::character varying, 'ERROR'::character varying])::text[])))
);


--
-- Name: auth_student_import_row_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_student_import_row ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_student_import_row_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: auth_user; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_user (
    id bigint NOT NULL,
    email character varying(254) NOT NULL,
    display_name character varying(150) NOT NULL,
    password_hash character varying(100),
    google_sub character varying(64),
    role character varying(10) NOT NULL,
    title character varying(100),
    status character varying(10) DEFAULT 'ACTIVE'::character varying NOT NULL,
    failed_attempts integer DEFAULT 0 NOT NULL,
    locked_until timestamp with time zone,
    last_sign_in_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    locale character varying(2) DEFAULT 'vi'::character varying NOT NULL,
    demo boolean DEFAULT false NOT NULL,
    CONSTRAINT auth_user_failed_attempts_check CHECK ((failed_attempts >= 0)),
    CONSTRAINT auth_user_role_check CHECK (((role)::text = ANY ((ARRAY['STUDENT'::character varying, 'STAFF'::character varying, 'MANAGER'::character varying, 'ADMIN'::character varying])::text[]))),
    CONSTRAINT auth_user_status_check CHECK (((status)::text = ANY ((ARRAY['INVITED'::character varying, 'ACTIVE'::character varying, 'DISABLED'::character varying])::text[]))),
    CONSTRAINT ck_user_locale CHECK (((locale)::text = ANY ((ARRAY['vi'::character varying, 'en'::character varying])::text[])))
);


--
-- Name: auth_user_block; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.auth_user_block (
    user_id bigint NOT NULL,
    building_id bigint NOT NULL
);


--
-- Name: auth_user_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.auth_user ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.auth_user_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: bil_bank_transaction_archive; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_bank_transaction_archive (
    id bigint NOT NULL,
    provider character varying(10) NOT NULL,
    provider_txn_id character varying(40) NOT NULL,
    gateway character varying(50),
    account_number character varying(30),
    transaction_at timestamp with time zone NOT NULL,
    transfer_type character varying(3) NOT NULL,
    amount bigint NOT NULL,
    content character varying(500),
    code character varying(40),
    reference_code character varying(60),
    raw jsonb NOT NULL,
    received_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    match_status character varying(16) DEFAULT 'PENDING'::character varying NOT NULL,
    invoice_id bigint,
    processed_at timestamp with time zone,
    CONSTRAINT bil_bank_transaction_amount_check CHECK ((amount >= 0)),
    CONSTRAINT bil_bank_transaction_match_status_check CHECK (((match_status)::text = ANY ((ARRAY['PENDING'::character varying, 'MATCHED'::character varying, 'UNMATCHED'::character varying, 'AMOUNT_MISMATCH'::character varying, 'ALREADY_PAID'::character varying, 'IGNORED'::character varying])::text[]))),
    CONSTRAINT bil_bank_transaction_provider_check CHECK (((provider)::text = ANY ((ARRAY['SEPAY'::character varying, 'MOCK'::character varying])::text[]))),
    CONSTRAINT bil_bank_transaction_transfer_type_check CHECK (((transfer_type)::text = ANY ((ARRAY['in'::character varying, 'out'::character varying])::text[])))
);


--
-- Name: TABLE bil_bank_transaction_archive; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.bil_bank_transaction_archive IS 'SePay webhook inbox until Change Specification v2 phase 5 (ADR-22); read-only archive';


--
-- Name: bil_bank_transaction_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.bil_bank_transaction_archive ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bil_bank_transaction_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: bil_deferred_utility; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_deferred_utility (
    id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    student_id bigint NOT NULL,
    period_id bigint NOT NULL,
    room_id bigint NOT NULL,
    amount bigint NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    settled_at timestamp with time zone,
    CONSTRAINT bil_deferred_utility_amount_check CHECK ((amount >= 0))
);


--
-- Name: bil_deferred_utility_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.bil_deferred_utility ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bil_deferred_utility_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: bil_invoice; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_invoice (
    id bigint NOT NULL,
    code character varying(24) NOT NULL,
    term_id bigint NOT NULL,
    student_id bigint NOT NULL,
    application_id bigint,
    allocation_id bigint,
    type character varying(12) NOT NULL,
    title character varying(150) NOT NULL,
    amount bigint NOT NULL,
    status character varying(22) DEFAULT 'UNPAID'::character varying NOT NULL,
    lines jsonb,
    breakdown jsonb,
    utility_deposit bigint DEFAULT 0 NOT NULL,
    transfer_content character varying(30) NOT NULL,
    qr_expires_at timestamp with time zone,
    issued_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    due_at timestamp with time zone NOT NULL,
    paid_at timestamp with time zone,
    payment_method character varying(10),
    reminded_at timestamp with time zone,
    voided_reason character varying(300),
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    reference character varying(60),
    student_name character varying(150) NOT NULL,
    student_code character varying(20) NOT NULL,
    gender character(1) NOT NULL,
    building_id bigint,
    reminders_sent smallint DEFAULT 0 NOT NULL,
    CONSTRAINT bil_invoice_amount_check CHECK ((amount > 0)),
    CONSTRAINT bil_invoice_gender_check CHECK ((gender = ANY (ARRAY['M'::bpchar, 'F'::bpchar]))),
    CONSTRAINT bil_invoice_reminders_sent_check CHECK (((reminders_sent >= 0) AND (reminders_sent <= 2))),
    CONSTRAINT bil_invoice_status_check CHECK (((status)::text = ANY ((ARRAY['UPCOMING'::character varying, 'UNPAID'::character varying, 'AWAITING_CONFIRMATION'::character varying, 'PAID'::character varying, 'OVERDUE'::character varying, 'REFUNDED'::character varying, 'VOID'::character varying])::text[]))),
    CONSTRAINT bil_invoice_utility_deposit_check CHECK ((utility_deposit >= 0)),
    CONSTRAINT ck_invoice_paid CHECK ((((status)::text = ANY ((ARRAY['PAID'::character varying, 'REFUNDED'::character varying])::text[])) = (paid_at IS NOT NULL))),
    CONSTRAINT ck_invoice_payment_method CHECK (((payment_method)::text = ANY ((ARRAY['VIETQR'::character varying, 'MANUAL'::character varying, 'TRANSFER'::character varying])::text[]))),
    CONSTRAINT ck_invoice_type CHECK (((type)::text = ANY ((ARRAY['DEPOSIT'::character varying, 'BALANCE'::character varying, 'UTILITY'::character varying, 'ROOM_CHANGE'::character varying, 'DAMAGE'::character varying, 'TERM_FEE'::character varying])::text[])))
);


--
-- Name: bil_invoice_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.bil_invoice ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bil_invoice_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: bil_meter_cut; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_meter_cut (
    id bigint NOT NULL,
    room_id bigint NOT NULL,
    cut_date date NOT NULL,
    electricity numeric(10,1) NOT NULL,
    water numeric(10,1) NOT NULL,
    reason character varying(12) NOT NULL,
    allocation_id bigint,
    recorded_by bigint,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT ck_meter_cut_reason CHECK (((reason)::text = ANY ((ARRAY['CHECK_IN'::character varying, 'CHECK_OUT'::character varying, 'ROOM_CHANGE'::character varying, 'SWAP'::character varying, 'MOVE'::character varying, 'TURNOVER'::character varying])::text[])))
);


--
-- Name: bil_meter_cut_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.bil_meter_cut ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bil_meter_cut_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: bil_meter_period; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_meter_period (
    id bigint NOT NULL,
    building_id bigint NOT NULL,
    label character varying(30) NOT NULL,
    period_start date NOT NULL,
    period_end date NOT NULL,
    due_at timestamp with time zone NOT NULL,
    closed_at timestamp with time zone,
    closed_by bigint,
    reminded_on date,
    CONSTRAINT ck_meter_period CHECK ((period_start < period_end))
);


--
-- Name: bil_meter_period_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.bil_meter_period ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bil_meter_period_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: bil_meter_reading; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_meter_reading (
    id bigint NOT NULL,
    period_id bigint NOT NULL,
    room_id bigint NOT NULL,
    electricity_prev numeric(10,1) NOT NULL,
    electricity_curr numeric(10,1),
    water_prev numeric(10,1) NOT NULL,
    water_curr numeric(10,1),
    status character varying(12) DEFAULT 'MISSING'::character varying NOT NULL,
    entered_by bigint,
    entered_at timestamp with time zone,
    confirmed_by bigint,
    confirmed_at timestamp with time zone,
    CONSTRAINT bil_meter_reading_status_check CHECK (((status)::text = ANY ((ARRAY['MISSING'::character varying, 'ENTERED'::character varying, 'CHECK_VALUE'::character varying, 'CONFIRMED'::character varying])::text[]))),
    CONSTRAINT ck_meter_monotonic CHECK ((((electricity_curr IS NULL) OR (electricity_curr >= electricity_prev)) AND ((water_curr IS NULL) OR (water_curr >= water_prev))))
);


--
-- Name: bil_meter_reading_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.bil_meter_reading ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bil_meter_reading_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: bil_no_check_out_settlement; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_no_check_out_settlement (
    allocation_id bigint NOT NULL,
    settled_at timestamp with time zone DEFAULT public.app_now() NOT NULL
);


--
-- Name: bil_payment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_payment (
    id bigint NOT NULL,
    invoice_id bigint NOT NULL,
    amount bigint NOT NULL,
    method character varying(10) NOT NULL,
    status character varying(10) DEFAULT 'CONFIRMED'::character varying NOT NULL,
    bank_transaction_id bigint,
    reference character varying(60),
    receipt_file_id bigint,
    paid_at timestamp with time zone NOT NULL,
    confirmed_by bigint,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    claim_id bigint,
    CONSTRAINT bil_payment_amount_check CHECK ((amount > 0)),
    CONSTRAINT bil_payment_status_check CHECK (((status)::text = ANY ((ARRAY['CONFIRMED'::character varying, 'REVERSED'::character varying])::text[]))),
    CONSTRAINT ck_payment_method CHECK (((method)::text = ANY ((ARRAY['VIETQR'::character varying, 'MANUAL'::character varying, 'TRANSFER'::character varying])::text[]))),
    CONSTRAINT ck_payment_source CHECK (((((method)::text = 'VIETQR'::text) AND (bank_transaction_id IS NOT NULL)) OR (((method)::text = 'MANUAL'::text) AND (confirmed_by IS NOT NULL) AND (reference IS NOT NULL)) OR (((method)::text = 'TRANSFER'::text) AND (claim_id IS NOT NULL) AND (confirmed_by IS NOT NULL))))
);


--
-- Name: bil_payment_claim; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_payment_claim (
    id bigint NOT NULL,
    invoice_id bigint NOT NULL,
    student_id bigint NOT NULL,
    claimed_at timestamp with time zone NOT NULL,
    claimed_by bigint NOT NULL,
    reference character varying(60),
    time_left_seconds bigint NOT NULL,
    status character varying(10) DEFAULT 'CLAIMED'::character varying NOT NULL,
    decided_by bigint,
    decided_at timestamp with time zone,
    reason character varying(500),
    receipt_file_id bigint,
    CONSTRAINT bil_payment_claim_status_check CHECK (((status)::text = ANY ((ARRAY['CLAIMED'::character varying, 'CONFIRMED'::character varying, 'REJECTED'::character varying])::text[]))),
    CONSTRAINT bil_payment_claim_time_left_seconds_check CHECK ((time_left_seconds >= 0)),
    CONSTRAINT ck_claim_decided CHECK ((((status)::text = 'CLAIMED'::text) = (decided_at IS NULL))),
    CONSTRAINT ck_claim_rejected CHECK ((((status)::text <> 'REJECTED'::text) OR (reason IS NOT NULL)))
);


--
-- Name: bil_payment_claim_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.bil_payment_claim ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bil_payment_claim_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: bil_payment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.bil_payment ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bil_payment_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: bil_refund; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_refund (
    id bigint NOT NULL,
    term_id bigint NOT NULL,
    student_id bigint NOT NULL,
    building_id bigint,
    source_type character varying(20) NOT NULL,
    source_id bigint,
    reason character varying(300) NOT NULL,
    rule_id bigint,
    paid_amount bigint NOT NULL,
    amount bigint NOT NULL,
    exception boolean DEFAULT false NOT NULL,
    status character varying(10) DEFAULT 'PENDING'::character varying NOT NULL,
    note character varying(500),
    decided_by bigint,
    decided_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    student_name character varying(150) NOT NULL,
    student_code character varying(20) NOT NULL,
    gender character(1) NOT NULL,
    invoice_id bigint,
    account_reminded_at timestamp with time zone,
    paid_reference character varying(100),
    paid_at timestamp with time zone,
    paid_by bigint,
    CONSTRAINT bil_refund_amount_check CHECK ((amount >= 0)),
    CONSTRAINT bil_refund_gender_check CHECK ((gender = ANY (ARRAY['M'::bpchar, 'F'::bpchar]))),
    CONSTRAINT bil_refund_paid_amount_check CHECK ((paid_amount >= 0)),
    CONSTRAINT bil_refund_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'APPROVED'::character varying, 'REJECTED'::character varying, 'PAID'::character varying])::text[]))),
    CONSTRAINT ck_refund_amount CHECK ((amount <= paid_amount)),
    CONSTRAINT ck_refund_exception_note CHECK (((NOT (exception AND ((status)::text = 'APPROVED'::text))) OR (note IS NOT NULL))),
    CONSTRAINT ck_refund_note CHECK ((((status)::text <> 'REJECTED'::text) OR (note IS NOT NULL))),
    CONSTRAINT ck_refund_source CHECK (((source_type)::text = ANY ((ARRAY['APPLICATION_CANCEL'::character varying, 'CHECK_OUT'::character varying, 'ROOM_CHANGE'::character varying, 'OTHER'::character varying, 'FORFEIT'::character varying, 'TERMINATION'::character varying, 'ROOM_CLASS'::character varying])::text[])))
);


--
-- Name: bil_refund_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.bil_refund ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bil_refund_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: bil_utility_warning; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bil_utility_warning (
    id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    student_id bigint NOT NULL,
    term_id bigint NOT NULL,
    building_id bigint,
    level character varying(5) NOT NULL,
    invoice_id bigint NOT NULL,
    overdue_count integer NOT NULL,
    debt bigint NOT NULL,
    terminate_on date,
    issued_at timestamp with time zone NOT NULL,
    closed_at timestamp with time zone,
    closed_reason character varying(10),
    CONSTRAINT bil_utility_warning_closed_reason_check CHECK (((closed_reason)::text = ANY ((ARRAY['PAID'::character varying, 'TERMINATED'::character varying, 'ENDED'::character varying])::text[]))),
    CONSTRAINT bil_utility_warning_debt_check CHECK ((debt >= 0)),
    CONSTRAINT bil_utility_warning_level_check CHECK (((level)::text = ANY ((ARRAY['FIRST'::character varying, 'FINAL'::character varying])::text[]))),
    CONSTRAINT bil_utility_warning_overdue_count_check CHECK ((overdue_count >= 0)),
    CONSTRAINT ck_warning_closed CHECK (((closed_at IS NULL) = (closed_reason IS NULL))),
    CONSTRAINT ck_warning_final CHECK ((((level)::text = 'FINAL'::text) = (terminate_on IS NOT NULL)))
);


--
-- Name: bil_utility_warning_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.bil_utility_warning ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.bil_utility_warning_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cfg_block_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_block_settings (
    building_id bigint NOT NULL,
    desk_opens time without time zone NOT NULL,
    desk_closes time without time zone NOT NULL,
    visit_from time without time zone NOT NULL,
    visit_until time without time zone NOT NULL,
    quiet_from time without time zone NOT NULL,
    house_rules text DEFAULT ''::text NOT NULL,
    edited_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    edited_by bigint,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT ck_block_desk CHECK ((desk_opens < desk_closes)),
    CONSTRAINT ck_block_visit CHECK ((visit_from < visit_until))
);


--
-- Name: cfg_eligibility_criterion; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_eligibility_criterion (
    key character varying(40) NOT NULL,
    title character varying(150) NOT NULL,
    note character varying(300),
    enabled boolean DEFAULT true NOT NULL,
    sort_order smallint DEFAULT 0 NOT NULL
);


--
-- Name: cfg_fee_policy; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_fee_policy (
    id smallint DEFAULT 1 NOT NULL,
    deposit_percent numeric(5,2) NOT NULL,
    deposit_hours integer NOT NULL,
    balance_days integer NOT NULL,
    policy_confirmed boolean DEFAULT false NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_by bigint,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT cfg_fee_policy_balance_days_check CHECK ((balance_days > 0)),
    CONSTRAINT cfg_fee_policy_deposit_hours_check CHECK ((deposit_hours > 0)),
    CONSTRAINT cfg_fee_policy_deposit_percent_check CHECK (((deposit_percent > (0)::numeric) AND (deposit_percent <= (100)::numeric))),
    CONSTRAINT cfg_fee_policy_id_check CHECK ((id = 1))
);


--
-- Name: cfg_lookup; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_lookup (
    list_key character varying(40) NOT NULL,
    code character varying(40) NOT NULL,
    label character varying(150) NOT NULL,
    sort_order smallint DEFAULT 0 NOT NULL,
    active boolean DEFAULT true NOT NULL
);


--
-- Name: cfg_matching_snapshot; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_matching_snapshot (
    id bigint NOT NULL,
    label character varying(20) NOT NULL,
    hard_constraints jsonb NOT NULL,
    criteria_order jsonb NOT NULL,
    weights jsonb NOT NULL,
    boost numeric(4,2) NOT NULL,
    active boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    created_by bigint,
    CONSTRAINT cfg_matching_snapshot_boost_check CHECK (((boost >= (1)::numeric) AND (boost <= (5)::numeric)))
);


--
-- Name: cfg_matching_snapshot_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.cfg_matching_snapshot ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.cfg_matching_snapshot_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cfg_parameter; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_parameter (
    key character varying(60) NOT NULL,
    section character varying(60) NOT NULL,
    label character varying(150) NOT NULL,
    value_type character varying(10) NOT NULL,
    value character varying(500) NOT NULL,
    helper character varying(300),
    options jsonb,
    sort_order smallint DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_by bigint,
    settings_group character varying(20),
    used_in character varying(300),
    CONSTRAINT cfg_parameter_settings_group_check CHECK (((settings_group)::text = ANY ((ARRAY['DEADLINES'::character varying, 'REFUNDS'::character varying, 'STAY'::character varying])::text[]))),
    CONSTRAINT cfg_parameter_value_type_check CHECK (((value_type)::text = ANY ((ARRAY['INT'::character varying, 'DECIMAL'::character varying, 'BOOL'::character varying, 'TEXT'::character varying, 'CHOICE'::character varying])::text[])))
);


--
-- Name: cfg_priority_group; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_priority_group (
    id bigint NOT NULL,
    key character varying(40) NOT NULL,
    title character varying(150) NOT NULL,
    note character varying(300),
    applied boolean DEFAULT true NOT NULL,
    sort_order smallint DEFAULT 0 NOT NULL
);


--
-- Name: cfg_priority_group_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.cfg_priority_group ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.cfg_priority_group_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cfg_refund_rule; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_refund_rule (
    id bigint NOT NULL,
    trigger_code character varying(40) NOT NULL,
    description character varying(200) NOT NULL,
    refund_percent numeric(5,2) NOT NULL,
    approver_role character varying(10) NOT NULL,
    active boolean DEFAULT true NOT NULL,
    sort_order smallint DEFAULT 0 NOT NULL,
    CONSTRAINT cfg_refund_rule_approver_role_check CHECK (((approver_role)::text = ANY ((ARRAY['SYSTEM'::character varying, 'STAFF'::character varying, 'MANAGER'::character varying, 'ADMIN'::character varying])::text[]))),
    CONSTRAINT cfg_refund_rule_refund_percent_check CHECK (((refund_percent >= (0)::numeric) AND (refund_percent <= (100)::numeric)))
);


--
-- Name: cfg_refund_rule_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.cfg_refund_rule ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.cfg_refund_rule_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cfg_room_class; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_room_class (
    id bigint NOT NULL,
    name character varying(50) NOT NULL,
    surcharge_rate numeric(5,4) NOT NULL,
    amenities text[] DEFAULT '{}'::text[] NOT NULL,
    status character varying(8) DEFAULT 'ACTIVE'::character varying NOT NULL,
    sort_order smallint DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT cfg_room_class_status_check CHECK (((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'INACTIVE'::character varying])::text[]))),
    CONSTRAINT cfg_room_class_surcharge_rate_check CHECK (((surcharge_rate >= (0)::numeric) AND (surcharge_rate <= (5)::numeric)))
);


--
-- Name: cfg_room_class_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.cfg_room_class ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.cfg_room_class_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cfg_room_type; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_room_type (
    id bigint NOT NULL,
    name character varying(50) NOT NULL,
    beds smallint NOT NULL,
    base_price bigint NOT NULL,
    roommate_selection character varying(6) DEFAULT 'AUTO'::character varying NOT NULL,
    description character varying(500),
    status character varying(8) DEFAULT 'ACTIVE'::character varying NOT NULL,
    sort_order smallint DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT cfg_room_type_base_price_check CHECK ((base_price > 0)),
    CONSTRAINT cfg_room_type_beds_check CHECK (((beds >= 1) AND (beds <= 12))),
    CONSTRAINT cfg_room_type_roommate_selection_check CHECK (((roommate_selection)::text = ANY ((ARRAY['AUTO'::character varying, 'MUTUAL'::character varying])::text[]))),
    CONSTRAINT cfg_room_type_status_check CHECK (((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'INACTIVE'::character varying])::text[]))),
    CONSTRAINT ck_room_type_mutual CHECK ((((roommate_selection)::text = 'AUTO'::text) OR (beds = 2)))
);


--
-- Name: cfg_room_type_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.cfg_room_type ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.cfg_room_type_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cfg_term; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_term (
    id bigint NOT NULL,
    code character varying(20) NOT NULL,
    name character varying(100) NOT NULL,
    status character varying(10) DEFAULT 'DRAFT'::character varying NOT NULL,
    stay_start date NOT NULL,
    stay_end date NOT NULL,
    registration_opens_at timestamp with time zone,
    registration_closes_at timestamp with time zone,
    results_published_at timestamp with time zone,
    roommate_hours integer,
    deposit_hours integer,
    balance_due_at timestamp with time zone,
    check_in_start date,
    check_in_end date,
    check_out_by date,
    published_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    publish_at timestamp with time zone,
    requests_open_at timestamp with time zone,
    requests_close_at timestamp with time zone,
    decisions_due_at timestamp with time zone,
    reconciliation_due_at timestamp with time zone,
    fees_issue_at timestamp with time zone,
    fees_due_at timestamp with time zone,
    reserved_new_percent numeric(5,2) DEFAULT 0 NOT NULL,
    deposit_percent numeric(5,2),
    utility_deposit bigint,
    matching_snapshot_id bigint,
    eligibility_keys jsonb,
    priority_group_keys jsonb,
    house_rules text,
    faq jsonb DEFAULT '[]'::jsonb NOT NULL,
    documents jsonb DEFAULT '[]'::jsonb NOT NULL,
    wizard_step smallint DEFAULT 7 NOT NULL,
    change_reasons jsonb DEFAULT '{}'::jsonb NOT NULL,
    round2_closes_at timestamp with time zone,
    round2_results_by timestamp with time zone,
    round1_published_at timestamp with time zone,
    round2_published_at timestamp with time zone,
    round1_warned_at timestamp with time zone,
    round2_warned_at timestamp with time zone,
    CONSTRAINT cfg_term_deposit_hours_check CHECK ((deposit_hours > 0)),
    CONSTRAINT cfg_term_deposit_percent_check CHECK (((deposit_percent > (0)::numeric) AND (deposit_percent <= (100)::numeric))),
    CONSTRAINT cfg_term_reserved_new_percent_check CHECK (((reserved_new_percent >= (0)::numeric) AND (reserved_new_percent <= (100)::numeric))),
    CONSTRAINT cfg_term_roommate_hours_check CHECK ((roommate_hours > 0)),
    CONSTRAINT cfg_term_status_check CHECK (((status)::text = ANY ((ARRAY['DRAFT'::character varying, 'PUBLISHED'::character varying, 'CLOSED'::character varying])::text[]))),
    CONSTRAINT cfg_term_utility_deposit_check CHECK ((utility_deposit >= 0)),
    CONSTRAINT cfg_term_wizard_step_check CHECK (((wizard_step >= 1) AND (wizard_step <= 7))),
    CONSTRAINT ck_term_checkin CHECK (((check_in_start <= check_in_end) AND (check_in_end <= stay_end))),
    CONSTRAINT ck_term_checkout CHECK ((check_out_by >= stay_start)),
    CONSTRAINT ck_term_published_complete CHECK ((((status)::text = 'DRAFT'::text) OR ((registration_opens_at IS NOT NULL) AND (registration_closes_at IS NOT NULL) AND (results_published_at IS NOT NULL) AND (roommate_hours IS NOT NULL) AND (deposit_hours IS NOT NULL) AND (balance_due_at IS NOT NULL) AND (check_in_start IS NOT NULL) AND (check_in_end IS NOT NULL) AND (check_out_by IS NOT NULL)))),
    CONSTRAINT ck_term_registration CHECK (((registration_opens_at < registration_closes_at) AND (registration_closes_at <= results_published_at))),
    CONSTRAINT ck_term_renewal_complete CHECK (((num_nulls(publish_at, requests_open_at, requests_close_at, decisions_due_at, reconciliation_due_at, fees_issue_at, fees_due_at) = ANY (ARRAY[0, 7])) OR ((status)::text = 'DRAFT'::text))),
    CONSTRAINT ck_term_stay CHECK ((stay_start < stay_end))
);


--
-- Name: cfg_term_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.cfg_term ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.cfg_term_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cfg_term_price; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_term_price (
    term_id bigint NOT NULL,
    room_type_id bigint NOT NULL,
    room_class_id bigint NOT NULL,
    price bigint NOT NULL,
    CONSTRAINT cfg_term_price_price_check CHECK ((price > 0))
);


--
-- Name: cfg_term_request; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_term_request (
    id bigint NOT NULL,
    code character varying(20) NOT NULL,
    term_name character varying(100) NOT NULL,
    stay_start date NOT NULL,
    stay_end date NOT NULL,
    proposal jsonb NOT NULL,
    notes character varying(2000),
    status character varying(14) DEFAULT 'SUBMITTED'::character varying NOT NULL,
    requested_by bigint NOT NULL,
    term_id bigint,
    decision_note character varying(1000),
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT cfg_term_request_status_check CHECK (((status)::text = ANY ((ARRAY['SUBMITTED'::character varying, 'IN_PROGRESS'::character varying, 'NEEDS_CHANGES'::character varying, 'DONE'::character varying, 'REJECTED'::character varying])::text[]))),
    CONSTRAINT ck_term_request_done CHECK ((((status)::text <> 'DONE'::text) OR (term_id IS NOT NULL))),
    CONSTRAINT ck_term_request_stay CHECK ((stay_start < stay_end))
);


--
-- Name: cfg_term_request_event; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_term_request_event (
    id bigint NOT NULL,
    request_id bigint NOT NULL,
    kind character varying(14) NOT NULL,
    actor_id bigint,
    note character varying(2000),
    at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT cfg_term_request_event_kind_check CHECK (((kind)::text = ANY ((ARRAY['SUBMITTED'::character varying, 'UPDATED'::character varying, 'COMMENT'::character varying, 'IN_PROGRESS'::character varying, 'NEEDS_CHANGES'::character varying, 'REJECTED'::character varying, 'BUILT'::character varying, 'DONE'::character varying])::text[])))
);


--
-- Name: cfg_term_request_event_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.cfg_term_request_event ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.cfg_term_request_event_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cfg_term_request_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.cfg_term_request ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.cfg_term_request_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cfg_utility_policy; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cfg_utility_policy (
    id smallint DEFAULT 1 NOT NULL,
    price_kwh bigint NOT NULL,
    price_m3 bigint NOT NULL,
    reading_day smallint NOT NULL,
    payment_due_days smallint NOT NULL,
    rounding character varying(20) NOT NULL,
    overdue_reminder character varying(20) NOT NULL,
    estimate_monthly bigint NOT NULL,
    months_held smallint NOT NULL,
    block_changes_when_overdue boolean DEFAULT true NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_by bigint,
    version bigint DEFAULT 0 NOT NULL,
    free_kwh_per_person integer DEFAULT 0 NOT NULL,
    free_m3_per_person integer DEFAULT 0 NOT NULL,
    CONSTRAINT cfg_utility_policy_estimate_monthly_check CHECK ((estimate_monthly >= 0)),
    CONSTRAINT cfg_utility_policy_free_kwh_per_person_check CHECK ((free_kwh_per_person >= 0)),
    CONSTRAINT cfg_utility_policy_free_m3_per_person_check CHECK ((free_m3_per_person >= 0)),
    CONSTRAINT cfg_utility_policy_id_check CHECK ((id = 1)),
    CONSTRAINT cfg_utility_policy_months_held_check CHECK ((months_held >= 0)),
    CONSTRAINT cfg_utility_policy_payment_due_days_check CHECK ((payment_due_days > 0)),
    CONSTRAINT cfg_utility_policy_price_kwh_check CHECK ((price_kwh >= 0)),
    CONSTRAINT cfg_utility_policy_price_m3_check CHECK ((price_m3 >= 0)),
    CONSTRAINT cfg_utility_policy_reading_day_check CHECK (((reading_day >= 1) AND (reading_day <= 28)))
);


--
-- Name: inv_asset_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.inv_asset_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: inv_bed; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_bed (
    id bigint NOT NULL,
    room_id bigint NOT NULL,
    label character varying(4) NOT NULL,
    status character varying(16) DEFAULT 'IN_SERVICE'::character varying NOT NULL,
    CONSTRAINT inv_bed_status_check CHECK (((status)::text = ANY ((ARRAY['IN_SERVICE'::character varying, 'OUT_OF_SERVICE'::character varying, 'RETIRED'::character varying])::text[])))
);


--
-- Name: inv_bed_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.inv_bed ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.inv_bed_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: inv_building; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_building (
    id bigint NOT NULL,
    code character varying(10) NOT NULL,
    name character varying(100) NOT NULL,
    gender character(1) NOT NULL,
    status character varying(8) DEFAULT 'ACTIVE'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT inv_building_gender_check CHECK ((gender = ANY (ARRAY['M'::bpchar, 'F'::bpchar]))),
    CONSTRAINT inv_building_status_check CHECK (((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'INACTIVE'::character varying])::text[])))
);


--
-- Name: inv_building_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.inv_building ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.inv_building_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: inv_door_code; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_door_code (
    id bigint NOT NULL,
    room_id bigint NOT NULL,
    code_cipher character varying(100) NOT NULL,
    status character varying(10) NOT NULL,
    source character varying(8) NOT NULL,
    proposed_by bigint NOT NULL,
    proposed_at timestamp with time zone NOT NULL,
    confirmed_by bigint,
    confirmed_at timestamp with time zone,
    ended_at timestamp with time zone,
    CONSTRAINT ck_door_code_confirmed CHECK ((((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'RETIRED'::character varying])::text[])) = (confirmed_at IS NOT NULL))),
    CONSTRAINT ck_door_code_ended CHECK ((((status)::text = ANY ((ARRAY['RETIRED'::character varying, 'CANCELLED'::character varying])::text[])) = (ended_at IS NOT NULL))),
    CONSTRAINT inv_door_code_source_check CHECK (((source)::text = ANY ((ARRAY['MANUAL'::character varying, 'RANDOM'::character varying, 'IMPORT'::character varying])::text[]))),
    CONSTRAINT inv_door_code_status_check CHECK (((status)::text = ANY ((ARRAY['PROPOSED'::character varying, 'ACTIVE'::character varying, 'RETIRED'::character varying, 'CANCELLED'::character varying])::text[])))
);


--
-- Name: inv_door_code_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.inv_door_code ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.inv_door_code_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: inv_door_code_task; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_door_code_task (
    id bigint NOT NULL,
    room_id bigint NOT NULL,
    reason character varying(12) NOT NULL,
    created_at timestamp with time zone NOT NULL,
    done_at timestamp with time zone,
    door_code_id bigint,
    CONSTRAINT ck_door_task_done CHECK (((done_at IS NULL) = (door_code_id IS NULL))),
    CONSTRAINT ck_door_task_reason CHECK (((reason)::text = ANY ((ARRAY['CHECK_OUT'::character varying, 'MOVE_OUT'::character varying, 'TERMINATION'::character varying])::text[])))
);


--
-- Name: inv_door_code_task_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.inv_door_code_task ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.inv_door_code_task_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: inv_floor; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_floor (
    id bigint NOT NULL,
    building_id bigint NOT NULL,
    floor_no smallint NOT NULL,
    room_class_id bigint,
    CONSTRAINT inv_floor_floor_no_check CHECK (((floor_no >= 0) AND (floor_no <= 60)))
);


--
-- Name: inv_floor_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.inv_floor ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.inv_floor_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: inv_floor_layout; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_floor_layout (
    floor_id bigint NOT NULL,
    room_type_id bigint NOT NULL,
    room_count smallint NOT NULL,
    CONSTRAINT inv_floor_layout_room_count_check CHECK (((room_count >= 0) AND (room_count <= 200)))
);


--
-- Name: inv_furniture_condition; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_furniture_condition (
    code character varying(16) NOT NULL,
    name character varying(60) NOT NULL,
    name_vi character varying(60) NOT NULL,
    value_percent smallint NOT NULL,
    sort_order smallint NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT inv_furniture_condition_value_percent_check CHECK (((value_percent >= 0) AND (value_percent <= 100)))
);


--
-- Name: inv_furniture_event; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_furniture_event (
    id bigint NOT NULL,
    item_id bigint NOT NULL,
    kind character varying(10) NOT NULL,
    from_value character varying(40),
    to_value character varying(40) NOT NULL,
    reason character varying(500),
    by_user bigint NOT NULL,
    at timestamp with time zone NOT NULL,
    CONSTRAINT inv_furniture_event_kind_check CHECK (((kind)::text = ANY ((ARRAY['REGISTERED'::character varying, 'STATUS'::character varying, 'MOVED'::character varying, 'REPAIR'::character varying])::text[])))
);


--
-- Name: inv_furniture_event_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.inv_furniture_event ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.inv_furniture_event_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: inv_furniture_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_furniture_item (
    id bigint NOT NULL,
    asset_code character varying(30) NOT NULL,
    furniture_type_id bigint NOT NULL,
    status character varying(10) NOT NULL,
    room_id bigint,
    store_building_id bigint,
    note character varying(500),
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    bed_id bigint,
    condition character varying(10) DEFAULT 'GOOD'::character varying NOT NULL,
    CONSTRAINT ck_furniture_in_store CHECK ((((status)::text <> 'IN_STORE'::text) OR (store_building_id IS NOT NULL))),
    CONSTRAINT ck_furniture_in_use CHECK ((((status)::text <> 'IN_USE'::text) OR (room_id IS NOT NULL))),
    CONSTRAINT ck_furniture_location CHECK (((room_id IS NULL) <> (store_building_id IS NULL))),
    CONSTRAINT inv_furniture_item_condition_check CHECK (((condition)::text = ANY ((ARRAY['GOOD'::character varying, 'WORN'::character varying, 'DAMAGED'::character varying, 'MISSING'::character varying])::text[]))),
    CONSTRAINT inv_furniture_item_status_check CHECK (((status)::text = ANY ((ARRAY['IN_USE'::character varying, 'BROKEN'::character varying, 'IN_REPAIR'::character varying, 'IN_STORE'::character varying, 'DISPOSED'::character varying])::text[])))
);


--
-- Name: inv_furniture_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.inv_furniture_item ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.inv_furniture_item_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: inv_furniture_move; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_furniture_move (
    id bigint NOT NULL,
    item_id bigint NOT NULL,
    from_room_id bigint,
    from_store_building_id bigint,
    to_room_id bigint,
    to_store_building_id bigint,
    reason character varying(300) NOT NULL,
    status character varying(10) NOT NULL,
    created_by bigint NOT NULL,
    created_at timestamp with time zone NOT NULL,
    closed_by bigint,
    closed_at timestamp with time zone,
    CONSTRAINT ck_move_closed CHECK ((((status)::text = 'PLANNED'::text) = (closed_at IS NULL))),
    CONSTRAINT ck_move_from CHECK (((from_room_id IS NULL) <> (from_store_building_id IS NULL))),
    CONSTRAINT ck_move_to CHECK (((to_room_id IS NULL) <> (to_store_building_id IS NULL))),
    CONSTRAINT inv_furniture_move_status_check CHECK (((status)::text = ANY ((ARRAY['PLANNED'::character varying, 'DONE'::character varying, 'CANCELLED'::character varying])::text[])))
);


--
-- Name: inv_furniture_move_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.inv_furniture_move ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.inv_furniture_move_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: inv_furniture_type; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_furniture_type (
    id bigint NOT NULL,
    code character varying(10) NOT NULL,
    name character varying(80) NOT NULL,
    name_vi character varying(80) NOT NULL,
    category character varying(10) NOT NULL,
    defines_class boolean DEFAULT false NOT NULL,
    status character varying(8) DEFAULT 'ACTIVE'::character varying NOT NULL,
    sort_order smallint DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    use_scope character varying(8) DEFAULT 'PERSONAL'::character varying NOT NULL,
    unit_price bigint,
    CONSTRAINT ck_furniture_type_code CHECK (((code)::text ~ '^[A-Z][A-Z0-9]{0,9}$'::text)),
    CONSTRAINT inv_furniture_type_category_check CHECK (((category)::text = ANY ((ARRAY['APPLIANCE'::character varying, 'FURNITURE'::character varying, 'FIXTURE'::character varying, 'OTHER'::character varying])::text[]))),
    CONSTRAINT inv_furniture_type_status_check CHECK (((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'INACTIVE'::character varying])::text[]))),
    CONSTRAINT inv_furniture_type_unit_price_check CHECK (((unit_price IS NULL) OR ((unit_price >= 0) AND (unit_price <= 1000000000)))),
    CONSTRAINT inv_furniture_type_use_scope_check CHECK (((use_scope)::text = ANY ((ARRAY['PERSONAL'::character varying, 'SHARED'::character varying])::text[])))
);


--
-- Name: inv_furniture_type_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.inv_furniture_type ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.inv_furniture_type_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: inv_room; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_room (
    id bigint NOT NULL,
    code character varying(20) NOT NULL,
    building_id bigint NOT NULL,
    floor_id bigint NOT NULL,
    room_type_id bigint NOT NULL,
    status character varying(16) DEFAULT 'IN_SERVICE'::character varying NOT NULL,
    oos_since timestamp with time zone,
    oos_reason character varying(40),
    oos_note character varying(500),
    oos_by bigint,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    room_class_id bigint NOT NULL,
    CONSTRAINT ck_room_oos CHECK ((((status)::text = 'OUT_OF_SERVICE'::text) = ((oos_since IS NOT NULL) AND (oos_reason IS NOT NULL)))),
    CONSTRAINT inv_room_status_check CHECK (((status)::text = ANY ((ARRAY['IN_SERVICE'::character varying, 'OUT_OF_SERVICE'::character varying, 'RETIRED'::character varying])::text[])))
);


--
-- Name: inv_room_class_requirement; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_room_class_requirement (
    room_class_id bigint NOT NULL,
    furniture_type_id bigint NOT NULL,
    quantity smallint NOT NULL,
    CONSTRAINT inv_room_class_requirement_quantity_check CHECK (((quantity >= 1) AND (quantity <= 20)))
);


--
-- Name: inv_room_class_term; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.inv_room_class_term (
    room_id bigint NOT NULL,
    term_id bigint NOT NULL,
    room_class_id bigint NOT NULL,
    set_by bigint NOT NULL,
    set_at timestamp with time zone DEFAULT public.app_now() NOT NULL
);


--
-- Name: inv_room_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.inv_room ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.inv_room_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: mnt_checklist; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_checklist (
    id bigint NOT NULL,
    family_key character varying(40) NOT NULL,
    name character varying(150) NOT NULL,
    version smallint NOT NULL,
    status character varying(10) DEFAULT 'DRAFT'::character varying NOT NULL,
    published_at timestamp with time zone,
    archived_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT mnt_checklist_status_check CHECK (((status)::text = ANY ((ARRAY['DRAFT'::character varying, 'PUBLISHED'::character varying, 'REPLACED'::character varying, 'ARCHIVED'::character varying])::text[]))),
    CONSTRAINT mnt_checklist_version_check CHECK ((version > 0))
);


--
-- Name: mnt_checklist_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.mnt_checklist ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.mnt_checklist_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: mnt_checklist_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_checklist_item (
    id bigint NOT NULL,
    checklist_id bigint NOT NULL,
    label character varying(200) NOT NULL,
    category character varying(40) NOT NULL,
    severity character varying(8) NOT NULL,
    sort_order smallint DEFAULT 0 NOT NULL,
    CONSTRAINT mnt_checklist_item_severity_check CHECK (((severity)::text = ANY ((ARRAY['CRITICAL'::character varying, 'MAJOR'::character varying, 'MINOR'::character varying, 'TRIVIAL'::character varying])::text[])))
);


--
-- Name: mnt_checklist_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.mnt_checklist_item ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.mnt_checklist_item_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: mnt_inspection_photo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_inspection_photo (
    id bigint NOT NULL,
    inspection_room_id bigint NOT NULL,
    check_key character varying(30),
    file_id bigint NOT NULL,
    taken_by bigint NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT mnt_inspection_photo_check_key_check CHECK (((check_key IS NULL) OR ((check_key)::text ~ '^FURNITURE:[0-9]+$'::text)))
);


--
-- Name: mnt_inspection_photo_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.mnt_inspection_photo ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.mnt_inspection_photo_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: mnt_inspection_result; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_inspection_result (
    inspection_room_id bigint NOT NULL,
    item_id bigint NOT NULL,
    result character varying(12) NOT NULL,
    note character varying(500),
    created_request_id bigint,
    CONSTRAINT mnt_inspection_result_result_check CHECK (((result)::text = ANY ((ARRAY['PASS'::character varying, 'FAIL'::character varying, 'NOT_CHECKED'::character varying])::text[])))
);


--
-- Name: mnt_inspection_room; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_inspection_room (
    id bigint NOT NULL,
    run_id bigint NOT NULL,
    room_id bigint NOT NULL,
    status character varying(12) DEFAULT 'PENDING'::character varying NOT NULL,
    inspected_at timestamp with time zone,
    electricity numeric(10,1),
    water numeric(10,1),
    meter_replaced boolean DEFAULT false NOT NULL,
    inspected_by bigint,
    CONSTRAINT mnt_inspection_room_electricity_check CHECK ((electricity >= (0)::numeric)),
    CONSTRAINT mnt_inspection_room_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'INSPECTED'::character varying, 'UNREACHABLE'::character varying])::text[]))),
    CONSTRAINT mnt_inspection_room_water_check CHECK ((water >= (0)::numeric))
);


--
-- Name: mnt_inspection_room_check; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_inspection_room_check (
    inspection_room_id bigint NOT NULL,
    check_key character varying(30) NOT NULL,
    result character varying(12) NOT NULL,
    note character varying(500),
    created_request_id bigint,
    condition character varying(10),
    CONSTRAINT ck_inspection_check_key CHECK ((((check_key)::text = 'PEOPLE'::text) OR ((check_key)::text ~ '^FURNITURE:[0-9]+$'::text))),
    CONSTRAINT mnt_inspection_room_check_condition_check CHECK (((condition)::text = ANY ((ARRAY['GOOD'::character varying, 'WORN'::character varying, 'DAMAGED'::character varying, 'MISSING'::character varying])::text[]))),
    CONSTRAINT mnt_inspection_room_check_result_check CHECK (((result)::text = ANY ((ARRAY['PASS'::character varying, 'FAIL'::character varying, 'NOT_CHECKED'::character varying])::text[])))
);


--
-- Name: mnt_inspection_room_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.mnt_inspection_room ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.mnt_inspection_room_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: mnt_inspection_run; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_inspection_run (
    id bigint NOT NULL,
    schedule_id bigint,
    building_id bigint NOT NULL,
    checklist_id bigint NOT NULL,
    run_date date NOT NULL,
    due_at timestamp with time zone NOT NULL,
    inspector_id bigint,
    status character varying(12) DEFAULT 'SCHEDULED'::character varying NOT NULL,
    submitted_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    follow_up_of bigint,
    CONSTRAINT mnt_inspection_run_status_check CHECK (((status)::text = ANY ((ARRAY['SCHEDULED'::character varying, 'IN_PROGRESS'::character varying, 'SUBMITTED'::character varying])::text[])))
);


--
-- Name: mnt_inspection_run_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.mnt_inspection_run ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.mnt_inspection_run_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: mnt_inspection_schedule; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_inspection_schedule (
    id bigint NOT NULL,
    building_id bigint NOT NULL,
    name character varying(150) NOT NULL,
    checklist_family character varying(40) NOT NULL,
    scope character varying(20) NOT NULL,
    floors smallint[],
    repeat character varying(10) NOT NULL,
    assignee_id bigint,
    due_within_days smallint NOT NULL,
    create_requests boolean DEFAULT true NOT NULL,
    notify_residents boolean DEFAULT true NOT NULL,
    next_run_at timestamp with time zone,
    status character varying(12) DEFAULT 'ACTIVE'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    kind character varying(12) DEFAULT 'PERIODIC'::character varying NOT NULL,
    CONSTRAINT ck_inspection_schedule_scope CHECK (((scope)::text = ANY ((ARRAY['ALL_ROOMS'::character varying, 'OCCUPIED'::character varying, 'EMPTY'::character varying, 'FLOORS'::character varying, 'INCOMING'::character varying])::text[]))),
    CONSTRAINT ck_schedule_floors CHECK ((((scope)::text <> 'FLOORS'::text) OR (floors IS NOT NULL))),
    CONSTRAINT mnt_inspection_schedule_due_within_days_check CHECK ((due_within_days > 0)),
    CONSTRAINT mnt_inspection_schedule_kind_check CHECK (((kind)::text = ANY ((ARRAY['PERIODIC'::character varying, 'PRE_ARRIVAL'::character varying])::text[]))),
    CONSTRAINT mnt_inspection_schedule_repeat_check CHECK (((repeat)::text = ANY ((ARRAY['ONCE'::character varying, 'WEEKLY'::character varying, 'MONTHLY'::character varying, 'TERMLY'::character varying])::text[]))),
    CONSTRAINT mnt_inspection_schedule_status_check CHECK (((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'PAUSED'::character varying, 'COMPLETED'::character varying])::text[])))
);


--
-- Name: mnt_inspection_schedule_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.mnt_inspection_schedule ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.mnt_inspection_schedule_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: mnt_request; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_request (
    id bigint NOT NULL,
    code character varying(24) NOT NULL,
    term_id bigint,
    room_id bigint NOT NULL,
    bed_id bigint,
    reporter_id bigint NOT NULL,
    source character varying(10) DEFAULT 'STUDENT'::character varying NOT NULL,
    title character varying(150) NOT NULL,
    description character varying(2000) NOT NULL,
    category character varying(40) NOT NULL,
    location character varying(40) NOT NULL,
    urgency character varying(8) NOT NULL,
    priority character varying(8) NOT NULL,
    staff_may_enter boolean DEFAULT false NOT NULL,
    status character varying(12) DEFAULT 'SUBMITTED'::character varying NOT NULL,
    assignee_id bigint,
    visit_window_start timestamp with time zone,
    visit_window_end timestamp with time zone,
    sla_due_at timestamp with time zone,
    reported_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    resolved_at timestamp with time zone,
    closed_at timestamp with time zone,
    confirmed_fixed boolean,
    reopen_count smallint DEFAULT 0 NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    building_id bigint NOT NULL,
    room_code character varying(20) NOT NULL,
    furniture_item_id bigint,
    CONSTRAINT ck_mnt_assigned CHECK ((((status)::text = ANY ((ARRAY['SUBMITTED'::character varying, 'CLOSED'::character varying])::text[])) OR (assignee_id IS NOT NULL))),
    CONSTRAINT ck_mnt_visit CHECK (((visit_window_start IS NULL) OR (visit_window_end > visit_window_start))),
    CONSTRAINT mnt_request_priority_check CHECK (((priority)::text = ANY ((ARRAY['HIGH'::character varying, 'MEDIUM'::character varying, 'LOW'::character varying])::text[]))),
    CONSTRAINT mnt_request_source_check CHECK (((source)::text = ANY ((ARRAY['STUDENT'::character varying, 'STAFF'::character varying, 'INSPECTION'::character varying])::text[]))),
    CONSTRAINT mnt_request_status_check CHECK (((status)::text = ANY ((ARRAY['SUBMITTED'::character varying, 'ASSIGNED'::character varying, 'IN_PROGRESS'::character varying, 'RESOLVED'::character varying, 'CLOSED'::character varying])::text[]))),
    CONSTRAINT mnt_request_urgency_check CHECK (((urgency)::text = ANY ((ARRAY['NORMAL'::character varying, 'URGENT'::character varying])::text[])))
);


--
-- Name: mnt_request_event; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_request_event (
    id bigint NOT NULL,
    request_id bigint NOT NULL,
    actor_id bigint,
    actor_role character varying(10),
    text character varying(300),
    message character varying(2000),
    internal boolean DEFAULT false NOT NULL,
    at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT ck_mnt_event_content CHECK (((text IS NOT NULL) OR (message IS NOT NULL)))
);


--
-- Name: mnt_request_event_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.mnt_request_event ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.mnt_request_event_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: mnt_request_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.mnt_request ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.mnt_request_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: mnt_request_photo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mnt_request_photo (
    request_id bigint NOT NULL,
    file_id bigint NOT NULL
);


--
-- Name: ntf_announcement; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ntf_announcement (
    id bigint NOT NULL,
    category character varying(12) NOT NULL,
    audience character varying(16) NOT NULL,
    term_id bigint,
    title character varying(200) NOT NULL,
    title_vi character varying(200) NOT NULL,
    body character varying(4000) NOT NULL,
    body_vi character varying(4000) NOT NULL,
    changes jsonb,
    link character varying(300),
    pinned boolean DEFAULT false NOT NULL,
    shown_from timestamp with time zone DEFAULT public.app_now() NOT NULL,
    shown_until timestamp with time zone,
    source character varying(14) NOT NULL,
    created_by bigint,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT ck_announcement_term CHECK ((((audience)::text <> 'TERM_APPLICANTS'::text) OR (term_id IS NOT NULL))),
    CONSTRAINT ck_announcement_window CHECK (((shown_until IS NULL) OR (shown_until > shown_from))),
    CONSTRAINT ntf_announcement_audience_check CHECK (((audience)::text = ANY ((ARRAY['ALL_STUDENTS'::character varying, 'RESIDENTS'::character varying, 'BLOCK_RESIDENTS'::character varying, 'TERM_APPLICANTS'::character varying])::text[]))),
    CONSTRAINT ntf_announcement_category_check CHECK (((category)::text = ANY ((ARRAY['REGISTRATION'::character varying, 'FINANCE'::character varying, 'RULES'::character varying, 'OPERATIONS'::character varying])::text[]))),
    CONSTRAINT ntf_announcement_source_check CHECK (((source)::text = ANY ((ARRAY['TERM_PUBLISHED'::character varying, 'TERM_CHANGED'::character varying, 'POLICY_CHANGED'::character varying, 'BLOCK_SETTINGS'::character varying, 'MANUAL'::character varying])::text[])))
);


--
-- Name: ntf_announcement_block; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ntf_announcement_block (
    announcement_id bigint NOT NULL,
    building_id bigint NOT NULL
);


--
-- Name: ntf_announcement_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.ntf_announcement ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.ntf_announcement_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: ntf_announcement_read; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ntf_announcement_read (
    announcement_id bigint NOT NULL,
    user_id bigint NOT NULL,
    read_at timestamp with time zone DEFAULT public.app_now() NOT NULL
);


--
-- Name: ntf_device; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ntf_device (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    token character varying(4096) NOT NULL,
    token_hash character(64) NOT NULL,
    platform character varying(8) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    last_seen_at timestamp with time zone DEFAULT now() NOT NULL,
    disabled_at timestamp with time zone,
    CONSTRAINT ntf_device_platform_check CHECK (((platform)::text = ANY ((ARRAY['ANDROID'::character varying, 'WEB'::character varying])::text[])))
);


--
-- Name: ntf_device_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.ntf_device ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.ntf_device_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: ntf_email_campaign; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ntf_email_campaign (
    id bigint NOT NULL,
    mode character varying(10) NOT NULL,
    term_id bigint,
    recipient_group character varying(40),
    building_id bigint,
    gender character(1),
    student_id bigint,
    template_key character varying(60) NOT NULL,
    subject character varying(200) NOT NULL,
    channel character varying(12) NOT NULL,
    send_at timestamp with time zone NOT NULL,
    status character varying(10) DEFAULT 'QUEUED'::character varying NOT NULL,
    queued_count integer DEFAULT 0 NOT NULL,
    sent_count integer DEFAULT 0 NOT NULL,
    created_by bigint NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT ck_campaign_one CHECK ((((mode)::text <> 'ONE'::text) OR (student_id IS NOT NULL))),
    CONSTRAINT ntf_email_campaign_channel_check CHECK (((channel)::text = ANY ((ARRAY['EMAIL'::character varying, 'EMAIL_PUSH'::character varying])::text[]))),
    CONSTRAINT ntf_email_campaign_gender_check CHECK ((gender = ANY (ARRAY['M'::bpchar, 'F'::bpchar]))),
    CONSTRAINT ntf_email_campaign_mode_check CHECK (((mode)::text = ANY ((ARRAY['ONE'::character varying, 'GROUP'::character varying])::text[]))),
    CONSTRAINT ntf_email_campaign_status_check CHECK (((status)::text = ANY ((ARRAY['QUEUED'::character varying, 'SENDING'::character varying, 'SENT'::character varying, 'FAILED'::character varying])::text[])))
);


--
-- Name: ntf_email_campaign_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.ntf_email_campaign ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.ntf_email_campaign_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: ntf_email_outbox; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ntf_email_outbox (
    id bigint NOT NULL,
    campaign_id bigint,
    to_email character varying(254) NOT NULL,
    subject character varying(200) NOT NULL,
    body_html text NOT NULL,
    status character varying(8) DEFAULT 'PENDING'::character varying NOT NULL,
    attempts smallint DEFAULT 0 NOT NULL,
    last_error character varying(1000),
    not_before timestamp with time zone DEFAULT public.app_now() NOT NULL,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    sent_at timestamp with time zone,
    demo_recipient boolean DEFAULT false NOT NULL,
    CONSTRAINT ntf_email_outbox_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'SENT'::character varying, 'FAILED'::character varying])::text[])))
);


--
-- Name: ntf_email_outbox_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.ntf_email_outbox ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.ntf_email_outbox_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: ntf_email_template; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ntf_email_template (
    key character varying(60) NOT NULL,
    name character varying(150) NOT NULL,
    subject character varying(200) NOT NULL,
    body_html text NOT NULL,
    transactional boolean DEFAULT false NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    subject_vi character varying(200),
    body_html_vi text
);


--
-- Name: ntf_notification; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ntf_notification (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    event_key character varying(60) NOT NULL,
    title character varying(200) NOT NULL,
    body character varying(1000) NOT NULL,
    link character varying(300),
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    read_at timestamp with time zone,
    title_vi character varying(200),
    body_vi character varying(1000)
);


--
-- Name: ntf_notification_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.ntf_notification ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.ntf_notification_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: ntf_template; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ntf_template (
    key character varying(60) NOT NULL,
    event character varying(150) NOT NULL,
    push boolean DEFAULT true NOT NULL,
    in_app boolean DEFAULT true NOT NULL,
    title_en character varying(200) NOT NULL,
    title_vi character varying(200) NOT NULL,
    body character varying(1000) NOT NULL,
    variables text[] DEFAULT '{}'::text[] NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_by bigint,
    body_vi character varying(1000) NOT NULL
);


--
-- Name: req_escalation; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.req_escalation (
    id bigint NOT NULL,
    building_id bigint NOT NULL,
    term_id bigint,
    kind character varying(20) NOT NULL,
    source_type character varying(20) NOT NULL,
    source_id bigint NOT NULL,
    title character varying(200) NOT NULL,
    why character varying(500) NOT NULL,
    tone character varying(10) DEFAULT 'WARNING'::character varying NOT NULL,
    owner_id bigint,
    status character varying(8) DEFAULT 'OPEN'::character varying NOT NULL,
    opened_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    handled_action character varying(20),
    handled_at timestamp with time zone,
    handled_by bigint,
    handled_note character varying(1000),
    version bigint DEFAULT 0 NOT NULL,
    source_code character varying(30),
    source_at timestamp with time zone,
    subtitle character varying(200),
    room_code character varying(20),
    link character varying(200),
    CONSTRAINT req_escalation_handled_action_check CHECK (((handled_action)::text = ANY ((ARRAY['REASSIGN'::character varying, 'TEMPORARY_BED'::character varying, 'CLOSED'::character varying])::text[]))),
    CONSTRAINT req_escalation_kind_check CHECK (((kind)::text = ANY ((ARRAY['SLA_BREACH'::character varying, 'NO_ASSIGNEE'::character varying, 'REOPENED'::character varying, 'NO_BED'::character varying, 'MANUAL'::character varying])::text[]))),
    CONSTRAINT req_escalation_source_type_check CHECK (((source_type)::text = ANY ((ARRAY['MAINTENANCE'::character varying, 'ROOM_CHANGE'::character varying, 'SWAP'::character varying, 'APPLICATION'::character varying])::text[]))),
    CONSTRAINT req_escalation_status_check CHECK (((status)::text = ANY ((ARRAY['OPEN'::character varying, 'HANDLED'::character varying])::text[]))),
    CONSTRAINT req_escalation_tone_check CHECK (((tone)::text = ANY ((ARRAY['INFO'::character varying, 'WARNING'::character varying, 'DANGER'::character varying])::text[])))
);


--
-- Name: req_escalation_event; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.req_escalation_event (
    id bigint NOT NULL,
    escalation_id bigint NOT NULL,
    text character varying(300) NOT NULL,
    at timestamp with time zone DEFAULT public.app_now() NOT NULL
);


--
-- Name: req_escalation_event_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.req_escalation_event ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.req_escalation_event_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: req_escalation_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.req_escalation ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.req_escalation_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: req_room_change; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.req_room_change (
    id bigint NOT NULL,
    code character varying(24) NOT NULL,
    term_id bigint NOT NULL,
    student_id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    kind character varying(6) NOT NULL,
    target_room_type_id bigint NOT NULL,
    target_room_class_id bigint NOT NULL,
    reason_code character varying(40) NOT NULL,
    details character varying(1000),
    price_difference bigint DEFAULT 0 NOT NULL,
    status character varying(10) DEFAULT 'SUBMITTED'::character varying NOT NULL,
    assignee_id bigint,
    sla_due_at timestamp with time zone,
    target_bed_id bigint,
    decided_by bigint,
    decided_at timestamp with time zone,
    decision_reason character varying(40),
    decision_note character varying(1000),
    invoice_id bigint,
    submitted_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    building_id bigint NOT NULL,
    CONSTRAINT ck_rc_approved CHECK ((((status)::text <> 'APPROVED'::text) OR (target_bed_id IS NOT NULL))),
    CONSTRAINT ck_rc_rejected CHECK ((((status)::text <> 'REJECTED'::text) OR (decision_reason IS NOT NULL))),
    CONSTRAINT req_room_change_kind_check CHECK (((kind)::text = ANY ((ARRAY['SAME'::character varying, 'CLASS'::character varying, 'TYPE'::character varying])::text[]))),
    CONSTRAINT req_room_change_status_check CHECK (((status)::text = ANY ((ARRAY['SUBMITTED'::character varying, 'PENDING'::character varying, 'APPROVED'::character varying, 'REJECTED'::character varying, 'CANCELLED'::character varying])::text[])))
);


--
-- Name: req_room_change_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.req_room_change ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.req_room_change_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: req_room_class_change; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.req_room_class_change (
    id bigint NOT NULL,
    code character varying(24) NOT NULL,
    term_id bigint NOT NULL,
    room_id bigint NOT NULL,
    building_id bigint NOT NULL,
    room_code character varying(20) NOT NULL,
    from_class_id bigint NOT NULL,
    to_class_id bigint NOT NULL,
    requested_by bigint NOT NULL,
    requester_role character varying(8) NOT NULL,
    reason character varying(500),
    status character varying(16) NOT NULL,
    sla_due_at timestamp with time zone,
    furniture jsonb,
    decided_by bigint,
    decided_at timestamp with time zone,
    decision_note character varying(1000),
    submitted_at timestamp with time zone NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT ck_class_change_classes CHECK ((from_class_id <> to_class_id)),
    CONSTRAINT ck_class_change_decided CHECK ((((status)::text <> ALL ((ARRAY['APPROVED'::character varying, 'REJECTED'::character varying, 'SET_BACK'::character varying])::text[])) OR (decided_at IS NOT NULL))),
    CONSTRAINT req_room_class_change_requester_role_check CHECK (((requester_role)::text = ANY ((ARRAY['STUDENT'::character varying, 'MANAGER'::character varying])::text[]))),
    CONSTRAINT req_room_class_change_status_check CHECK (((status)::text = ANY ((ARRAY['AWAITING_CONSENT'::character varying, 'SUBMITTED'::character varying, 'APPROVED'::character varying, 'REJECTED'::character varying, 'CANCELLED'::character varying, 'SET_BACK'::character varying])::text[])))
);


--
-- Name: req_room_class_change_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.req_room_class_change ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.req_room_class_change_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: req_room_class_consent; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.req_room_class_consent (
    change_id bigint NOT NULL,
    student_id bigint NOT NULL,
    allocation_id bigint NOT NULL,
    status character varying(8) DEFAULT 'PENDING'::character varying NOT NULL,
    asked_at timestamp with time zone NOT NULL,
    answered_at timestamp with time zone,
    CONSTRAINT ck_consent_answered CHECK ((((status)::text = 'PENDING'::text) = (answered_at IS NULL))),
    CONSTRAINT req_room_class_consent_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'AGREED'::character varying, 'DECLINED'::character varying])::text[])))
);


--
-- Name: req_routing_rule; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.req_routing_rule (
    id bigint NOT NULL,
    building_id bigint NOT NULL,
    request_type character varying(20) NOT NULL,
    scope character varying(100) DEFAULT 'ALL'::character varying NOT NULL,
    condition character varying(100),
    assignee_id bigint NOT NULL,
    fallback_id bigint,
    active boolean DEFAULT true NOT NULL,
    sort_order smallint DEFAULT 0 NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT ck_routing_fallback CHECK (((fallback_id IS NULL) OR (fallback_id <> assignee_id))),
    CONSTRAINT req_routing_rule_request_type_check CHECK (((request_type)::text = ANY ((ARRAY['MAINTENANCE'::character varying, 'ROOM_CHANGE'::character varying, 'SWAP'::character varying, 'PAYMENT'::character varying, 'LATE_CHECK_IN'::character varying])::text[])))
);


--
-- Name: req_routing_rule_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.req_routing_rule ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.req_routing_rule_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: req_sla_policy; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.req_sla_policy (
    building_id bigint NOT NULL,
    urgent_hours smallint NOT NULL,
    normal_hours smallint NOT NULL,
    room_change_hours smallint NOT NULL,
    updated_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    updated_by bigint,
    CONSTRAINT req_sla_policy_normal_hours_check CHECK ((normal_hours > 0)),
    CONSTRAINT req_sla_policy_room_change_hours_check CHECK ((room_change_hours > 0)),
    CONSTRAINT req_sla_policy_urgent_hours_check CHECK ((urgent_hours > 0))
);


--
-- Name: req_swap; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.req_swap (
    id bigint NOT NULL,
    term_id bigint NOT NULL,
    kind character varying(6) NOT NULL,
    a_allocation_id bigint NOT NULL,
    b_allocation_id bigint NOT NULL,
    status character varying(10) DEFAULT 'INVITED'::character varying NOT NULL,
    cross_block boolean NOT NULL,
    price_difference bigint DEFAULT 0 NOT NULL,
    reason character varying(500),
    expires_at timestamp with time zone NOT NULL,
    agreed_at timestamp with time zone,
    decided_by bigint,
    decided_at timestamp with time zone,
    decision_reason character varying(500),
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    version bigint DEFAULT 0 NOT NULL,
    a_building_id bigint NOT NULL,
    b_building_id bigint NOT NULL,
    staff_decided_by bigint,
    staff_decided_at timestamp with time zone,
    a_student_id bigint NOT NULL,
    CONSTRAINT ck_swap_distinct CHECK ((a_allocation_id <> b_allocation_id)),
    CONSTRAINT ck_swap_kind CHECK (((kind)::text = 'DIRECT'::text)),
    CONSTRAINT ck_swap_rejected CHECK ((((status)::text <> 'REJECTED'::text) OR (decision_reason IS NOT NULL))),
    CONSTRAINT ck_swap_status CHECK (((status)::text = ANY ((ARRAY['INVITED'::character varying, 'DECLINED'::character varying, 'EXPIRED'::character varying, 'PENDING'::character varying, 'TO_MANAGER'::character varying, 'APPROVED'::character varying, 'REJECTED'::character varying, 'CANCELLED'::character varying])::text[])))
);


--
-- Name: req_swap_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.req_swap ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.req_swap_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: rpt_v_allocation; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_allocation AS
 SELECT id,
    term_id,
    student_id,
    bed_id,
    status,
    allocated_at,
    checked_in_at,
    ended_at,
    end_reason,
    resident_at,
    code_released_at,
    source,
    renewal,
    fee_paid_at,
    stay_id
   FROM public.asg_allocation
  WHERE ((status)::text <> 'HELD'::text);


--
-- Name: rpt_v_application; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_application AS
 SELECT id,
    code,
    term_id,
    student_id,
    student_name,
    student_code,
    gender,
    room_type_id,
    room_class_id,
    status,
    created_at,
    submitted_at,
    deposit_due_at
   FROM public.app_application;


--
-- Name: rpt_v_assignment_run; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_assignment_run AS
 SELECT id,
    term_id,
    kind,
    status,
    started_at,
    input_count,
    proposed_count,
    conflict_count,
    waitlisted_count
   FROM public.asg_run;


--
-- Name: rpt_v_assignment_run_block; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_assignment_run_block AS
 SELECT run_id,
    building_id,
    status,
    submitted_at
   FROM public.asg_run_block;


--
-- Name: rpt_v_bed; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_bed AS
 SELECT b.id AS bed_id,
    b.label AS bed,
    b.status AS bed_status,
    r.id AS room_id,
    r.code AS room,
    r.status AS room_status,
    r.oos_since,
    r.room_type_id,
    r.room_class_id,
    f.floor_no AS floor,
    bl.id AS building_id,
    bl.code AS block,
    bl.gender,
    bl.status AS block_status
   FROM (((public.inv_bed b
     JOIN public.inv_room r ON ((r.id = b.room_id)))
     JOIN public.inv_floor f ON ((f.id = r.floor_id)))
     JOIN public.inv_building bl ON ((bl.id = r.building_id)));


--
-- Name: rpt_v_checklist; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_checklist AS
 SELECT id,
    family_key,
    name,
    version,
    status
   FROM public.mnt_checklist;


--
-- Name: rpt_v_escalation; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_escalation AS
 SELECT id,
    building_id,
    term_id,
    kind,
    source_type,
    source_code,
    title,
    why,
    tone,
    status,
    opened_at,
    link
   FROM public.req_escalation;


--
-- Name: rpt_v_fee_policy; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_fee_policy AS
 SELECT policy_confirmed
   FROM public.cfg_fee_policy
  WHERE (id = 1);


--
-- Name: rpt_v_invoice; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_invoice AS
 SELECT id,
    code,
    term_id,
    student_id,
    student_name,
    student_code,
    gender,
    building_id,
    type,
    title,
    amount,
    status,
    issued_at,
    due_at,
    paid_at
   FROM public.bil_invoice;


--
-- Name: rpt_v_late_check_in; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_late_check_in AS
 SELECT id,
    allocation_id,
    status,
    created_at,
    source
   FROM public.asg_late_check_in;


--
-- Name: rpt_v_maintenance; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_maintenance AS
 SELECT id,
    code,
    term_id,
    building_id,
    room_code,
    category,
    priority,
    urgency,
    source,
    status,
    assignee_id,
    reported_at,
    resolved_at,
    closed_at,
    sla_due_at
   FROM public.mnt_request;


--
-- Name: rpt_v_meter_period; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_meter_period AS
 SELECT id,
    building_id,
    label,
    period_start,
    period_end,
    closed_at
   FROM public.bil_meter_period;


--
-- Name: rpt_v_payment_claim; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_payment_claim AS
 SELECT c.id,
    c.invoice_id,
    i.term_id,
    i.building_id,
    i.gender,
    i.type,
    i.amount,
    c.status,
    c.claimed_at,
    c.decided_at
   FROM (public.bil_payment_claim c
     JOIN public.bil_invoice i ON ((i.id = c.invoice_id)));


--
-- Name: rpt_v_proposal; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_proposal AS
 SELECT run_id,
    building_id,
    bed_id,
    ((issue_code IS NOT NULL) AND (NOT resolved)) AS open_conflict,
    waitlisted
   FROM public.asg_proposal_item;


--
-- Name: rpt_v_reconciliation_item; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_reconciliation_item AS
 SELECT i.id,
    r.term_id,
    r.kind,
    i.grp,
    i.status,
    i.outcome,
    r.created_at,
    i.resolved_at
   FROM (public.auth_reconciliation_item i
     JOIN public.auth_reconciliation r ON ((r.id = i.reconciliation_id)));


--
-- Name: rpt_v_refund; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_refund AS
 SELECT id,
    term_id,
    student_id,
    building_id,
    source_type,
    amount,
    status,
    decided_at,
    gender
   FROM public.bil_refund;


--
-- Name: rpt_v_renewal; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_renewal AS
 SELECT term_id,
    previous_term_id,
    opened_at,
    continuing,
    closed_at,
    fees_issued_at,
    fees_closed_at
   FROM public.asg_renewal;


--
-- Name: rpt_v_room_change; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_room_change AS
 SELECT id,
    code,
    term_id,
    student_id,
    building_id,
    kind,
    status,
    submitted_at,
    decided_at
   FROM public.req_room_change;


--
-- Name: rpt_v_room_class; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_room_class AS
 SELECT r.id AS room_id,
    t.id AS term_id,
    public.inv_room_class_in(r.id, t.id) AS room_class_id
   FROM (public.inv_room r
     CROSS JOIN public.cfg_term t);


--
-- Name: rpt_v_room_class_change; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_room_class_change AS
 SELECT id,
    code,
    term_id,
    room_id,
    building_id,
    from_class_id,
    to_class_id,
    status,
    submitted_at,
    decided_at
   FROM public.req_room_class_change;


--
-- Name: rpt_v_routing_rule; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_routing_rule AS
 SELECT building_id,
    request_type,
    scope,
    active
   FROM public.req_routing_rule;


--
-- Name: rpt_v_sla_policy; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_sla_policy AS
 SELECT building_id,
    urgent_hours,
    normal_hours,
    room_change_hours
   FROM public.req_sla_policy;


--
-- Name: rpt_v_stay; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_stay AS
 SELECT id,
    student_id,
    first_term_id,
    last_term_id,
    terms_used,
    status,
    end_kind,
    started_at,
    ended_at
   FROM public.asg_stay;


--
-- Name: rpt_v_swap; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_swap AS
 SELECT id,
    term_id,
    a_building_id,
    b_building_id,
    status,
    created_at,
    decided_at
   FROM public.req_swap;


--
-- Name: rpt_v_term; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_term AS
 SELECT id,
    code,
    name,
    status,
    stay_start,
    stay_end,
    registration_opens_at,
    registration_closes_at,
    results_published_at,
    balance_due_at,
    check_in_start,
    check_in_end,
    check_out_by,
    published_at,
    publish_at,
    requests_open_at,
    requests_close_at,
    decisions_due_at,
    reconciliation_due_at,
    fees_issue_at,
    fees_due_at,
    reserved_new_percent,
    deposit_percent,
    utility_deposit
   FROM public.cfg_term;


--
-- Name: rpt_v_term_price; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_term_price AS
 SELECT term_id,
    room_type_id,
    room_class_id,
    price
   FROM public.cfg_term_price;


--
-- Name: rpt_v_term_request; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_term_request AS
 SELECT id,
    code,
    term_name,
    status,
    term_id,
    created_at
   FROM public.cfg_term_request;


--
-- Name: rpt_v_termination; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_termination AS
 SELECT id,
    allocation_id,
    term_id,
    student_id,
    reason,
    status,
    started_at,
    move_out_by,
    ended_at
   FROM public.asg_termination;


--
-- Name: rpt_v_user; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_user AS
 SELECT id,
    role,
    status,
    last_sign_in_at
   FROM public.auth_user;


--
-- Name: rpt_v_user_block; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_user_block AS
 SELECT user_id,
    building_id
   FROM public.auth_user_block;


--
-- Name: rpt_v_utility_warning; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.rpt_v_utility_warning AS
 SELECT id,
    allocation_id,
    student_id,
    term_id,
    building_id,
    level,
    issued_at,
    closed_at,
    closed_reason
   FROM public.bil_utility_warning;


--
-- Name: shared_audit_log; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.shared_audit_log (
    id bigint NOT NULL,
    at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    actor_id bigint,
    actor_label character varying(150) NOT NULL,
    action character varying(60) NOT NULL,
    tone character varying(10) DEFAULT 'INFO'::character varying NOT NULL,
    object_type character varying(40) NOT NULL,
    object_id character varying(60),
    object_label character varying(200),
    change jsonb,
    ip_address character varying(45),
    CONSTRAINT shared_audit_log_tone_check CHECK (((tone)::text = ANY ((ARRAY['INFO'::character varying, 'SUCCESS'::character varying, 'WARNING'::character varying, 'DANGER'::character varying])::text[])))
);


--
-- Name: shared_audit_log_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.shared_audit_log ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.shared_audit_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: shared_file; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.shared_file (
    id bigint NOT NULL,
    storage_key character varying(255) NOT NULL,
    original_name character varying(255) NOT NULL,
    content_type character varying(100) NOT NULL,
    size_bytes bigint NOT NULL,
    sha256 character(64) NOT NULL,
    owner_module character varying(10) NOT NULL,
    created_by bigint,
    created_at timestamp with time zone DEFAULT public.app_now() NOT NULL,
    CONSTRAINT shared_file_size_bytes_check CHECK ((size_bytes >= 0))
);


--
-- Name: shared_file_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.shared_file ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.shared_file_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: sys_demo_clock; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sys_demo_clock (
    id smallint NOT NULL,
    offset_seconds bigint DEFAULT 0 NOT NULL,
    set_at timestamp with time zone,
    set_by character varying(120),
    CONSTRAINT sys_demo_clock_id_check CHECK ((id = 1)),
    CONSTRAINT sys_demo_clock_offset_seconds_check CHECK ((offset_seconds >= 0))
);


--
-- Name: sys_demo_jump; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sys_demo_jump (
    id bigint NOT NULL,
    target character varying(80) NOT NULL,
    label_vi character varying(200) NOT NULL,
    label_en character varying(200) NOT NULL,
    from_at timestamp with time zone,
    to_at timestamp with time zone,
    status character varying(8) NOT NULL,
    stops_total integer DEFAULT 0 NOT NULL,
    stops_done integer DEFAULT 0 NOT NULL,
    current_job character varying(60),
    results jsonb DEFAULT '[]'::jsonb NOT NULL,
    started_at timestamp with time zone NOT NULL,
    finished_at timestamp with time zone,
    started_by character varying(120),
    CONSTRAINT sys_demo_jump_status_check CHECK (((status)::text = ANY ((ARRAY['RUNNING'::character varying, 'DONE'::character varying, 'FAILED'::character varying])::text[])))
);


--
-- Name: sys_demo_jump_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sys_demo_jump_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sys_demo_jump_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sys_demo_jump_id_seq OWNED BY public.sys_demo_jump.id;


--
-- Name: sys_job_run; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sys_job_run (
    id bigint NOT NULL,
    job character varying(40) NOT NULL,
    started_at timestamp with time zone NOT NULL,
    finished_at timestamp with time zone,
    ok boolean,
    error_class character varying(200),
    error_code character varying(60)
);


--
-- Name: sys_job_run_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.sys_job_run ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.sys_job_run_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: vis_family_day; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vis_family_day (
    id bigint NOT NULL,
    building_id bigint NOT NULL,
    title character varying(120) NOT NULL,
    description character varying(2000),
    area character varying(200) NOT NULL,
    registration_opens_at timestamp with time zone NOT NULL,
    registration_closes_at timestamp with time zone NOT NULL,
    max_guests integer NOT NULL,
    status character varying(20) DEFAULT 'DRAFT'::character varying NOT NULL,
    created_by bigint NOT NULL,
    created_at timestamp with time zone NOT NULL,
    published_at timestamp with time zone,
    cancelled_at timestamp with time zone,
    cancel_reason character varying(500),
    closed_at timestamp with time zone,
    closed_by bigint,
    close_note character varying(500),
    version bigint DEFAULT 0 NOT NULL,
    CONSTRAINT ck_vis_family_day_window CHECK ((registration_closes_at > registration_opens_at)),
    CONSTRAINT vis_family_day_max_guests_check CHECK (((max_guests >= 1) AND (max_guests <= 10))),
    CONSTRAINT vis_family_day_status_check CHECK (((status)::text = ANY ((ARRAY['DRAFT'::character varying, 'PUBLISHED'::character varying, 'CANCELLED'::character varying, 'COMPLETED'::character varying])::text[])))
);


--
-- Name: vis_family_day_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.vis_family_day_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: vis_family_day_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.vis_family_day_id_seq OWNED BY public.vis_family_day.id;


--
-- Name: vis_registration; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vis_registration (
    id bigint NOT NULL,
    family_day_id bigint NOT NULL,
    time_slot_id bigint NOT NULL,
    student_id bigint NOT NULL,
    status character varying(20) DEFAULT 'APPROVED'::character varying NOT NULL,
    created_at timestamp with time zone NOT NULL,
    cancelled_at timestamp with time zone,
    cancelled_by bigint,
    cancel_reason character varying(500),
    CONSTRAINT vis_registration_status_check CHECK (((status)::text = ANY ((ARRAY['APPROVED'::character varying, 'CANCELLED'::character varying])::text[])))
);


--
-- Name: vis_registration_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.vis_registration_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: vis_registration_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.vis_registration_id_seq OWNED BY public.vis_registration.id;


--
-- Name: vis_time_slot; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vis_time_slot (
    id bigint NOT NULL,
    family_day_id bigint NOT NULL,
    starts_at timestamp with time zone NOT NULL,
    ends_at timestamp with time zone NOT NULL,
    capacity integer NOT NULL,
    booked integer DEFAULT 0 NOT NULL,
    CONSTRAINT ck_vis_time_slot_capacity CHECK (((booked >= 0) AND (booked <= capacity))),
    CONSTRAINT ck_vis_time_slot_order CHECK ((ends_at > starts_at)),
    CONSTRAINT vis_time_slot_capacity_check CHECK (((capacity >= 1) AND (capacity <= 5000)))
);


--
-- Name: vis_time_slot_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.vis_time_slot_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: vis_time_slot_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.vis_time_slot_id_seq OWNED BY public.vis_time_slot.id;


--
-- Name: vis_visitor; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vis_visitor (
    id bigint NOT NULL,
    registration_id bigint NOT NULL,
    full_name character varying(100) NOT NULL,
    relationship character varying(40) NOT NULL,
    birth_year integer NOT NULL,
    pass_token character varying(64) NOT NULL,
    status character varying(20) DEFAULT 'NOT_ARRIVED'::character varying NOT NULL,
    checked_in_at timestamp with time zone,
    checked_in_by bigint,
    checked_out_at timestamp with time zone,
    checked_out_by bigint,
    check_out_note character varying(500),
    overdue_reminded_at timestamp with time zone,
    overdue_reminders integer DEFAULT 0 NOT NULL,
    safety_confirmed_at timestamp with time zone,
    safety_note character varying(500),
    CONSTRAINT ck_vis_visitor_in CHECK ((((status)::text <> ALL ((ARRAY['CHECKED_IN'::character varying, 'CHECKED_OUT'::character varying])::text[])) OR (checked_in_at IS NOT NULL))),
    CONSTRAINT ck_vis_visitor_out CHECK ((((status)::text <> 'CHECKED_OUT'::text) OR (checked_out_at IS NOT NULL))),
    CONSTRAINT vis_visitor_status_check CHECK (((status)::text = ANY ((ARRAY['NOT_ARRIVED'::character varying, 'CHECKED_IN'::character varying, 'CHECKED_OUT'::character varying, 'NO_SHOW'::character varying, 'CANCELLED'::character varying])::text[])))
);


--
-- Name: vis_visitor_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.vis_visitor_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: vis_visitor_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.vis_visitor_id_seq OWNED BY public.vis_visitor.id;


--
-- Name: auth_staff_activity id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_activity ALTER COLUMN id SET DEFAULT nextval('public.auth_staff_activity_id_seq'::regclass);


--
-- Name: auth_staff_shift id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_shift ALTER COLUMN id SET DEFAULT nextval('public.auth_staff_shift_id_seq'::regclass);


--
-- Name: auth_staff_week_shift id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_week_shift ALTER COLUMN id SET DEFAULT nextval('public.auth_staff_week_shift_id_seq'::regclass);


--
-- Name: sys_demo_jump id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sys_demo_jump ALTER COLUMN id SET DEFAULT nextval('public.sys_demo_jump_id_seq'::regclass);


--
-- Name: vis_family_day id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_family_day ALTER COLUMN id SET DEFAULT nextval('public.vis_family_day_id_seq'::regclass);


--
-- Name: vis_registration id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_registration ALTER COLUMN id SET DEFAULT nextval('public.vis_registration_id_seq'::regclass);


--
-- Name: vis_time_slot id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_time_slot ALTER COLUMN id SET DEFAULT nextval('public.vis_time_slot_id_seq'::regclass);


--
-- Name: vis_visitor id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_visitor ALTER COLUMN id SET DEFAULT nextval('public.vis_visitor_id_seq'::regclass);


--
-- Name: app_application app_application_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application
    ADD CONSTRAINT app_application_code_key UNIQUE (code);


--
-- Name: app_application_event app_application_event_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application_event
    ADD CONSTRAINT app_application_event_pkey PRIMARY KEY (id);


--
-- Name: app_application app_application_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application
    ADD CONSTRAINT app_application_pkey PRIMARY KEY (id);


--
-- Name: app_roommate_check app_roommate_check_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_roommate_check
    ADD CONSTRAINT app_roommate_check_pkey PRIMARY KEY (id);


--
-- Name: app_roommate_invitation app_roommate_invitation_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_roommate_invitation
    ADD CONSTRAINT app_roommate_invitation_pkey PRIMARY KEY (id);


--
-- Name: app_round2_offer app_round2_offer_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_round2_offer
    ADD CONSTRAINT app_round2_offer_pkey PRIMARY KEY (id);


--
-- Name: app_round2_option app_round2_option_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_round2_option
    ADD CONSTRAINT app_round2_option_pkey PRIMARY KEY (id);


--
-- Name: asg_allocation asg_allocation_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_pkey PRIMARY KEY (id);


--
-- Name: asg_check_out asg_check_out_allocation_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out
    ADD CONSTRAINT asg_check_out_allocation_id_key UNIQUE (allocation_id);


--
-- Name: asg_check_out_damage asg_check_out_damage_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_damage
    ADD CONSTRAINT asg_check_out_damage_pkey PRIMARY KEY (check_out_id, furniture_item_id);


--
-- Name: asg_check_out_declaration asg_check_out_declaration_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_declaration
    ADD CONSTRAINT asg_check_out_declaration_pkey PRIMARY KEY (allocation_id);


--
-- Name: asg_check_out_dispute_item asg_check_out_dispute_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_dispute_item
    ADD CONSTRAINT asg_check_out_dispute_item_pkey PRIMARY KEY (dispute_id, furniture_item_id);


--
-- Name: asg_check_out_dispute asg_check_out_dispute_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_dispute
    ADD CONSTRAINT asg_check_out_dispute_pkey PRIMARY KEY (id);


--
-- Name: asg_check_out_meter_report asg_check_out_meter_report_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_meter_report
    ADD CONSTRAINT asg_check_out_meter_report_pkey PRIMARY KEY (allocation_id);


--
-- Name: asg_check_out asg_check_out_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out
    ADD CONSTRAINT asg_check_out_pkey PRIMARY KEY (id);


--
-- Name: asg_damage_claim asg_damage_claim_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_damage_claim
    ADD CONSTRAINT asg_damage_claim_pkey PRIMARY KEY (id);


--
-- Name: asg_furniture_report asg_furniture_report_allocation_id_furniture_item_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_furniture_report
    ADD CONSTRAINT asg_furniture_report_allocation_id_furniture_item_id_key UNIQUE (allocation_id, furniture_item_id);


--
-- Name: asg_furniture_report_photo asg_furniture_report_photo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_furniture_report_photo
    ADD CONSTRAINT asg_furniture_report_photo_pkey PRIMARY KEY (id);


--
-- Name: asg_furniture_report asg_furniture_report_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_furniture_report
    ADD CONSTRAINT asg_furniture_report_pkey PRIMARY KEY (id);


--
-- Name: asg_handover_item asg_handover_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover_item
    ADD CONSTRAINT asg_handover_item_pkey PRIMARY KEY (handover_id, furniture_item_id);


--
-- Name: asg_handover_photo asg_handover_photo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover_photo
    ADD CONSTRAINT asg_handover_photo_pkey PRIMARY KEY (id);


--
-- Name: asg_handover asg_handover_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover
    ADD CONSTRAINT asg_handover_pkey PRIMARY KEY (id);


--
-- Name: asg_item_charge asg_item_charge_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_item_charge
    ADD CONSTRAINT asg_item_charge_pkey PRIMARY KEY (id);


--
-- Name: asg_late_check_in asg_late_check_in_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_late_check_in
    ADD CONSTRAINT asg_late_check_in_pkey PRIMARY KEY (id);


--
-- Name: asg_proposal_item asg_proposal_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_proposal_item
    ADD CONSTRAINT asg_proposal_item_pkey PRIMARY KEY (id);


--
-- Name: asg_renewal asg_renewal_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_renewal
    ADD CONSTRAINT asg_renewal_pkey PRIMARY KEY (term_id);


--
-- Name: asg_room_record asg_room_record_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_room_record
    ADD CONSTRAINT asg_room_record_pkey PRIMARY KEY (id);


--
-- Name: asg_room_record asg_room_record_room_id_term_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_room_record
    ADD CONSTRAINT asg_room_record_room_id_term_id_key UNIQUE (room_id, term_id);


--
-- Name: asg_run_block asg_run_block_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_run_block
    ADD CONSTRAINT asg_run_block_pkey PRIMARY KEY (run_id, building_id);


--
-- Name: asg_run asg_run_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_run
    ADD CONSTRAINT asg_run_pkey PRIMARY KEY (id);


--
-- Name: asg_stay asg_stay_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_stay
    ADD CONSTRAINT asg_stay_pkey PRIMARY KEY (id);


--
-- Name: asg_termination asg_termination_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_termination
    ADD CONSTRAINT asg_termination_pkey PRIMARY KEY (id);


--
-- Name: auth_action_token auth_action_token_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_action_token
    ADD CONSTRAINT auth_action_token_pkey PRIMARY KEY (id);


--
-- Name: auth_action_token auth_action_token_token_hash_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_action_token
    ADD CONSTRAINT auth_action_token_token_hash_key UNIQUE (token_hash);


--
-- Name: auth_consent auth_consent_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_consent
    ADD CONSTRAINT auth_consent_pkey PRIMARY KEY (id);


--
-- Name: auth_erasure_request auth_erasure_request_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_erasure_request
    ADD CONSTRAINT auth_erasure_request_pkey PRIMARY KEY (id);


--
-- Name: auth_reconciliation_item auth_reconciliation_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_reconciliation_item
    ADD CONSTRAINT auth_reconciliation_item_pkey PRIMARY KEY (id);


--
-- Name: auth_reconciliation auth_reconciliation_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_reconciliation
    ADD CONSTRAINT auth_reconciliation_pkey PRIMARY KEY (id);


--
-- Name: auth_schedule_send auth_schedule_send_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_schedule_send
    ADD CONSTRAINT auth_schedule_send_pkey PRIMARY KEY (week_start, building_id);


--
-- Name: auth_schedule_week auth_schedule_week_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_schedule_week
    ADD CONSTRAINT auth_schedule_week_pkey PRIMARY KEY (week_start);


--
-- Name: auth_session auth_session_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_session
    ADD CONSTRAINT auth_session_pkey PRIMARY KEY (id);


--
-- Name: auth_session auth_session_token_hash_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_session
    ADD CONSTRAINT auth_session_token_hash_key UNIQUE (token_hash);


--
-- Name: auth_staff_account_request auth_staff_account_request_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_account_request
    ADD CONSTRAINT auth_staff_account_request_pkey PRIMARY KEY (id);


--
-- Name: auth_staff_activity auth_staff_activity_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_activity
    ADD CONSTRAINT auth_staff_activity_pkey PRIMARY KEY (id);


--
-- Name: auth_staff_profile auth_staff_profile_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_profile
    ADD CONSTRAINT auth_staff_profile_pkey PRIMARY KEY (user_id);


--
-- Name: auth_staff_shift auth_staff_shift_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_shift
    ADD CONSTRAINT auth_staff_shift_pkey PRIMARY KEY (id);


--
-- Name: auth_staff_shift auth_staff_shift_user_id_weekday_start_time_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_shift
    ADD CONSTRAINT auth_staff_shift_user_id_weekday_start_time_key UNIQUE (user_id, weekday, start_time);


--
-- Name: auth_staff_week auth_staff_week_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_week
    ADD CONSTRAINT auth_staff_week_pkey PRIMARY KEY (user_id, week_start);


--
-- Name: auth_staff_week_shift auth_staff_week_shift_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_week_shift
    ADD CONSTRAINT auth_staff_week_shift_pkey PRIMARY KEY (id);


--
-- Name: auth_staff_week_shift auth_staff_week_shift_user_id_week_start_weekday_start_time_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_week_shift
    ADD CONSTRAINT auth_staff_week_shift_user_id_week_start_weekday_start_time_key UNIQUE (user_id, week_start, weekday, start_time);


--
-- Name: auth_student_emergency_contact auth_student_emergency_contact_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student_emergency_contact
    ADD CONSTRAINT auth_student_emergency_contact_pkey PRIMARY KEY (id);


--
-- Name: auth_student_import auth_student_import_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student_import
    ADD CONSTRAINT auth_student_import_pkey PRIMARY KEY (id);


--
-- Name: auth_student_import_row auth_student_import_row_import_id_line_no_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student_import_row
    ADD CONSTRAINT auth_student_import_row_import_id_line_no_key UNIQUE (import_id, line_no);


--
-- Name: auth_student_import_row auth_student_import_row_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student_import_row
    ADD CONSTRAINT auth_student_import_row_pkey PRIMARY KEY (id);


--
-- Name: auth_student auth_student_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student
    ADD CONSTRAINT auth_student_pkey PRIMARY KEY (user_id);


--
-- Name: auth_student auth_student_student_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student
    ADD CONSTRAINT auth_student_student_code_key UNIQUE (student_code);


--
-- Name: auth_user_block auth_user_block_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_user_block
    ADD CONSTRAINT auth_user_block_pkey PRIMARY KEY (user_id, building_id);


--
-- Name: auth_user auth_user_google_sub_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_user
    ADD CONSTRAINT auth_user_google_sub_key UNIQUE (google_sub);


--
-- Name: auth_user auth_user_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_user
    ADD CONSTRAINT auth_user_pkey PRIMARY KEY (id);


--
-- Name: bil_bank_transaction_archive bil_bank_transaction_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_bank_transaction_archive
    ADD CONSTRAINT bil_bank_transaction_pkey PRIMARY KEY (id);


--
-- Name: bil_deferred_utility bil_deferred_utility_allocation_id_period_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_deferred_utility
    ADD CONSTRAINT bil_deferred_utility_allocation_id_period_id_key UNIQUE (allocation_id, period_id);


--
-- Name: bil_deferred_utility bil_deferred_utility_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_deferred_utility
    ADD CONSTRAINT bil_deferred_utility_pkey PRIMARY KEY (id);


--
-- Name: bil_invoice bil_invoice_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_invoice
    ADD CONSTRAINT bil_invoice_code_key UNIQUE (code);


--
-- Name: bil_invoice bil_invoice_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_invoice
    ADD CONSTRAINT bil_invoice_pkey PRIMARY KEY (id);


--
-- Name: bil_invoice bil_invoice_transfer_content_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_invoice
    ADD CONSTRAINT bil_invoice_transfer_content_key UNIQUE (transfer_content);


--
-- Name: bil_meter_cut bil_meter_cut_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_cut
    ADD CONSTRAINT bil_meter_cut_pkey PRIMARY KEY (id);


--
-- Name: bil_meter_period bil_meter_period_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_period
    ADD CONSTRAINT bil_meter_period_pkey PRIMARY KEY (id);


--
-- Name: bil_meter_reading bil_meter_reading_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_reading
    ADD CONSTRAINT bil_meter_reading_pkey PRIMARY KEY (id);


--
-- Name: bil_no_check_out_settlement bil_no_check_out_settlement_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_no_check_out_settlement
    ADD CONSTRAINT bil_no_check_out_settlement_pkey PRIMARY KEY (allocation_id);


--
-- Name: bil_payment bil_payment_bank_transaction_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment
    ADD CONSTRAINT bil_payment_bank_transaction_id_key UNIQUE (bank_transaction_id);


--
-- Name: bil_payment bil_payment_claim_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment
    ADD CONSTRAINT bil_payment_claim_id_key UNIQUE (claim_id);


--
-- Name: bil_payment_claim bil_payment_claim_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment_claim
    ADD CONSTRAINT bil_payment_claim_pkey PRIMARY KEY (id);


--
-- Name: bil_payment bil_payment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment
    ADD CONSTRAINT bil_payment_pkey PRIMARY KEY (id);


--
-- Name: bil_refund bil_refund_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_refund
    ADD CONSTRAINT bil_refund_pkey PRIMARY KEY (id);


--
-- Name: bil_utility_warning bil_utility_warning_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_utility_warning
    ADD CONSTRAINT bil_utility_warning_pkey PRIMARY KEY (id);


--
-- Name: cfg_block_settings cfg_block_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_block_settings
    ADD CONSTRAINT cfg_block_settings_pkey PRIMARY KEY (building_id);


--
-- Name: cfg_eligibility_criterion cfg_eligibility_criterion_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_eligibility_criterion
    ADD CONSTRAINT cfg_eligibility_criterion_pkey PRIMARY KEY (key);


--
-- Name: cfg_fee_policy cfg_fee_policy_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_fee_policy
    ADD CONSTRAINT cfg_fee_policy_pkey PRIMARY KEY (id);


--
-- Name: cfg_lookup cfg_lookup_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_lookup
    ADD CONSTRAINT cfg_lookup_pkey PRIMARY KEY (list_key, code);


--
-- Name: cfg_matching_snapshot cfg_matching_snapshot_label_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_matching_snapshot
    ADD CONSTRAINT cfg_matching_snapshot_label_key UNIQUE (label);


--
-- Name: cfg_matching_snapshot cfg_matching_snapshot_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_matching_snapshot
    ADD CONSTRAINT cfg_matching_snapshot_pkey PRIMARY KEY (id);


--
-- Name: cfg_parameter cfg_parameter_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_parameter
    ADD CONSTRAINT cfg_parameter_pkey PRIMARY KEY (key);


--
-- Name: cfg_priority_group cfg_priority_group_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_priority_group
    ADD CONSTRAINT cfg_priority_group_key_key UNIQUE (key);


--
-- Name: cfg_priority_group cfg_priority_group_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_priority_group
    ADD CONSTRAINT cfg_priority_group_pkey PRIMARY KEY (id);


--
-- Name: cfg_refund_rule cfg_refund_rule_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_refund_rule
    ADD CONSTRAINT cfg_refund_rule_pkey PRIMARY KEY (id);


--
-- Name: cfg_room_class cfg_room_class_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_room_class
    ADD CONSTRAINT cfg_room_class_name_key UNIQUE (name);


--
-- Name: cfg_room_class cfg_room_class_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_room_class
    ADD CONSTRAINT cfg_room_class_pkey PRIMARY KEY (id);


--
-- Name: cfg_room_type cfg_room_type_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_room_type
    ADD CONSTRAINT cfg_room_type_name_key UNIQUE (name);


--
-- Name: cfg_room_type cfg_room_type_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_room_type
    ADD CONSTRAINT cfg_room_type_pkey PRIMARY KEY (id);


--
-- Name: cfg_term cfg_term_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term
    ADD CONSTRAINT cfg_term_code_key UNIQUE (code);


--
-- Name: cfg_term cfg_term_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term
    ADD CONSTRAINT cfg_term_pkey PRIMARY KEY (id);


--
-- Name: cfg_term_price cfg_term_price_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_price
    ADD CONSTRAINT cfg_term_price_pkey PRIMARY KEY (term_id, room_type_id, room_class_id);


--
-- Name: cfg_term_request cfg_term_request_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_request
    ADD CONSTRAINT cfg_term_request_code_key UNIQUE (code);


--
-- Name: cfg_term_request_event cfg_term_request_event_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_request_event
    ADD CONSTRAINT cfg_term_request_event_pkey PRIMARY KEY (id);


--
-- Name: cfg_term_request cfg_term_request_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_request
    ADD CONSTRAINT cfg_term_request_pkey PRIMARY KEY (id);


--
-- Name: cfg_utility_policy cfg_utility_policy_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_utility_policy
    ADD CONSTRAINT cfg_utility_policy_pkey PRIMARY KEY (id);


--
-- Name: cfg_term ex_term_no_overlap; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term
    ADD CONSTRAINT ex_term_no_overlap EXCLUDE USING gist (daterange(stay_start, stay_end, '[]'::text) WITH &&) WHERE (((status)::text <> 'DRAFT'::text));


--
-- Name: inv_bed inv_bed_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_bed
    ADD CONSTRAINT inv_bed_pkey PRIMARY KEY (id);


--
-- Name: inv_building inv_building_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_building
    ADD CONSTRAINT inv_building_code_key UNIQUE (code);


--
-- Name: inv_building inv_building_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_building
    ADD CONSTRAINT inv_building_pkey PRIMARY KEY (id);


--
-- Name: inv_door_code inv_door_code_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_door_code
    ADD CONSTRAINT inv_door_code_pkey PRIMARY KEY (id);


--
-- Name: inv_door_code_task inv_door_code_task_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_door_code_task
    ADD CONSTRAINT inv_door_code_task_pkey PRIMARY KEY (id);


--
-- Name: inv_floor_layout inv_floor_layout_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_floor_layout
    ADD CONSTRAINT inv_floor_layout_pkey PRIMARY KEY (floor_id, room_type_id);


--
-- Name: inv_floor inv_floor_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_floor
    ADD CONSTRAINT inv_floor_pkey PRIMARY KEY (id);


--
-- Name: inv_furniture_condition inv_furniture_condition_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_condition
    ADD CONSTRAINT inv_furniture_condition_pkey PRIMARY KEY (code);


--
-- Name: inv_furniture_event inv_furniture_event_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_event
    ADD CONSTRAINT inv_furniture_event_pkey PRIMARY KEY (id);


--
-- Name: inv_furniture_item inv_furniture_item_asset_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_item
    ADD CONSTRAINT inv_furniture_item_asset_code_key UNIQUE (asset_code);


--
-- Name: inv_furniture_item inv_furniture_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_item
    ADD CONSTRAINT inv_furniture_item_pkey PRIMARY KEY (id);


--
-- Name: inv_furniture_move inv_furniture_move_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_move
    ADD CONSTRAINT inv_furniture_move_pkey PRIMARY KEY (id);


--
-- Name: inv_furniture_type inv_furniture_type_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_type
    ADD CONSTRAINT inv_furniture_type_code_key UNIQUE (code);


--
-- Name: inv_furniture_type inv_furniture_type_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_type
    ADD CONSTRAINT inv_furniture_type_name_key UNIQUE (name);


--
-- Name: inv_furniture_type inv_furniture_type_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_type
    ADD CONSTRAINT inv_furniture_type_pkey PRIMARY KEY (id);


--
-- Name: inv_room_class_requirement inv_room_class_requirement_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room_class_requirement
    ADD CONSTRAINT inv_room_class_requirement_pkey PRIMARY KEY (room_class_id, furniture_type_id);


--
-- Name: inv_room_class_term inv_room_class_term_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room_class_term
    ADD CONSTRAINT inv_room_class_term_pkey PRIMARY KEY (room_id, term_id);


--
-- Name: inv_room inv_room_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room
    ADD CONSTRAINT inv_room_code_key UNIQUE (code);


--
-- Name: inv_room inv_room_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room
    ADD CONSTRAINT inv_room_pkey PRIMARY KEY (id);


--
-- Name: mnt_checklist_item mnt_checklist_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_checklist_item
    ADD CONSTRAINT mnt_checklist_item_pkey PRIMARY KEY (id);


--
-- Name: mnt_checklist mnt_checklist_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_checklist
    ADD CONSTRAINT mnt_checklist_pkey PRIMARY KEY (id);


--
-- Name: mnt_inspection_photo mnt_inspection_photo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_photo
    ADD CONSTRAINT mnt_inspection_photo_pkey PRIMARY KEY (id);


--
-- Name: mnt_inspection_result mnt_inspection_result_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_result
    ADD CONSTRAINT mnt_inspection_result_pkey PRIMARY KEY (inspection_room_id, item_id);


--
-- Name: mnt_inspection_room_check mnt_inspection_room_check_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_room_check
    ADD CONSTRAINT mnt_inspection_room_check_pkey PRIMARY KEY (inspection_room_id, check_key);


--
-- Name: mnt_inspection_room mnt_inspection_room_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_room
    ADD CONSTRAINT mnt_inspection_room_pkey PRIMARY KEY (id);


--
-- Name: mnt_inspection_run mnt_inspection_run_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_run
    ADD CONSTRAINT mnt_inspection_run_pkey PRIMARY KEY (id);


--
-- Name: mnt_inspection_schedule mnt_inspection_schedule_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_schedule
    ADD CONSTRAINT mnt_inspection_schedule_pkey PRIMARY KEY (id);


--
-- Name: mnt_request mnt_request_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request
    ADD CONSTRAINT mnt_request_code_key UNIQUE (code);


--
-- Name: mnt_request_event mnt_request_event_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request_event
    ADD CONSTRAINT mnt_request_event_pkey PRIMARY KEY (id);


--
-- Name: mnt_request_photo mnt_request_photo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request_photo
    ADD CONSTRAINT mnt_request_photo_pkey PRIMARY KEY (request_id, file_id);


--
-- Name: mnt_request mnt_request_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request
    ADD CONSTRAINT mnt_request_pkey PRIMARY KEY (id);


--
-- Name: ntf_announcement_block ntf_announcement_block_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_announcement_block
    ADD CONSTRAINT ntf_announcement_block_pkey PRIMARY KEY (announcement_id, building_id);


--
-- Name: ntf_announcement ntf_announcement_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_announcement
    ADD CONSTRAINT ntf_announcement_pkey PRIMARY KEY (id);


--
-- Name: ntf_announcement_read ntf_announcement_read_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_announcement_read
    ADD CONSTRAINT ntf_announcement_read_pkey PRIMARY KEY (announcement_id, user_id);


--
-- Name: ntf_device ntf_device_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_device
    ADD CONSTRAINT ntf_device_pkey PRIMARY KEY (id);


--
-- Name: ntf_device ntf_device_token_hash_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_device
    ADD CONSTRAINT ntf_device_token_hash_key UNIQUE (token_hash);


--
-- Name: ntf_email_campaign ntf_email_campaign_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_email_campaign
    ADD CONSTRAINT ntf_email_campaign_pkey PRIMARY KEY (id);


--
-- Name: ntf_email_outbox ntf_email_outbox_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_email_outbox
    ADD CONSTRAINT ntf_email_outbox_pkey PRIMARY KEY (id);


--
-- Name: ntf_email_template ntf_email_template_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_email_template
    ADD CONSTRAINT ntf_email_template_pkey PRIMARY KEY (key);


--
-- Name: ntf_notification ntf_notification_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_notification
    ADD CONSTRAINT ntf_notification_pkey PRIMARY KEY (id);


--
-- Name: ntf_template ntf_template_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_template
    ADD CONSTRAINT ntf_template_pkey PRIMARY KEY (key);


--
-- Name: req_escalation_event req_escalation_event_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_escalation_event
    ADD CONSTRAINT req_escalation_event_pkey PRIMARY KEY (id);


--
-- Name: req_escalation req_escalation_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_escalation
    ADD CONSTRAINT req_escalation_pkey PRIMARY KEY (id);


--
-- Name: req_room_change req_room_change_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_code_key UNIQUE (code);


--
-- Name: req_room_change req_room_change_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_pkey PRIMARY KEY (id);


--
-- Name: req_room_class_change req_room_class_change_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_change
    ADD CONSTRAINT req_room_class_change_code_key UNIQUE (code);


--
-- Name: req_room_class_change req_room_class_change_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_change
    ADD CONSTRAINT req_room_class_change_pkey PRIMARY KEY (id);


--
-- Name: req_room_class_consent req_room_class_consent_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_consent
    ADD CONSTRAINT req_room_class_consent_pkey PRIMARY KEY (change_id, student_id);


--
-- Name: req_routing_rule req_routing_rule_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_routing_rule
    ADD CONSTRAINT req_routing_rule_pkey PRIMARY KEY (id);


--
-- Name: req_sla_policy req_sla_policy_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_sla_policy
    ADD CONSTRAINT req_sla_policy_pkey PRIMARY KEY (building_id);


--
-- Name: req_swap req_swap_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_swap
    ADD CONSTRAINT req_swap_pkey PRIMARY KEY (id);


--
-- Name: shared_audit_log shared_audit_log_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_audit_log
    ADD CONSTRAINT shared_audit_log_pkey PRIMARY KEY (id);


--
-- Name: shared_file shared_file_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_file
    ADD CONSTRAINT shared_file_pkey PRIMARY KEY (id);


--
-- Name: shared_file shared_file_storage_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_file
    ADD CONSTRAINT shared_file_storage_key_key UNIQUE (storage_key);


--
-- Name: sys_demo_clock sys_demo_clock_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sys_demo_clock
    ADD CONSTRAINT sys_demo_clock_pkey PRIMARY KEY (id);


--
-- Name: sys_demo_jump sys_demo_jump_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sys_demo_jump
    ADD CONSTRAINT sys_demo_jump_pkey PRIMARY KEY (id);


--
-- Name: sys_job_run sys_job_run_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sys_job_run
    ADD CONSTRAINT sys_job_run_pkey PRIMARY KEY (id);


--
-- Name: auth_consent ux_auth_consent; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_consent
    ADD CONSTRAINT ux_auth_consent UNIQUE (user_id, version);


--
-- Name: bil_bank_transaction_archive ux_bank_txn; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_bank_transaction_archive
    ADD CONSTRAINT ux_bank_txn UNIQUE (provider, provider_txn_id);


--
-- Name: inv_bed ux_bed; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_bed
    ADD CONSTRAINT ux_bed UNIQUE (room_id, label);


--
-- Name: mnt_checklist ux_checklist_version; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_checklist
    ADD CONSTRAINT ux_checklist_version UNIQUE (family_key, version);


--
-- Name: inv_floor ux_floor; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_floor
    ADD CONSTRAINT ux_floor UNIQUE (building_id, floor_no);


--
-- Name: mnt_inspection_room ux_inspection_room; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_room
    ADD CONSTRAINT ux_inspection_room UNIQUE (run_id, room_id);


--
-- Name: asg_item_charge ux_item_charge; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_item_charge
    ADD CONSTRAINT ux_item_charge UNIQUE (furniture_item_id, baseline_at);


--
-- Name: bil_meter_period ux_meter_period; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_period
    ADD CONSTRAINT ux_meter_period UNIQUE (building_id, period_start);


--
-- Name: bil_meter_reading ux_meter_reading; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_reading
    ADD CONSTRAINT ux_meter_reading UNIQUE (period_id, room_id);


--
-- Name: asg_proposal_item ux_proposal_app; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_proposal_item
    ADD CONSTRAINT ux_proposal_app UNIQUE (run_id, application_id);


--
-- Name: vis_family_day vis_family_day_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_family_day
    ADD CONSTRAINT vis_family_day_pkey PRIMARY KEY (id);


--
-- Name: vis_registration vis_registration_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_registration
    ADD CONSTRAINT vis_registration_pkey PRIMARY KEY (id);


--
-- Name: vis_time_slot vis_time_slot_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_time_slot
    ADD CONSTRAINT vis_time_slot_pkey PRIMARY KEY (id);


--
-- Name: vis_visitor vis_visitor_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_visitor
    ADD CONSTRAINT vis_visitor_pkey PRIMARY KEY (id);


--
-- Name: ix_alloc_application; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_alloc_application ON public.asg_allocation USING btree (application_id);


--
-- Name: ix_alloc_renewal; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_alloc_renewal ON public.asg_allocation USING btree (term_id, renewal) WHERE (((status)::text = 'ACTIVE'::text) AND (renewal IS NOT NULL));


--
-- Name: ix_alloc_stay; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_alloc_stay ON public.asg_allocation USING btree (stay_id);


--
-- Name: ix_alloc_term; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_alloc_term ON public.asg_allocation USING btree (term_id, status);


--
-- Name: ix_alloc_waiting_code; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_alloc_waiting_code ON public.asg_allocation USING btree (term_id) WHERE (((status)::text = 'ACTIVE'::text) AND (code_released_at IS NULL));


--
-- Name: ix_announcement_read_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_announcement_read_user ON public.ntf_announcement_read USING btree (user_id);


--
-- Name: ix_announcement_shown; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_announcement_shown ON public.ntf_announcement USING btree (shown_from DESC, id DESC);


--
-- Name: ix_app_deposit_due; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_app_deposit_due ON public.app_application USING btree (deposit_due_at) WHERE ((status)::text = 'AWAITING_DEPOSIT'::text);


--
-- Name: ix_app_event_app; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_app_event_app ON public.app_application_event USING btree (application_id, at);


--
-- Name: ix_app_student; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_app_student ON public.app_application USING btree (student_id, created_at DESC);


--
-- Name: ix_app_term_gender_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_app_term_gender_status ON public.app_application USING btree (term_id, gender, status);


--
-- Name: ix_app_term_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_app_term_status ON public.app_application USING btree (term_id, status);


--
-- Name: ix_asg_run_term; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_asg_run_term ON public.asg_run USING btree (term_id, started_at DESC);


--
-- Name: ix_ast_question; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_ast_question ON public.ast_question USING btree (user_id, asked_at);


--
-- Name: ix_ast_question_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_ast_question_at ON public.ast_question USING btree (asked_at);


--
-- Name: ix_audit_action_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_audit_action_at ON public.shared_audit_log USING btree (action, at DESC);


--
-- Name: ix_audit_actor_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_audit_actor_at ON public.shared_audit_log USING btree (actor_id, at DESC);


--
-- Name: ix_audit_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_audit_at ON public.shared_audit_log USING btree (at DESC);


--
-- Name: ix_auth_action_token_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_action_token_user ON public.auth_action_token USING btree (user_id, purpose);


--
-- Name: ix_auth_erasure_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_erasure_status ON public.auth_erasure_request USING btree (status, requested_at);


--
-- Name: ix_auth_rate_event; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_rate_event ON public.auth_rate_event USING btree (bucket, client, at);


--
-- Name: ix_auth_rate_event_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_rate_event_at ON public.auth_rate_event USING btree (bucket, at);


--
-- Name: ix_auth_session_expires; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_session_expires ON public.auth_session USING btree (expires_at);


--
-- Name: ix_auth_session_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_session_user ON public.auth_session USING btree (user_id) WHERE (revoked_at IS NULL);


--
-- Name: ix_auth_staff_activity_flagged; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_staff_activity_flagged ON public.auth_staff_activity USING btree (at DESC) WHERE (NOT (in_shift AND role_match));


--
-- Name: ix_auth_staff_activity_user_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_staff_activity_user_at ON public.auth_staff_activity USING btree (user_id, at DESC);


--
-- Name: ix_auth_staff_shift_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_staff_shift_user ON public.auth_staff_shift USING btree (user_id);


--
-- Name: ix_auth_student_emergency_contact_student; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_student_emergency_contact_student ON public.auth_student_emergency_contact USING btree (student_id, "position");


--
-- Name: ix_auth_student_gender; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_student_gender ON public.auth_student USING btree (gender);


--
-- Name: ix_auth_student_pending; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_student_pending ON public.auth_student USING btree (verification) WHERE ((verification)::text <> 'VERIFIED'::text);


--
-- Name: ix_auth_user_role_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_auth_user_role_status ON public.auth_user USING btree (role, status);


--
-- Name: ix_bank_txn_pending; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_bank_txn_pending ON public.bil_bank_transaction_archive USING btree (received_at) WHERE ((match_status)::text = 'PENDING'::text);


--
-- Name: ix_claim_invoice; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_claim_invoice ON public.bil_payment_claim USING btree (invoice_id, claimed_at DESC);


--
-- Name: ix_claim_student; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_claim_student ON public.bil_payment_claim USING btree (student_id);


--
-- Name: ix_claim_waiting; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_claim_waiting ON public.bil_payment_claim USING btree (claimed_at) WHERE ((status)::text = 'CLAIMED'::text);


--
-- Name: ix_class_change_term; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_class_change_term ON public.req_room_class_change USING btree (term_id, status);


--
-- Name: ix_consent_student; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_consent_student ON public.req_room_class_consent USING btree (student_id, status);


--
-- Name: ix_damage_claim_allocation; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_damage_claim_allocation ON public.asg_damage_claim USING btree (allocation_id, status);


--
-- Name: ix_damage_claim_declined; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_damage_claim_declined ON public.asg_damage_claim USING btree (id) WHERE (((status)::text = 'DECLINED'::text) AND (manager_review IS NULL));


--
-- Name: ix_deferred_utility_open; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_deferred_utility_open ON public.bil_deferred_utility USING btree (student_id) WHERE (settled_at IS NULL);


--
-- Name: ix_door_code_room; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_door_code_room ON public.inv_door_code USING btree (room_id, proposed_at DESC);


--
-- Name: ix_email_outbox_campaign; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_email_outbox_campaign ON public.ntf_email_outbox USING btree (campaign_id) WHERE (campaign_id IS NOT NULL);


--
-- Name: ix_email_outbox_due; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_email_outbox_due ON public.ntf_email_outbox USING btree (not_before) WHERE ((status)::text = 'PENDING'::text);


--
-- Name: ix_escalation_block; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_escalation_block ON public.req_escalation USING btree (building_id, status);


--
-- Name: ix_escalation_source_code; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_escalation_source_code ON public.req_escalation USING btree (source_code);


--
-- Name: ix_furniture_bed; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_furniture_bed ON public.inv_furniture_item USING btree (bed_id) WHERE (bed_id IS NOT NULL);


--
-- Name: ix_furniture_event_item; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_furniture_event_item ON public.inv_furniture_event USING btree (item_id, at DESC);


--
-- Name: ix_furniture_move_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_furniture_move_status ON public.inv_furniture_move USING btree (status, created_at);


--
-- Name: ix_furniture_report_alloc; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_furniture_report_alloc ON public.asg_furniture_report USING btree (allocation_id);


--
-- Name: ix_furniture_report_photo; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_furniture_report_photo ON public.asg_furniture_report_photo USING btree (allocation_id, furniture_item_id);


--
-- Name: ix_furniture_room; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_furniture_room ON public.inv_furniture_item USING btree (room_id) WHERE (room_id IS NOT NULL);


--
-- Name: ix_furniture_store; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_furniture_store ON public.inv_furniture_item USING btree (store_building_id) WHERE (store_building_id IS NOT NULL);


--
-- Name: ix_furniture_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_furniture_type ON public.inv_furniture_item USING btree (furniture_type_id);


--
-- Name: ix_handover_photo; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_handover_photo ON public.asg_handover_photo USING btree (handover_id);


--
-- Name: ix_handover_room; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_handover_room ON public.asg_handover USING btree (room_id, status);


--
-- Name: ix_handover_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_handover_status ON public.asg_handover USING btree (status, due_at);


--
-- Name: ix_inspection_check_key; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_inspection_check_key ON public.mnt_inspection_room_check USING btree (check_key);


--
-- Name: ix_inspection_photo; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_inspection_photo ON public.mnt_inspection_photo USING btree (inspection_room_id);


--
-- Name: ix_inspection_run_block; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_inspection_run_block ON public.mnt_inspection_run USING btree (building_id, run_date);


--
-- Name: ix_invite_expires; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_invite_expires ON public.app_roommate_invitation USING btree (expires_at) WHERE ((status)::text = 'PENDING'::text);


--
-- Name: ix_invite_invitee; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_invite_invitee ON public.app_roommate_invitation USING btree (invitee_student_id, status);


--
-- Name: ix_invoice_building; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_invoice_building ON public.bil_invoice USING btree (building_id, status);


--
-- Name: ix_invoice_due; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_invoice_due ON public.bil_invoice USING btree (due_at) WHERE ((status)::text = ANY ((ARRAY['UNPAID'::character varying, 'OVERDUE'::character varying])::text[]));


--
-- Name: ix_invoice_student_term; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_invoice_student_term ON public.bil_invoice USING btree (student_id, term_id);


--
-- Name: ix_invoice_term_gender; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_invoice_term_gender ON public.bil_invoice USING btree (term_id, gender, status);


--
-- Name: ix_invoice_term_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_invoice_term_status ON public.bil_invoice USING btree (term_id, status);


--
-- Name: ix_meter_cut_room; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_meter_cut_room ON public.bil_meter_cut USING btree (room_id, cut_date);


--
-- Name: ix_mnt_assignee; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_mnt_assignee ON public.mnt_request USING btree (assignee_id) WHERE ((status)::text = ANY ((ARRAY['ASSIGNED'::character varying, 'IN_PROGRESS'::character varying])::text[]));


--
-- Name: ix_mnt_block_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_mnt_block_status ON public.mnt_request USING btree (building_id, status);


--
-- Name: ix_mnt_event_request; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_mnt_event_request ON public.mnt_request_event USING btree (request_id, at);


--
-- Name: ix_mnt_furniture_item; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_mnt_furniture_item ON public.mnt_request USING btree (furniture_item_id) WHERE (furniture_item_id IS NOT NULL);


--
-- Name: ix_mnt_reporter; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_mnt_reporter ON public.mnt_request USING btree (reporter_id);


--
-- Name: ix_mnt_room; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_mnt_room ON public.mnt_request USING btree (room_id, reported_at DESC);


--
-- Name: ix_mnt_sla; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_mnt_sla ON public.mnt_request USING btree (sla_due_at) WHERE ((status)::text = ANY ((ARRAY['SUBMITTED'::character varying, 'ASSIGNED'::character varying, 'IN_PROGRESS'::character varying])::text[]));


--
-- Name: ix_mnt_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_mnt_status ON public.mnt_request USING btree (status, priority);


--
-- Name: ix_ntf_device_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_ntf_device_user ON public.ntf_device USING btree (user_id) WHERE (disabled_at IS NULL);


--
-- Name: ix_ntf_user_created; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_ntf_user_created ON public.ntf_notification USING btree (user_id, created_at DESC);


--
-- Name: ix_ntf_user_unread; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_ntf_user_unread ON public.ntf_notification USING btree (user_id) WHERE (read_at IS NULL);


--
-- Name: ix_proposal_block; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_proposal_block ON public.asg_proposal_item USING btree (run_id, building_id);


--
-- Name: ix_rc_allocation; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_rc_allocation ON public.req_room_change USING btree (allocation_id);


--
-- Name: ix_rc_block_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_rc_block_status ON public.req_room_change USING btree (building_id, status);


--
-- Name: ix_rc_term_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_rc_term_status ON public.req_room_change USING btree (term_id, status);


--
-- Name: ix_reconciliation_item; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_reconciliation_item ON public.auth_reconciliation_item USING btree (reconciliation_id, grp, status);


--
-- Name: ix_reconciliation_term; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_reconciliation_term ON public.auth_reconciliation USING btree (term_id, created_at DESC);


--
-- Name: ix_refund_block_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_refund_block_status ON public.bil_refund USING btree (building_id, status);


--
-- Name: ix_refund_term_gender; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_refund_term_gender ON public.bil_refund USING btree (term_id, gender, status);


--
-- Name: ix_room_building_floor; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_room_building_floor ON public.inv_room USING btree (building_id, floor_id);


--
-- Name: ix_room_class; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_room_class ON public.inv_room USING btree (room_class_id);


--
-- Name: ix_room_class_term_term; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_room_class_term_term ON public.inv_room_class_term USING btree (term_id);


--
-- Name: ix_room_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_room_type ON public.inv_room USING btree (room_type_id);


--
-- Name: ix_roommate_check; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_roommate_check ON public.app_roommate_check USING btree (term_id, student_id, at);


--
-- Name: ix_round2_expires; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_round2_expires ON public.app_round2_offer USING btree (expires_at) WHERE ((status)::text = 'PENDING'::text);


--
-- Name: ix_round2_option_offer; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_round2_option_offer ON public.app_round2_option USING btree (offer_id);


--
-- Name: ix_routing_block; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_routing_block ON public.req_routing_rule USING btree (building_id, request_type) WHERE active;


--
-- Name: ix_student_import_row_outcome; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_student_import_row_outcome ON public.auth_student_import_row USING btree (import_id, outcome);


--
-- Name: ix_student_import_uploaded; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_student_import_uploaded ON public.auth_student_import USING btree (uploaded_at DESC);


--
-- Name: ix_swap_blocks; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_swap_blocks ON public.req_swap USING btree (a_building_id, b_building_id, status);


--
-- Name: ix_swap_term_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_swap_term_status ON public.req_swap USING btree (term_id, status);


--
-- Name: ix_sys_job_run; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_sys_job_run ON public.sys_job_run USING btree (job, started_at DESC);


--
-- Name: ix_term_request_event; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_term_request_event ON public.cfg_term_request_event USING btree (request_id, at, id);


--
-- Name: ix_termination_term; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_termination_term ON public.asg_termination USING btree (term_id, status);


--
-- Name: ix_user_block_building; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_user_block_building ON public.auth_user_block USING btree (building_id);


--
-- Name: ix_utility_warning_student; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_utility_warning_student ON public.bil_utility_warning USING btree (student_id, issued_at DESC);


--
-- Name: ix_vis_family_day_building; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_vis_family_day_building ON public.vis_family_day USING btree (building_id, status);


--
-- Name: ix_vis_registration_slot; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_vis_registration_slot ON public.vis_registration USING btree (time_slot_id);


--
-- Name: ix_vis_registration_student; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_vis_registration_student ON public.vis_registration USING btree (student_id);


--
-- Name: ix_vis_time_slot_day; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_vis_time_slot_day ON public.vis_time_slot USING btree (family_day_id, starts_at);


--
-- Name: ix_vis_visitor_registration; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_vis_visitor_registration ON public.vis_visitor USING btree (registration_id);


--
-- Name: ux_alloc_bed_term; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_alloc_bed_term ON public.asg_allocation USING btree (bed_id, term_id) WHERE ((status)::text = ANY ((ARRAY['HELD'::character varying, 'ACTIVE'::character varying])::text[]));


--
-- Name: ux_alloc_student_term; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_alloc_student_term ON public.asg_allocation USING btree (student_id, term_id) WHERE ((status)::text = ANY ((ARRAY['HELD'::character varying, 'ACTIVE'::character varying])::text[]));


--
-- Name: ux_app_one_live_per_term; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_app_one_live_per_term ON public.app_application USING btree (term_id, student_id) WHERE ((status)::text <> ALL ((ARRAY['REJECTED'::character varying, 'CANCELLED'::character varying, 'EXPIRED'::character varying])::text[]));


--
-- Name: ux_asg_furniture_report_photo_meter; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_asg_furniture_report_photo_meter ON public.asg_furniture_report_photo USING btree (allocation_id, meter) WHERE (meter IS NOT NULL);


--
-- Name: ux_asg_one_live_run; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_asg_one_live_run ON public.asg_run USING btree (term_id) WHERE (((kind)::text <> 'DRY_RUN'::text) AND ((status)::text = ANY ((ARRAY['RUNNING'::character varying, 'PROPOSED'::character varying, 'IN_REVIEW'::character varying])::text[])));


--
-- Name: ux_auth_erasure_pending; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_auth_erasure_pending ON public.auth_erasure_request USING btree (student_id) WHERE ((status)::text = 'PENDING'::text);


--
-- Name: ux_auth_user_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_auth_user_email ON public.auth_user USING btree (lower((email)::text));


--
-- Name: ux_check_out_dispute_open; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_check_out_dispute_open ON public.asg_check_out_dispute USING btree (allocation_id) WHERE ((status)::text = 'OPEN'::text);


--
-- Name: ux_checklist_one_published; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_checklist_one_published ON public.mnt_checklist USING btree (family_key) WHERE ((status)::text = 'PUBLISHED'::text);


--
-- Name: ux_claim_open; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_claim_open ON public.bil_payment_claim USING btree (invoice_id) WHERE ((status)::text = 'CLAIMED'::text);


--
-- Name: ux_class_change_open; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_class_change_open ON public.req_room_class_change USING btree (room_id, term_id) WHERE ((status)::text = ANY ((ARRAY['AWAITING_CONSENT'::character varying, 'SUBMITTED'::character varying])::text[]));


--
-- Name: ux_door_code_active; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_door_code_active ON public.inv_door_code USING btree (room_id) WHERE ((status)::text = 'ACTIVE'::text);


--
-- Name: ux_door_code_proposed; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_door_code_proposed ON public.inv_door_code USING btree (room_id) WHERE ((status)::text = 'PROPOSED'::text);


--
-- Name: ux_door_task_open; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_door_task_open ON public.inv_door_code_task USING btree (room_id) WHERE (done_at IS NULL);


--
-- Name: ux_escalation_open; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_escalation_open ON public.req_escalation USING btree (source_type, source_id) WHERE ((status)::text = 'OPEN'::text);


--
-- Name: ux_furniture_planned_move; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_furniture_planned_move ON public.inv_furniture_move USING btree (item_id) WHERE ((status)::text = 'PLANNED'::text);


--
-- Name: ux_handover_allocation; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_handover_allocation ON public.asg_handover USING btree (allocation_id) WHERE ((status)::text <> 'CANCELLED'::text);


--
-- Name: ux_invite_one_pending_per_inviter; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_invite_one_pending_per_inviter ON public.app_roommate_invitation USING btree (inviter_application_id) WHERE ((status)::text = 'PENDING'::text);


--
-- Name: ux_invoice_one_deposit; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_invoice_one_deposit ON public.bil_invoice USING btree (application_id) WHERE (((type)::text = 'DEPOSIT'::text) AND ((status)::text <> 'VOID'::text));


--
-- Name: ux_invoice_one_term_fee; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_invoice_one_term_fee ON public.bil_invoice USING btree (allocation_id) WHERE (((type)::text = 'TERM_FEE'::text) AND ((status)::text <> 'VOID'::text));


--
-- Name: ux_late_one_pending; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_late_one_pending ON public.asg_late_check_in USING btree (allocation_id) WHERE ((status)::text = 'PENDING'::text);


--
-- Name: ux_matching_one_active; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_matching_one_active ON public.cfg_matching_snapshot USING btree (active) WHERE active;


--
-- Name: ux_payment_one_confirmed; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_payment_one_confirmed ON public.bil_payment USING btree (invoice_id) WHERE ((status)::text = 'CONFIRMED'::text);


--
-- Name: ux_proposal_bed; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_proposal_bed ON public.asg_proposal_item USING btree (run_id, bed_id) WHERE (bed_id IS NOT NULL);


--
-- Name: ux_rc_one_per_term; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_rc_one_per_term ON public.req_room_change USING btree (student_id, term_id);


--
-- Name: ux_refund_one_per_invoice; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_refund_one_per_invoice ON public.bil_refund USING btree (invoice_id) WHERE ((invoice_id IS NOT NULL) AND ((status)::text <> 'REJECTED'::text));


--
-- Name: ux_round2_bed_held; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_round2_bed_held ON public.app_round2_option USING btree (bed_id) WHERE held;


--
-- Name: ux_round2_one_pending; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_round2_one_pending ON public.app_round2_offer USING btree (application_id) WHERE ((status)::text = 'PENDING'::text);


--
-- Name: ux_stay_active; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_stay_active ON public.asg_stay USING btree (student_id) WHERE ((status)::text = 'ACTIVE'::text);


--
-- Name: ux_swap_one_open_a; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_swap_one_open_a ON public.req_swap USING btree (a_allocation_id) WHERE ((status)::text = ANY ((ARRAY['INVITED'::character varying, 'PENDING'::character varying, 'TO_MANAGER'::character varying])::text[]));


--
-- Name: ux_swap_one_sent_per_term; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_swap_one_sent_per_term ON public.req_swap USING btree (a_student_id, term_id);


--
-- Name: ux_sys_demo_jump_running; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_sys_demo_jump_running ON public.sys_demo_jump USING btree ((true)) WHERE ((status)::text = 'RUNNING'::text);


--
-- Name: ux_term_request_open; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_term_request_open ON public.cfg_term_request USING btree (lower((term_name)::text)) WHERE ((status)::text = ANY ((ARRAY['SUBMITTED'::character varying, 'IN_PROGRESS'::character varying, 'NEEDS_CHANGES'::character varying])::text[]));


--
-- Name: ux_term_request_term; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_term_request_term ON public.cfg_term_request USING btree (term_id) WHERE ((term_id IS NOT NULL) AND ((status)::text <> 'REJECTED'::text));


--
-- Name: ux_termination_open; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_termination_open ON public.asg_termination USING btree (allocation_id) WHERE ((status)::text = ANY ((ARRAY['NOTICE_SENT'::character varying, 'OVERDUE'::character varying])::text[]));


--
-- Name: ux_utility_warning_open; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_utility_warning_open ON public.bil_utility_warning USING btree (allocation_id, level) WHERE (closed_at IS NULL);


--
-- Name: ux_vis_registration_live; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_vis_registration_live ON public.vis_registration USING btree (family_day_id, student_id) WHERE ((status)::text = 'APPROVED'::text);


--
-- Name: ux_vis_visitor_pass; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_vis_visitor_pass ON public.vis_visitor USING btree (pass_token);


--
-- Name: bil_invoice tr_invoice_fixed; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER tr_invoice_fixed BEFORE UPDATE ON public.bil_invoice FOR EACH ROW EXECUTE FUNCTION public.bil_invoice_fixed();


--
-- Name: inv_room trg_inv_room_building; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_inv_room_building BEFORE INSERT OR UPDATE OF floor_id, building_id ON public.inv_room FOR EACH ROW EXECUTE FUNCTION public.inv_room_building_matches_floor();


--
-- Name: app_application_event app_application_event_actor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application_event
    ADD CONSTRAINT app_application_event_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES public.auth_user(id);


--
-- Name: app_application_event app_application_event_application_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application_event
    ADD CONSTRAINT app_application_event_application_id_fkey FOREIGN KEY (application_id) REFERENCES public.app_application(id) ON DELETE CASCADE;


--
-- Name: app_application app_application_partner_application_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application
    ADD CONSTRAINT app_application_partner_application_id_fkey FOREIGN KEY (partner_application_id) REFERENCES public.app_application(id);


--
-- Name: app_application app_application_reviewed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application
    ADD CONSTRAINT app_application_reviewed_by_fkey FOREIGN KEY (reviewed_by) REFERENCES public.auth_user(id);


--
-- Name: app_application app_application_room_class_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application
    ADD CONSTRAINT app_application_room_class_id_fkey FOREIGN KEY (room_class_id) REFERENCES public.cfg_room_class(id);


--
-- Name: app_application app_application_room_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application
    ADD CONSTRAINT app_application_room_type_id_fkey FOREIGN KEY (room_type_id) REFERENCES public.cfg_room_type(id);


--
-- Name: app_application app_application_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application
    ADD CONSTRAINT app_application_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: app_application app_application_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_application
    ADD CONSTRAINT app_application_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: app_roommate_check app_roommate_check_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_roommate_check
    ADD CONSTRAINT app_roommate_check_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: app_roommate_check app_roommate_check_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_roommate_check
    ADD CONSTRAINT app_roommate_check_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: app_roommate_invitation app_roommate_invitation_invitee_application_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_roommate_invitation
    ADD CONSTRAINT app_roommate_invitation_invitee_application_id_fkey FOREIGN KEY (invitee_application_id) REFERENCES public.app_application(id);


--
-- Name: app_roommate_invitation app_roommate_invitation_invitee_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_roommate_invitation
    ADD CONSTRAINT app_roommate_invitation_invitee_student_id_fkey FOREIGN KEY (invitee_student_id) REFERENCES public.auth_user(id);


--
-- Name: app_roommate_invitation app_roommate_invitation_inviter_application_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_roommate_invitation
    ADD CONSTRAINT app_roommate_invitation_inviter_application_id_fkey FOREIGN KEY (inviter_application_id) REFERENCES public.app_application(id);


--
-- Name: app_roommate_invitation app_roommate_invitation_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_roommate_invitation
    ADD CONSTRAINT app_roommate_invitation_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: app_round2_offer app_round2_offer_application_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_round2_offer
    ADD CONSTRAINT app_round2_offer_application_id_fkey FOREIGN KEY (application_id) REFERENCES public.app_application(id);


--
-- Name: app_round2_option app_round2_option_bed_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_round2_option
    ADD CONSTRAINT app_round2_option_bed_id_fkey FOREIGN KEY (bed_id) REFERENCES public.inv_bed(id);


--
-- Name: app_round2_option app_round2_option_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_round2_option
    ADD CONSTRAINT app_round2_option_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: app_round2_option app_round2_option_offer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_round2_option
    ADD CONSTRAINT app_round2_option_offer_id_fkey FOREIGN KEY (offer_id) REFERENCES public.app_round2_offer(id) ON DELETE CASCADE;


--
-- Name: app_round2_option app_round2_option_room_class_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_round2_option
    ADD CONSTRAINT app_round2_option_room_class_id_fkey FOREIGN KEY (room_class_id) REFERENCES public.cfg_room_class(id);


--
-- Name: app_round2_option app_round2_option_room_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_round2_option
    ADD CONSTRAINT app_round2_option_room_type_id_fkey FOREIGN KEY (room_type_id) REFERENCES public.cfg_room_type(id);


--
-- Name: asg_allocation asg_allocation_allocated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_allocated_by_fkey FOREIGN KEY (allocated_by) REFERENCES public.auth_user(id);


--
-- Name: asg_allocation asg_allocation_application_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_application_id_fkey FOREIGN KEY (application_id) REFERENCES public.app_application(id);


--
-- Name: asg_allocation asg_allocation_bed_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_bed_id_fkey FOREIGN KEY (bed_id) REFERENCES public.inv_bed(id);


--
-- Name: asg_allocation asg_allocation_checked_in_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_checked_in_by_fkey FOREIGN KEY (checked_in_by) REFERENCES public.auth_user(id);


--
-- Name: asg_allocation asg_allocation_moved_to_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_moved_to_fkey FOREIGN KEY (moved_to) REFERENCES public.asg_allocation(id);


--
-- Name: asg_allocation asg_allocation_previous_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_previous_allocation_id_fkey FOREIGN KEY (previous_allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: asg_allocation asg_allocation_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_run_id_fkey FOREIGN KEY (run_id) REFERENCES public.asg_run(id);


--
-- Name: asg_allocation asg_allocation_stay_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_stay_id_fkey FOREIGN KEY (stay_id) REFERENCES public.asg_stay(id);


--
-- Name: asg_allocation asg_allocation_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: asg_allocation asg_allocation_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_allocation
    ADD CONSTRAINT asg_allocation_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: asg_check_out asg_check_out_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out
    ADD CONSTRAINT asg_check_out_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: asg_check_out asg_check_out_completed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out
    ADD CONSTRAINT asg_check_out_completed_by_fkey FOREIGN KEY (completed_by) REFERENCES public.auth_user(id);


--
-- Name: asg_check_out_damage asg_check_out_damage_check_out_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_damage
    ADD CONSTRAINT asg_check_out_damage_check_out_id_fkey FOREIGN KEY (check_out_id) REFERENCES public.asg_check_out(id) ON DELETE CASCADE;


--
-- Name: asg_check_out_damage asg_check_out_damage_furniture_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_damage
    ADD CONSTRAINT asg_check_out_damage_furniture_item_id_fkey FOREIGN KEY (furniture_item_id) REFERENCES public.inv_furniture_item(id);


--
-- Name: asg_check_out_damage asg_check_out_damage_reviewed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_damage
    ADD CONSTRAINT asg_check_out_damage_reviewed_by_fkey FOREIGN KEY (reviewed_by) REFERENCES public.auth_user(id);


--
-- Name: asg_check_out_declaration asg_check_out_declaration_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_declaration
    ADD CONSTRAINT asg_check_out_declaration_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id) ON DELETE CASCADE;


--
-- Name: asg_check_out_dispute asg_check_out_dispute_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_dispute
    ADD CONSTRAINT asg_check_out_dispute_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id) ON DELETE CASCADE;


--
-- Name: asg_check_out_dispute asg_check_out_dispute_answered_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_dispute
    ADD CONSTRAINT asg_check_out_dispute_answered_by_fkey FOREIGN KEY (answered_by) REFERENCES public.auth_user(id);


--
-- Name: asg_check_out_dispute_item asg_check_out_dispute_item_dispute_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_dispute_item
    ADD CONSTRAINT asg_check_out_dispute_item_dispute_id_fkey FOREIGN KEY (dispute_id) REFERENCES public.asg_check_out_dispute(id) ON DELETE CASCADE;


--
-- Name: asg_check_out_dispute_item asg_check_out_dispute_item_furniture_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_dispute_item
    ADD CONSTRAINT asg_check_out_dispute_item_furniture_item_id_fkey FOREIGN KEY (furniture_item_id) REFERENCES public.inv_furniture_item(id);


--
-- Name: asg_check_out asg_check_out_draft_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out
    ADD CONSTRAINT asg_check_out_draft_by_fkey FOREIGN KEY (draft_by) REFERENCES public.auth_user(id);


--
-- Name: asg_check_out asg_check_out_flagged_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out
    ADD CONSTRAINT asg_check_out_flagged_by_fkey FOREIGN KEY (flagged_by) REFERENCES public.auth_user(id);


--
-- Name: asg_check_out_meter_report asg_check_out_meter_report_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out_meter_report
    ADD CONSTRAINT asg_check_out_meter_report_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id) ON DELETE CASCADE;


--
-- Name: asg_check_out asg_check_out_verified_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_check_out
    ADD CONSTRAINT asg_check_out_verified_by_fkey FOREIGN KEY (verified_by) REFERENCES public.auth_user(id);


--
-- Name: asg_damage_claim asg_damage_claim_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_damage_claim
    ADD CONSTRAINT asg_damage_claim_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: asg_damage_claim asg_damage_claim_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_damage_claim
    ADD CONSTRAINT asg_damage_claim_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.auth_user(id);


--
-- Name: asg_damage_claim asg_damage_claim_furniture_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_damage_claim
    ADD CONSTRAINT asg_damage_claim_furniture_item_id_fkey FOREIGN KEY (furniture_item_id) REFERENCES public.inv_furniture_item(id);


--
-- Name: asg_damage_claim asg_damage_claim_reviewed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_damage_claim
    ADD CONSTRAINT asg_damage_claim_reviewed_by_fkey FOREIGN KEY (reviewed_by) REFERENCES public.auth_user(id);


--
-- Name: asg_furniture_report asg_furniture_report_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_furniture_report
    ADD CONSTRAINT asg_furniture_report_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id) ON DELETE CASCADE;


--
-- Name: asg_furniture_report asg_furniture_report_furniture_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_furniture_report
    ADD CONSTRAINT asg_furniture_report_furniture_item_id_fkey FOREIGN KEY (furniture_item_id) REFERENCES public.inv_furniture_item(id);


--
-- Name: asg_furniture_report_photo asg_furniture_report_photo_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_furniture_report_photo
    ADD CONSTRAINT asg_furniture_report_photo_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id) ON DELETE CASCADE;


--
-- Name: asg_furniture_report_photo asg_furniture_report_photo_file_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_furniture_report_photo
    ADD CONSTRAINT asg_furniture_report_photo_file_id_fkey FOREIGN KEY (file_id) REFERENCES public.shared_file(id);


--
-- Name: asg_furniture_report_photo asg_furniture_report_photo_furniture_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_furniture_report_photo
    ADD CONSTRAINT asg_furniture_report_photo_furniture_item_id_fkey FOREIGN KEY (furniture_item_id) REFERENCES public.inv_furniture_item(id);


--
-- Name: asg_furniture_report_photo asg_furniture_report_photo_taken_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_furniture_report_photo
    ADD CONSTRAINT asg_furniture_report_photo_taken_by_fkey FOREIGN KEY (taken_by) REFERENCES public.auth_user(id);


--
-- Name: asg_handover asg_handover_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover
    ADD CONSTRAINT asg_handover_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: asg_handover asg_handover_finalized_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover
    ADD CONSTRAINT asg_handover_finalized_by_fkey FOREIGN KEY (finalized_by) REFERENCES public.auth_user(id);


--
-- Name: asg_handover_item asg_handover_item_furniture_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover_item
    ADD CONSTRAINT asg_handover_item_furniture_item_id_fkey FOREIGN KEY (furniture_item_id) REFERENCES public.inv_furniture_item(id);


--
-- Name: asg_handover_item asg_handover_item_handover_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover_item
    ADD CONSTRAINT asg_handover_item_handover_id_fkey FOREIGN KEY (handover_id) REFERENCES public.asg_handover(id) ON DELETE CASCADE;


--
-- Name: asg_handover_photo asg_handover_photo_file_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover_photo
    ADD CONSTRAINT asg_handover_photo_file_id_fkey FOREIGN KEY (file_id) REFERENCES public.shared_file(id);


--
-- Name: asg_handover_photo asg_handover_photo_furniture_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover_photo
    ADD CONSTRAINT asg_handover_photo_furniture_item_id_fkey FOREIGN KEY (furniture_item_id) REFERENCES public.inv_furniture_item(id);


--
-- Name: asg_handover_photo asg_handover_photo_handover_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover_photo
    ADD CONSTRAINT asg_handover_photo_handover_id_fkey FOREIGN KEY (handover_id) REFERENCES public.asg_handover(id) ON DELETE CASCADE;


--
-- Name: asg_handover_photo asg_handover_photo_taken_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover_photo
    ADD CONSTRAINT asg_handover_photo_taken_by_fkey FOREIGN KEY (taken_by) REFERENCES public.auth_user(id);


--
-- Name: asg_handover asg_handover_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover
    ADD CONSTRAINT asg_handover_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: asg_handover asg_handover_verified_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover
    ADD CONSTRAINT asg_handover_verified_by_fkey FOREIGN KEY (verified_by) REFERENCES public.auth_user(id);


--
-- Name: asg_handover asg_handover_verify_requested_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_handover
    ADD CONSTRAINT asg_handover_verify_requested_by_fkey FOREIGN KEY (verify_requested_by) REFERENCES public.auth_user(id);


--
-- Name: asg_late_check_in asg_late_check_in_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_late_check_in
    ADD CONSTRAINT asg_late_check_in_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: asg_late_check_in asg_late_check_in_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_late_check_in
    ADD CONSTRAINT asg_late_check_in_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.auth_user(id);


--
-- Name: asg_late_check_in asg_late_check_in_evidence_file_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_late_check_in
    ADD CONSTRAINT asg_late_check_in_evidence_file_id_fkey FOREIGN KEY (evidence_file_id) REFERENCES public.shared_file(id);


--
-- Name: asg_late_check_in asg_late_check_in_received_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_late_check_in
    ADD CONSTRAINT asg_late_check_in_received_by_fkey FOREIGN KEY (received_by) REFERENCES public.auth_user(id);


--
-- Name: asg_proposal_item asg_proposal_item_application_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_proposal_item
    ADD CONSTRAINT asg_proposal_item_application_id_fkey FOREIGN KEY (application_id) REFERENCES public.app_application(id);


--
-- Name: asg_proposal_item asg_proposal_item_bed_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_proposal_item
    ADD CONSTRAINT asg_proposal_item_bed_id_fkey FOREIGN KEY (bed_id) REFERENCES public.inv_bed(id);


--
-- Name: asg_proposal_item asg_proposal_item_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_proposal_item
    ADD CONSTRAINT asg_proposal_item_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: asg_proposal_item asg_proposal_item_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_proposal_item
    ADD CONSTRAINT asg_proposal_item_run_id_fkey FOREIGN KEY (run_id) REFERENCES public.asg_run(id) ON DELETE CASCADE;


--
-- Name: asg_renewal asg_renewal_fees_issued_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_renewal
    ADD CONSTRAINT asg_renewal_fees_issued_by_fkey FOREIGN KEY (fees_issued_by) REFERENCES public.auth_user(id);


--
-- Name: asg_renewal asg_renewal_previous_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_renewal
    ADD CONSTRAINT asg_renewal_previous_term_id_fkey FOREIGN KEY (previous_term_id) REFERENCES public.cfg_term(id);


--
-- Name: asg_renewal asg_renewal_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_renewal
    ADD CONSTRAINT asg_renewal_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: asg_room_record asg_room_record_recorded_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_room_record
    ADD CONSTRAINT asg_room_record_recorded_by_fkey FOREIGN KEY (recorded_by) REFERENCES public.auth_user(id);


--
-- Name: asg_room_record asg_room_record_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_room_record
    ADD CONSTRAINT asg_room_record_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: asg_run_block asg_run_block_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_run_block
    ADD CONSTRAINT asg_run_block_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: asg_run_block asg_run_block_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_run_block
    ADD CONSTRAINT asg_run_block_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.auth_user(id);


--
-- Name: asg_run_block asg_run_block_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_run_block
    ADD CONSTRAINT asg_run_block_run_id_fkey FOREIGN KEY (run_id) REFERENCES public.asg_run(id) ON DELETE CASCADE;


--
-- Name: asg_run_block asg_run_block_submitted_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_run_block
    ADD CONSTRAINT asg_run_block_submitted_by_fkey FOREIGN KEY (submitted_by) REFERENCES public.auth_user(id);


--
-- Name: asg_run asg_run_matching_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_run
    ADD CONSTRAINT asg_run_matching_snapshot_id_fkey FOREIGN KEY (matching_snapshot_id) REFERENCES public.cfg_matching_snapshot(id);


--
-- Name: asg_run asg_run_started_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_run
    ADD CONSTRAINT asg_run_started_by_fkey FOREIGN KEY (started_by) REFERENCES public.auth_user(id);


--
-- Name: asg_run asg_run_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_run
    ADD CONSTRAINT asg_run_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: asg_stay asg_stay_first_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_stay
    ADD CONSTRAINT asg_stay_first_term_id_fkey FOREIGN KEY (first_term_id) REFERENCES public.cfg_term(id);


--
-- Name: asg_stay asg_stay_last_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_stay
    ADD CONSTRAINT asg_stay_last_term_id_fkey FOREIGN KEY (last_term_id) REFERENCES public.cfg_term(id);


--
-- Name: asg_stay asg_stay_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_stay
    ADD CONSTRAINT asg_stay_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: asg_termination asg_termination_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_termination
    ADD CONSTRAINT asg_termination_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: asg_termination asg_termination_ended_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_termination
    ADD CONSTRAINT asg_termination_ended_by_fkey FOREIGN KEY (ended_by) REFERENCES public.auth_user(id);


--
-- Name: asg_termination asg_termination_started_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_termination
    ADD CONSTRAINT asg_termination_started_by_fkey FOREIGN KEY (started_by) REFERENCES public.auth_user(id);


--
-- Name: asg_termination asg_termination_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_termination
    ADD CONSTRAINT asg_termination_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: asg_termination asg_termination_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.asg_termination
    ADD CONSTRAINT asg_termination_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: ast_question ast_question_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ast_question
    ADD CONSTRAINT ast_question_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: auth_action_token auth_action_token_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_action_token
    ADD CONSTRAINT auth_action_token_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: auth_consent auth_consent_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_consent
    ADD CONSTRAINT auth_consent_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: auth_erasure_request auth_erasure_request_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_erasure_request
    ADD CONSTRAINT auth_erasure_request_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.auth_user(id);


--
-- Name: auth_erasure_request auth_erasure_request_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_erasure_request
    ADD CONSTRAINT auth_erasure_request_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: auth_reconciliation auth_reconciliation_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_reconciliation
    ADD CONSTRAINT auth_reconciliation_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.auth_user(id);


--
-- Name: auth_reconciliation_item auth_reconciliation_item_reconciliation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_reconciliation_item
    ADD CONSTRAINT auth_reconciliation_item_reconciliation_id_fkey FOREIGN KEY (reconciliation_id) REFERENCES public.auth_reconciliation(id) ON DELETE CASCADE;


--
-- Name: auth_reconciliation_item auth_reconciliation_item_resolved_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_reconciliation_item
    ADD CONSTRAINT auth_reconciliation_item_resolved_by_fkey FOREIGN KEY (resolved_by) REFERENCES public.auth_user(id);


--
-- Name: auth_reconciliation_item auth_reconciliation_item_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_reconciliation_item
    ADD CONSTRAINT auth_reconciliation_item_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: auth_reconciliation auth_reconciliation_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_reconciliation
    ADD CONSTRAINT auth_reconciliation_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: auth_schedule_send auth_schedule_send_sent_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_schedule_send
    ADD CONSTRAINT auth_schedule_send_sent_by_fkey FOREIGN KEY (sent_by) REFERENCES public.auth_user(id);


--
-- Name: auth_session auth_session_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_session
    ADD CONSTRAINT auth_session_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: auth_staff_account_request auth_staff_account_request_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_account_request
    ADD CONSTRAINT auth_staff_account_request_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: auth_staff_account_request auth_staff_account_request_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_account_request
    ADD CONSTRAINT auth_staff_account_request_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.auth_user(id);


--
-- Name: auth_staff_account_request auth_staff_account_request_requested_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_account_request
    ADD CONSTRAINT auth_staff_account_request_requested_by_fkey FOREIGN KEY (requested_by) REFERENCES public.auth_user(id);


--
-- Name: auth_staff_activity auth_staff_activity_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_activity
    ADD CONSTRAINT auth_staff_activity_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: auth_staff_profile auth_staff_profile_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_profile
    ADD CONSTRAINT auth_staff_profile_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: auth_staff_shift auth_staff_shift_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_shift
    ADD CONSTRAINT auth_staff_shift_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: auth_staff_week_shift auth_staff_week_shift_user_id_week_start_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_week_shift
    ADD CONSTRAINT auth_staff_week_shift_user_id_week_start_fkey FOREIGN KEY (user_id, week_start) REFERENCES public.auth_staff_week(user_id, week_start) ON DELETE CASCADE;


--
-- Name: auth_staff_week auth_staff_week_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_week
    ADD CONSTRAINT auth_staff_week_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.auth_user(id);


--
-- Name: auth_staff_week auth_staff_week_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_staff_week
    ADD CONSTRAINT auth_staff_week_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: auth_student_emergency_contact auth_student_emergency_contact_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student_emergency_contact
    ADD CONSTRAINT auth_student_emergency_contact_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_student(user_id) ON DELETE CASCADE;


--
-- Name: auth_student_import auth_student_import_applied_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student_import
    ADD CONSTRAINT auth_student_import_applied_by_fkey FOREIGN KEY (applied_by) REFERENCES public.auth_user(id);


--
-- Name: auth_student_import_row auth_student_import_row_import_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student_import_row
    ADD CONSTRAINT auth_student_import_row_import_id_fkey FOREIGN KEY (import_id) REFERENCES public.auth_student_import(id) ON DELETE CASCADE;


--
-- Name: auth_student_import_row auth_student_import_row_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student_import_row
    ADD CONSTRAINT auth_student_import_row_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id);


--
-- Name: auth_student_import auth_student_import_uploaded_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student_import
    ADD CONSTRAINT auth_student_import_uploaded_by_fkey FOREIGN KEY (uploaded_by) REFERENCES public.auth_user(id);


--
-- Name: auth_student auth_student_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student
    ADD CONSTRAINT auth_student_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: auth_student auth_student_verified_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_student
    ADD CONSTRAINT auth_student_verified_by_fkey FOREIGN KEY (verified_by) REFERENCES public.auth_user(id);


--
-- Name: auth_user_block auth_user_block_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_user_block
    ADD CONSTRAINT auth_user_block_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: auth_user_block auth_user_block_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.auth_user_block
    ADD CONSTRAINT auth_user_block_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: bil_bank_transaction_archive bil_bank_transaction_invoice_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_bank_transaction_archive
    ADD CONSTRAINT bil_bank_transaction_invoice_id_fkey FOREIGN KEY (invoice_id) REFERENCES public.bil_invoice(id);


--
-- Name: bil_deferred_utility bil_deferred_utility_period_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_deferred_utility
    ADD CONSTRAINT bil_deferred_utility_period_id_fkey FOREIGN KEY (period_id) REFERENCES public.bil_meter_period(id);


--
-- Name: bil_deferred_utility bil_deferred_utility_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_deferred_utility
    ADD CONSTRAINT bil_deferred_utility_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: bil_invoice bil_invoice_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_invoice
    ADD CONSTRAINT bil_invoice_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: bil_invoice bil_invoice_application_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_invoice
    ADD CONSTRAINT bil_invoice_application_id_fkey FOREIGN KEY (application_id) REFERENCES public.app_application(id);


--
-- Name: bil_invoice bil_invoice_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_invoice
    ADD CONSTRAINT bil_invoice_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: bil_invoice bil_invoice_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_invoice
    ADD CONSTRAINT bil_invoice_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: bil_invoice bil_invoice_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_invoice
    ADD CONSTRAINT bil_invoice_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: bil_meter_cut bil_meter_cut_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_cut
    ADD CONSTRAINT bil_meter_cut_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: bil_meter_cut bil_meter_cut_recorded_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_cut
    ADD CONSTRAINT bil_meter_cut_recorded_by_fkey FOREIGN KEY (recorded_by) REFERENCES public.auth_user(id);


--
-- Name: bil_meter_cut bil_meter_cut_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_cut
    ADD CONSTRAINT bil_meter_cut_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: bil_meter_period bil_meter_period_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_period
    ADD CONSTRAINT bil_meter_period_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: bil_meter_period bil_meter_period_closed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_period
    ADD CONSTRAINT bil_meter_period_closed_by_fkey FOREIGN KEY (closed_by) REFERENCES public.auth_user(id);


--
-- Name: bil_meter_reading bil_meter_reading_confirmed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_reading
    ADD CONSTRAINT bil_meter_reading_confirmed_by_fkey FOREIGN KEY (confirmed_by) REFERENCES public.auth_user(id);


--
-- Name: bil_meter_reading bil_meter_reading_entered_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_reading
    ADD CONSTRAINT bil_meter_reading_entered_by_fkey FOREIGN KEY (entered_by) REFERENCES public.auth_user(id);


--
-- Name: bil_meter_reading bil_meter_reading_period_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_reading
    ADD CONSTRAINT bil_meter_reading_period_id_fkey FOREIGN KEY (period_id) REFERENCES public.bil_meter_period(id);


--
-- Name: bil_meter_reading bil_meter_reading_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_meter_reading
    ADD CONSTRAINT bil_meter_reading_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: bil_payment bil_payment_bank_transaction_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment
    ADD CONSTRAINT bil_payment_bank_transaction_id_fkey FOREIGN KEY (bank_transaction_id) REFERENCES public.bil_bank_transaction_archive(id);


--
-- Name: bil_payment_claim bil_payment_claim_claimed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment_claim
    ADD CONSTRAINT bil_payment_claim_claimed_by_fkey FOREIGN KEY (claimed_by) REFERENCES public.auth_user(id);


--
-- Name: bil_payment_claim bil_payment_claim_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment_claim
    ADD CONSTRAINT bil_payment_claim_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.auth_user(id);


--
-- Name: bil_payment bil_payment_claim_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment
    ADD CONSTRAINT bil_payment_claim_id_fkey FOREIGN KEY (claim_id) REFERENCES public.bil_payment_claim(id);


--
-- Name: bil_payment_claim bil_payment_claim_invoice_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment_claim
    ADD CONSTRAINT bil_payment_claim_invoice_id_fkey FOREIGN KEY (invoice_id) REFERENCES public.bil_invoice(id);


--
-- Name: bil_payment_claim bil_payment_claim_receipt_file_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment_claim
    ADD CONSTRAINT bil_payment_claim_receipt_file_id_fkey FOREIGN KEY (receipt_file_id) REFERENCES public.shared_file(id);


--
-- Name: bil_payment_claim bil_payment_claim_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment_claim
    ADD CONSTRAINT bil_payment_claim_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: bil_payment bil_payment_confirmed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment
    ADD CONSTRAINT bil_payment_confirmed_by_fkey FOREIGN KEY (confirmed_by) REFERENCES public.auth_user(id);


--
-- Name: bil_payment bil_payment_invoice_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment
    ADD CONSTRAINT bil_payment_invoice_id_fkey FOREIGN KEY (invoice_id) REFERENCES public.bil_invoice(id);


--
-- Name: bil_payment bil_payment_receipt_file_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_payment
    ADD CONSTRAINT bil_payment_receipt_file_id_fkey FOREIGN KEY (receipt_file_id) REFERENCES public.shared_file(id);


--
-- Name: bil_refund bil_refund_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_refund
    ADD CONSTRAINT bil_refund_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: bil_refund bil_refund_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_refund
    ADD CONSTRAINT bil_refund_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.auth_user(id);


--
-- Name: bil_refund bil_refund_invoice_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_refund
    ADD CONSTRAINT bil_refund_invoice_id_fkey FOREIGN KEY (invoice_id) REFERENCES public.bil_invoice(id);


--
-- Name: bil_refund bil_refund_paid_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_refund
    ADD CONSTRAINT bil_refund_paid_by_fkey FOREIGN KEY (paid_by) REFERENCES public.auth_user(id);


--
-- Name: bil_refund bil_refund_rule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_refund
    ADD CONSTRAINT bil_refund_rule_id_fkey FOREIGN KEY (rule_id) REFERENCES public.cfg_refund_rule(id);


--
-- Name: bil_refund bil_refund_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_refund
    ADD CONSTRAINT bil_refund_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: bil_refund bil_refund_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_refund
    ADD CONSTRAINT bil_refund_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: bil_utility_warning bil_utility_warning_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_utility_warning
    ADD CONSTRAINT bil_utility_warning_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: bil_utility_warning bil_utility_warning_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_utility_warning
    ADD CONSTRAINT bil_utility_warning_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: bil_utility_warning bil_utility_warning_invoice_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_utility_warning
    ADD CONSTRAINT bil_utility_warning_invoice_id_fkey FOREIGN KEY (invoice_id) REFERENCES public.bil_invoice(id);


--
-- Name: bil_utility_warning bil_utility_warning_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_utility_warning
    ADD CONSTRAINT bil_utility_warning_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: bil_utility_warning bil_utility_warning_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bil_utility_warning
    ADD CONSTRAINT bil_utility_warning_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: cfg_block_settings cfg_block_settings_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_block_settings
    ADD CONSTRAINT cfg_block_settings_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: cfg_block_settings cfg_block_settings_edited_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_block_settings
    ADD CONSTRAINT cfg_block_settings_edited_by_fkey FOREIGN KEY (edited_by) REFERENCES public.auth_user(id);


--
-- Name: cfg_fee_policy cfg_fee_policy_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_fee_policy
    ADD CONSTRAINT cfg_fee_policy_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.auth_user(id);


--
-- Name: cfg_matching_snapshot cfg_matching_snapshot_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_matching_snapshot
    ADD CONSTRAINT cfg_matching_snapshot_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.auth_user(id);


--
-- Name: cfg_parameter cfg_parameter_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_parameter
    ADD CONSTRAINT cfg_parameter_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.auth_user(id);


--
-- Name: cfg_term cfg_term_matching_snapshot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term
    ADD CONSTRAINT cfg_term_matching_snapshot_id_fkey FOREIGN KEY (matching_snapshot_id) REFERENCES public.cfg_matching_snapshot(id);


--
-- Name: cfg_term_price cfg_term_price_room_class_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_price
    ADD CONSTRAINT cfg_term_price_room_class_id_fkey FOREIGN KEY (room_class_id) REFERENCES public.cfg_room_class(id);


--
-- Name: cfg_term_price cfg_term_price_room_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_price
    ADD CONSTRAINT cfg_term_price_room_type_id_fkey FOREIGN KEY (room_type_id) REFERENCES public.cfg_room_type(id);


--
-- Name: cfg_term_price cfg_term_price_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_price
    ADD CONSTRAINT cfg_term_price_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id) ON DELETE CASCADE;


--
-- Name: cfg_term_request_event cfg_term_request_event_actor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_request_event
    ADD CONSTRAINT cfg_term_request_event_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES public.auth_user(id);


--
-- Name: cfg_term_request_event cfg_term_request_event_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_request_event
    ADD CONSTRAINT cfg_term_request_event_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.cfg_term_request(id) ON DELETE CASCADE;


--
-- Name: cfg_term_request cfg_term_request_requested_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_request
    ADD CONSTRAINT cfg_term_request_requested_by_fkey FOREIGN KEY (requested_by) REFERENCES public.auth_user(id);


--
-- Name: cfg_term_request cfg_term_request_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_term_request
    ADD CONSTRAINT cfg_term_request_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id) ON DELETE SET NULL;


--
-- Name: cfg_utility_policy cfg_utility_policy_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cfg_utility_policy
    ADD CONSTRAINT cfg_utility_policy_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.auth_user(id);


--
-- Name: inv_bed inv_bed_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_bed
    ADD CONSTRAINT inv_bed_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: inv_door_code inv_door_code_confirmed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_door_code
    ADD CONSTRAINT inv_door_code_confirmed_by_fkey FOREIGN KEY (confirmed_by) REFERENCES public.auth_user(id);


--
-- Name: inv_door_code inv_door_code_proposed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_door_code
    ADD CONSTRAINT inv_door_code_proposed_by_fkey FOREIGN KEY (proposed_by) REFERENCES public.auth_user(id);


--
-- Name: inv_door_code inv_door_code_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_door_code
    ADD CONSTRAINT inv_door_code_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: inv_door_code_task inv_door_code_task_door_code_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_door_code_task
    ADD CONSTRAINT inv_door_code_task_door_code_id_fkey FOREIGN KEY (door_code_id) REFERENCES public.inv_door_code(id);


--
-- Name: inv_door_code_task inv_door_code_task_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_door_code_task
    ADD CONSTRAINT inv_door_code_task_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: inv_floor inv_floor_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_floor
    ADD CONSTRAINT inv_floor_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: inv_floor_layout inv_floor_layout_floor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_floor_layout
    ADD CONSTRAINT inv_floor_layout_floor_id_fkey FOREIGN KEY (floor_id) REFERENCES public.inv_floor(id) ON DELETE CASCADE;


--
-- Name: inv_floor_layout inv_floor_layout_room_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_floor_layout
    ADD CONSTRAINT inv_floor_layout_room_type_id_fkey FOREIGN KEY (room_type_id) REFERENCES public.cfg_room_type(id);


--
-- Name: inv_floor inv_floor_room_class_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_floor
    ADD CONSTRAINT inv_floor_room_class_id_fkey FOREIGN KEY (room_class_id) REFERENCES public.cfg_room_class(id);


--
-- Name: inv_furniture_event inv_furniture_event_by_user_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_event
    ADD CONSTRAINT inv_furniture_event_by_user_fkey FOREIGN KEY (by_user) REFERENCES public.auth_user(id);


--
-- Name: inv_furniture_event inv_furniture_event_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_event
    ADD CONSTRAINT inv_furniture_event_item_id_fkey FOREIGN KEY (item_id) REFERENCES public.inv_furniture_item(id);


--
-- Name: inv_furniture_item inv_furniture_item_bed_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_item
    ADD CONSTRAINT inv_furniture_item_bed_id_fkey FOREIGN KEY (bed_id) REFERENCES public.inv_bed(id);


--
-- Name: inv_furniture_item inv_furniture_item_furniture_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_item
    ADD CONSTRAINT inv_furniture_item_furniture_type_id_fkey FOREIGN KEY (furniture_type_id) REFERENCES public.inv_furniture_type(id);


--
-- Name: inv_furniture_item inv_furniture_item_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_item
    ADD CONSTRAINT inv_furniture_item_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: inv_furniture_item inv_furniture_item_store_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_item
    ADD CONSTRAINT inv_furniture_item_store_building_id_fkey FOREIGN KEY (store_building_id) REFERENCES public.inv_building(id);


--
-- Name: inv_furniture_move inv_furniture_move_closed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_move
    ADD CONSTRAINT inv_furniture_move_closed_by_fkey FOREIGN KEY (closed_by) REFERENCES public.auth_user(id);


--
-- Name: inv_furniture_move inv_furniture_move_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_move
    ADD CONSTRAINT inv_furniture_move_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.auth_user(id);


--
-- Name: inv_furniture_move inv_furniture_move_from_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_move
    ADD CONSTRAINT inv_furniture_move_from_room_id_fkey FOREIGN KEY (from_room_id) REFERENCES public.inv_room(id);


--
-- Name: inv_furniture_move inv_furniture_move_from_store_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_move
    ADD CONSTRAINT inv_furniture_move_from_store_building_id_fkey FOREIGN KEY (from_store_building_id) REFERENCES public.inv_building(id);


--
-- Name: inv_furniture_move inv_furniture_move_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_move
    ADD CONSTRAINT inv_furniture_move_item_id_fkey FOREIGN KEY (item_id) REFERENCES public.inv_furniture_item(id);


--
-- Name: inv_furniture_move inv_furniture_move_to_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_move
    ADD CONSTRAINT inv_furniture_move_to_room_id_fkey FOREIGN KEY (to_room_id) REFERENCES public.inv_room(id);


--
-- Name: inv_furniture_move inv_furniture_move_to_store_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_furniture_move
    ADD CONSTRAINT inv_furniture_move_to_store_building_id_fkey FOREIGN KEY (to_store_building_id) REFERENCES public.inv_building(id);


--
-- Name: inv_room inv_room_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room
    ADD CONSTRAINT inv_room_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: inv_room_class_requirement inv_room_class_requirement_furniture_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room_class_requirement
    ADD CONSTRAINT inv_room_class_requirement_furniture_type_id_fkey FOREIGN KEY (furniture_type_id) REFERENCES public.inv_furniture_type(id);


--
-- Name: inv_room_class_requirement inv_room_class_requirement_room_class_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room_class_requirement
    ADD CONSTRAINT inv_room_class_requirement_room_class_id_fkey FOREIGN KEY (room_class_id) REFERENCES public.cfg_room_class(id);


--
-- Name: inv_room_class_term inv_room_class_term_room_class_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room_class_term
    ADD CONSTRAINT inv_room_class_term_room_class_id_fkey FOREIGN KEY (room_class_id) REFERENCES public.cfg_room_class(id);


--
-- Name: inv_room_class_term inv_room_class_term_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room_class_term
    ADD CONSTRAINT inv_room_class_term_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: inv_room_class_term inv_room_class_term_set_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room_class_term
    ADD CONSTRAINT inv_room_class_term_set_by_fkey FOREIGN KEY (set_by) REFERENCES public.auth_user(id);


--
-- Name: inv_room_class_term inv_room_class_term_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room_class_term
    ADD CONSTRAINT inv_room_class_term_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: inv_room inv_room_floor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room
    ADD CONSTRAINT inv_room_floor_id_fkey FOREIGN KEY (floor_id) REFERENCES public.inv_floor(id);


--
-- Name: inv_room inv_room_oos_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room
    ADD CONSTRAINT inv_room_oos_by_fkey FOREIGN KEY (oos_by) REFERENCES public.auth_user(id);


--
-- Name: inv_room inv_room_room_class_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room
    ADD CONSTRAINT inv_room_room_class_id_fkey FOREIGN KEY (room_class_id) REFERENCES public.cfg_room_class(id);


--
-- Name: inv_room inv_room_room_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.inv_room
    ADD CONSTRAINT inv_room_room_type_id_fkey FOREIGN KEY (room_type_id) REFERENCES public.cfg_room_type(id);


--
-- Name: mnt_checklist_item mnt_checklist_item_checklist_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_checklist_item
    ADD CONSTRAINT mnt_checklist_item_checklist_id_fkey FOREIGN KEY (checklist_id) REFERENCES public.mnt_checklist(id) ON DELETE CASCADE;


--
-- Name: mnt_inspection_photo mnt_inspection_photo_file_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_photo
    ADD CONSTRAINT mnt_inspection_photo_file_id_fkey FOREIGN KEY (file_id) REFERENCES public.shared_file(id);


--
-- Name: mnt_inspection_photo mnt_inspection_photo_inspection_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_photo
    ADD CONSTRAINT mnt_inspection_photo_inspection_room_id_fkey FOREIGN KEY (inspection_room_id) REFERENCES public.mnt_inspection_room(id) ON DELETE CASCADE;


--
-- Name: mnt_inspection_photo mnt_inspection_photo_taken_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_photo
    ADD CONSTRAINT mnt_inspection_photo_taken_by_fkey FOREIGN KEY (taken_by) REFERENCES public.auth_user(id);


--
-- Name: mnt_inspection_result mnt_inspection_result_created_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_result
    ADD CONSTRAINT mnt_inspection_result_created_request_id_fkey FOREIGN KEY (created_request_id) REFERENCES public.mnt_request(id);


--
-- Name: mnt_inspection_result mnt_inspection_result_inspection_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_result
    ADD CONSTRAINT mnt_inspection_result_inspection_room_id_fkey FOREIGN KEY (inspection_room_id) REFERENCES public.mnt_inspection_room(id) ON DELETE CASCADE;


--
-- Name: mnt_inspection_result mnt_inspection_result_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_result
    ADD CONSTRAINT mnt_inspection_result_item_id_fkey FOREIGN KEY (item_id) REFERENCES public.mnt_checklist_item(id);


--
-- Name: mnt_inspection_room_check mnt_inspection_room_check_created_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_room_check
    ADD CONSTRAINT mnt_inspection_room_check_created_request_id_fkey FOREIGN KEY (created_request_id) REFERENCES public.mnt_request(id);


--
-- Name: mnt_inspection_room_check mnt_inspection_room_check_inspection_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_room_check
    ADD CONSTRAINT mnt_inspection_room_check_inspection_room_id_fkey FOREIGN KEY (inspection_room_id) REFERENCES public.mnt_inspection_room(id) ON DELETE CASCADE;


--
-- Name: mnt_inspection_room mnt_inspection_room_inspected_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_room
    ADD CONSTRAINT mnt_inspection_room_inspected_by_fkey FOREIGN KEY (inspected_by) REFERENCES public.auth_user(id);


--
-- Name: mnt_inspection_room mnt_inspection_room_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_room
    ADD CONSTRAINT mnt_inspection_room_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: mnt_inspection_room mnt_inspection_room_run_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_room
    ADD CONSTRAINT mnt_inspection_room_run_id_fkey FOREIGN KEY (run_id) REFERENCES public.mnt_inspection_run(id) ON DELETE CASCADE;


--
-- Name: mnt_inspection_run mnt_inspection_run_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_run
    ADD CONSTRAINT mnt_inspection_run_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: mnt_inspection_run mnt_inspection_run_checklist_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_run
    ADD CONSTRAINT mnt_inspection_run_checklist_id_fkey FOREIGN KEY (checklist_id) REFERENCES public.mnt_checklist(id);


--
-- Name: mnt_inspection_run mnt_inspection_run_follow_up_of_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_run
    ADD CONSTRAINT mnt_inspection_run_follow_up_of_fkey FOREIGN KEY (follow_up_of) REFERENCES public.mnt_inspection_run(id);


--
-- Name: mnt_inspection_run mnt_inspection_run_inspector_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_run
    ADD CONSTRAINT mnt_inspection_run_inspector_id_fkey FOREIGN KEY (inspector_id) REFERENCES public.auth_user(id);


--
-- Name: mnt_inspection_run mnt_inspection_run_schedule_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_run
    ADD CONSTRAINT mnt_inspection_run_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.mnt_inspection_schedule(id);


--
-- Name: mnt_inspection_schedule mnt_inspection_schedule_assignee_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_schedule
    ADD CONSTRAINT mnt_inspection_schedule_assignee_id_fkey FOREIGN KEY (assignee_id) REFERENCES public.auth_user(id);


--
-- Name: mnt_inspection_schedule mnt_inspection_schedule_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_inspection_schedule
    ADD CONSTRAINT mnt_inspection_schedule_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: mnt_request mnt_request_assignee_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request
    ADD CONSTRAINT mnt_request_assignee_id_fkey FOREIGN KEY (assignee_id) REFERENCES public.auth_user(id);


--
-- Name: mnt_request mnt_request_bed_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request
    ADD CONSTRAINT mnt_request_bed_id_fkey FOREIGN KEY (bed_id) REFERENCES public.inv_bed(id);


--
-- Name: mnt_request mnt_request_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request
    ADD CONSTRAINT mnt_request_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: mnt_request_event mnt_request_event_actor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request_event
    ADD CONSTRAINT mnt_request_event_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES public.auth_user(id);


--
-- Name: mnt_request_event mnt_request_event_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request_event
    ADD CONSTRAINT mnt_request_event_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.mnt_request(id) ON DELETE CASCADE;


--
-- Name: mnt_request mnt_request_furniture_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request
    ADD CONSTRAINT mnt_request_furniture_item_id_fkey FOREIGN KEY (furniture_item_id) REFERENCES public.inv_furniture_item(id);


--
-- Name: mnt_request_photo mnt_request_photo_file_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request_photo
    ADD CONSTRAINT mnt_request_photo_file_id_fkey FOREIGN KEY (file_id) REFERENCES public.shared_file(id);


--
-- Name: mnt_request_photo mnt_request_photo_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request_photo
    ADD CONSTRAINT mnt_request_photo_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.mnt_request(id) ON DELETE CASCADE;


--
-- Name: mnt_request mnt_request_reporter_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request
    ADD CONSTRAINT mnt_request_reporter_id_fkey FOREIGN KEY (reporter_id) REFERENCES public.auth_user(id);


--
-- Name: mnt_request mnt_request_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request
    ADD CONSTRAINT mnt_request_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: mnt_request mnt_request_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mnt_request
    ADD CONSTRAINT mnt_request_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: ntf_announcement_block ntf_announcement_block_announcement_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_announcement_block
    ADD CONSTRAINT ntf_announcement_block_announcement_id_fkey FOREIGN KEY (announcement_id) REFERENCES public.ntf_announcement(id) ON DELETE CASCADE;


--
-- Name: ntf_announcement_block ntf_announcement_block_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_announcement_block
    ADD CONSTRAINT ntf_announcement_block_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: ntf_announcement ntf_announcement_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_announcement
    ADD CONSTRAINT ntf_announcement_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.auth_user(id);


--
-- Name: ntf_announcement_read ntf_announcement_read_announcement_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_announcement_read
    ADD CONSTRAINT ntf_announcement_read_announcement_id_fkey FOREIGN KEY (announcement_id) REFERENCES public.ntf_announcement(id) ON DELETE CASCADE;


--
-- Name: ntf_announcement_read ntf_announcement_read_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_announcement_read
    ADD CONSTRAINT ntf_announcement_read_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id);


--
-- Name: ntf_announcement ntf_announcement_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_announcement
    ADD CONSTRAINT ntf_announcement_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id) ON DELETE CASCADE;


--
-- Name: ntf_device ntf_device_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_device
    ADD CONSTRAINT ntf_device_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: ntf_email_campaign ntf_email_campaign_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_email_campaign
    ADD CONSTRAINT ntf_email_campaign_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: ntf_email_campaign ntf_email_campaign_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_email_campaign
    ADD CONSTRAINT ntf_email_campaign_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.auth_user(id);


--
-- Name: ntf_email_campaign ntf_email_campaign_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_email_campaign
    ADD CONSTRAINT ntf_email_campaign_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: ntf_email_campaign ntf_email_campaign_template_key_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_email_campaign
    ADD CONSTRAINT ntf_email_campaign_template_key_fkey FOREIGN KEY (template_key) REFERENCES public.ntf_email_template(key);


--
-- Name: ntf_email_campaign ntf_email_campaign_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_email_campaign
    ADD CONSTRAINT ntf_email_campaign_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: ntf_email_outbox ntf_email_outbox_campaign_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_email_outbox
    ADD CONSTRAINT ntf_email_outbox_campaign_id_fkey FOREIGN KEY (campaign_id) REFERENCES public.ntf_email_campaign(id);


--
-- Name: ntf_notification ntf_notification_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_notification
    ADD CONSTRAINT ntf_notification_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.auth_user(id) ON DELETE CASCADE;


--
-- Name: ntf_template ntf_template_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ntf_template
    ADD CONSTRAINT ntf_template_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.auth_user(id);


--
-- Name: req_escalation req_escalation_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_escalation
    ADD CONSTRAINT req_escalation_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: req_escalation_event req_escalation_event_escalation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_escalation_event
    ADD CONSTRAINT req_escalation_event_escalation_id_fkey FOREIGN KEY (escalation_id) REFERENCES public.req_escalation(id) ON DELETE CASCADE;


--
-- Name: req_escalation req_escalation_handled_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_escalation
    ADD CONSTRAINT req_escalation_handled_by_fkey FOREIGN KEY (handled_by) REFERENCES public.auth_user(id);


--
-- Name: req_escalation req_escalation_owner_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_escalation
    ADD CONSTRAINT req_escalation_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES public.auth_user(id);


--
-- Name: req_escalation req_escalation_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_escalation
    ADD CONSTRAINT req_escalation_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: req_room_change req_room_change_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: req_room_change req_room_change_assignee_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_assignee_id_fkey FOREIGN KEY (assignee_id) REFERENCES public.auth_user(id);


--
-- Name: req_room_change req_room_change_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: req_room_change req_room_change_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.auth_user(id);


--
-- Name: req_room_change req_room_change_invoice_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_invoice_id_fkey FOREIGN KEY (invoice_id) REFERENCES public.bil_invoice(id);


--
-- Name: req_room_change req_room_change_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: req_room_change req_room_change_target_bed_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_target_bed_id_fkey FOREIGN KEY (target_bed_id) REFERENCES public.inv_bed(id);


--
-- Name: req_room_change req_room_change_target_room_class_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_target_room_class_id_fkey FOREIGN KEY (target_room_class_id) REFERENCES public.cfg_room_class(id);


--
-- Name: req_room_change req_room_change_target_room_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_target_room_type_id_fkey FOREIGN KEY (target_room_type_id) REFERENCES public.cfg_room_type(id);


--
-- Name: req_room_change req_room_change_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_change
    ADD CONSTRAINT req_room_change_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: req_room_class_change req_room_class_change_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_change
    ADD CONSTRAINT req_room_class_change_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: req_room_class_change req_room_class_change_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_change
    ADD CONSTRAINT req_room_class_change_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.auth_user(id);


--
-- Name: req_room_class_change req_room_class_change_from_class_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_change
    ADD CONSTRAINT req_room_class_change_from_class_id_fkey FOREIGN KEY (from_class_id) REFERENCES public.cfg_room_class(id);


--
-- Name: req_room_class_change req_room_class_change_requested_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_change
    ADD CONSTRAINT req_room_class_change_requested_by_fkey FOREIGN KEY (requested_by) REFERENCES public.auth_user(id);


--
-- Name: req_room_class_change req_room_class_change_room_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_change
    ADD CONSTRAINT req_room_class_change_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.inv_room(id);


--
-- Name: req_room_class_change req_room_class_change_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_change
    ADD CONSTRAINT req_room_class_change_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: req_room_class_change req_room_class_change_to_class_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_change
    ADD CONSTRAINT req_room_class_change_to_class_id_fkey FOREIGN KEY (to_class_id) REFERENCES public.cfg_room_class(id);


--
-- Name: req_room_class_consent req_room_class_consent_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_consent
    ADD CONSTRAINT req_room_class_consent_allocation_id_fkey FOREIGN KEY (allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: req_room_class_consent req_room_class_consent_change_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_consent
    ADD CONSTRAINT req_room_class_consent_change_id_fkey FOREIGN KEY (change_id) REFERENCES public.req_room_class_change(id) ON DELETE CASCADE;


--
-- Name: req_room_class_consent req_room_class_consent_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_room_class_consent
    ADD CONSTRAINT req_room_class_consent_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: req_routing_rule req_routing_rule_assignee_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_routing_rule
    ADD CONSTRAINT req_routing_rule_assignee_id_fkey FOREIGN KEY (assignee_id) REFERENCES public.auth_user(id);


--
-- Name: req_routing_rule req_routing_rule_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_routing_rule
    ADD CONSTRAINT req_routing_rule_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: req_routing_rule req_routing_rule_fallback_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_routing_rule
    ADD CONSTRAINT req_routing_rule_fallback_id_fkey FOREIGN KEY (fallback_id) REFERENCES public.auth_user(id);


--
-- Name: req_sla_policy req_sla_policy_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_sla_policy
    ADD CONSTRAINT req_sla_policy_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: req_sla_policy req_sla_policy_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_sla_policy
    ADD CONSTRAINT req_sla_policy_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.auth_user(id);


--
-- Name: req_swap req_swap_a_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_swap
    ADD CONSTRAINT req_swap_a_allocation_id_fkey FOREIGN KEY (a_allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: req_swap req_swap_a_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_swap
    ADD CONSTRAINT req_swap_a_building_id_fkey FOREIGN KEY (a_building_id) REFERENCES public.inv_building(id);


--
-- Name: req_swap req_swap_a_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_swap
    ADD CONSTRAINT req_swap_a_student_id_fkey FOREIGN KEY (a_student_id) REFERENCES public.auth_user(id);


--
-- Name: req_swap req_swap_b_allocation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_swap
    ADD CONSTRAINT req_swap_b_allocation_id_fkey FOREIGN KEY (b_allocation_id) REFERENCES public.asg_allocation(id);


--
-- Name: req_swap req_swap_b_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_swap
    ADD CONSTRAINT req_swap_b_building_id_fkey FOREIGN KEY (b_building_id) REFERENCES public.inv_building(id);


--
-- Name: req_swap req_swap_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_swap
    ADD CONSTRAINT req_swap_decided_by_fkey FOREIGN KEY (decided_by) REFERENCES public.auth_user(id);


--
-- Name: req_swap req_swap_staff_decided_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_swap
    ADD CONSTRAINT req_swap_staff_decided_by_fkey FOREIGN KEY (staff_decided_by) REFERENCES public.auth_user(id);


--
-- Name: req_swap req_swap_term_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.req_swap
    ADD CONSTRAINT req_swap_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.cfg_term(id);


--
-- Name: vis_family_day vis_family_day_building_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_family_day
    ADD CONSTRAINT vis_family_day_building_id_fkey FOREIGN KEY (building_id) REFERENCES public.inv_building(id);


--
-- Name: vis_family_day vis_family_day_closed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_family_day
    ADD CONSTRAINT vis_family_day_closed_by_fkey FOREIGN KEY (closed_by) REFERENCES public.auth_user(id);


--
-- Name: vis_family_day vis_family_day_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_family_day
    ADD CONSTRAINT vis_family_day_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.auth_user(id);


--
-- Name: vis_registration vis_registration_cancelled_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_registration
    ADD CONSTRAINT vis_registration_cancelled_by_fkey FOREIGN KEY (cancelled_by) REFERENCES public.auth_user(id);


--
-- Name: vis_registration vis_registration_family_day_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_registration
    ADD CONSTRAINT vis_registration_family_day_id_fkey FOREIGN KEY (family_day_id) REFERENCES public.vis_family_day(id);


--
-- Name: vis_registration vis_registration_student_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_registration
    ADD CONSTRAINT vis_registration_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.auth_user(id);


--
-- Name: vis_registration vis_registration_time_slot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_registration
    ADD CONSTRAINT vis_registration_time_slot_id_fkey FOREIGN KEY (time_slot_id) REFERENCES public.vis_time_slot(id);


--
-- Name: vis_time_slot vis_time_slot_family_day_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_time_slot
    ADD CONSTRAINT vis_time_slot_family_day_id_fkey FOREIGN KEY (family_day_id) REFERENCES public.vis_family_day(id) ON DELETE CASCADE;


--
-- Name: vis_visitor vis_visitor_checked_in_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_visitor
    ADD CONSTRAINT vis_visitor_checked_in_by_fkey FOREIGN KEY (checked_in_by) REFERENCES public.auth_user(id);


--
-- Name: vis_visitor vis_visitor_checked_out_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_visitor
    ADD CONSTRAINT vis_visitor_checked_out_by_fkey FOREIGN KEY (checked_out_by) REFERENCES public.auth_user(id);


--
-- Name: vis_visitor vis_visitor_registration_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vis_visitor
    ADD CONSTRAINT vis_visitor_registration_id_fkey FOREIGN KEY (registration_id) REFERENCES public.vis_registration(id);


--
-- PostgreSQL database dump complete
--

\unrestrict SZNkTMhUcQX8AAVaNuw2wMLVeU84ieQo9dIHoJRvrNYbj85UC7xL8vKXFysAZuf

