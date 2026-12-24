import { useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { Plus } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { usePermission } from '@/hooks/usePermission'
import { fetchCosts, useCanViewCost } from '@/lib/costs'
import { fmtDateTime, fmtMoney, fmtNum } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { DataTable, type Column } from '@/components/data/DataTable'
import { Badge } from '@/components/ui/Badge'
import { Button } from '@/components/ui/Button'
import { Select } from '@/components/ui/Field'
import { PROD_STATUS } from '../lib'

export default function ProductionListPage() {
  const nav = useNavigate(); const { can } = usePermission(); const canCost = useCanViewCost(); const [branch, setBranch] = useState(''); const [status, setStatus] = useState('')
  const { data, isLoading } = useQuery({
    queryKey: ['production', branch, status, canCost],
    queryFn: async () => {
      let q = supabase.from('production_orders').select('id,order_no,qty,status,created_at,done_at,note, product:products(name,unit:units(name)), branch:branches(name)').order('created_at', { ascending: false }).limit(300)
      if (branch) q = q.eq('branch_id', branch); if (status) q = q.eq('status', status)
      const { data, error } = await q; if (error) throw error
      const costs = canCost ? await fetchCosts('production_orders', (data ?? []).map((r: any) => r.id)) : {}
      return (data ?? []).map((r: any) => ({ ...r, unit_cost: costs[r.id] }))
    },
  })
  const cols: Column<any>[] = [
    { key: 'order_no', header: 'الرقم', render: (r) => <b dir="ltr" className="whitespace-nowrap">{r.order_no}</b> },
    { key: 'product', header: 'المنتج', render: (r) => <b>{r.product?.name}</b> },
    { key: 'qty', header: 'الكمية', render: (r) => <span className="whitespace-nowrap">{fmtNum(r.qty)} {r.product?.unit?.name}</span> },
    { key: 'status', header: 'الحالة', render: (r) => <Badge tone={PROD_STATUS[r.status]?.[1]}>{PROD_STATUS[r.status]?.[0]}</Badge> },
    ...(canCost ? [{ key: 'unit_cost', header: 'تكلفة الوحدة', render: (r: any) => (r.unit_cost == null ? '—' : fmtMoney(r.unit_cost)) }] : []),
    { key: 'branch', header: 'الفرع', render: (r) => r.branch?.name },
    { key: 'at', header: 'التاريخ', render: (r) => fmtDateTime(r.done_at ?? r.created_at) },
  ]
  return (
    <>
      <PageHeader title="أوامر التصنيع" subtitle="تصرف المكونات من المخزون وتُدخل المنتج الجاهز بتكلفته"
        actions={can('production', 'create') && <Link to="/production/new"><Button><Plus className="h-4 w-4" /> أمر تصنيع</Button></Link>} />
      <div className="mb-4 grid gap-3 sm:grid-cols-2 lg:max-w-xl">
        <BranchSelect includeAll value={branch} onChange={setBranch} />
        <Select aria-label="الحالة" value={status} onChange={(e) => setStatus(e.target.value)}><option value="">كل الحالات</option>{Object.entries(PROD_STATUS).map(([k, v]) => <option key={k} value={k}>{v[0]}</option>)}</Select>
      </div>
      <DataTable columns={cols} rows={data} loading={isLoading} onRowClick={(r) => nav(`/production/${r.id}`)} empty="لا توجد أوامر تصنيع" />
    </>
  )
}
