import { Button } from '@/components/ui/Button'
import { Alert, Card } from '@/components/ui/Display'
import { StatusTag } from '@/components/ui/Tag'
import { formatDate, formatDateTime, formatVnd } from '@/lib/format'
import { t, tr } from '@/i18n'
import { CardHead, Facts } from './StayContractCard'

/**
 * The next Term (spec §6.10, spec 2026-12-05): where the student stays, the next-Term fee, and while the requests
 * window is open the requests that change it (room change, swap). Every resident keeps their Bed at M2; not paying
 * the next-Term fee by M7 releases it (there is no extension or end of stay).
 */
export function NextTermCard({ data }) {
  const n = data.nextTerm
  if (!n) {
    return (
      <Card padding="lg" className="flex shrink-0 flex-col gap-3">
        <CardHead title={t('Next term plan')} tag={<StatusTag status="Upcoming" tone="neutral" />} />
        <p className="text-sm text-fg-secondary">
          {t('Registration for the next term is not open yet. You will be notified when room change and swap requests become available before the current term ends.')}
        </p>
        <div className="flex flex-wrap items-center gap-2 pt-1">
          <Button variant="default" size="sm" to="/student/requests">
            {t('View submitted requests')}
          </Button>
          <Button variant="text" size="sm" to="/student/requests/room-change/new">
            {t('Room change info')}
          </Button>
        </div>
      </Card>
    )
  }
  const w = n.window
  const filing = Boolean(w?.filing)
  const continuing = n.state !== 'Not continuing'

  return (
    <Card padding="lg" className="flex shrink-0 flex-col gap-4">
      <CardHead title={t('Next term · {term}', { term: n.term?.name })} tag={<StatusTag status={n.state} />} />
      {!continuing ? (
        <Alert type="warning" title="No bed for the next term">
          {t('Reason: {reason}.', { reason: tr(n.endReason) })} {n.checkOutBy && t('Check out by {date}.', { date: formatDate(n.checkOutBy) })}
        </Alert>
      ) : (
        <>
          <Facts
            rows={[
              ['Your bed next term', `${t('{room} · Bed {bed}', { room: n.room, bed: n.bed })} · ${tr(n.roomTypeName)} · ${tr(n.roomClassName)}`],
              n.termPrice != null && ['Next-term fee', formatVnd(n.termPrice)],
            ]}
          />
          {n.fee && (
            <div className="flex flex-col gap-3 rounded-lg bg-subtle px-4 py-3">
              <div className="flex flex-wrap items-baseline justify-between gap-x-3 gap-y-1">
                <span className="text-lg font-semibold whitespace-nowrap text-fg tabular">{formatVnd(n.fee.amount)}</span>
                {n.fee.status === 'Unpaid' ? (
                  <span className="text-sm whitespace-nowrap text-fg-secondary tabular">{t('Due {date}', { date: formatDateTime(n.fee.dueAt) })}</span>
                ) : (
                  <StatusTag status={n.fee.status} />
                )}
              </div>
              {n.fee.status === 'Unpaid' && (
                <Button variant="primary" size="lg" block to={`/student/invoices/${n.fee.invoiceId}/pay`}>
                  Pay next-term fee
                </Button>
              )}
            </div>
          )}
          <p className="text-sm text-pretty text-fg-secondary">
            {t('Your bed is kept for the next term. Pay the next-term fee when it is issued to keep it; unpaid, it is released and you check out when this term ends.')}
          </p>
        </>
      )}
      {(w || (filing && n.state === 'Continuing')) && (
        <div className="flex flex-col gap-3 border-t border-line pt-4">
          {w && (
            <p className="text-sm text-fg-secondary">
              {filing
                ? t('Requests for the next term are open until {date}.', { date: formatDateTime(w.closesAt) })
                : t('Requests for the next term closed on {date}.', { date: formatDateTime(w.closesAt) })}
            </p>
          )}
          {filing && n.state === 'Continuing' && (
            <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
              <Button tip="Ask for another room from next term. Staff decide; nothing is charged now." size="md" block to="/student/requests/room-change/new">
                Change room next term
              </Button>
              <Button tip="Invite another resident to exchange beds with you from next term." size="md" block to="/student/requests/swap/new">
                Swap beds for next term
              </Button>
            </div>
          )}
        </div>
      )}
    </Card>
  )
}
