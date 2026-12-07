import { useEffect, useRef, useState } from 'react'
import { AlertTriangle, CheckCircle2, Package } from 'lucide-react'
import { useUnsavedChanges } from '@/app/unsaved'
import { Radio } from '@/components/ui/Choice'
import { Alert } from '@/components/ui/Display'
import { Input, Select } from '@/components/ui/Field'
import { Tag } from '@/components/ui/Tag'
import { InfoTip } from '@/components/ui/Tooltip'
import { cx } from '@/lib/cx'
import { conditionName, conditionOptions, conditionTone, fineCondition, isFixture, isWorse, typeName } from '@/lib/furniture'
import { formatDateTime, formatVnd } from '@/lib/format'
import { parseDecimal, parseReading } from '@/lib/numbers'
import { t, tr } from '@/i18n'

// Check-out › the things of the student's Bed and Room (spec 2026-12-07 §5): their Bed's items, the Room's shared items
// and its six fixtures, each Usable / Needs repair / Missing (fixtures No problem / Needs repair).
// GET /check-outs/:allocationId/furniture → { items: [{ itemId ("<id>" or "fixture-<id>"), kind, assetCode, type,
//   typeVi, bed, personal, atCheckIn (the latest record), atCheckOut, amount, fullAmount, sharedWith, cause, review,
//   studentReportedCondition, studentReportedNote }], total, saved, residents, checkInReport }
// The server measures each charge from the thing's latest record (repair fee or value, split among who lived with it);
// a line Staff mark Wear is never charged. The amounts shown are the server's, as of the last save.
// PUT …/furniture { items: [{ itemId, condition, note, cause: STUDENT_DAMAGE | WEAR }], electricity, water }

const reviewTone = { Pending: 'warning', Kept: 'error', Dropped: 'success' }
const CAUSE_CODE = { Wear: 'WEAR', 'Student damage': 'STUDENT_DAMAGE' }

/** A meter reading as typed (Vietnamese or English separators); not a number = left out. */
function reading(value) {
  const n = parseDecimal(value)
  return n == null || Number.isNaN(n) ? undefined : n
}

const startOf = (i) => i.atCheckIn ?? fineCondition(i.itemId)

/**
 * @param query the furniture query (owned by the panel, which also uses its total)
 * @param condition 'good' | 'damaged' | ''
 * @param onConditionChange switches between all fine and recording what needs repair or is missing
 */
export function FurnitureConditions({
  query,
  done,
  condition,
  onConditionChange,
  electricity,
  water,
  onLiveTotalChange,
  onLiveSummaryChange,
}) {
  const data = query.data
  const [answers, setAnswers] = useState({})
  // A reading that is not a number ("1.360" is ambiguous) must not be dropped silently on Save (final review #5).
  const readingsBad = [electricity, water].some((v) => Number.isNaN(parseReading(v)))

  useEffect(() => {
    if (!data) return
    setAnswers(
      Object.fromEntries(
        data.items.map((i) => [
          i.itemId,
          {
            condition: data.saved ? (i.atCheckOut ?? startOf(i)) : (i.studentReportedCondition ?? i.atCheckOut ?? startOf(i)),
            note: data.saved ? (i.note ?? '') : (i.note ?? i.studentReportedNote ?? ''),
            cause: CAUSE_CODE[i.cause] ?? 'STUDENT_DAMAGE',
          },
        ]),
      ),
    )
  }, [data])

  // "Everything is as recorded": each thing back to its latest record.
  const selectAllGood = () => {
    onConditionChange?.('good')
    if (data?.items) setAnswers(Object.fromEntries(data.items.map((i) => [i.itemId, { condition: startOf(i), note: '', cause: 'STUDENT_DAMAGE' }])))
  }

  const items = data?.items ?? []
  const studentReportedItems = items.filter((i) => i.studentReportedCondition && isWorse(i.studentReportedCondition))
  const residents = Math.max(1, data?.residents ?? 1)
  const computedLines = items.map((i) => {
    const a = answers[i.itemId] ?? { condition: i.atCheckOut ?? startOf(i), note: '', cause: 'STUDENT_DAMAGE' }
    const answer = { ...a, condition: condition === 'good' ? startOf(i) : a.condition }
    const effectiveReview = i.review === 'Dropped' || i.review === 'Kept' ? i.review : null
    return { item: i, answer, amount: i.amount, fullAmount: i.fullAmount || i.amount, split: i.sharedWith || 1, effectiveReview, countedInTotal: effectiveReview !== 'Dropped' }
  })

  const hasUnsavedAnswers =
    Boolean(data) &&
    (!data.saved
      ? condition === 'damaged' || computedLines.some((l) => l.answer.condition !== startOf(l.item) || Boolean(l.answer.note?.trim()))
      : computedLines.some((l) => {
          const i = l.item
          return l.answer.condition !== (i.atCheckOut ?? startOf(i)) || (l.answer.note ?? '') !== (i.note ?? '') || l.answer.cause !== (CAUSE_CODE[i.cause] ?? 'STUDENT_DAMAGE')
        }))
  useUnsavedChanges(hasUnsavedAnswers)

  // The server's amounts: they change on save (the record rule is the server's).
  const liveTotal = condition === 'good' ? 0 : computedLines.filter((l) => l.countedInTotal).reduce((s, l) => s + l.amount, 0)
  const chargedLines = condition === 'good' ? [] : computedLines.filter((l) => l.countedInTotal && l.amount > 0)

  const totalCbRef = useRef(onLiveTotalChange)
  const summaryCbRef = useRef(onLiveSummaryChange)
  totalCbRef.current = onLiveTotalChange
  summaryCbRef.current = onLiveSummaryChange

  useEffect(() => {
    totalCbRef.current?.(liveTotal)
  }, [liveTotal])

  useEffect(() => {
    if (!data || !summaryCbRef.current) return
    summaryCbRef.current({
      lines: chargedLines,
      dirty: hasUnsavedAnswers,
      payload: {
        items: computedLines.map((l) => ({
          itemId: l.item.itemId,
          condition: l.answer.condition,
          note: l.answer.note?.trim() || undefined,
          cause: isWorse(l.answer.condition) ? l.answer.cause : undefined,
        })),
        electricity: reading(electricity),
        water: reading(water),
      },
    })
  }, [data, liveTotal, hasUnsavedAnswers, condition, answers, electricity, water])

  const flaggedLines = computedLines.filter((l) => isWorse(l.answer.condition) || l.amount > 0)

  if (!data) return null

  return (
    <div className="flex flex-col gap-4">
      {/* Top Condition Mode Switcher */}
      <div className="flex flex-wrap items-center justify-between gap-3 rounded-lg border border-line bg-subtle/40 px-4 py-3">
        <div className="flex flex-col gap-2">
          <span className="text-xs font-medium text-fg-secondary">{t('Room condition')}:</span>
          <div className="flex flex-wrap items-center gap-x-5 gap-y-2">
            <Radio name="room-condition" label="Everything as recorded" checked={condition === 'good'} disabled={done} onChange={selectAllGood} />
            <Radio name="room-condition" label="Something needs repair or is missing" checked={condition === 'damaged'} disabled={done} onChange={() => onConditionChange?.('damaged')} />
          </div>
        </div>
        {liveTotal > 0 ? (
          <span className="rounded-md bg-warning-bg px-3 py-1 text-sm font-semibold text-warning-fg tabular">− {formatVnd(liveTotal)}</span>
        ) : condition === 'good' ? (
          <span className="rounded-md bg-success-bg px-3 py-1 text-sm font-semibold text-success-fg tabular">{formatVnd(0)}</span>
        ) : null}
      </div>

      <div className="flex flex-wrap items-center justify-between gap-2 text-xs text-fg-secondary">
        <div className="flex items-center gap-1.5">
          <Package size={14} strokeWidth={1.5} aria-hidden="true" className="shrink-0 text-fg-brand" />
          <span className="font-medium text-fg">{data.checkInReport ? `Final ${data.checkInReport.id}` : t('No Final report')}</span>
          <InfoTip
            label={
              <span className="flex flex-col gap-1 text-left">
                <span>{t('Each thing is compared with its latest record: an inspection, a check-in report, a check-out or a finished request.')}</span>
                <span>{t('Needs repair costs the repair fee, Missing the value, split among who lived with it since that record. Wear is never charged.')}</span>
                {data.checkInReport && (
                  <span>
                    {t('Final report {id} ({how}, {date}).', { id: data.checkInReport.id, how: tr(data.checkInReport.source), date: formatDateTime(data.checkInReport.finalizedAt) })}
                  </span>
                )}
              </span>
            }
          />
        </div>
        {hasUnsavedAnswers && !done && <span className="font-medium text-warning-fg">{t('Save to update the charges.')}</span>}
      </div>

      {studentReportedItems.length > 0 && (
        <Alert type="warning" title={t('Student declared {n} things that need repair or are missing', { n: studentReportedItems.length })}>
          <ul className="mt-1 flex flex-col gap-1 text-xs">
            {studentReportedItems.map((i) => (
              <li key={i.itemId} className="flex flex-wrap items-center gap-1.5">
                <span className="font-medium text-fg">
                  {typeName(i)}
                  {i.assetCode ? ` (${i.assetCode})` : ''}:
                </span>
                <Tag tone={conditionTone[i.studentReportedCondition] ?? 'warning'}>{conditionName(i.studentReportedCondition)}</Tag>
                {i.studentReportedNote && <span className="text-fg-secondary">— {i.studentReportedNote}</span>}
              </li>
            ))}
          </ul>
        </Alert>
      )}

      {(condition === 'damaged' || data.saved || flaggedLines.length > 0 || studentReportedItems.length > 0) && (
        <ul className="divide-y divide-line overflow-hidden rounded-lg border border-line bg-surface">
          {computedLines.map(({ item: i, answer: a, amount, split, effectiveReview }) => {
            const worse = isWorse(a.condition) && a.condition !== startOf(i)
            const set = (patch) => setAnswers((s) => ({ ...s, [i.itemId]: { ...a, ...patch } }))
            return (
              <li key={i.itemId} className={cx('flex flex-col gap-2.5 px-4 py-3.5 transition-colors', amount > 0 ? 'bg-brand-subtle/20' : worse ? 'bg-subtle/30' : 'hover:bg-subtle/30')}>
                <div className="flex flex-wrap items-center justify-between gap-4">
                  <div className="flex min-w-0 flex-1 flex-col gap-1">
                    <div className="flex flex-wrap items-baseline gap-2.5">
                      <span className="text-base font-semibold text-fg">{typeName(i)}</span>
                      <span className="text-xs font-medium text-fg-brand">
                        {isFixture(i.itemId) ? t('Room fixture') : i.personal ? t('Bed {bed}', { bed: i.bed }) : t('Shared')}
                      </span>
                      {i.assetCode && <span className="font-mono text-xs text-fg-tertiary">{i.assetCode}</span>}
                      {i.studentReportedCondition && isWorse(i.studentReportedCondition) && (
                        <Tag tone={conditionTone[i.studentReportedCondition] ?? 'warning'}>
                          <AlertTriangle size={12} strokeWidth={1.5} aria-hidden="true" />
                          {t('Student declared: {c}', { c: conditionName(i.studentReportedCondition) })}
                        </Tag>
                      )}
                    </div>
                    <span className="text-xs text-fg-secondary">
                      {t('Latest record')}: <strong className="font-medium text-fg">{i.atCheckIn ? conditionName(i.atCheckIn) : t('none (nobody is charged)')}</strong>
                    </span>
                  </div>

                  <div className="flex shrink-0 flex-wrap items-center gap-3">
                    {amount > 0 && (
                      <div className="flex flex-col items-end text-right">
                        <span className="text-base font-semibold text-fg tabular">{formatVnd(amount)}</span>
                        {split > 1 && <span className="text-xs text-fg-secondary tabular">{`${formatVnd(i.fullAmount)} ÷ ${split}`}</span>}
                      </div>
                    )}
                    {effectiveReview && <Tag tone={reviewTone[effectiveReview] ?? 'neutral'}>{t(effectiveReview)}</Tag>}
                    {worse && (
                      <Select
                        size="sm"
                        wrapperClassName="w-40 shrink-0"
                        disabled={done}
                        aria-label={t('Cause for {item}', { item: typeName(i) })}
                        value={a.cause}
                        onChange={(e) => set({ cause: e.target.value })}
                        options={[
                          { value: 'STUDENT_DAMAGE', label: t('Student damage') },
                          { value: 'WEAR', label: t('Wear') },
                        ]}
                      />
                    )}
                    <Select
                      size="sm"
                      wrapperClassName="w-40 shrink-0"
                      disabled={done || condition === 'good'}
                      aria-label={t('Condition of {item}', { item: i.assetCode ?? typeName(i) })}
                      value={a.condition}
                      onChange={(e) => {
                        if (isWorse(e.target.value) && condition !== 'damaged') onConditionChange?.('damaged')
                        set({ condition: e.target.value })
                      }}
                      options={conditionOptions(null, { fixture: isFixture(i.itemId) })}
                    />
                  </div>
                </div>

                {(worse || Boolean(a.note) || Boolean(i.studentReportedNote)) && (
                  <Input
                    size="sm"
                    disabled={done}
                    aria-label={t('Note for {item}', { item: i.assetCode ?? typeName(i) })}
                    value={a.note}
                    onChange={(e) => set({ note: e.target.value })}
                    placeholder={t('Note (optional)...')}
                    maxLength={300}
                  />
                )}
              </li>
            )
          })}
        </ul>
      )}

      <div className="flex flex-col gap-4 rounded-lg border border-line bg-surface p-5">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <span className="text-base font-semibold text-fg">{t('Summary of things that need repair or are missing')}</span>
          <span className="rounded-md border border-line bg-subtle/60 px-3 py-1 text-sm font-semibold text-fg tabular">
            {t('Total furniture charge: {amount}', { amount: formatVnd(liveTotal) })}
          </span>
        </div>
        {flaggedLines.length === 0 ? (
          <p className="flex items-center gap-2 text-sm text-success-fg">
            <CheckCircle2 size={16} strokeWidth={1.5} aria-hidden="true" className="shrink-0" />
            {t('Everything is as recorded. No damage charge.')}
          </p>
        ) : (
          <ul className="divide-y divide-line/60 rounded-lg border border-line">
            {flaggedLines.map(({ item: i, answer: a, amount, fullAmount, split, effectiveReview }) => (
              <li key={i.itemId} className="flex flex-wrap items-center justify-between gap-3 px-4 py-3 text-sm">
                <span className="flex min-w-0 flex-wrap items-center gap-2">
                  <span className="font-semibold text-fg">{typeName(i)}</span>
                  {i.assetCode && <span className="rounded bg-subtle px-1.5 py-0.5 font-mono text-xs text-fg-tertiary">{i.assetCode}</span>}
                  <Tag tone={conditionTone[a.condition] ?? 'warning'}>{conditionName(a.condition)}</Tag>
                  {a.cause === 'WEAR' && <Tag tone="neutral">{t('Wear')}</Tag>}
                  {split > 1 && <span className="text-xs text-fg-brand tabular">{t('{full} ÷ {n} residents; roommates get an invoice for their share', { full: formatVnd(fullAmount), n: split })}</span>}
                </span>
                <span className="text-base font-semibold text-fg tabular">{effectiveReview === 'Pending' ? t('Pending') : formatVnd(amount)}</span>
              </li>
            ))}
          </ul>
        )}
        {readingsBad && <p className="text-xs text-warning-fg">{t('Check the meter readings: one is not a number.')}</p>}
        {residents > 1 && <p className="text-xs text-fg-tertiary">{t('Shared things are split among the residents who lived with them.')}</p>}
      </div>
    </div>
  )
}
