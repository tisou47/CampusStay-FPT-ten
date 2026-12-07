import test from 'node:test'
import assert from 'node:assert/strict'
import { readableConstraint as r } from './constraint.mjs'

test('constraints read like the reader writes them', () => {
  assert.equal(r("CHECK ((gender = ANY (ARRAY['M'::bpchar, 'F'::bpchar])))"), "CHECK (gender IN ('M', 'F'))")
  assert.equal(r("CHECK (((refund_status)::text = ANY ((ARRAY['NONE'::character varying, 'PAID'::character varying])::text[])))"),
    "CHECK (refund_status IN ('NONE', 'PAID'))")
  assert.equal(r('CHECK (((semester_no >= 0) AND (semester_no <= 12)))'), 'CHECK ((semester_no >= 0) AND (semester_no <= 12))')
  assert.equal(r("CHECK (((roommate_preferences IS NULL) OR ((roommate_mode)::text = 'AUTO'::text)))"),
    "CHECK ((roommate_preferences IS NULL) OR (roommate_mode = 'AUTO'))")
  assert.equal(r('CHECK ((term_id <> previous_term_id))'), 'CHECK (term_id <> previous_term_id)')
  assert.equal(r('UNIQUE (student_code)'), 'UNIQUE (student_code)')
  assert.equal(r("EXCLUDE USING gist (daterange(stay_start, stay_end, '[]'::text) WITH &&) WHERE (((status)::text <> 'DRAFT'::text))"),
    "EXCLUDE USING gist (daterange(stay_start, stay_end, '[]') WITH &&) WHERE (status <> 'DRAFT')")
})
