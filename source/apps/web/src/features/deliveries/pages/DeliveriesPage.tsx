import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate, toISODate } from '@/lib/formatters'
import { DELIVERY_STATUS } from '@/lib/status'
import { PageHeader } from '@/components/shared/PageHeader'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { DataTable, type Column } from '@/components/data/DataTable'
import { StatusBadge } from '@/components/ui/Badge'
import { Tabs } from '@/components/ui/Tabs'
import { DeliveryModal } from '../components/DeliveryModal'

/** كل سندات التسليم: ما لم يخرج، وما في الطريق، وما سُلّم */
export default function DeliveriesPage() {
  const { seesAllBranches } = usePermission()
  const [tab, setTab] = useState<'open' | 'delivered' | 'failed' | 'all'>('open')
  const [branch, setBranch] = useState('')
  const [open, setOpen] = useState<string | null>(null)
  const { data, isLoading } = useQuery({
    queryKey: ['deliveries', 'list', tab, branch],
    queryFn: async () => {
      let q = supabase.from('delivery_notes').select('id,note_no,status,scheduled_date,address,vehicle,received_by,customer:customers(name,phone),invoice:sales_invoices(invoice_no),driver:employees!driver_id(full_name),branch:branches(name)')
        .order('scheduled_date', { ascending: tab === 'open' }).order('created_at', { ascending: false }).limit(300)
      if (tab === 'open') q = q.in('status', ['pending', 'out']); else if (tab !== 'all') q = q.eq('status', tab)
      if (branch) q = q.eq('branch_id', branch)
      const { data, error } = await q
      if (error) throw error
      return (data ?? []) as any[]
    },
  })
  const today = toISODate(new Date())
  const cols: Column<any>[] = [
    { key: 'note_no', header: 'السند', render: (r) => <b dir="ltr">{r.note_no}</b> },
    { key: 'scheduled_date', header: 'الموعد', render: (r) => <span className={['pending', 'out'].includes(r.status) && r.scheduled_date < today ? 'font-bold text-red-700' : ''}>{fmtDate(r.scheduled_date)}</span> },
    { key: 'customer', header: 'العميل', render: (r) => r.customer?.name ?? '—' }, { key: 'address', header: 'العنوان' },
    { key: 'driver', header: 'السائق', render: (r) => r.driver?.full_name ?? '—' }, { key: 'invoice', header: 'الفاتورة', render: (r) => <span dir="ltr">{r.invoice?.invoice_no}</span> },
    ...(seesAllBranches ? [{ key: 'branch', header: 'الفرع', render: (r: any) => r.branch?.name }] : []),
    { key: 'status', header: 'الحالة', render: (r) => <StatusBadge map={DELIVERY_STATUS} value={r.status} /> },
  ]
  return (
    <>
      <PageHeader title="سندات التسليم" subtitle="خروج البضاعة المفوترة مع السائق وتأكيد استلام العميل" actions={seesAllBranches && <BranchSelect includeAll value={branch} onChange={setBranch} className="w-44" />} />
      <Tabs tabs={[['open', 'قيد التسليم'], ['delivered', 'تم التسليم'], ['failed', 'تعذّر'], ['all', 'الكل']] as const} value={tab} onChange={setTab} />
      <DataTable columns={cols} rows={data} loading={isLoading} onRowClick={(r) => setOpen(r.id)} empty="لا توجد سندات. تصدر من فاتورة الجملة أو من صفحة أي فاتورة" />
      {open && <DeliveryModal id={open} onClose={() => setOpen(null)} />}
    </>
  )
}
