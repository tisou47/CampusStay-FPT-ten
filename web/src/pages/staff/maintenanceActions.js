/**
 * Which buttons a Maintenance Request offers (spec 2026-12-07 §3). The server checks every action; this only keeps
 * the screens from offering what it would refuse.
 *
 * @param {object} r
 * @param {string} r.status       DRAFT, SUBMITTED, IN_PROGRESS, AWAITING_CONFIRMATION, COMPLETED or CANCELLED
 * @param {string} r.role         STUDENT, STAFF or MANAGER
 * @param {boolean} [r.isAssignee]  the Staff member in charge
 * @param {boolean} [r.isConfirmer] the student who confirms the fix
 * @param {boolean} [r.isCreator]   who created the request (or the draft)
 * @param {string} [r.supplyStatus] REQUESTED, DELIVERED or RECEIVED
 * @param {string} [r.targetKind]   ITEM or FIXTURE (supply is for furniture only)
 * @returns {string[]} in order: assign, take, submit, done, requestSupply, deliver, receive, confirm, close, cancel
 */
export function actionsFor({ status, role, isAssignee, isConfirmer, isCreator, supplyStatus, targetKind, kind }) {
  const manager = role === 'MANAGER'
  const staff = role === 'STAFF'
  const out = []
  switch (status) {
    case 'DRAFT':
      if (staff && isCreator) out.push('submit', 'cancel')
      else if (manager) out.push('cancel')
      break
    case 'SUBMITTED':
      if (manager) out.push('assign')
      if (staff) out.push('take')
      if (manager || isCreator) out.push('cancel')
      break
    case 'IN_PROGRESS': {
      if (manager) out.push('assign')
      const inCharge = manager || (staff && isAssignee)
      if (!inCharge) break
      // a replacement asked for or on its way: done waits until it is received
      // a Missing item is done only once replaced (found again = cancel)
      if (supplyStatus === 'RECEIVED' || (!supplyStatus && kind !== 'MISSING')) out.push('done')
      if (targetKind === 'ITEM' && !supplyStatus && !manager) out.push('requestSupply')
      if (manager && supplyStatus === 'REQUESTED') out.push('deliver')
      if (supplyStatus === 'DELIVERED' && !manager) out.push('receive') // only the Staff member in charge receives
      if (supplyStatus !== 'RECEIVED') out.push('cancel')
      break
    }
    case 'AWAITING_CONFIRMATION':
      if (role === 'STUDENT' && isConfirmer) out.push('confirm')
      if (manager) out.push('close')
      break
    default:
  }
  return out
}
