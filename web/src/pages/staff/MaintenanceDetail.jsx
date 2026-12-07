import { useEffect, useState } from 'react'
import { useParams } from 'react-router'
import { Ban, Check, CheckCheck, Clock, MessageSquare, PackageCheck, PackageSearch, SearchX, Send, Truck, UserCheck } from 'lucide-react'
import { api } from '@/api/endpoints'
import { useMutation, useQuery } from '@/api/hooks'
import { useToast } from '@/app/toast'
import { useSession } from '@/app/session'
import { PageHeader } from '@/components/layout/BackOfficeLayout'
import { Button } from '@/components/ui/Button'
import { Checkbox, Radio } from '@/components/ui/Choice'
import { Alert, Avatar, Breadcrumb, Card } from '@/components/ui/Display'
import { InfoTip } from '@/components/ui/Tooltip'
import { DatePicker, TimeRangePicker } from '@/components/ui/date-time'
import { Field, Select, Textarea } from '@/components/ui/Field'
import { Modal } from '@/components/ui/Overlay'
import { EmptyBlock, ErrorState, LoadingState } from '@/components/ui/States'
import { SlaBadge, StatusTag, Tag } from '@/components/ui/Tag'
import { cx } from '@/lib/cx'
import { campusToday, formatDateTime, formatTime } from '@/lib/format'
import { conditionLabel, conditionName, conditionTone, typeName } from '@/lib/furniture'
import { useRoleBase } from '@/lib/useRoleBase'
import { DeliverModal, SupplyTag } from '@/pages/manager/MaintenanceSupply'
import { actionsFor } from './maintenanceActions'
import { t, tr } from '@/i18n'

// SCR-MNT-11 Maintenance Detail (Figma 42:2739). Shared with the Manager portal. Spec 2026-12-07 §3.
// GET /maintenance-requests/:id (back-office view) → { id, title, status, statusCode, room, bed, category, location,
//   reportedAt, reporter: { name, role }, urgency, priority, staffMayEnter, description, photos: [{ url, name }],
//   assignee: { id, name } | null, visitWindow, events: [{ who, role, at, text, message, internal }], slaDueAt,
//   target: { kind ITEM | FIXTURE, id, label, labelVi, condition }, kind REPAIR | MISSING, cause, confirmBy,
//   supplyStatus REQUESTED | DELIVERED | RECEIVED | null, cancelReason, staff: [{ id, name, skills }], visitHours }
// PATCH /maintenance-requests/:id { priority, visitWindow } · POST …/updates { message, internal }
// POST …/submit · …/take · …/assign { staffId } · …/done { cause, note } · …/close · …/cancel { reason }
// POST …/supply/request { reason } · …/supply/receive (Managers deliver: DeliverModal)

const CAUSES = [
  { value: 'STUDENT_DAMAGE', label: 'Damaged by a student' },
  { value: 'WEAR', label: 'Wear by age' },
]
const OPEN = ['SUBMITTED', 'IN_PROGRESS']

// One step of the request history, joined to the next by a rail; internal notes are tinted.
function Event({ event, last }) {
  return (
    <li className="relative flex items-start gap-3 pb-4 last:pb-0">
      {!last && <span aria-hidden="true" className="absolute top-10 bottom-1 left-4 w-px bg-line" />}
      <Avatar name={event.who} />
      <div className={cx('flex min-w-0 flex-1 flex-col gap-1', event.internal && 'rounded-md bg-warning-bg px-3 py-2')}>
        <p className="flex flex-wrap items-center gap-x-2 gap-y-1 text-base">
          <span className="font-medium text-fg">{tr(event.text)}</span>
          {event.internal && <Tag dot={false}>Internal note</Tag>}
        </p>
        {event.message && <p className="text-base whitespace-pre-line text-fg">{event.message}</p>}
        <p className="text-sm text-fg-tertiary">
          {[event.who, event.role ? tr(event.role) : null, formatDateTime(event.at)].filter(Boolean).join(' · ')}
        </p>
      </div>
    </li>
  )
}

// A label over its value; every fact of the request card uses it, so the row lines up.
function Fact({ label, tip, children }) {
  return (
    <div className="flex min-w-0 flex-col gap-1">
      <dt className="flex items-center gap-1 text-sm whitespace-nowrap text-fg-tertiary">
        {t(label)}
        {tip && <InfoTip label={tip} />}
      </dt>
      <dd className="flex min-h-8 items-center text-base font-medium text-fg">{children}</dd>
    </div>
  )
}

/** A reason or a note asked before an action: cancel (reason), ask for a replacement (reason), done (cause + note). */
function AskModal({ ask, pending, onClose, onSubmit }) {
  const [text, setText] = useState('')
  const [cause, setCause] = useState('')
  const done = ask.action === 'done'
  const ready = done ? Boolean(cause) : Boolean(text.trim())
  return (
    <Modal
      open
      onClose={onClose}
      title={ask.title}
      description={ask.description}
      footer={
        <>
          <Button onClick={onClose}>Back</Button>
          <Button variant={ask.action === 'cancel' ? 'danger' : 'primary'} disabled={pending || !ready} onClick={() => onSubmit({ text: text.trim(), cause })}>
            {pending ? t('Saving…') : t(ask.button)}
          </Button>
        </>
      }
    >
      <div className="flex flex-col gap-4">
        {done && (
          <fieldset className="flex flex-col gap-2">
            <legend className="mb-1 text-base font-medium text-fg">{t('What caused it?')}</legend>
            {CAUSES.map((c) => (
              <Radio key={c.value} name="cause" label={c.label} checked={cause === c.value} onChange={() => setCause(c.value)} />
            ))}
            <p className="text-sm text-fg-tertiary">{t('Damage by a student is charged to who lived with it since its last record.')}</p>
          </fieldset>
        )}
        <Field label={done ? 'Note' : ask.label} required={!done}>
          {(id) => <Textarea id={id} rows={3} maxLength={done ? 500 : 300} value={text} onChange={(e) => setText(e.target.value)} />}
        </Field>
      </div>
    </Modal>
  )
}

const ASKS = {
  cancel: { title: 'Cancel this request?', description: 'The thing goes back to the condition it had before the request.', label: 'Why is it cancelled?', button: 'Cancel request' },
  requestSupply: { title: 'Ask for a replacement', description: 'Managers bring an item of the same type to the Block lobby.', label: 'Why is a replacement needed?', button: 'Ask for a replacement' },
  done: { title: 'Mark the request done', description: 'The thing becomes usable again. The student confirms when the request came from their Room.', button: 'Mark done' },
}

function RequestDetail({ r, staff, priorities }) {
  const base = useRoleBase()
  const { notify, notifyError } = useToast()
  const [priority, setPriority] = useState(r.priority)
  const [assigneeId, setAssigneeId] = useState(r.assignee?.id ?? '')
  const [visit, setVisit] = useState(r.visitWindow ?? '')
  const [message, setMessage] = useState('')
  const [internal, setInternal] = useState(false)
  const [ask, setAsk] = useState(null)
  const [delivering, setDelivering] = useState(false)
  useEffect(() => {
    setPriority(r.priority)
    setAssigneeId(r.assignee?.id ?? '')
    setVisit(r.visitWindow ?? '')
  }, [r])

  const studentRequest = r.reporter?.role === 'Student'
  const open = OPEN.includes(r.statusCode)
  const options = { invalidates: ['maintenance', 'dashboard', 'maintenance-supply', 'maintenance-awaiting'] }

  // The person in charge does the work; Staff take a Created request, Managers assign anyone of the Block.
  const { user } = useSession()
  const role = String(user?.role ?? '').toUpperCase()
  const isStaff = role === 'STAFF'
  const mine = r.assignee && String(r.assignee.id) === String(user?.id)
  const someoneElse = isStaff && r.assignee && !mine
  // drafts are shown only to who wrote them
  const actions = actionsFor({ status: r.statusCode, role, isAssignee: mine, isCreator: r.statusCode === 'DRAFT', supplyStatus: r.supplyStatus, targetKind: r.target?.kind, kind: r.kind })
  const can = (a) => actions.includes(a)
  // The student hears of a new visit, not of the priority alone.
  const tells = studentRequest && visit.trim() !== (r.visitWindow ?? '')
  const save = useMutation(() => api.maintenance.update(r.id, { priority, visitWindow: visit.trim() || null }), {
    ...options,
    onSuccess: () => notify({ title: tells ? 'Saved and student notified' : 'Saved', message: tells ? t('{name} was notified.', { name: r.reporter.name }) : t('{id} was updated.', { id: r.id }) }),
    onError: (e) => notifyError(e, 'Could not save'),
  })
  const act = useMutation(
    (action, body) =>
      ({
        submit: () => api.maintenance.submit(r.id),
        take: () => api.maintenance.take(r.id),
        assign: () => api.maintenance.assign(r.id, { staffId: Number(assigneeId) }),
        done: () => api.maintenance.done(r.id, { cause: body.cause, note: body.text || undefined }),
        cancel: () => api.maintenance.cancel(r.id, { reason: body.text }),
        requestSupply: () => api.maintenance.requestSupply(r.id, { reason: body.text }),
        receive: () => api.maintenance.receive(r.id),
        close: () => api.maintenance.close(r.id),
      })[action](),
    {
      ...options,
      onSuccess: (_, action) => {
        setAsk(null)
        const titles = {
          submit: 'Request created',
          take: t('You are now in charge of {id}', { id: r.id }),
          assign: 'Assigned',
          done: 'Marked done',
          cancel: 'Request cancelled',
          requestSupply: 'Replacement requested',
          receive: 'Replacement received',
          close: 'Request completed',
        }
        notify({ title: titles[action], message: studentRequest && action !== 'requestSupply' ? t('{name} was notified.', { name: r.reporter.name }) : undefined })
      },
      onError: (e) => notifyError(e, 'Could not update the request'),
    },
  )
  const post = useMutation(() => api.maintenance.addUpdate(r.id, { message: message.trim(), internal }), {
    ...options,
    onSuccess: () => {
      setMessage('')
      notify({ title: internal ? 'Internal note added' : 'Update posted', message: internal ? 'Only staff and managers can see it.' : t('{name} was notified.', { name: r.reporter?.name ?? t('The reporter') }) })
    },
    onError: (e) => notifyError(e, 'Could not post the update'),
  })
  const busy = save.pending || act.pending
  // Where the problem is, always naming the room: "Room A-801 · Bed A", or "Balcony · Room A-801".
  const place = r.bed ? t('{room} · Bed {bed}', { room: r.room, bed: r.bed }) : r.room
  const where = !r.location || r.location === 'Room' ? t('Room {code}', { code: place }) : `${tr(r.location)} · ${t('Room {code}', { code: place })}`

  return (
    <>
      <PageHeader
        breadcrumb={<Breadcrumb items={[{ label: 'Maintenance', to: `${base}/maintenance` }, { label: r.id }]} />}
        title={
          <span className="block max-w-[34vw] truncate" title={r.target ? typeName(r.target) : tr(r.title)}>
            {r.target ? typeName(r.target) : tr(r.title)}
          </span>
        }
        badge={
          <span className="mr-6 flex shrink-0 items-center gap-2">
            <StatusTag status={r.status} />
            <SupplyTag status={r.supplyStatus} />
          </span>
        }
        description={
          <span className="flex flex-wrap items-center gap-x-2 gap-y-1 whitespace-nowrap">
            {[r.reporter?.name, r.reporter?.role ? tr(r.reporter.role) : null, formatDateTime(r.reportedAt)].filter(Boolean).join(' · ')}
            {r.urgency === 'Urgent' && <StatusTag status={r.urgency} tone="error" />}
          </span>
        }
        actions={
          <>
            {can('cancel') && (
              <Button icon={Ban} onClick={() => setAsk('cancel')} disabled={busy}>
                Cancel
              </Button>
            )}
            {can('requestSupply') && (
              <Button icon={PackageSearch} onClick={() => setAsk('requestSupply')} disabled={busy}>
                Ask for a replacement
              </Button>
            )}
            {can('deliver') && (
              <Button icon={Truck} onClick={() => setDelivering(true)} disabled={busy}>
                Deliver a replacement
              </Button>
            )}
            {can('receive') && (
              <Button variant="primary" icon={PackageCheck} onClick={() => act.run('receive')} disabled={busy}>
                Received
              </Button>
            )}
            {can('submit') && (
              <Button variant="primary" icon={Send} onClick={() => act.run('submit')} disabled={busy}>
                Create request
              </Button>
            )}
            {can('take') && (
              <Button variant="primary" icon={UserCheck} onClick={() => act.run('take')} disabled={busy}>
                Take this request
              </Button>
            )}
            {can('done') && (
              <Button variant="primary" icon={Check} onClick={() => setAsk('done')} disabled={busy}>
                Mark done
              </Button>
            )}
            {can('close') && (
              <Button variant="primary" icon={CheckCheck} onClick={() => act.run('close')} disabled={busy}>
                Close without confirmation
              </Button>
            )}
          </>
        }
      />

      {someoneElse && open && (
        <Alert type="warning" title={t('{name} is in charge of this request', { name: r.assignee.name })} className="shrink-0">
          {t('Only the person in charge changes its status. If they are away or off duty, ask a Manager to move it to someone else.')}
        </Alert>
      )}
      {isStaff && mine && r.statusCode === 'IN_PROGRESS' && (
        <Alert type="info" title="You are in charge of this request" className="shrink-0">
          {r.supplyStatus === 'REQUESTED'
            ? t('A replacement was asked for. Managers deliver it to the Block lobby; then mark it received.')
            : r.supplyStatus === 'DELIVERED'
              ? t('The replacement waits in the Block lobby. Mark it received once it is in the Room.')
              : t('Fix it, keep the student updated and mark it done with its cause.')}
        </Alert>
      )}
      {r.statusCode === 'AWAITING_CONFIRMATION' && (
        <Alert title={t('Waiting for {name} to confirm the fix', { name: r.confirmBy ?? t('the student') })} className="shrink-0">
          {t('A Manager may close it when the student does not confirm in time.')}
        </Alert>
      )}
      {r.statusCode === 'COMPLETED' && (
        <Alert type="success" title="Completed" className="shrink-0">
          {r.cause ? t('Cause: {cause}.', { cause: t(CAUSES.find((c) => c.value === r.cause)?.label ?? r.cause) }) : t('The request is finished.')}
        </Alert>
      )}
      {r.statusCode === 'CANCELLED' && (
        <Alert type="warning" title="Cancelled" className="shrink-0">
          {r.cancelReason ? tr(r.cancelReason) : t('The request was cancelled.')}
        </Alert>
      )}

      {/* Two columns: the request and its conversation | what the desk decides. */}
      <div className="grid flex-1 grid-cols-1 items-start gap-4 pb-4 xl:grid-cols-[minmax(0,1fr)_360px]">
        <div className="flex min-w-0 flex-col gap-4">
          {/* What was reported */}
          <Card className="flex shrink-0 flex-col gap-4">
            {r.description && <p className="rounded-md bg-subtle px-4 py-3 text-base whitespace-pre-line text-fg">{tr(r.description)}</p>}
            {r.photos?.length > 0 && (
              <ul className="flex flex-wrap gap-2" aria-label={t('Photos')}>
                {r.photos.map((p) => (
                  <li key={p.url}>
                    <a href={p.url} target="_blank" rel="noreferrer" className="block size-16 overflow-hidden rounded-md border border-line bg-subtle">
                      <img src={p.url} alt={p.name ?? t('Photo')} className="size-full object-cover" />
                    </a>
                  </li>
                ))}
              </ul>
            )}
            <dl className="grid grid-cols-2 gap-x-10 gap-y-4 lg:grid-cols-[auto_auto_auto_minmax(240px,1fr)]">
              <Fact label="Where">{where}</Fact>
              <Fact label="Kind">{conditionName(r.kind === 'MISSING' ? 'MISSING' : 'NEEDS_REPAIR')}</Fact>
              <Fact label="Entry when absent">{t(r.staffMayEnter === false ? 'Not allowed' : 'Allowed')}</Fact>
              <Fact label={r.target?.kind === 'FIXTURE' ? 'Room fixture' : 'Furniture item'} tip="One request names one thing. While it is open, the thing cannot be changed elsewhere.">
                {r.target ? (
                  <span className="flex min-w-0 items-center gap-2">
                    <span className="truncate">{typeName(r.target)}</span>
                    <Tag tone={conditionTone[conditionLabel(r.target.condition)] ?? 'neutral'}>
                      {conditionName(r.target.condition)}
                    </Tag>
                  </span>
                ) : (
                  '—'
                )}
              </Fact>
            </dl>
          </Card>

          {/* The conversation: generous height for history + full-width composer at the bottom */}
          <Card className="flex flex-col gap-3.5">
            <h2 className="flex shrink-0 items-center gap-2 text-h3 font-semibold text-fg">
              <MessageSquare size={18} aria-hidden="true" className="text-fg-secondary" />
              {t('Updates')}
              <span className="text-sm font-normal text-fg-tertiary">{(r.events ?? []).length}</span>
            </h2>
            <ol className="-mr-2 flex max-h-80 min-h-44 flex-col overflow-y-auto pr-2">
              {(r.events ?? []).map((e, i, all) => (
                <Event key={`${i}-${e.at}`} event={e} last={i === all.length - 1} />
              ))}
            </ol>
            <div className="flex shrink-0 flex-col gap-2.5 border-t border-line pt-3">
              <Textarea
                aria-label={t('Update')}
                rows={3}
                value={message}
                onChange={(e) => setMessage(e.target.value)}
                placeholder={internal || !studentRequest ? 'Write an internal note for staff…' : 'Write an update for the student…'}
                className="w-full"
              />
              <div className="flex flex-wrap items-center justify-between gap-3">
                <Checkbox label="Internal note (hidden from the student)" checked={internal} onChange={(e) => setInternal(e.target.checked)} />
                <Button variant="primary" onClick={() => post.run()} disabled={!message.trim() || post.pending}>
                  Post update
                </Button>
              </div>
            </div>
          </Card>
        </div>

        {/* What the desk decides */}
        <Card className="flex flex-col gap-3.5 self-start">
          <h2 className="text-h3 font-semibold text-fg">{t('Handling')}</h2>
          {r.slaDueAt && open && (
            <div className="flex items-center justify-between gap-3 rounded-md bg-subtle px-3 py-2 text-sm text-fg-secondary">
              <span className="flex min-w-0 items-center gap-2">
                <Clock size={16} aria-hidden="true" className="shrink-0" />
                {t('Due {date}', { date: formatDateTime(r.slaDueAt) })}
              </span>
              <SlaBadge dueAt={r.slaDueAt} />
            </div>
          )}
          {can('assign') ? (
            <div className="flex items-end gap-2">
              <Field label="Assignee" className="min-w-0 flex-1">
                {(id) => (
                  <Select
                    id={id}
                    value={assigneeId}
                    onChange={(e) => setAssigneeId(e.target.value)}
                    options={[{ value: '', label: 'Choose…', disabled: true }, ...staff.map((m) => ({ value: m.id, label: m.skills?.length ? `${m.name} · ${tr(m.skills[0])}` : m.name }))]}
                  />
                )}
              </Field>
              <Button icon={UserCheck} onClick={() => act.run('assign')} disabled={busy || !assigneeId || String(assigneeId) === String(r.assignee?.id ?? '')}>
                Assign
              </Button>
            </div>
          ) : (
            <div className="flex flex-col gap-1.5">
              <span className="text-sm font-medium text-fg">{t('Assignee')}</span>
              <span className={cx('flex min-h-10 items-center rounded-md border border-line bg-subtle px-3 py-2 text-base', r.assignee ? 'font-medium text-fg' : 'text-fg-tertiary')}>
                {r.assignee ? (mine ? t('{name} (you)', { name: r.assignee.name }) : r.assignee.name) : t('Unassigned')}
              </span>
            </div>
          )}
          <Field label="Priority" helper={studentRequest && r.urgency ? t('The student marked it {urgency}.', { urgency: tr(r.urgency) }) : undefined}>
            {(id) => <Select id={id} value={priority ?? ''} onChange={(e) => setPriority(e.target.value)} options={priorities} disabled={!open} />}
          </Field>
          <VisitWindowField value={visit} onChange={setVisit} hours={r.visitHours} />
          <Button variant="primary" icon={Check} block onClick={() => save.run()} disabled={busy || !open}>
            {tells ? 'Save and notify student' : 'Save'}
          </Button>
        </Card>
      </div>
      {ask && <AskModal ask={{ action: ask, ...ASKS[ask] }} pending={act.pending} onClose={() => setAsk(null)} onSubmit={(body) => act.run(ask, body)} />}
      {delivering && <DeliverModal request={{ id: r.id }} onClose={() => setDelivering(false)} />}
    </>
  )
}


// The visit window stays the text "dd/mm/yyyy hh:mm – hh:mm" the API stores; it is picked as a day and two whole
// hours. A window written another way is kept until a new day is chosen.
const WINDOW = /^(\d{2})\/(\d{2})\/(\d{4}) (\d{2}:\d{2}) – (\d{2}:\d{2})$/
// A new window starts from now on and stays inside the Block's desk hours (hours: { from, until } "HH:mm", or null:
// the whole day); the API refuses anything else.
function VisitWindowField({ value, onChange, hours }) {
  const m = WINDOW.exec(value ?? '')
  const day = m ? `${m[3]}-${m[2]}-${m[1]}` : ''
  const [from, to] = m ? [m[4], m[5]] : ['', '']
  const opens = hours?.from ?? '00:00'
  const closes = hours?.until ?? '23:00'
  const today = campusToday()
  const now = formatTime(new Date()) // "HH:mm" on the campus clock
  // A start must still be ahead: today's hours already begun are greyed out.
  const past = (d, s) => d === today && s <= now
  const firstStart = (d) => {
    const [h, mm] = opens.split(':').map(Number)
    for (let x = h; x < 24; x++) {
      const s = `${String(x).padStart(2, '0')}:${String(x === h ? mm : 0).padStart(2, '0')}`
      if (s >= opens && s < closes && !past(d, s)) return s
    }
    return ''
  }
  const write = (d, a, b) => {
    if (!d) return onChange('')
    const [y, mo, dd] = d.split('-')
    const start = a && !past(d, a) ? a : firstStart(d)
    if (!start) return onChange('')
    const twoLater = `${String(Math.min(23, Number(start.slice(0, 2)) + 2)).padStart(2, '0')}:${start.slice(3)}`
    const end = b && b > start && b <= closes ? b : twoLater <= closes ? twoLater : closes
    onChange(`${dd}/${mo}/${y} ${start} – ${end}`)
  }
  // Today is offered only while a start is still possible before the desk closes.
  const min = firstStart(today) ? today : nextDay(today)
  const outside = m && (from < opens || to > closes)
  return (
    <Field
      label="Visit window"
      error={outside ? t("Outside the Block's hours") : undefined}
      helper={value && !m ? t('Written as: {value}', { value }) : hours ? t("Visits are planned within the Block's hours, {from} – {until}, from now on.", { from: opens, until: closes }) : undefined}
    >
      {(id) => (
        <div className="flex flex-col gap-2">
          <DatePicker id={id} clearable value={day} minDate={min} onChange={(d) => write(d, from, to)} />
          <TimeRangePicker
            value={{ start: from, end: to }}
            disabled={!day}
            minTime={opens}
            maxTime={closes}
            disabledTimes={(s) => past(day, s)}
            onChange={({ start, end }) => write(day, start, end)}
          />
        </div>
      )}
    </Field>
  )
}

function nextDay(isoDay) {
  const d = new Date(`${isoDay}T00:00:00Z`)
  d.setUTCDate(d.getUTCDate() + 1)
  return d.toISOString().slice(0, 10)
}

export default function MaintenanceDetail() {
  const { id } = useParams()
  const base = useRoleBase()
  const query = useQuery(['maintenance', id], ({ signal }) => api.maintenance.get(id, { signal }))
  const options = useQuery(['maintenance-options', 'staff'], ({ signal }) => api.maintenance.options({ for: 'staff' }, { signal }))

  if (query.data) return <RequestDetail r={query.data} staff={query.data.staff ?? options.data?.staff ?? []} priorities={options.data?.priorities ?? [query.data.priority].filter(Boolean)} />
  return (
    <>
      <PageHeader breadcrumb={<Breadcrumb items={[{ label: 'Maintenance', to: `${base}/maintenance` }, { label: id }]} />} title={id} />
      {query.loading ? (
        <LoadingState />
      ) : query.error?.status === 404 ? (
        <EmptyBlock icon={SearchX} title={t('{id} was not found', { id })} action={<Button to={`${base}/maintenance`}>Back to queue</Button>}>
          The request may belong to another block.
        </EmptyBlock>
      ) : (
        <ErrorState error={query.error} onRetry={query.reload} />
      )}
    </>
  )
}
