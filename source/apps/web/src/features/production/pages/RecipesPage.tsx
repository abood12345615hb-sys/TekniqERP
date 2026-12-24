import { useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Plus, TrendingUp } from 'lucide-react'
import { usePermission } from '@/hooks/usePermission'
import { fmtMoney, fmtNum } from '@/lib/formatters'
import { useCanViewCost } from '@/lib/costs'
import { PageHeader } from '@/components/shared/PageHeader'
import { ProductPicker } from '@/components/shared/ProductPicker'
import { DataTable, type Column } from '@/components/data/DataTable'
import { Badge } from '@/components/ui/Badge'
import { Button } from '@/components/ui/Button'
import { Input } from '@/components/ui/Field'
import { Modal } from '@/components/ui/Modal'
import { KIND_LABEL, netPrice, useRecipeReport, type RecipeRow } from '../lib'

/** منتجات لها مكونات: تكلفتها الآن وهامشها، وما ارتفعت تكلفته بسبب مكوّن */
export default function RecipesPage() {
  const nav = useNavigate(); const { can } = usePermission(); const canCost = useCanViewCost()
  const { data, isLoading } = useRecipeReport()
  const [q, setQ] = useState(''); const [raised, setRaised] = useState(false); const [pick, setPick] = useState(false)
  const rows = useMemo(() => (data ?? []).filter((r) => r.name.toLowerCase().includes(q.trim().toLowerCase()) && (!raised || !!r.raised?.length)), [data, q, raised])
  const hit = (data ?? []).filter((r) => r.raised?.length).length
  const cols: Column<RecipeRow>[] = [
    { key: 'name', header: 'المنتج', render: (r) => <div><b>{r.name}</b><div className="text-xs text-stone-500">{r.components} مكونات{!r.is_active && ' · موقوف'}</div></div> },
    { key: 'kind', header: 'النوع', render: (r) => <Badge tone={r.kind === 'kit' ? 'blue' : 'gray'}>{r.kind === 'kit' ? KIND_LABEL.kit : 'يُصنع للمخزون'}</Badge> },
    { key: 'price', header: 'سعر البيع', render: (r) => fmtMoney(r.price) },
    ...(canCost ? [
      { key: 'cost', header: 'التكلفة الآن', render: (r: RecipeRow) => <b>{fmtMoney(r.cost)}</b> },
      { key: 'margin', header: 'هامش الربح', render: (r: RecipeRow) => { const n = netPrice(r); const m = n > 0 ? ((n - Number(r.cost)) / n) * 100 : 0; return <b className={m < 0 ? 'text-red-700' : m < 15 ? 'text-amber-700' : 'text-emerald-700'}>{fmtNum(Math.round(m * 10) / 10)}%</b> } },
      { key: 'raised', header: 'ارتفع منذ آخر حفظ', render: (r: RecipeRow) => (r.raised?.length ? <div className="text-xs leading-6">{r.raised.slice(0, 3).map((x) => <div key={x.name}><b>{x.name}</b>: من {fmtMoney(x.from)} إلى {fmtMoney(x.to)}</div>)}</div> : '—') },
    ] : []),
  ]
  return (
    <>
      <PageHeader title="المكونات والتكلفة" subtitle="مكونات كل منتج وتكلفته وهامش ربحه"
        actions={can('production', 'update') && <Button onClick={() => setPick(true)}><Plus className="h-4 w-4" /> مكونات منتج</Button>} />
      <div className="mb-4 flex flex-wrap items-center gap-3">
        <Input className="max-w-sm" placeholder="بحث باسم المنتج..." value={q} onChange={(e) => setQ(e.target.value)} />
        {canCost && hit > 0 && <button type="button" aria-pressed={raised} onClick={() => setRaised(!raised)} className={`flex min-h-10 items-center gap-2 rounded-xl border px-3 text-sm font-semibold ${raised ? 'border-amber-500 bg-amber-50 text-amber-900' : 'border-cream-400 bg-surface text-stone-700'}`}><TrendingUp className="h-4 w-4" /> ارتفعت تكلفتها ({hit})</button>}
      </div>
      <DataTable columns={cols} rows={rows} loading={isLoading} onRowClick={(r) => nav(`/production/recipes/${r.id}`)} empty="لا توجد مكونات مسجلة. ابدأ بزر «مكونات منتج»" />
      <Modal open={pick} onClose={() => setPick(false)} title="اختر المنتج">
        <ProductPicker kinds={['stock', 'kit']} priceField="retail_price" maxHeight="max-h-80" onPick={(p) => nav(`/production/recipes/${p.id}`)} />
      </Modal>
    </>
  )
}
