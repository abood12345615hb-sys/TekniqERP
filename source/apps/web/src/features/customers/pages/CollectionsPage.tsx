import { useMemo, useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Plus } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate, fmtMoney, toISODate } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { PartySelect } from '@/components/shared/PartySelect'
import { DataTable, type Column } from '@/components/data/DataTable'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Input } from '@/components/ui/Field'
import { CollectDialog } from '../components/CollectDialog'

/** إيصالات التحصيل: كل دفعة سطر واحد مهما توزّعت */
export default function CollectionsPage() {
  const { can } = usePermission()
  const [from, setFrom] = useState(toISODate(new Date(Date.now() - 29 * 86400000)))
  const [to, setTo] = useState(toISODate(new Date()))
  const [pick, setPick] = useState(false)
  const [cust, setCust] = useState('')
  const [collect, setCollect] = useState<{ id: string; name: string } | null>(null)
  const { data, isLoading } = useQuery({
    queryKey: ['collections', from, to],
    queryFn: async () => {
      const { data, error } = await supabase.from('customer_payments').select('id,receipt_no,paid_at,amount,note,customer:customers(id,name),method:payment_methods(name),rep:employees!rep_id(full_name),invoice:sales_invoices(invoice_no)')
        .gte('paid_at', from).lte('paid_at', to).order('paid_at', { ascending: false }).order('created_at', { ascending: false }).limit(1000)
      if (error) throw error
      return (data ?? []) as any[]
    },
  })
  const rows = useMemo(() => {
    const m = new Map<string, any>()
    ;(data ?? []).forEach((r) => {
      const k = r.receipt_no ?? r.id
      const g = m.get(k) ?? { ...r, id: k, amount: 0, invoices: [] as string[], account: 0 }
      g.amount += Number(r.amount)
      if (r.invoice) g.invoices.push(r.invoice.invoice_no); else g.account += Number(r.amount)
      m.set(k, g)
    })
    return [...m.values()]
  }, [data])
  const cols: Column<any>[] = [
    { key: 'receipt_no', header: 'الإيصال', render: (r) => <b dir="ltr">{r.receipt_no ?? '—'}</b> }, { key: 'paid_at', header: 'التاريخ', render: (r) => fmtDate(r.paid_at) },
    { key: 'customer', header: 'العميل', render: (r) => r.customer?.name }, { key: 'amount', header: 'المبلغ', render: (r) => <b>{fmtMoney(r.amount)}</b> },
    { key: 'invoices', header: 'الفواتير', render: (r) => <span className="text-xs"><span dir="ltr">{r.invoices.join('، ')}</span>{r.account > 0 && `${r.invoices.length ? ' + ' : ''}على الحساب ${fmtMoney(r.account, false)}`}</span> },
    { key: 'method', header: 'الطريقة', render: (r) => r.method?.name }, { key: 'rep', header: 'المحصّل', render: (r) => r.rep?.full_name ?? '—' },
  ]
  return (
    <>
      <PageHeader title="التحصيل من العملاء" subtitle={`${rows.length} إيصال · ${fmtMoney(rows.reduce((s, r) => s + r.amount, 0))}`}
        actions={<><Input type="date" value={from} onChange={(e) => setFrom(e.target.value)} className="w-36" /><Input type="date" value={to} onChange={(e) => setTo(e.target.value)} className="w-36" />
          {can('collections', 'create') && <Button onClick={() => { setCust(''); setPick(true) }}><Plus className="h-4 w-4" /> تحصيل</Button>}</>} />
      <DataTable columns={cols} rows={rows} loading={isLoading} empty="لا تحصيلات في هذه الفترة" />
      <Modal open={pick} onClose={() => setPick(false)} title="ممن استلمت؟"><PartySelect type="customer" value={cust} onChange={async (id) => {
        setCust(id); if (!id) return
        const { data } = await supabase.from('customers').select('name').eq('id', id).single()
        setPick(false); setCollect({ id, name: data?.name ?? '' })
      }} /></Modal>
      {collect && <CollectDialog customerId={collect.id} name={collect.name} onClose={() => setCollect(null)} />}
    </>
  )
}
