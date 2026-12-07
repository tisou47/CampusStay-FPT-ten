import { useEffect, useRef, useState } from 'react'
import { PHOTO_ACCEPT, PHOTO_MAX_MB, photoProblem } from '@/lib/uploads'
import { useNavigate } from 'react-router'
import { Check, KeyRound, Upload, X } from 'lucide-react'
import { api } from '@/api/endpoints'
import { useMutation, useQuery } from '@/api/hooks'
import { useToast } from '@/app/toast'
import { allowLeave, useUnsavedChanges } from '@/app/unsaved'
import { Button } from '@/components/ui/Button'
import { Checkbox, Radio } from '@/components/ui/Choice'
import { Alert, Card, StepIndicator } from '@/components/ui/Display'
import { EmptyBlock } from '@/components/ui/States'
import { Field, Select, StaticField, Textarea } from '@/components/ui/Field'
import { StudentPage } from './shared'
import { useMyAllocation } from './swap'
import { t, tr } from '@/i18n'
import { formatNumber } from '@/lib/format'
import { conditionName, typeName } from '@/lib/furniture'

// SCR-MNT-02 New Maintenance Request (Figma 41:1719; spec 2026-12-07 §3: one request names one thing of my Room)
// GET /maintenance-requests/options → { things: [{ kind ITEM | FIXTURE, id, label, labelVi, condition, openRequest }] }
// POST /maintenance-requests (multipart) targetKind, targetId, kind REPAIR | MISSING, description, urgency,
//   staffMayEnter, photos[] → { id, status }
const MAX_DESCRIPTION = 2000
const MAX_PHOTOS = 5
const nextSteps = ['Created', 'In progress', 'Awaiting confirmation', 'You confirm the fix']

export default function NewMaintenanceRequest() {
  const navigate = useNavigate()
  const { notify } = useToast()
  const fileInput = useRef(null)
  const options = useQuery(['maintenance-options'], ({ signal }) => api.maintenance.options({ for: 'student' }, { signal }))
  const allocation = useMyAllocation()
  const a = allocation.data?.allocation
  const [form, setForm] = useState({ thing: '', kind: 'REPAIR', description: '', urgency: 'Normal', entry: true })
  const [photos, setPhotos] = useState([]) // { file, url }
  const [touched, setTouched] = useState(false)
  // Anything typed or a photo added asks before leaving the page or switching the language.
  useUnsavedChanges(Boolean(form.thing || form.description.trim() || photos.length))
  const set = (key) => (e) => setForm((f) => ({ ...f, [key]: e.target.value }))
  const things = options.data?.things ?? []
  // one select over both kinds ("ITEM-12", "FIXTURE-3"); a fixture is never Missing
  const thing = things.find((x) => `${x.kind}-${x.id}` === form.thing)
  const kind = thing?.kind === 'ITEM' ? form.kind : 'REPAIR'
  const descriptionError = touched && !form.description.trim() ? t('Describe the problem.') : undefined
  // The list could not load: say so on the field instead of leaving an empty dropdown.
  const thingError = options.error ? t('Could not load this data') : touched && !thing ? t('Choose what needs repair.') : undefined
  const thingOptions = (k) =>
    things
      .filter((x) => x.kind === k)
      .map((x) => (
        <option key={x.id} value={`${x.kind}-${x.id}`} disabled={Boolean(x.openRequest)}>
          {`${typeName(x)} · ${conditionName(x.condition)}${x.openRequest ? ` · ${t('{id} is open', { id: x.openRequest })}` : ''}`}
        </option>
      ))

  const shown = useRef(photos)
  shown.current = photos
  useEffect(() => () => shown.current.forEach((p) => URL.revokeObjectURL(p.url)), [])

  const addPhotos = (e) => {
    const picked = Array.from(e.target.files ?? [])
    const refused = picked.filter((file) => photoProblem(file))
    if (refused.length) notify({ type: 'warning', title: 'Some photos were not added', message: refused.map((file) => photoProblem(file) === 'size' ? t('{name} is larger than {n} MB. Take a smaller photo.', { name: file.name, n: PHOTO_MAX_MB }) : t('{name} is not a JPEG or PNG photo.', { name: file.name })).join(' ') })
    const files = picked.filter((file) => !photoProblem(file))
    setPhotos((list) => [...list, ...files.map((file) => ({ file, url: URL.createObjectURL(file) }))].slice(0, MAX_PHOTOS))
    e.target.value = ''
  }

  const submit = useMutation(
    () => {
      const data = new FormData()
      data.set('targetKind', thing.kind)
      data.set('targetId', thing.id)
      data.set('kind', kind)
      data.set('description', form.description.trim())
      data.set('urgency', form.urgency)
      data.set('staffMayEnter', String(form.entry))
      photos.forEach((p) => data.append('photos', p.file))
      return api.maintenance.create(data)
    },
    {
      invalidates: ['requests', 'home'],
      onSuccess: (result) => {
        notify({ title: 'Request submitted', message: t('{id} was sent to the maintenance staff.', { id: result?.id ?? t('Your request') }) })
        allowLeave()
        navigate('/student/requests')
      },
      onError: () => {},
    },
  )

  const onSubmit = () => {
    setTouched(true)
    if (!thing || !form.description.trim()) return
    submit.run()
  }

  // A student who has not moved in yet cannot report a problem (the API refuses it): say so before the form (QA B29).
  if (a && !a.residentSince) {
    return (
      <StudentPage breadcrumb={[{ label: 'Requests', to: '/student/requests' }, { label: 'New maintenance request' }]} title="New maintenance request">
        <Card padding="lg">
          <EmptyBlock icon={KeyRound} title="You can report a problem once you have checked in to your Room." action={<Button to="/student/room">View My room</Button>}>
            Maintenance requests are for the room you live in.
          </EmptyBlock>
        </Card>
      </StudentPage>
    )
  }

  return (
    <StudentPage breadcrumb={[{ label: 'Requests', to: '/student/requests' }, { label: 'New maintenance request' }]} title="New maintenance request">
      <div className="flex flex-col gap-3 lg:min-h-0 lg:flex-1 lg:flex-row lg:items-stretch lg:gap-6">
        <Card padding="lg" className="flex min-h-0 min-w-0 flex-1 flex-col gap-4">
          <div className="flex flex-col gap-4">
            {submit.error && (
              <Alert type="error" title="Could not submit the request">
                {submit.error.message}
              </Alert>
            )}
            {!a && allocation.data && (
              <Alert type="warning" title="You have no room this term">
                Maintenance requests are for the room you live in.
              </Alert>
            )}
            <Field label="Location" helper="Filled in from your allocation.">
              <StaticField size="lg" className="text-fg-disabled">
                {a ? [t('{room} · Bed {bed}', { room: a.room, bed: a.bed }), a.blockLabel ? tr(a.blockLabel) : t('Block {code}', { code: a.block }), a.floor != null && t('Floor {n}', { n: a.floor })].filter(Boolean).join(' · ') : '—'}
              </StaticField>
            </Field>
            <Field label="What needs repair" required error={thingError} helper="A request names one thing. Something with an open request cannot be reported again.">
              {(id) => (
                <Select id={id} size="lg" value={form.thing} onChange={set('thing')} invalid={Boolean(thingError)}>
                  <option value="" disabled>
                    {t('Choose…')}
                  </option>
                  <optgroup label={t('Furniture')}>{thingOptions('ITEM')}</optgroup>
                  <optgroup label={t('Room fixtures')}>{thingOptions('FIXTURE')}</optgroup>
                </Select>
              )}
            </Field>
            {thing?.kind === 'ITEM' && (
              <fieldset className="flex flex-col gap-2">
                <legend className="mb-2 text-base font-medium text-fg">{t('What is wrong?')}</legend>
                <div className="flex flex-col gap-3 lg:flex-row lg:items-start lg:gap-6">
                  <Radio name="kind" label="Needs repair" checked={form.kind === 'REPAIR'} onChange={() => setForm((f) => ({ ...f, kind: 'REPAIR' }))} />
                  <Radio name="kind" label={conditionName('MISSING')} checked={form.kind === 'MISSING'} onChange={() => setForm((f) => ({ ...f, kind: 'MISSING' }))} />
                </div>
              </fieldset>
            )}
            <Field label="Description" required error={descriptionError} helper={t('{n} / {max} characters', { n: formatNumber(form.description.length), max: formatNumber(MAX_DESCRIPTION) })}>
              {(id) => <Textarea id={id} size="lg" rows={3} value={form.description} onChange={set('description')} invalid={Boolean(descriptionError)} maxLength={MAX_DESCRIPTION} />}
            </Field>

            <fieldset className="flex flex-col gap-2">
              <legend className="mb-2 text-base font-medium text-fg">{t('How urgent is it?')}</legend>
              <div className="flex flex-col gap-3 lg:flex-row lg:items-start lg:gap-6">
                <Radio name="urgency" label="Normal" checked={form.urgency === 'Normal'} onChange={() => setForm((f) => ({ ...f, urgency: 'Normal' }))} />
                <Radio name="urgency" label="Urgent: water leak, no power, safety risk" checked={form.urgency === 'Urgent'} onChange={() => setForm((f) => ({ ...f, urgency: 'Urgent' }))} />
              </div>
              <p className="text-sm text-fg-tertiary">{t('Staff set the final priority.')}</p>
            </fieldset>

            <div className="flex flex-col gap-2">
              <p className="text-base font-medium text-fg">{t('Photos (optional, up to {n})', { n: MAX_PHOTOS })}</p>
              <div className="flex items-start gap-3">
                {photos.map((p) => (
                  // The remove mark is always shown (a phone has no hover), in the corner so the photo stays visible.
                  <button
                    key={p.url}
                    type="button"
                    title={t('Remove {name}', { name: p.file.name })}
                    aria-label={t('Remove {name}', { name: p.file.name })}
                    onClick={() => {
                      URL.revokeObjectURL(p.url)
                      setPhotos((list) => list.filter((x) => x !== p))
                    }}
                    className="group relative size-20 overflow-hidden rounded-md border border-line bg-subtle"
                  >
                    <img src={p.url} alt="" className="size-full object-cover" />
                    <span className="absolute top-1 right-1 flex size-6 items-center justify-center rounded-full bg-fg/70 text-fg-on-brand transition-colors group-hover:bg-error">
                      <X size={14} aria-hidden="true" />
                    </span>
                  </button>
                ))}
                {photos.length < MAX_PHOTOS && (
                  <button
                    type="button"
                    onClick={() => fileInput.current?.click()}
                    className="flex size-20 flex-col items-center justify-center gap-1 rounded-md border border-dashed border-line-strong text-fg-secondary hover:border-primary hover:text-fg-brand"
                  >
                    <Upload size={20} aria-hidden="true" />
                    <span className="text-sm">{t('Add photo')}</span>
                  </button>
                )}
                <input ref={fileInput} type="file" accept={PHOTO_ACCEPT} multiple hidden onChange={addPhotos} />
              </div>
            </div>

            <Checkbox label="Staff may enter the room to fix this when I am not there" checked={form.entry} onChange={(e) => setForm((f) => ({ ...f, entry: e.target.checked }))} />
          </div>

          <div className="flex shrink-0 justify-end gap-3">
            <Button size="lg" to="/student/requests">
              Cancel
            </Button>
            <Button variant="primary" size="lg" icon={Check} onClick={onSubmit} disabled={submit.pending || !a}>
              {submit.pending ? t('Submitting…') : t('Submit request')}
            </Button>
          </div>
        </Card>

        <div className="flex w-full shrink-0 flex-col gap-3 lg:w-90 lg:gap-4">
          <Alert type="error" title="Emergency?" className="shrink-0">
            {a?.block
              ? t('For fire, flooding or electrical danger, go to the {block} desk on Floor 1 right away. Do not wait for this form.', { block: a.blockLabel ? tr(a.blockLabel) : t('Block {code}', { code: a.block }) })
              : t('For fire, flooding or electrical danger, go to the desk on Floor 1 right away. Do not wait for this form.')}
          </Alert>
          <Card padding="lg" className="flex shrink-0 flex-col gap-3">
            <h2 className="text-h3 font-semibold text-fg">{t('What happens next')}</h2>
            <ol className="flex flex-col gap-3">
              {nextSteps.map((title, i) => (
                <li key={title} className="flex items-center gap-2">
                  <StepIndicator state={i === 0 ? 'current' : 'upcoming'} number={i + 1} />
                  <span className={i === 0 ? 'text-base font-medium text-fg' : 'text-base text-fg-tertiary'}>{t(title)}</span>
                </li>
              ))}
            </ol>
            <p className="text-sm text-fg-tertiary">{t('You get a notification at each step.')}</p>
          </Card>
        </div>
      </div>
    </StudentPage>
  )
}
