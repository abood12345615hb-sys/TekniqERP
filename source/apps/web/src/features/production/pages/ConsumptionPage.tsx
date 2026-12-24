import { useState } from 'react'
import { useSearchParams } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { usePermission } from '@/hooks/usePermission'
import { fmtDateTime, fmtMoney, fmtNum, sumBy, toISODate } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { StatCard } from '@/components/shared/StatCard'
import { DataTable, type Column } from '@/components/data/DataTable'
import { Field, Input, Select } from '@/components/ui/Field'

/** ما استُهلك من كل مكوّن: لوردية واحدة، أو لفترة مع التالف وفرق الجرد */
export default function ConsumptionPage() {
  const { can } = usePermission(); const [params, setParams] = useSearchParams(); const shift = params.get('shift') ?? ''; const byShift = params.has('shift')
  const [from, setFrom] = useState(toISODate(new Date(new Date().getFullYear(), new Date().getMonth(), 1))); const [to, setTo] = useState(toISODate(new Date())); const [branch, setBranch] = useState('')
  const { data: shifts } = useQuery({ queryKey: ['consumption-shifts'], enabled: byShift && can('shifts', 'view'), queryFn: async () => (await supabase.from('shifts').select('id,opened_at,status,cashier:profiles!user_id(full_name),branch:branches(name)').order('opened_at', { ascending: false }).limit(60)).data as any[] })
  const { data, isLoading, error } = useQuery({
    queryKey: ['consumption', byShift ? shift : `${from}|${to}|${branch}`], enabled: !byShift || !!shift,
    queryFn: async () => { const { data, error } = await supabase.rpc('fn_consumption', byShift ? { p_shift: shift } : { p_from: from, p_to: to, p_branch: branch || null }); if (error) throw error; return data as { can_cost: boolean; components: any[]; products: any[] } },
  })
  const n = (v: any) => (Number(v) ? fmtNum(v) : '—')
  const pct = (r: any) => { const used = Number(r.sold) + Number(r.production); const lost = Number(r.waste) - Number(r.count_diff); return used > 0 && lost ? Math.round((lost / used) * 1000) / 10 : null }
  const cols: Column<any>[] = [
    { key: 'name', header: 'المكوّن', render: (r) => <div><b>{r.name}</b><div className="text-xs text-stone-500">{r.unit}</div></div> },
    { key: 'sold', header: byShift ? 'استهلاك الوردية' : 'مع المبيعات', render: (r) => <b>{n(r.sold)}</b> },
    ...(!byShift ? [
      { key: 'production', header: 'في التصنيع', render: (r: any) => n(r.production) }, { key: 'waste', header: 'تالف مسجل', render: (r: any) => n(r.waste) },
      { key: 'count_diff', header: 'فرق الجرد', render: (r: any) => <span className={Number(r.count_diff) < 0 ? 'font-bold text-red-700' : ''}>{Number(r.count_diff) ? fmtNum(r.count_diff) : '—'}</span> },
      { key: 'pct', header: 'الفاقد من الاستهلاك', render: (r: any) => { const p = pct(r); return p == null ? '—' : <b className={p > 5 ? 'text-red-700' : 'text-stone-700'}>{fmtNum(p)}%</b> } }] : []),
    ...(data?.can_cost ? [{ key: 'value', header: 'قيمة الاستهلاك', render: (r: any) => fmtMoney(r.value) }] : []),
  ]
  const tab = (on: boolean, go: () => void, l: string) => <button type="button" aria-pressed={on} onClick={go} className={`min-h-10 rounded-xl px-4 text-sm font-semibold ${on ? 'bg-brand-800 text-gold-200' : 'bg-surface text-brand-600'}`}>{l}</button>
  return (
    <>
      <PageHeader title="استهلاك المكونات" subtitle="المبيعات ناقص مرتجعاتها، مقابل التالف وفرق الجرد" />
      <div className="mb-4 flex flex-wrap items-end gap-3">
        <div className="flex gap-1 rounded-2xl border border-cream-300 bg-surface p-1">{tab(!byShift, () => setParams({}), 'فترة')}{can('shifts', 'view') && tab(byShift, () => setParams({ shift: '' }), 'وردية')}</div>
        {byShift ? <Field label="الوردية" className="min-w-0 flex-1 sm:max-w-md"><Select value={shift} onChange={(e) => setParams({ shift: e.target.value })}><option value="">— اختر —</option>{shifts?.map((s) => <option key={s.id} value={s.id}>{s.cashier?.full_name} · {s.branch?.name} · {fmtDateTime(s.opened_at)}{s.status === 'open' ? ' · مفتوحة' : ''}</option>)}</Select></Field>
          : <><Field label="من"><Input type="date" value={from} onChange={(e) => setFrom(e.target.value)} /></Field><Field label="إلى"><Input type="date" value={to} onChange={(e) => setTo(e.target.value)} /></Field><Field label="الفرع"><BranchSelect includeAll value={branch} onChange={setBranch} /></Field></>}
      </div>
      {error ? <div className="card p-6 text-sm text-red-700">تعذر تحميل التقرير. راجع الفترة المختارة.</div> : byShift && !shift ? <div className="card p-10 text-center text-sm">اختر وردية لعرض استهلاكها.</div> : <>
        {data?.can_cost && <div className="mb-4 grid grid-cols-2 gap-3 lg:max-w-xl"><StatCard label="قيمة الاستهلاك" value={fmtMoney(sumBy(data.components, 'value'))} />{!byShift && <StatCard label="قيمة التالف والعجز" value={fmtMoney(sumBy(data.components, 'loss_value'))} tone="red" />}</div>}
        <DataTable columns={cols} rows={data?.components} loading={isLoading} empty="لا استهلاك مسجل" />
        {!!data?.products.length && <div className="mt-5"><b className="mb-2 block text-sm">ما بيع مجهزاً عند البيع</b><DataTable rowKey={(r) => r.name} columns={[{ key: 'name', header: 'المنتج', render: (r) => <b>{r.name}</b> }, { key: 'qty', header: 'المباع', render: (r) => fmtNum(r.qty) }, { key: 'returned', header: 'المرتجع', render: (r) => n(r.returned) }]} rows={data.products} /></div>}
      </>}
    </>
  )
}
