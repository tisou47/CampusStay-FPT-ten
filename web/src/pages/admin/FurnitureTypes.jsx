import { useState } from 'react'
import { Check, Package, Pencil, Plus } from 'lucide-react'
import { api } from '@/api/endpoints'
import { useMutation, useQuery } from '@/api/hooks'
import { useToast } from '@/app/toast'
import { PageHeader } from '@/components/layout/BackOfficeLayout'
import { Button } from '@/components/ui/Button'
import { Checkbox } from '@/components/ui/Choice'
import { Alert } from '@/components/ui/Display'
import { Field, Input, Select } from '@/components/ui/Field'
import { Drawer } from '@/components/ui/Overlay'
import { TableStatus } from '@/components/ui/States'
import { Table, TBody, THead, Td, Th, Tr } from '@/components/ui/Table'
import { StatusTag, Tag } from '@/components/ui/Tag'
import { formatNumber, formatVnd } from '@/lib/format'
import { t, tr, useI18n } from '@/i18n'

// SCR-INV-14 Furniture types (Change Spec v2 phase 3, spec §6.19, §9 "Buildings and rooms"; value: user decision 19/11/2026).
// GET /admin/furniture-types → { items: [{ id, code, name, nameVi, category, definesClass, status, use, price, repairFee,
//   items }], categories, uses, fixtureKinds }
// POST /admin/furniture-types { code, name, nameVi, category, definesClass, status, use, price, repairFee } ·
//   PUT /admin/furniture-types/:id
// Spec 2026-12-07 §5: a student found at fault pays the repair fee (Needs repair) or the value (Missing) of the type.

// Digits only: "8.000.000" or "8000000" → 8000000; empty → null (no price yet).
const toPrice = (s) => {
  const digits = String(s ?? '').replace(/\D/g, '')
  return digits ? Number(digits) : null
}

function EditDrawer({ item, categories, uses, onClose }) {
  const { notify } = useToast()
  const isNew = !item.id
  const [form, setForm] = useState({
    code: item.code ?? '',
    name: item.name ?? '',
    nameVi: item.nameVi ?? '',
    category: item.category ?? categories[0] ?? '',
    definesClass: item.definesClass ?? false,
    status: item.status ?? 'Active',
    use: item.use ?? '',
    price: item.price != null ? formatNumber(item.price) : '',
    repairFee: item.repairFee != null ? formatNumber(item.repairFee) : '',
  })
  const set = (k) => (e) => setForm((f) => ({ ...f, [k]: e.target.value }))
  const money = (k) => (e) => setForm((x) => ({ ...x, [k]: e.target.value.replace(/[^\d.]/g, '') }))
  const body = () => ({ ...form, use: form.use || undefined, price: toPrice(form.price), repairFee: toPrice(form.repairFee) })
  const save = useMutation(() => (isNew ? api.admin.furnitureTypes.create(body()) : api.admin.furnitureTypes.update(item.id, body())), {
    invalidates: ['admin-furniture-types', 'admin-requirements'],
    onSuccess: () => {
      notify({ title: t('{name} saved', { name: form.name.trim() }), message: isNew ? 'Register its items in Manager › Furniture.' : 'Changes are written to the audit log.' })
      onClose()
    },
    onError: () => {},
  })
  const f = save.error?.fields ?? {}
  return (
    <Drawer
      open
      onClose={onClose}
      title={isNew ? 'New furniture type' : t('Edit furniture type · {name}', { name: item.name })}
      footer={
        <>
          <Button onClick={onClose}>Cancel</Button>
          <Button variant="primary" icon={Check} onClick={() => save.run()} disabled={!form.name.trim() || !form.nameVi.trim() || (isNew && !form.code.trim()) || save.pending}>
            Save
          </Button>
        </>
      }
    >
      {save.error && <Alert type="error" title="Could not save">{save.error.summary}</Alert>}
      <Field label="Code" helper="Starts every asset code, e.g. AC-000123. It cannot change later." error={f.code}>
        {(id) => <Input id={id} value={form.code} onChange={(e) => setForm((x) => ({ ...x, code: e.target.value.toUpperCase() }))} disabled={!isNew} placeholder="e.g. TV" />}
      </Field>
      <Field label="Name (English)" error={f.name}>
        {(id) => <Input id={id} value={form.name} onChange={set('name')} placeholder="e.g. Television" />}
      </Field>
      <Field label="Name (Vietnamese)" error={f.nameVi}>
        {(id) => <Input id={id} value={form.nameVi} onChange={set('nameVi')} placeholder="e.g. Ti vi" />}
      </Field>
      <div className="flex gap-3">
        <Field label="Category" className="flex-1" error={f.category}>
          {(id) => <Select id={id} value={form.category} onChange={set('category')} options={categories.map((c) => ({ value: c, label: tr(c) }))} />}
        </Field>
        <Field label="Status" className="flex-1">
          {(id) => <Select id={id} value={form.status} onChange={set('status')} options={['Active', 'Inactive']} />}
        </Field>
      </div>
      <div className="flex gap-3">
        <Field label="Used by" className="flex-1" helper="Personal: one per bed. Shared: the whole room uses it." error={f.use}>
          {(id) => (
            <Select
              id={id}
              value={form.use}
              onChange={set('use')}
              options={[...(isNew ? [{ value: '', label: t('By category') }] : []), ...uses.map((u) => ({ value: u, label: t(u === 'Personal' ? 'Personal' : 'Shared') }))]}
            />
          )}
        </Field>
      </div>
      <div className="flex gap-3">
        <Field label="Value (₫)" className="flex-1" helper="Charged when an item is missing. Empty: not set yet." error={f.price}>
          {(id) => <Input id={id} value={form.price} onChange={money('price')} inputMode="numeric" placeholder="e.g. 8.000.000" />}
        </Field>
        <Field label="Repair fee (₫)" className="flex-1" helper="Charged when an item needs repair. Empty: not set yet." error={f.repairFee}>
          {(id) => <Input id={id} value={form.repairFee} onChange={money('repairFee')} inputMode="numeric" placeholder="e.g. 500.000" />}
        </Field>
      </div>
      <Checkbox
        label="Defines the room tier"
        description="Room tiers can require it (air conditioner, fridge…). Standard types (bed, wardrobe) are in every room and do not decide the class."
        checked={form.definesClass}
        onChange={(e) => setForm((x) => ({ ...x, definesClass: e.target.checked }))}
      />
    </Drawer>
  )
}

export default function FurnitureTypes() {
  const { lang } = useI18n()
  const query = useQuery(['admin-furniture-types'], ({ signal }) => api.admin.furnitureTypes.list(undefined, { signal }))
  const [editing, setEditing] = useState(null)
  const items = query.data?.items ?? []

  return (
    <>
      <PageHeader
        title="Furniture types"
        actions={
          <Button variant="primary" icon={Plus} onClick={() => setEditing({})} disabled={!query.data}>
            New furniture type
          </Button>
        }
      />

      <Table fill>
        <THead>
          <tr>
            <Th className="w-24">Code</Th>
            <Th>Name</Th>
            <Th className="w-32">Category</Th>
            <Th className="w-28">Used by</Th>
            <Th className="w-48">Role</Th>
            <Th className="w-32" align="right">
              Value
            </Th>
            <Th className="w-32" align="right">
              Repair fee
            </Th>
            <Th className="w-24" align="right">
              Items recorded
            </Th>
            <Th className="w-32">Status</Th>
            <Th className="w-24">
              <span className="sr-only">{t('Actions')}</span>
            </Th>
          </tr>
        </THead>
        <TBody>
          <TableStatus query={query} colSpan={10} rows={items} emptyIcon={Package} emptyTitle="No furniture types yet" />
          {items.map((x) => (
            <Tr key={x.id} className="[&>td]:h-12">
              <Td className="font-medium">{x.code}</Td>
              <Td>
                <div className="flex flex-col gap-0.5">
                  <span className="text-fg">{lang === 'vi' ? x.nameVi : x.name}</span>
                  <span className="text-sm text-fg-tertiary">{lang === 'vi' ? x.name : x.nameVi}</span>
                </div>
              </Td>
              <Td>{tr(x.category)}</Td>
              <Td>{x.use === 'Shared' ? <Tag tone="info">Shared</Tag> : <Tag>Personal</Tag>}</Td>
              <Td>{x.definesClass ? <Tag tone="brand">Defines the room tier</Tag> : <Tag>Standard</Tag>}</Td>
              <Td align="right" className="tabular">
                {x.price != null ? formatVnd(x.price) : <span className="text-fg-tertiary">{t('Not set')}</span>}
              </Td>
              <Td align="right" className="tabular">
                {x.repairFee != null ? formatVnd(x.repairFee) : <span className="text-fg-tertiary">{t('Not set')}</span>}
              </Td>
              <Td align="right" className="tabular">
                {formatNumber(x.items)}
              </Td>
              <Td>
                <StatusTag status={x.status} />
              </Td>
              <Td>
                <Button variant="text" icon={Pencil} onClick={() => setEditing(x)}>
                  Edit
                </Button>
              </Td>
            </Tr>
          ))}
        </TBody>
      </Table>
      {editing && <EditDrawer key={editing.id ?? 'new'} item={editing} categories={query.data?.categories ?? []} uses={query.data?.uses ?? ['Personal', 'Shared']} onClose={() => setEditing(null)} />}

    </>
  )
}
