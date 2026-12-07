import { useState } from 'react'
import { useNavigate } from 'react-router'
import { PackageCheck, Truck } from 'lucide-react'
import { api } from '@/api/endpoints'
import { useMutation, useQuery } from '@/api/hooks'
import { useScopeQuery } from '@/app/session'
import { useToast } from '@/app/toast'
import { PageHeader } from '@/components/layout/BackOfficeLayout'
import { Button } from '@/components/ui/Button'
import { Radio } from '@/components/ui/Choice'
import { Alert } from '@/components/ui/Display'
import { Modal } from '@/components/ui/Overlay'
import { EmptyBlock, LoadingState, TableStatus } from '@/components/ui/States'
import { Table, TBody, THead, Td, Th, Tr, stop } from '@/components/ui/Table'
import { Tag } from '@/components/ui/Tag'
import { t, tr } from '@/i18n'

// Manager › Supply (spec 2026-12-07 §3, supply step): furniture the Staff in charge asked a replacement for.
// GET /maintenance-requests/supply?block → [{ id, room, item, supplyStatus REQUESTED | DELIVERED, assignee }]
// GET /maintenance-requests/:id/supply/candidates → [{ itemId, assetCode, place, emptiesRoom }]
// POST /maintenance-requests/:id/supply/deliver { itemId }: the item waits in the Block lobby for the Staff member.

export const SUPPLY_LABEL = { REQUESTED: 'Replacement requested', DELIVERED: 'Delivered to the lobby', RECEIVED: 'Received' }
const SUPPLY_TONE = { REQUESTED: 'warning', DELIVERED: 'info', RECEIVED: 'success' }
export const SupplyTag = ({ status }) => (status ? <Tag tone={SUPPLY_TONE[status] ?? 'neutral'}>{SUPPLY_LABEL[status] ?? status}</Tag> : null)

/** Picks an item of the same type from a store or an empty Room and marks it delivered to the Block lobby. */
export function DeliverModal({ request, onClose }) {
  const { notify, notifyError } = useToast()
  const [itemId, setItemId] = useState(null)
  const candidates = useQuery(['supply-candidates', request?.id], ({ signal }) => api.maintenance.candidates(request.id, { signal }), { enabled: Boolean(request) })
  const chosen = (candidates.data ?? []).find((c) => c.itemId === itemId)
  const deliver = useMutation(() => api.maintenance.deliver(request.id, { itemId }), {
    invalidates: ['maintenance', 'maintenance-supply', 'supply-candidates'],
    onSuccess: () => {
      notify({ title: 'Marked delivered', message: t('The Staff member in charge of {id} was told.', { id: request.id }) })
      onClose()
    },
    onError: (e) => notifyError(e, 'Could not mark it delivered'),
  })
  return (
    <Modal
      open={Boolean(request)}
      onClose={onClose}
      width={560}
      title={t('Deliver a replacement for {id}', { id: request?.id })}
      description="Choose an item of the same type. It goes to the Block lobby, where the Staff member in charge receives it."
      footer={
        <>
          <Button onClick={onClose}>Cancel</Button>
          <Button variant="primary" icon={Truck} disabled={!itemId || deliver.pending} onClick={() => deliver.run()}>
            Mark delivered
          </Button>
        </>
      }
    >
      {candidates.loading ? (
        <LoadingState />
      ) : (candidates.data ?? []).length === 0 ? (
        <EmptyBlock icon={PackageCheck} title="No item of this type is free">
          Add one to a store of the Block, then come back.
        </EmptyBlock>
      ) : (
        <div className="flex flex-col gap-2">
          {candidates.data.map((c) => (
            <Radio
              key={c.itemId}
              name="candidate"
              checked={itemId === c.itemId}
              onChange={() => setItemId(c.itemId)}
              label={`${c.assetCode} · ${tr(c.place)}`}
              description={c.emptiesRoom ? t('From an empty Room: that Room will lack it.') : undefined}
            />
          ))}
          {chosen?.emptiesRoom && (
            <Alert type="warning" title="This Room will lack the item">
              Taking it from an empty Room leaves that Room short until it is replaced.
            </Alert>
          )}
        </div>
      )}
    </Modal>
  )
}

export default function MaintenanceSupply() {
  const scope = useScopeQuery()
  const navigate = useNavigate()
  const [delivering, setDelivering] = useState(null)
  const query = useQuery(['maintenance-supply', scope], ({ signal }) => api.maintenance.supply(scope, { signal }))
  const items = query.data ?? []
  return (
    <>
      <PageHeader title="Furniture supply" description="Replacements the Staff in charge asked for. Deliver an item to the Block lobby; the Staff member receives it." />
      <Table fill>
        <THead>
          <tr>
            <Th className="w-36">Request</Th>
            <Th className="w-28">Room</Th>
            <Th>Item</Th>
            <Th className="w-56">Supply</Th>
            <Th className="w-48">In charge</Th>
            <Th className="w-36">
              <span className="sr-only">{t('Actions')}</span>
            </Th>
          </tr>
        </THead>
        <TBody>
          <TableStatus query={query} rows={items} colSpan={6} emptyIcon={PackageCheck} emptyTitle="No replacement is waiting" />
          {items.map((r) => (
            <Tr key={r.id} onClick={() => navigate(`/manager/maintenance/${r.id}`)} className="[&>td]:h-12">
              <Td className="font-medium text-fg-brand">{r.id}</Td>
              <Td className="font-medium">{r.room}</Td>
              <Td>{tr(r.item)}</Td>
              <Td>
                <SupplyTag status={r.supplyStatus} />
              </Td>
              <Td className="text-fg-secondary">{r.assignee ?? '—'}</Td>
              <Td onClick={stop}>
                {r.supplyStatus === 'REQUESTED' && (
                  <Button size="sm" variant="primary" icon={Truck} onClick={() => setDelivering(r)}>
                    Deliver
                  </Button>
                )}
              </Td>
            </Tr>
          ))}
        </TBody>
      </Table>
      {delivering && <DeliverModal request={delivering} onClose={() => setDelivering(null)} />}
    </>
  )
}
