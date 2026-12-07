import { useEffect, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router'
import { ArrowLeft, ArrowRight, CheckCheck, ClipboardCheck, FileText, Info, RotateCcw, Save, Zap } from 'lucide-react'
import { api } from '@/api/endpoints'
import { useMutation, useQuery } from '@/api/hooks'
import { useScopeQuery } from '@/app/session'
import { useToast } from '@/app/toast'
import { Button } from '@/components/ui/Button'
import { DetailFacts } from '@/components/ui/DetailFacts'
import { Field, Input, Select } from '@/components/ui/Field'
import { ErrorState, LoadingState } from '@/components/ui/States'
import { Table, TBody, THead, Td, Th, Tr } from '@/components/ui/Table'
import { Tag } from '@/components/ui/Tag'
import { cx } from '@/lib/cx'
import { formatCurrency, formatDate, formatDateTime, formatNumber } from '@/lib/format'
import { parseReading } from '@/lib/numbers'
import { conditionLabel, conditionName, conditionTone } from '@/lib/furniture'
import { t, tr } from '@/i18n'
import { RANK, printRoom, roomItems } from './inspectionPrint'

// Codes the API takes (spec 2026-12-07 §4): an item Usable / Needs repair / Missing, a fixture No problem / Needs repair.
const CODES = { ITEM: ['USABLE', 'NEEDS_REPAIR', 'MISSING'], FIXTURE: ['OK', 'NEEDS_REPAIR'] }
const FINE = { ITEM: 'USABLE', FIXTURE: 'OK' }
const tagOf = (code) => <Tag tone={conditionTone[conditionLabel(code)] ?? 'neutral'}>{conditionName(code)}</Tag>
const statusTone = { 'In progress': 'info', Done: 'success', 'To do': 'neutral', 'Not reachable': 'warning' }

function RoomInspectionForm({ run, room, nextTodoRoom }) {
  const navigate = useNavigate()
  const { notify, notifyError } = useToast()
  const [activeSeg, setActiveSeg] = useState('overview')

  const overviewRef = useRef(null)
  const metersRef = useRef(null)
  const itemsRef = useRef(null)

  const items = roomItems(run, room)
  // a thing an open request answers for is read only: its finding is not sent
  const open = items.filter((it) => !it.locked)
  const initial = Object.fromEntries(items.map((it) => [it.key, { condition: it.finding ?? null, cause: it.cause ?? '', note: it.note ?? '' }]))

  const [results, setResults] = useState(initial)
  const [meters, setMeters] = useState({
    electricity: room.meters?.electricity ?? '',
    water: room.meters?.water ?? '',
    replaced: room.meters?.replaced ?? false,
  })
  const [touched, setTouched] = useState({ electricity: false, water: false })

  useEffect(() => {
    setResults(initial)
    setMeters({
      electricity: room.meters?.electricity ?? '',
      water: room.meters?.water ?? '',
      replaced: room.meters?.replaced ?? false,
    })
    setTouched({ electricity: false, water: false })
    setActiveSeg('overview')
  }, [run.id, room.room])

  const sent = run.status === 'Submitted'
  const mine = Boolean(run.mine)
  const assignee = run.assigneeName ?? run.inspectorName
  const done = sent || !mine || room.status === 'Done'
  // worse than its condition now: in an occupied Room the inspector says why (student damage is charged)
  const worse = (it) => RANK[results[it.key]?.condition] > RANK[it.condition]
  const needsCause = (it) => room.occupied && worse(it)
  const failed = open.filter((it) => RANK[results[it.key]?.condition] > 0).length
  const untouched = open.every((it) => !results[it.key]?.condition) && meters.electricity === '' && meters.water === ''
  const metersMissing = room.metersNeeded && (meters.electricity === '' || meters.water === '')

  const meterError = (key, unit) => {
    const raw = String(meters[key] ?? '').trim()
    if (raw === '') return t('Enter the reading ({unit}).', { unit })
    const value = parseReading(raw)
    if (Number.isNaN(value)) return Number(raw) < 0 ? t('The reading cannot be negative.') : t('Enter a valid number.')
    const last = room.previousMeters?.[key]
    if (!meters.replaced && last != null && value < Number(last)) {
      return t('Lower than the last reading ({value} {unit}). Read the meter again.', { value: formatNumber(last), unit })
    }
    return null
  }

  const electricityError = room.metersNeeded ? meterError('electricity', 'kWh') : null
  const waterError = room.metersNeeded ? meterError('water', 'm³') : null

  const unanswered = open.filter((it) => !results[it.key]?.condition).length
  const noCause = open.filter((it) => needsCause(it) && !results[it.key]?.cause).length

  const canSave = !untouched && unanswered === 0 && noCause === 0 && !electricityError && !waterError
  const saveHint = unanswered > 0
    ? t('{n} things still need a condition.', { n: unanswered })
    : noCause > 0
      ? t('{n} things found worse need a cause.', { n: noCause })
      : electricityError || waterError
        ? t('Enter valid electricity and water readings.')
        : null

  const setField = (key, field, value) => setResults((rs) => ({ ...rs, [key]: { ...rs[key], [field]: value } }))
  const markAllGood = () => {
    setResults((rs) => {
      const next = { ...rs }
      for (const it of open) next[it.key] = { ...next[it.key], condition: FINE[it.kind], cause: '' }
      return next
    })
  }

  const save = useMutation(
    () =>
      api.inspections.saveRoom(run.id, room.room, {
        findings: open.map((it) => {
          const r = results[it.key]
          return { kind: it.kind, id: it.id, condition: r.condition, cause: needsCause(it) ? r.cause : undefined, note: r.note.trim() || undefined }
        }),
        meters:
          meters.electricity !== '' || meters.water !== ''
            ? { electricity: parseReading(meters.electricity), water: parseReading(meters.water), replaced: meters.replaced }
            : undefined,
      }),
    {
      invalidates: ['inspections', 'maintenance', 'furniture'],
      onSuccess: (res) =>
        notify({
          title: t('{room} saved', { room: room.room }),
          message: res?.charged > 0 ? t('Student damage charged: {amount}.', { amount: formatCurrency(res.charged) }) : t('Saved.'),
        }),
      onError: (e) => notifyError(e, 'Could not save the room'),
    },
  )

  const reopen = useMutation(() => api.inspections.reopenRoom(run.id, room.room), {
    invalidates: ['inspections'],
    onSuccess: () => notify({ title: t('{room} is open again', { room: room.room }), message: 'Correct the results and save the room again.' }),
    onError: (e) => notifyError(e, 'Could not reopen the room'),
  })

  const checkedCount = items.filter((it) => it.locked || results[it.key]?.condition).length

  const jumpTo = (key, ref) => {
    setActiveSeg(key)
    ref.current?.scrollIntoView({ behavior: 'smooth', block: 'start' })
  }

  const segments = [
    { key: 'overview', label: 'Overview', icon: Info, ref: overviewRef },
    ...(room.metersNeeded ? [{ key: 'meters', label: '1. Room meters', icon: Zap, ref: metersRef }] : []),
    { key: 'items', label: room.metersNeeded ? '2. Furniture & fixtures' : '1. Furniture & fixtures', icon: ClipboardCheck, ref: itemsRef },
  ]

  return (
    <div className="flex flex-col gap-5 pb-8">
      {/* Sticky Header Segment Bar */}
      <div className="sticky top-0 z-20 -mx-1 flex flex-wrap items-center justify-between gap-3 rounded-lg border border-line bg-surface/95 px-3 py-2 backdrop-blur-xs">
        <Button size="sm" icon={ArrowLeft} onClick={() => navigate('/staff/inspections')}>
          {t('Back to rooms')}
        </Button>

        <nav aria-label={t('Inspection sections')} className="flex flex-wrap items-center gap-1 rounded-lg bg-subtle p-1">
          {segments.map((seg) => {
            const Icon = seg.icon
            const isActive = activeSeg === seg.key
            return (
              <button
                key={seg.key}
                type="button"
                onClick={() => jumpTo(seg.key, seg.ref)}
                className={cx(
                  'inline-flex items-center gap-1.5 rounded-md px-3 py-1.5 text-xs font-medium transition-colors focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-focus',
                  isActive ? 'bg-primary font-semibold text-fg-on-brand' : 'text-fg-secondary hover:bg-surface hover:text-fg',
                )}
              >
                <Icon size={14} strokeWidth={1.5} aria-hidden="true" />
                <span>{t(seg.label)}</span>
              </button>
            )
          })}
        </nav>

        <div className="flex flex-wrap items-center gap-2">
          <Button
            size="sm"
            icon={FileText}
            onClick={() => printRoom(run, room) || notify({ type: 'info', title: 'Allow pop-ups to print the report' })}
          >
            View and print report
          </Button>
          {!sent && mine && ['Done', 'Not reachable'].includes(room.status) && (
            <Button size="sm" icon={RotateCcw} onClick={() => reopen.run()} disabled={reopen.pending}>
              Reopen room
            </Button>
          )}
          {!done && (
            <Button
              size="sm"
              variant="primary"
              icon={Save}
              onClick={() => {
                setTouched({ electricity: true, water: true })
                if (canSave) save.run()
              }}
              disabled={!canSave || save.pending}
            >
              {metersMissing ? t('Save (meters still needed)') : t('Save room')}
            </Button>
          )}
        </div>
      </div>

      {/* Section 0: Room Overview */}
      <div ref={overviewRef} className="flex scroll-mt-16 flex-col gap-4">
        <section className="flex flex-wrap items-center justify-between gap-4 rounded-lg border border-line bg-surface p-5">
          <div className="flex min-w-0 flex-col gap-1.5">
            <div className="flex flex-wrap items-center gap-2">
              <h1 className="text-h2 font-semibold text-fg">{room.room}</h1>
              <Tag tone={statusTone[room.status] ?? 'neutral'}>{room.status}</Tag>
              <Tag tone={room.occupied ? 'info' : 'neutral'}>{room.occupied ? t('Occupied') : t('Empty')}</Tag>
            </div>
            <p className="text-sm text-fg-secondary">
              {run.id} · {tr(run.scheduleName)} · {t('Report 1 (Room baseline · Web fast entry)')}
            </p>
          </div>
          {nextTodoRoom && (
            <Button
              size="sm"
              onClick={() => navigate(`/staff/inspections/${encodeURIComponent(run.id)}/rooms/${encodeURIComponent(nextTodoRoom.room)}`)}
            >
              <span className="inline-flex items-center gap-1.5">
                {t('Next room: {room}', { room: nextTodoRoom.room })}
                <ArrowRight size={14} strokeWidth={1.5} aria-hidden="true" />
              </span>
            </Button>
          )}
        </section>

        <section className="rounded-lg border border-line bg-surface p-5">
          <DetailFacts
            facts={[
              { label: 'Run', value: run.id },
              { label: 'Room', value: room.room },
              { label: 'Room type', value: [tr(room.roomTypeName), tr(room.roomClassName)].filter(Boolean).join(' ') },
              { label: 'Assignee', value: assignee || t('Unassigned') },
              { label: 'Inspected at', value: room.inspectedAt ? formatDateTime(room.inspectedAt) : null },
              { label: 'Checked', value: `${checkedCount}/${items.length}` },
            ]}
          />
        </section>
      </div>

      {/* Section 1: Meters */}
      {room.metersNeeded && (
        <section ref={metersRef} className="flex scroll-mt-16 flex-col gap-4 rounded-lg border border-line bg-surface p-6">
          <div className="flex flex-wrap items-center justify-between gap-2 border-b border-line pb-3">
            <div className="flex items-center gap-2">
              <Zap size={18} strokeWidth={1.5} aria-hidden="true" className="text-fg-brand" />
              <div>
                <h2 className="text-h3 font-semibold text-fg">{t('Meters of the Room')}</h2>
                <p className="text-xs text-fg-secondary">
                  {t('Enter the current electricity and water readings for {room}.', { room: room.room })}
                </p>
              </div>
            </div>
            <Tag tone={!electricityError && !waterError ? 'success' : 'warning'}>
              {!electricityError && !waterError ? t('Entered') : t('Pending')}
            </Tag>
          </div>

          <div className="grid grid-cols-1 gap-5 md:grid-cols-2">
            <Field
              label="Electricity (kWh)"
              required={room.metersNeeded}
              error={!done && touched.electricity ? electricityError : undefined}
              helper={
                room.previousMeters
                  ? t('Previous reading: {value} kWh (recorded {date})', {
                      value: formatNumber(room.previousMeters.electricity),
                      date: formatDate(room.previousMeters.date),
                    })
                  : undefined
              }
            >
              <Input
                inputMode="decimal"
                disabled={done}
                invalid={!done && touched.electricity && Boolean(electricityError)}
                value={meters.electricity}
                onChange={(e) => {
                  setMeters((m) => ({ ...m, electricity: e.target.value }))
                  setTouched((s) => ({ ...s, electricity: true }))
                }}
                onBlur={() => setTouched((s) => ({ ...s, electricity: true }))}
                className="text-left text-base font-semibold tabular"
              />
            </Field>

            <Field
              label="Water (m³)"
              required={room.metersNeeded}
              error={!done && touched.water ? waterError : undefined}
              helper={
                room.previousMeters
                  ? t('Previous reading: {value} m³ (recorded {date})', {
                      value: formatNumber(room.previousMeters.water),
                      date: formatDate(room.previousMeters.date),
                    })
                  : undefined
              }
            >
              <Input
                inputMode="decimal"
                disabled={done}
                invalid={!done && touched.water && Boolean(waterError)}
                value={meters.water}
                onChange={(e) => {
                  setMeters((m) => ({ ...m, water: e.target.value }))
                  setTouched((s) => ({ ...s, water: true }))
                }}
                onBlur={() => setTouched((s) => ({ ...s, water: true }))}
                className="text-left text-base font-semibold tabular"
              />
            </Field>
          </div>
        </section>
      )}

      {/* Section 2: Checklist & Furniture */}
      <section ref={itemsRef} className="flex scroll-mt-16 flex-col gap-4 rounded-lg border border-line bg-surface p-6">
        <div className="flex flex-wrap items-center justify-between gap-2 border-b border-line pb-3">
          <div className="flex items-center gap-2">
            <ClipboardCheck size={18} strokeWidth={1.5} aria-hidden="true" className="text-fg-brand" />
            <div>
              <h2 className="text-h3 font-semibold text-fg">
                {t('Furniture & fixtures ({n})', { n: items.length })}
              </h2>
              <p className="text-xs text-fg-secondary">
                {t('Checked {n} of {total}', { n: checkedCount, total: items.length })}
                {failed > 0 ? ` · ${t('{n} need repair: open requests from the Needs repair list', { n: failed })}` : ''}
              </p>
            </div>
          </div>
          {!done && items.length > 0 && (
            <Button size="sm" icon={CheckCheck} onClick={markAllGood}>
              {t('Mark all fine')}
            </Button>
          )}
        </div>

        <Table className="overflow-visible">
          <THead>
            <tr>
              <Th>Item</Th>
              <Th className="w-36">Now</Th>
              <Th className="w-76">Found</Th>
              <Th className="w-72">Note</Th>
            </tr>
          </THead>
          <TBody>
            {items.map((item) => {
              const r = results[item.key]
              return (
                <Tr key={item.key} className={cx('[&>td]:py-2', RANK[r.condition] > 0 && 'bg-warning-bg/35')}>
                  <Td>
                    <div className="flex flex-col">
                      <span className="text-sm font-medium text-fg">{item.label}</span>
                      <span className="text-xs text-fg-tertiary">{t(item.kind === 'FIXTURE' ? 'Room fixture' : 'Furniture item')}</span>
                    </div>
                  </Td>
                  <Td>{tagOf(item.condition)}</Td>
                  <Td>
                    {item.locked ? (
                      <span className="text-xs text-fg-secondary">{t('An open request answers for it: read only.')}</span>
                    ) : done ? (
                      r.condition ? tagOf(r.condition) : '—'
                    ) : (
                      <div className="flex flex-col gap-1.5">
                        <Select
                          size="sm"
                          wrapperClassName="w-44"
                          aria-label={t('Condition of {item}', { item: item.label })}
                          value={r.condition ?? ''}
                          onChange={(e) => setField(item.key, 'condition', e.target.value || null)}
                        >
                          <option value="" disabled hidden />
                          {CODES[item.kind].map((code) => (
                            <option key={code} value={code}>
                              {conditionName(code)}
                            </option>
                          ))}
                        </Select>
                        {needsCause(item) && (
                          <Select
                            size="sm"
                            wrapperClassName="w-44"
                            aria-label={t('Cause for {item}', { item: item.label })}
                            value={r.cause}
                            invalid={!r.cause}
                            onChange={(e) => setField(item.key, 'cause', e.target.value)}
                            options={[
                              { value: '', label: t('Cause…'), disabled: true },
                              { value: 'STUDENT_DAMAGE', label: t('Damaged by a student') },
                              { value: 'WEAR', label: t('Wear by age') },
                            ]}
                          />
                        )}
                      </div>
                    )}
                  </Td>
                  <Td>
                    {done || item.locked ? (
                      <span className="text-sm text-fg">{r.note || '—'}</span>
                    ) : (
                      <Input
                        size="sm"
                        aria-label={t('Note for {item}', { item: item.label })}
                        value={r.note}
                        maxLength={500}
                        onChange={(e) => setField(item.key, 'note', e.target.value)}
                        placeholder="What do you see?"
                      />
                    )}
                  </Td>
                </Tr>
              )
            })}
          </TBody>
        </Table>

        <div className="flex flex-wrap items-center justify-between gap-3 border-t border-line pt-4">
          <div className="text-xs text-fg-secondary">
            {sent ? (
              <span className="font-medium text-fg">{t('This run was sent: read the Rooms, print a Room’s report or export the run.')}</span>
            ) : !mine ? (
              <span className="font-medium text-warning-fg">
                {assignee
                  ? t('This run is assigned to {name}. You can only view or export it.', { name: assignee })
                  : t('This run has not been assigned to any staff member yet.')}
              </span>
            ) : (
              saveHint && <span className="font-medium text-warning-fg">{saveHint}</span>
            )}
          </div>
          {!done && (
            <Button
              variant="primary"
              icon={Save}
              onClick={() => {
                setTouched({ electricity: true, water: true })
                if (canSave) save.run()
              }}
              disabled={!canSave || save.pending}
            >
              {metersMissing ? t('Save (meters still needed)') : t('Save room')}
            </Button>
          )}
        </div>
      </section>
    </div>
  )
}

export default function InspectionRoomPage() {
  const { runId, roomCode } = useParams()
  const scope = useScopeQuery()
  const runsQuery = useQuery(['inspections', 'runs', scope], ({ signal }) => api.inspections.runs(scope, { signal }))
  const roomsQuery = useQuery(['inspections', 'rooms', runId, 'all'], ({ signal }) =>
    api.inspections.rooms(runId, { page: 1, pageSize: 100 }, { signal }),
    { enabled: Boolean(runId) },
  )

  if ((runsQuery.loading && !runsQuery.data) || (roomsQuery.loading && !roomsQuery.data)) {
    return <LoadingState className="min-h-80" />
  }
  if (runsQuery.error && !runsQuery.data) return <ErrorState error={runsQuery.error} onRetry={runsQuery.reload} />
  if (roomsQuery.error && !roomsQuery.data) return <ErrorState error={roomsQuery.error} onRetry={roomsQuery.reload} />

  const run = (runsQuery.data?.items ?? []).find((r) => String(r.id) === String(runId))
  const rooms = roomsQuery.data?.items ?? []
  const room = rooms.find((r) => String(r.room) === String(roomCode))
  if (!run || !room) {
    return <ErrorState error={{ message: t('Room or inspection run not found.') }} onRetry={roomsQuery.reload} />
  }

  const nextTodoRoom = rooms.find(
    (r) => r.room !== room.room && (r.status === 'To do' || r.status === 'In progress'),
  )

  return <RoomInspectionForm key={`${run.id}-${room.room}-${room.status}`} run={run} room={room} nextTodoRoom={nextTodoRoom} />
}
