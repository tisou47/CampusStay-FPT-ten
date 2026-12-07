// What the student sees when their invited roommate dropped out (the backend writes it only as a line of the
// Application's history: ApplicationService.dropRoommate) and when they hold an invitation not answered yet.

/** The history lines dropRoommate writes; the Application then goes on with an automatic match. */
export const ROOMMATE_DROPPED = [
  'Roommate invitation not accepted',
  'Roommate invitation expired',
  "Your roommate's Application was not approved",
  'Your roommate moved to Round 2',
  "Your roommate's Deposit was not confirmed",
  'Your roommate cancelled their Application',
  'Your roommate did not pay the Deposit in time',
]

/** Statuses before a Bed is given: the news still matters then. */
const BEFORE_BED = ['Awaiting Deposit', 'Awaiting Roommate', 'Submitted', 'Under Review', 'Approved', 'Waitlisted']

/** The latest roommate drop-out of an Application still waiting for a Bed, else null. */
export function roommateDropped(app) {
  if (!app || !BEFORE_BED.includes(app.status)) return null
  const hits = (app.events ?? []).filter((e) => ROOMMATE_DROPPED.includes(e.title))
  return hits.at(-1) ?? null
}

/** A roommate invitation the student still has to answer (not expired). */
export function pendingInvitation(data) {
  const inv = data?.invitation
  if (!inv) return null
  return !inv.expiresAt || new Date(inv.expiresAt) > new Date() ? inv : null
}
