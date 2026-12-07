import { useState } from 'react'
import { useNavigate } from 'react-router'
import { CreditCard, ReceiptText, Undo2 } from 'lucide-react'
import { api } from '@/api/endpoints'
import { useQuery } from '@/api/hooks'
import { Button } from '@/components/ui/Button'
import { Alert } from '@/components/ui/Display'
import { Pagination } from '@/components/ui/Pagination'
import { EmptyBlock, QueryState, TableStatus } from '@/components/ui/States'
import { Table, TBody, THead, Td, Th, Tr, stop } from '@/components/ui/Table'
import { Tabs } from '@/components/ui/Tabs'
import { StatusTag, Tag } from '@/components/ui/Tag'
import { InfoTip } from '@/components/ui/Tooltip'
import { cx } from '@/lib/cx'
import { formatDate, formatDateTime, formatNumber, formatVnd } from '@/lib/format'
import { ReceiptModal, StatusList, StatusRow, StudentPage } from './shared'
import { RefundAccountCard } from './refundAccount'
import { t, tr } from '@/i18n'

// SCR-BIL-01 My Invoices (Figma 19:1051)
// GET /students/me/invoices?termId&page&pageSize → {
//   items: [{ id, type, typeLabel, title, termName, amount, dueAt, status, paidAt, paymentMethod, transferContent }], total,
//   summary: { outstanding, dueCount, nextDueAt, paidTotal, paidCount, upcoming: { typeLabel, amount, note } | null,
//              awaitingCount, warning: { level (Warning, Final warning), debt, overdue, terminateOn, issuedAt } | null } }
// The Utility debt warning (spec §6.14): unpaid Utility for the configured months, or a debt reaching the Utility
// Deposit, ends the stay after the final warning.
// GET /students/me/refunds → { items: [{ id, reason, rule, percent, paid, amount, status, createdAt, decidedAt, note }],
//   total, pendingAmount } — refunds are not Invoices, so they are listed apart (R-24).
// Layout: summary tiles → one refund-account block → Tab switcher (Invoices & fees | Refund items) → active tab card.

/** Every Invoice opens its detail (lines or meter breakdown, the receipt once paid); paying starts from there (R-26). */
export const invoicePath = (inv) => `/student/invoices/${inv.id}`

// Approved and Paid both read as good news for the student (money is coming back), so both are green.
const REFUND_TONES = { Pending: 'warning', Approved: 'success', Paid: 'success', Rejected: 'error' }

// Shared shell of the page's sections: white surface, hairline, 12 px corners, the card elevation.
const shell = 'flex shrink-0 flex-col overflow-hidden rounded-xl border border-line bg-surface shadow-card'

/* ---------------------------------------------------------------- Summary */

// tone → value colour: `due` asks for action (brand ink), `paid` is done money (green), `muted` is a zero or an
// empty value, so it steps back instead of shouting "0 ₫". No glyphs: the label says what the figure is.
const TILE_TONES = { due: 'text-fg-brand', paid: 'text-success-fg', default: 'text-fg', muted: 'text-fg-tertiary' }

function SummaryTile({ label, tip, value, note, noteTone, tone = 'default', className }) {
  return (
    <section className={cx('flex min-w-0 flex-col gap-1 rounded-xl border border-line bg-surface p-4 shadow-card lg:p-5', className)}>
      <h2 className="flex min-w-0 items-center gap-1.5 text-sm font-medium text-fg-secondary">
        <span className="truncate">{label}</span>
        {tip && <InfoTip label={tip} />}
      </h2>
      <p className={cx('text-kpi font-semibold tabular', TILE_TONES[tone])}>{value}</p>
      <p className={cx('truncate text-sm', noteTone ?? 'text-fg-tertiary')} title={typeof note === 'string' ? note : undefined}>
        {note}
      </p>
    </section>
  )
}

function Summary({ summary, term }) {
  const outstanding = summary?.outstanding ?? 0
  const paidTotal = summary?.paidTotal ?? 0
  // An empty "Next invoice" tile only pushes the invoices down: it shows when one is coming.
  const upcoming = summary?.upcoming
  return (
    <div className={cx('grid shrink-0 grid-cols-1 gap-3 lg:gap-4', upcoming || !summary ? 'sm:grid-cols-3' : 'sm:grid-cols-2')}>
      <SummaryTile
        label={t('Outstanding')}
        tip={t('Total of your invoices that are not paid yet.')}
        tone={!summary ? 'default' : outstanding > 0 ? 'due' : 'muted'}
        value={summary ? formatVnd(outstanding) : '—'}
        note={summary?.dueCount ? t(summary.dueCount === 1 ? '{n} invoice due · next {date}' : '{n} invoices due · next {date}', { n: summary.dueCount, date: formatDate(summary.nextDueAt) }) : t('Nothing to pay right now')}
        noteTone={summary && !summary.dueCount ? 'text-success-fg' : summary?.dueCount ? 'text-fg-brand' : undefined}
      />
      <SummaryTile
        label={term ? t('Paid for {term}', { term: term.name }) : t('Paid')}
        tone={!summary ? 'default' : outstanding > 0 ? 'default' : paidTotal > 0 ? 'paid' : 'muted'}
        value={summary ? formatVnd(paidTotal) : '—'}
        note={summary?.paidCount ? t(summary.paidCount === 1 ? '{n} payment' : '{n} payments', { n: summary.paidCount }) : t('No payments yet')}
      />
      {(upcoming || !summary) && <SummaryTile
        label={t('Next invoice')}
        tip={t('The next invoice the dormitory will issue to you, and its amount.')}
        tone={summary?.upcoming ? 'default' : 'muted'}
        value={summary?.upcoming ? formatVnd(summary.upcoming.amount) : '—'}
        note={summary?.upcoming ? `${tr(summary.upcoming.typeLabel)} · ${tr(summary.upcoming.note)}` : t('No upcoming invoice')}
      />}
    </div>
  )
}

/* ---------------------------------------------------------------- Tabs & Shared bits */

/** One quiet line under the tabs: what the list holds, and anything waiting on the right. */
function PanelIntro({ children, aside }) {
  return (
    <div className="flex flex-col gap-2 border-b border-line px-4 py-3 sm:flex-row sm:items-center sm:justify-between lg:px-5">
      <p className="text-sm text-fg-secondary">{children}</p>
      {aside}
    </div>
  )
}

/** Money on its way back to the student, as a small pill. */
function OnItsWay({ amount, onClick }) {
  const label = <span className="tabular">{t('{amount} on its way to you', { amount: formatVnd(amount) })}</span>
  const classes = 'inline-flex shrink-0 items-center rounded-full bg-warning-bg px-3 py-1 text-sm font-medium text-warning-fg'
  return onClick ? (
    <button type="button" onClick={onClick} className={cx(classes, 'transition-colors hover:bg-subtle')}>
      {label}
    </button>
  ) : (
    <span className={classes}>{label}</span>
  )
}

/* ---------------------------------------------------------------- Invoices */

function Invoices({ query, page, pageSize, setPage, setPageSize, onReceipt }) {
  const navigate = useNavigate()
  const items = query.data?.items ?? []
  const total = query.data?.total ?? 0
  return (
    <section
      id="billing-panel"
      role="tabpanel"
      aria-labelledby="billing-panel-invoices"
      className={cx(shell, 'animate-fade-in')}
    >
      <PanelIntro>{t('Open an invoice to see its lines, pay it or get the receipt.')}</PanelIntro>

      {/* Phone: MOB-BIL-01 Invoices (Figma 56:203) — one row per Invoice instead of the table. */}
      <div className="p-4 lg:hidden">
        <QueryState query={query} compact empty={<EmptyBlock icon={ReceiptText} title="No invoices">The deposit invoice is issued when you submit an application.</EmptyBlock>}>
          {(data) => (
            <StatusList>
              {data.items.map((inv) => (
                <StatusRow
                  key={inv.id}
                  icon={CreditCard}
                  value={`${tr(inv.typeLabel)} · ${formatVnd(inv.amount)}`}
                  note={`${inv.id} · ${inv.status === 'Paid' ? t('paid {date}', { date: formatDate(inv.paidAt) }) : t('due {date}', { date: formatDate(inv.dueAt) })}`}
                  tag={inv.status === 'Upcoming' ? <Tag>Upcoming</Tag> : <StatusTag status={inv.status} />}
                  to={invoicePath(inv)}
                />
              ))}
            </StatusList>
          )}
        </QueryState>
      </div>

      <Table size="lg" inset="lg" bare className="max-lg:hidden">
        <THead>
          <tr>
            <Th className="w-44">
              {t('Invoice')}
            </Th>
            <Th className="w-48">
              {t('Type')}
            </Th>
            <Th className="w-36">
              {t('Term')}
            </Th>
            <Th className="w-40" align="right">
              {t('Amount')}
            </Th>
            <Th className="w-44">
              {t('Due')}
            </Th>
            <Th>
              {t('Status')}
            </Th>
            <Th className="w-28">
              <span className="sr-only">{t('Actions')}</span>
            </Th>
          </tr>
        </THead>
        <TBody>
          <TableStatus query={query} colSpan={7} emptyIcon={ReceiptText} emptyTitle="No invoices" emptyText="The deposit invoice is issued when you submit an application." />
          {items.map((inv) => (
            <Tr key={inv.id} onClick={() => navigate(invoicePath(inv))}>
              <Td className="py-4 font-medium text-fg-brand tabular">{inv.id}</Td>
              <Td className="max-w-48 truncate py-4" title={tr(inv.typeLabel)}>
                {tr(inv.typeLabel)}
              </Td>
              <Td className="py-4 text-fg-secondary">{inv.termName}</Td>
              <Td align="right" className="py-4 font-semibold whitespace-nowrap text-fg tabular">
                {formatVnd(inv.amount)}
              </Td>
              <Td className="py-4 whitespace-nowrap text-fg-secondary tabular">{formatDateTime(inv.dueAt)}</Td>
              <Td className="py-4">{inv.status === 'Upcoming' ? <Tag>Upcoming</Tag> : <StatusTag status={inv.status} />}</Td>
              <Td className="py-4" align="right" onClick={stop}>
                {inv.status === 'Paid' && (
                  <Button variant="text" onClick={() => onReceipt(inv)}>
                    Receipt
                  </Button>
                )}
                {(inv.status === 'Unpaid' || inv.status === 'Overdue') && (
                  <Button variant="default" size="sm" to={`/student/invoices/${inv.id}/pay`}>
                    Pay
                  </Button>
                )}
              </Td>
            </Tr>
          ))}
        </TBody>
      </Table>

      {total > 0 && (
        <footer className="border-t border-line bg-surface px-4 py-3 lg:px-5">
          {/* The total sits at the left edge, the page controls and the size changer at the right. */}
          <Pagination
            className="w-full [&>p]:mr-auto [&>p]:text-sm [&>p]:text-fg-tertiary"
            total={total}
            page={page}
            pageSize={pageSize}
            onChange={setPage}
            onPageSizeChange={(n) => {
              setPageSize(n)
              setPage(1)
            }}
          />
        </footer>
      )}
    </section>
  )
}

/* ---------------------------------------------------------------- Refunds */

/** The student's refunds: what comes back, by which rule, and where it stands. */
function Refunds({ query, page, onPage }) {
  const data = query.data
  const items = data?.items ?? []
  const pendingAmount = data?.pendingAmount ?? 0
  const percent = (r) => (r.percent != null ? `${formatNumber(r.percent)}%` : '—')
  return (
    <section
      id="billing-panel"
      role="tabpanel"
      aria-labelledby="billing-panel-refunds"
      className={cx(shell, 'animate-fade-in')}
    >
      <PanelIntro aside={pendingAmount > 0 ? <OnItsWay amount={pendingAmount} /> : null}>
        {t('Money the dormitory returns to you, the rule behind it, and where each refund stands.')}
      </PanelIntro>

      {/* Phone: one block per refund, the amount on the right like the invoice rows. */}
      <div className="lg:hidden">
        <QueryState
          query={query}
          compact
          empty={
            <div className="p-4">
              <EmptyBlock icon={Undo2} title="No refunds yet">
                Deposit and utility settlements appear here when your stay ends or an application is cancelled.
              </EmptyBlock>
            </div>
          }
        >
          {() => (
            <ul className="divide-y divide-line">
              {items.map((r) => (
                <li key={r.id} className="flex flex-col gap-2 px-4 py-4">
                  <div className="flex items-start justify-between gap-3">
                    <p className="min-w-0 text-base font-medium text-fg">{tr(r.reason)}</p>
                    <StatusTag status={r.status} tone={REFUND_TONES[r.status]} />
                  </div>
                  {r.rule && <p className="text-sm text-fg-secondary">{tr(r.rule)}</p>}
                  {r.note && <p className="text-sm text-fg-tertiary">{tr(r.note)}</p>}
                  <div className="flex items-end justify-between gap-3 pt-1">
                    <p className="text-sm text-fg-tertiary tabular">
                      {t('Paid')} {formatVnd(r.paid)} · {percent(r)}
                      <br />
                      {t('Requested')} {formatDate(r.createdAt)}
                    </p>
                    <p className="text-lg font-semibold whitespace-nowrap text-fg tabular">{formatVnd(r.amount)}</p>
                  </div>
                </li>
              ))}
            </ul>
          )}
        </QueryState>
      </div>

      <Table size="lg" inset="lg" bare className="max-lg:hidden">
        <THead>
          <tr>
            <Th className="min-w-56">
              {t('Reason')}
            </Th>
            <Th className="min-w-56">
              {t('Rule')}
            </Th>
            <Th className="w-36" align="right">
              {t('Paid')}
            </Th>
            <Th className="w-24" align="right">
              {t('Percent')}
            </Th>
            <Th className="w-36" align="right">
              {t('Refund')}
            </Th>
            <Th className="w-32">
              {t('Requested')}
            </Th>
            <Th className="w-32">
              {t('Decided')}
            </Th>
            <Th className="w-32">
              {t('Status')}
            </Th>
          </tr>
        </THead>
        <TBody>
          <TableStatus
            query={query}
            colSpan={8}
            emptyIcon={Undo2}
            emptyTitle="No refunds yet"
            emptyText="Deposit and utility settlements appear here when your stay ends or an application is cancelled."
          />
          {items.map((r) => (
            <Tr key={r.id}>
              <Td className="py-4">
                <div className="flex flex-col gap-0.5">
                  <span className="font-medium text-fg">{tr(r.reason)}</span>
                  {r.note && <span className="text-sm text-fg-tertiary">{tr(r.note)}</span>}
                </div>
              </Td>
              <Td className="max-w-72 py-4 text-sm text-fg-secondary">{tr(r.rule) || '—'}</Td>
              <Td align="right" className="py-4 whitespace-nowrap text-fg-secondary tabular">
                {formatVnd(r.paid)}
              </Td>
              <Td align="right" className="py-4 text-fg-secondary tabular">
                {percent(r)}
              </Td>
              <Td align="right" className="py-4 font-semibold whitespace-nowrap text-fg tabular">
                {formatVnd(r.amount)}
              </Td>
              <Td className="py-4 whitespace-nowrap text-fg-secondary tabular">{formatDate(r.createdAt)}</Td>
              <Td className="py-4 whitespace-nowrap text-fg-secondary tabular">
                {r.decidedAt ? formatDate(r.decidedAt) : r.status === 'Pending' ? <span className="text-fg-tertiary">{t('Pending review')}</span> : '—'}
              </Td>
              <Td className="py-4">
                <StatusTag status={r.status} tone={REFUND_TONES[r.status]} />
              </Td>
            </Tr>
          ))}
        </TBody>
      </Table>
      {data?.total > 20 && (
        <footer className="border-t border-line bg-surface px-4 py-3 lg:px-5">
          <Pagination className="w-full [&>p]:mr-auto [&>p]:text-sm [&>p]:text-fg-tertiary" total={data.total} page={page} pageSize={20} showSizeChanger={false} onChange={onPage} />
        </footer>
      )}
    </section>
  )
}

/* ---------------------------------------------------------------- Page */

/** The header line follows what matters now: money to pay, money coming back, or nothing to do. */
function describe(summary, refunds) {
  if (summary?.outstanding > 0) return t('You have {amount} to pay. Transfer each invoice before its due date, then press I have transferred.', { amount: formatVnd(summary.outstanding) })
  if (refunds?.pendingAmount > 0) return t('Everything is paid. {amount} is being refunded to you.', { amount: formatVnd(refunds.pendingAmount) })
  return t('Everything is paid. Your invoices and refunds are listed here.')
}

export default function MyInvoices() {
  const [tab, setTab] = useState('invoices')
  const [receipt, setReceipt] = useState(null)
  const [page, setPage] = useState(1)
  const [pageSize, setPageSize] = useState(10)
  // Every Term, unpaid first (WEB-STU-22): an older Term's unpaid Invoice must not hide behind the Term switch.
  const query = useQuery(['invoices', 'mine', page, pageSize], ({ signal }) => api.me.invoices({ page, pageSize }, { signal }))
  // Refunds page like invoices, and the tab counts the API's total (WEB-STU-30).
  const [refundPage, setRefundPage] = useState(1)
  const refunds = useQuery(['refunds', 'mine', refundPage], ({ signal }) => api.me.refunds({ page: refundPage, pageSize: 20 }, { signal }))
  const summary = query.data?.summary
  const pendingRefundAmount = refunds.data?.pendingAmount ?? 0

  const tabs = [
    { key: 'invoices', label: t('Invoices & fees'), count: query.data?.total },
    { key: 'refunds', label: t('Refund items'), count: refunds.data?.total ?? refunds.data?.items?.length },
  ]

  return (
    // lg:flex-none! lets the column grow with its content, so the page scrolls instead of the tables.
    <StudentPage title="Payments" description={describe(summary, refunds.data)} className="lg:flex-none!">
      {summary?.warning && (
        <Alert
          type={summary.warning.level === 'Final warning' ? 'error' : 'warning'}
          title={summary.warning.level === 'Final warning' ? 'Final warning: Utility debt' : 'Utility overdue'}
          className="shrink-0"
        >
          {summary.warning.level === 'Final warning'
            ? t('You owe {debt} for utility. Pay everything before {date}, or your stay will be terminated.', { debt: formatVnd(summary.warning.debt), date: formatDate(summary.warning.terminateOn) })
            : t('You owe {debt} for utility. Pay it now: unpaid utility can end your stay.', { debt: formatVnd(summary.warning.debt) })}
        </Alert>
      )}
      {summary?.awaitingCount > 0 && (
        <Alert type="info" title="Transfers waiting for a manager" className="shrink-0">
          {t('{n} of your transfers wait for confirmation. Their deadlines are paused.', { n: summary.awaitingCount })}
        </Alert>
      )}

      <Summary summary={summary} />

      {/* The one place the refund bank account lives on this page: above the lists only while a refund waits for it. */}
      {pendingRefundAmount > 0 && <RefundAccountCard pendingAmount={pendingRefundAmount} />}

      <div className="flex shrink-0 flex-col gap-2 sm:flex-row sm:items-end sm:justify-between sm:border-b sm:border-line">
        <Tabs items={tabs} value={tab} onChange={setTab} label={t('Payments')} panelId="billing-panel" className="sm:border-b-0" />
        {pendingRefundAmount > 0 && tab !== 'refunds' && (
          <div className="pb-2">
            <OnItsWay amount={pendingRefundAmount} onClick={() => setTab('refunds')} />
          </div>
        )}
      </div>

      {tab === 'invoices' ? (
        <Invoices query={query} page={page} pageSize={pageSize} setPage={setPage} setPageSize={setPageSize} onReceipt={setReceipt} />
      ) : (
        <Refunds query={refunds} page={refundPage} onPage={setRefundPage} />
      )}

      {pendingRefundAmount <= 0 && <RefundAccountCard pendingAmount={pendingRefundAmount} />}

      <div aria-hidden="true" className="h-2 shrink-0" />
      <ReceiptModal invoice={receipt} onClose={() => setReceipt(null)} />
    </StudentPage>
  )
}
