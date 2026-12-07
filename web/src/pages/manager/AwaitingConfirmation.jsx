import { useNavigate } from 'react-router'
import { CheckCheck } from 'lucide-react'
import { api } from '@/api/endpoints'
import { useMutation, useQuery } from '@/api/hooks'
import { useScopeQuery } from '@/app/session'
import { useToast } from '@/app/toast'
import { PageHeader } from '@/components/layout/BackOfficeLayout'
import { Button } from '@/components/ui/Button'
import { TableStatus } from '@/components/ui/States'
import { Table, TBody, THead, Td, Th, Tr, stop } from '@/components/ui/Table'
import { Tag } from '@/components/ui/Tag'
import { formatDateTime } from '@/lib/format'
import { t, tr } from '@/i18n'

// Manager › Awaiting confirmation (spec 2026-12-07 §3): fixed requests their student has not confirmed for
// maintenance.confirm_wait_days, or whose student no longer lives in the Room. A Manager closes them.
// GET /maintenance-requests/awaiting-confirmation?block → [{ id, room, title, resolvedAt, confirmBy, confirmerLeft }]
// POST /maintenance-requests/:id/close

export default function AwaitingConfirmation() {
  const scope = useScopeQuery()
  const navigate = useNavigate()
  const { notify, notifyError } = useToast()
  const query = useQuery(['maintenance-awaiting', scope], ({ signal }) => api.maintenance.awaiting(scope, { signal }))
  const items = query.data ?? []
  const close = useMutation((r) => api.maintenance.close(r.id), {
    invalidates: ['maintenance', 'maintenance-awaiting'],
    onSuccess: (_, r) => notify({ title: 'Request completed', message: t('{id} is closed without the student’s confirmation.', { id: r.id }) }),
    onError: (e) => notifyError(e, 'Could not close the request'),
  })
  return (
    <>
      <PageHeader title="Awaiting confirmation" description="Fixed requests the student has not confirmed in time, or whose student has left the Room." />
      <Table fill>
        <THead>
          <tr>
            <Th className="w-36">Request</Th>
            <Th className="w-28">Room</Th>
            <Th>Title</Th>
            <Th className="w-44">Fixed on</Th>
            <Th className="w-56">To confirm</Th>
            <Th className="w-32">
              <span className="sr-only">{t('Actions')}</span>
            </Th>
          </tr>
        </THead>
        <TBody>
          <TableStatus query={query} rows={items} colSpan={6} emptyIcon={CheckCheck} emptyTitle="Nothing is waiting too long" />
          {items.map((r) => (
            <Tr key={r.id} onClick={() => navigate(`/manager/maintenance/${r.id}`)} className="[&>td]:h-12">
              <Td className="font-medium text-fg-brand">{r.id}</Td>
              <Td className="font-medium">{r.room}</Td>
              <Td className="max-w-0 truncate">{tr(r.title)}</Td>
              <Td className="text-fg-secondary tabular">{formatDateTime(r.resolvedAt)}</Td>
              <Td>
                <span className="flex items-center gap-2">
                  {r.confirmBy ?? '—'}
                  {r.confirmerLeft && <Tag tone="warning">Left the Room</Tag>}
                </span>
              </Td>
              <Td onClick={stop}>
                <Button size="sm" variant="primary" disabled={close.pending} onClick={() => close.run(r)}>
                  Close
                </Button>
              </Td>
            </Tr>
          ))}
        </TBody>
      </Table>
    </>
  )
}
