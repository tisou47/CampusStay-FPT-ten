import test from 'node:test'
import assert from 'node:assert/strict'
import { actionsFor } from './maintenanceActions.js'

test('Staff take a Created request; Managers assign it; its creator may cancel it', () => {
  assert.ok(actionsFor({ status: 'SUBMITTED', role: 'STAFF' }).includes('take'))
  assert.ok(!actionsFor({ status: 'SUBMITTED', role: 'STAFF' }).includes('cancel'))
  assert.deepEqual(actionsFor({ status: 'SUBMITTED', role: 'MANAGER' }), ['assign', 'cancel'])
  assert.deepEqual(actionsFor({ status: 'SUBMITTED', role: 'STUDENT', isCreator: true }), ['cancel'])
})

test('a student cannot cancel a request in progress; the Staff member in charge finishes or cancels it', () => {
  assert.ok(!actionsFor({ status: 'IN_PROGRESS', role: 'STUDENT', isCreator: true }).includes('cancel'))
  assert.deepEqual(actionsFor({ status: 'IN_PROGRESS', role: 'STAFF', isAssignee: true, targetKind: 'FIXTURE' }),
    ['done', 'cancel'])
  assert.deepEqual(actionsFor({ status: 'IN_PROGRESS', role: 'STAFF', isAssignee: false }), [])
  assert.deepEqual(actionsFor({ status: 'IN_PROGRESS', role: 'MANAGER', targetKind: 'FIXTURE' }),
    ['assign', 'done', 'cancel'])
})

test('the supply step: ask, deliver, receive, and no done while a replacement is on its way', () => {
  const staff = { status: 'IN_PROGRESS', role: 'STAFF', isAssignee: true, targetKind: 'ITEM' }
  assert.deepEqual(actionsFor(staff), ['done', 'requestSupply', 'cancel'])
  assert.deepEqual(actionsFor({ ...staff, supplyStatus: 'REQUESTED' }), ['cancel'])
  assert.deepEqual(actionsFor({ ...staff, supplyStatus: 'DELIVERED' }), ['receive', 'cancel'])
  assert.deepEqual(actionsFor({ ...staff, supplyStatus: 'RECEIVED' }), ['done'])
  assert.ok(actionsFor({ status: 'IN_PROGRESS', role: 'MANAGER', targetKind: 'ITEM', supplyStatus: 'REQUESTED' })
    .includes('deliver'))
})

test('a Missing item is done only once replaced; only the Staff member in charge receives', () => {
  const missing = { status: 'IN_PROGRESS', role: 'STAFF', isAssignee: true, targetKind: 'ITEM', kind: 'MISSING' }
  assert.deepEqual(actionsFor(missing), ['requestSupply', 'cancel'])
  assert.deepEqual(actionsFor({ ...missing, supplyStatus: 'RECEIVED' }), ['done'])
  assert.ok(!actionsFor({ status: 'IN_PROGRESS', role: 'MANAGER', targetKind: 'ITEM', supplyStatus: 'DELIVERED' }).includes('receive'))
})

test('a fixed request: the student only confirms; a Manager closes', () => {
  assert.deepEqual(actionsFor({ status: 'AWAITING_CONFIRMATION', role: 'STUDENT', isConfirmer: true }), ['confirm'])
  assert.deepEqual(actionsFor({ status: 'AWAITING_CONFIRMATION', role: 'STUDENT', isConfirmer: false }), [])
  assert.deepEqual(actionsFor({ status: 'AWAITING_CONFIRMATION', role: 'MANAGER' }), ['close'])
})

test('drafts belong to the Staff member who wrote them; finished requests take no action', () => {
  assert.deepEqual(actionsFor({ status: 'DRAFT', role: 'STAFF', isCreator: true }), ['submit', 'cancel'])
  assert.deepEqual(actionsFor({ status: 'DRAFT', role: 'MANAGER' }), ['cancel'])
  for (const status of ['COMPLETED', 'CANCELLED']) {
    assert.deepEqual(actionsFor({ status, role: 'MANAGER' }), [])
  }
})
