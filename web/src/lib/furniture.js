import { getLang } from '@/i18n'

/**
 * A furniture type's name in the language in use. Types are Admin data named in both languages, so the API
 * sends both: `type` / `typeVi` on items and conformance lines, `name` / `nameVi` on types.
 */
export function typeName(o) {
  if (!o) return ''
  const vi = o.typeVi ?? o.nameVi ?? o.labelVi
  const en = o.type ?? o.name ?? o.label
  return (getLang() === 'vi' ? vi : en) || en || vi || ''
}

/**
 * Conditions of the things of a Room (spec 2026-12-07 §2): a furniture item is Usable, Needs repair or Missing; a room
 * fixture (water pipes, wiring, sockets, ceiling lights, toilet, washbasin) has No problem or Needs repair. Their own
 * words, not the shared dictionary: there "Missing" means "not there yet" (Chưa có), here an item that is gone (Thiếu).
 */
const CONDITION_VI = { Usable: 'Dùng được', 'Needs repair': 'Cần sửa', Missing: 'Thiếu', 'No problem': 'Không có vấn đề' }
export const CONDITIONS = ['Usable', 'Needs repair', 'Missing']
export const FIXTURE_CONDITIONS = ['No problem', 'Needs repair']
export const conditionTone = { Usable: 'success', 'No problem': 'success', 'Needs repair': 'error', Missing: 'warning' }

/** The API's codes (USABLE, NEEDS_REPAIR, MISSING, OK) or labels, as the label. */
const CODES = { USABLE: 'Usable', NEEDS_REPAIR: 'Needs repair', MISSING: 'Missing', OK: 'No problem' }
export const conditionLabel = (value) => (value ? CODES[value] ?? value : '')

/** A condition in the language in use (the second argument is ignored: conditions are fixed, not Admin data). */
export const conditionName = (value) => {
  const label = conditionLabel(value)
  if (!label) return ''
  return getLang() === 'vi' ? CONDITION_VI[label] ?? label : label
}

/** A line key of a report ("fixture-3") or a thing's kind ("FIXTURE") names a fixture. */
export const isFixture = (keyOrKind) => keyOrKind === 'FIXTURE' || String(keyOrKind ?? '').startsWith('fixture-')

/** Select options of the conditions, labelled in the language in use: a fixture's two, else an item's three. */
export const conditionOptions = (_levels, { fixture = false } = {}) =>
  (fixture ? FIXTURE_CONDITIONS : CONDITIONS).map((value) => ({ value, label: conditionName(value) }))

/** The condition nothing is wrong with, for an item or a fixture. */
export const fineCondition = (keyOrKind) => (isFixture(keyOrKind) ? 'No problem' : 'Usable')

/** Worse than fine: a line that may open a request or a charge. */
export const isWorse = (value) => ['Needs repair', 'Missing'].includes(conditionLabel(value))

/** "1 × Air conditioner" lines of a conformance list, joined. */
export const countLines = (lines) => (lines ?? []).map((l) => `${l.quantity} × ${typeName(l)}`).join(' · ')
