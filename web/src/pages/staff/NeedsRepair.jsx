import { useState } from 'react'
import { Link } from 'react-router'
import { CheckCheck, Save, Wrench } from 'lucide-react'
import { api } from '@/api/endpoints'
import { useMutation, useQuery } from '@/api/hooks'
import { useScopeQuery } from '@/app/session'
import { useToast } from '@/app/toast'
import { PageHeader } from '@/components/layout/BackOfficeLayout'
import { Button } from '@/components/ui/Button'
import { Radio } from '@/components/ui/Choice'
import { Card } from '@/components/ui/Display'
import { Field, Textarea } from '@/components/ui/Field'
import { Modal } from '@/components/ui/Overlay'
import { EmptyBlock, QueryState } from '@/components/ui/States'
import { Tag } from '@/components/ui/Tag'
import { conditionLabel, conditionName, conditionTone, typeName } from '@/lib/furniture'
import { useRoleBase } from '@/lib/useRoleBase'
import { t } from '@/i18n'

// Staff › Needs repair (spec 2026-12-07 §4): the Rooms of the Blocks with a thing that needs repair or is missing.
// An inspection opens no request: Staff open them here, for empty Rooms only (a resident reports their own Room).
// GET /inventory/needs-repair?block → [{ room, block, occupied, things: [{ kind, id, label, labelVi, condition, bed,
//   openRequest }] }]
// POST /maintenance-requests (multipart) targetKind, targetId, kind, description, draft → { id, status }

function CreateModal({ room, thing, onClose }) {
  const { notify, notifyError } = useToast()
  const [description, setDescription] = useState('')
  const [kind, setKind] = useState(thing.kind === 'ITEM' && conditionLabel(thing.condition) === 'Missing' ? 'MISSING' : 'REPAIR')
  const create = useMutation(
    (draft) => {
      const data = new FormData()
      data.set('targetKind', thing.kind)
      data.set('targetId', String(thing.id))
      data.set('kind', kind)
      data.set('description', description.trim())
      data.set('draft', String(draft))
      return api.maintenance.create(data)
    },
    {
      invalidates: ['needs-repair', 'maintenance'],
      onSuccess: (res, draft) => {
        notify({ title: draft ? 'Draft saved' : 'Request created', message: t('{id} · Room {room}', { id: res?.id, room }) })
        onClose()
      },
      onError: (e) => notifyError(e, 'Could not create the request'),
    },
  )
  return (
    <Modal
      open
      onClose={onClose}
      title={t('New request · Room {room}', { room })}
      description={`${typeName(thing)} · ${conditionName(thing.condition)}`}
      footer={
        <>
          <Button onClick={onClose}>Cancel</Button>
          <Button icon={Save} disabled={create.pending || !description.trim()} onClick={() => create.run(true)}>
            Save draft
          </Button>
          <Button variant="primary" icon={Wrench} disabled={create.pending || !description.trim()} onClick={() => create.run(false)}>
            Create request
          </Button>
        </>
      }
    >
      <div className="flex flex-col gap-4">
        {thing.kind === 'ITEM' && (
          <fieldset className="flex gap-6">
            <legend className="sr-only">{t('Kind')}</legend>
            <Radio name="kind" label="Needs repair" checked={kind === 'REPAIR'} onChange={() => setKind('REPAIR')} />
            <Radio name="kind" label={conditionName('MISSING')} checked={kind === 'MISSING'} onChange={() => setKind('MISSING')} />
          </fieldset>
        )}
        <Field label="What is wrong?" required>
          {(id) => <Textarea id={id} rows={3} maxLength={2000} value={description} onChange={(e) => setDescription(e.target.value)} />}
        </Field>
      </div>
    </Modal>
  )
}

export default function NeedsRepair() {
  const scope = useScopeQuery()
  const base = useRoleBase()
  const [creating, setCreating] = useState(null)
  const query = useQuery(['needs-repair', scope], ({ signal }) => api.inventory.needsRepair(scope, { signal }))
  return (
    <>
      <PageHeader title="Needs repair" description="Rooms with something that needs repair or is missing. Open a request for an empty Room; residents report their own Room." />
      <QueryState
        query={query}
        empty={
          <EmptyBlock icon={CheckCheck} title="Nothing needs repair">
            Every thing of the Rooms is usable.
          </EmptyBlock>
        }
      >
        {(rooms) => (
          <div className="grid grid-cols-1 gap-3 pb-4 lg:grid-cols-2">
            {rooms.map((r) => (
              <Card key={r.room} className="flex flex-col gap-3">
                <div className="flex items-center gap-2">
                  <Link to={`${base}/rooms/${encodeURIComponent(r.room)}`} className="text-h3 font-semibold text-fg-link hover:underline">
                    {t('Room {code}', { code: r.room })}
                  </Link>
                  <Tag tone={r.occupied ? 'info' : 'neutral'}>{r.occupied ? t('Occupied') : t('Empty')}</Tag>
                </div>
                <ul className="flex flex-col divide-y divide-line">
                  {r.things.map((x) => (
                    <li key={`${x.kind}-${x.id}`} className="flex flex-wrap items-center justify-between gap-2 py-2">
                      <span className="flex min-w-0 items-center gap-2">
                        <span className="truncate text-base text-fg">{typeName(x)}</span>
                        {x.bed && <span className="text-xs text-fg-tertiary">{t('Bed {bed}', { bed: x.bed })}</span>}
                        <Tag tone={conditionTone[conditionLabel(x.condition)] ?? 'neutral'}>{conditionName(x.condition)}</Tag>
                      </span>
                      {x.openRequest ? (
                        <Link to={`${base}/maintenance/${x.openRequest}`} className="text-sm font-medium text-fg-link hover:underline">
                          {x.openRequest}
                        </Link>
                      ) : r.occupied ? (
                        <span className="text-xs text-fg-tertiary">{t('The resident reports it')}</span>
                      ) : (
                        <Button size="sm" icon={Wrench} onClick={() => setCreating({ room: r.room, thing: x })}>
                          Create request
                        </Button>
                      )}
                    </li>
                  ))}
                </ul>
              </Card>
            ))}
          </div>
        )}
      </QueryState>
      {creating && <CreateModal room={creating.room} thing={creating.thing} onClose={() => setCreating(null)} />}
    </>
  )
}
