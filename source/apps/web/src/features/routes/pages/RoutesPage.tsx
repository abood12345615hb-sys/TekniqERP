import { useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { ArrowDown, ArrowUp, MapPin, Phone, Plus, X } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { usePermission } from '@/hooks/usePermission'
import { useActiveEmployees } from '@/hooks/useLookups'
import { useRun } from '@/hooks/useRun'
import { fmtDate, fmtMoney, fmtNum, toISODate } from '@/lib/formatters'
import { VISIT_RESULT } from '@/lib/status'
import { PageHeader } from '@/components/shared/PageHeader'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { DataTable, type Column } from '@/components/data/DataTable'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Badge, StatusBadge } from '@/components/ui/Badge'
import { Tabs } from '@/components/ui/Tabs'
import { Field, Input, Select } from '@/components/ui/Field'
import { ListSkeleton } from '@/components/ui/Skeleton'
import { CollectDialog } from '@/features/customers/components/CollectDialog'

const DAYS = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت']

export default function RoutesPage() {
  const { can } = usePermission()
  const manage = can('routes', 'update')
  const all = manage || can('routes', 'export')
  const [tab, setTab] = useState<'today' | 'routes' | 'perf'>('today')
  return (
    <>
      <PageHeader title={all ? 'المندوبون وخطوط التوزيع' : 'خط اليوم'} subtitle={all ? 'خطوط التوزيع وعملاؤها ومتابعة الزيارات' : 'عملاؤك بالترتيب: سجّل طلباً أو تحصيلاً أو نتيجة الزيارة'} />
      <Tabs tabs={[['today', 'زيارات اليوم'], ...(all ? [['routes', 'الخطوط'] as const] : []), ['perf', all ? 'أداء المندوبين' : 'أدائي']] as any} value={tab} onChange={(t) => setTab(t as typeof tab)} />
      {tab === 'today' && <TodaySheet all={all} />}
      {tab === 'routes' && <RoutesList manage={manage} />}
      {tab === 'perf' && <Performance />}
    </>
  )
}

function TodaySheet({ all }: { all: boolean }) {
  const nav = useNavigate()
  const run = useRun()
  const { can } = usePermission()
  const [date, setDate] = useState(toISODate(new Date()))
  const [collect, setCollect] = useState<any | null>(null)
  const [visit, setVisit] = useState<any | null>(null)
  const { data, isLoading, error } = useQuery({
    queryKey: ['route-sheet', date],
    queryFn: async () => { const { data, error } = await supabase.rpc('fn_route_sheet', { p_date: date }); if (error) throw error; return (data ?? []) as any[] },
  })
  const groups = useMemo(() => { const m = new Map<string, any[]>(); (data ?? []).forEach((r) => m.set(r.route_id, [...(m.get(r.route_id) ?? []), r])); return [...m.values()] }, [data])
  const log = (c: any, result: string, note = '') => run(supabase.rpc('fn_log_visit', { p: { customer_id: c.customer_id, visit_date: date, result, note } }), { success: 'سُجّلت الزيارة', keys: ['route-sheet', 'rep-performance'], done: () => setVisit(null) })
  const canLog = can('routes', 'create')
  return (
    <>
      <div className="mb-4 flex items-center gap-2"><Input type="date" value={date} onChange={(e) => setDate(e.target.value)} className="w-40" /><span className="text-sm text-stone-500">{DAYS[new Date(`${date}T00:00:00`).getDay()]}</span></div>
      {error && <div className="card p-4 text-sm text-red-700">{errMsg(error)}</div>}
      {isLoading ? <ListSkeleton rows={5} /> : !groups.length && !error ? <div className="card p-10 text-center text-sm text-stone-600">لا زيارات في هذا اليوم.{all ? ' أنشئ خطاً وحدّد أيامه وعملاءه من تبويب «الخطوط».' : ''}</div> : groups.map((g) => (
        <section key={g[0].route_id} className="mb-5">
          <div className="mb-2 flex items-center justify-between"><h3 className="font-bold text-brand-800">{g[0].route_name}{all && <span className="ms-2 text-xs font-normal text-stone-500">{g[0].rep_name ?? 'بلا مندوب'}</span>}</h3><span className="text-xs text-stone-500">زُير {g.filter((c) => c.visit_id).length} من {g.length}</span></div>
          <ol className="space-y-2">{g.map((c, i) => (
            <li key={c.customer_id} className={`card p-3 ${c.visit_id ? 'opacity-75' : ''}`}>
              <div className="flex items-start gap-3">
                <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full bg-brand-50 text-xs font-bold text-brand-700">{i + 1}</span>
                <div className="min-w-0 flex-1">
                  <div className="flex items-center justify-between gap-2"><b className="truncate">{c.customer_name}</b>{c.visit_result && <StatusBadge map={VISIT_RESULT} value={c.visit_result} />}</div>
                  <div className="mt-0.5 flex flex-wrap gap-x-3 text-xs text-stone-500">
                    {c.phone && <a href={`tel:${c.phone}`} className="inline-flex items-center gap-1 text-brand-700" dir="ltr"><Phone className="h-3 w-3" />{c.phone}</a>}
                    {c.address && <span className="inline-flex items-center gap-1"><MapPin className="h-3 w-3" />{c.address}</span>}
                    <span>آخر فاتورة: {c.last_invoice_at ? fmtDate(c.last_invoice_at) : 'لا يوجد'}</span>
                  </div>
                  {Number(c.balance_due) > 0 && <div className="mt-1 text-xs">الرصيد <b>{fmtMoney(c.balance_due)}</b>{Number(c.overdue) > 0 && <span className="font-semibold text-red-700"> · متأخر {fmtMoney(c.overdue)}</span>}</div>}
                </div>
              </div>
              <div className="mt-3 flex flex-wrap gap-2">
                {can('sales_orders', 'create') && <Button size="sm" onClick={() => nav(`/sales-orders?new=order&customer=${c.customer_id}`)}>طلب جديد</Button>}
                {(can('collections', 'create')) && <Button size="sm" variant="secondary" onClick={() => setCollect(c)}>تحصيل</Button>}
                {canLog && <Button size="sm" variant="ghost" onClick={() => setVisit(c)}>نتيجة الزيارة</Button>}
              </div>
            </li>))}</ol>
        </section>))}
      {collect && <CollectDialog customerId={collect.customer_id} name={collect.customer_name} onClose={() => setCollect(null)} onDone={() => { if (canLog && !collect.visit_id) void log(collect, 'collection') }} />}
      {visit && <VisitDialog customer={visit} onClose={() => setVisit(null)} onSave={(r, n) => log(visit, r, n)} />}
    </>
  )
}

function VisitDialog({ customer, onClose, onSave }: { customer: any; onClose: () => void; onSave: (result: string, note: string) => Promise<unknown> }) {
  const [result, setResult] = useState(customer.visit_result ?? 'no_order')
  const [note, setNote] = useState('')
  return (
    <Modal open onClose={onClose} title={`زيارة ${customer.customer_name}`} footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button onClick={() => onSave(result, note)}>حفظ</Button></>}>
      <Field label="النتيجة"><Select value={result} onChange={(e) => setResult(e.target.value)}><option value="order">أخذت طلباً</option><option value="collection">حصّلت مبلغاً</option><option value="no_order">لا يحتاج شيئاً</option><option value="closed">المحل مغلق</option></Select></Field>
      <Field label="ملاحظة" className="mt-3"><Input value={note} onChange={(e) => setNote(e.target.value)} /></Field>
    </Modal>
  )
}

function RoutesList({ manage }: { manage: boolean }) {
  const qc = useQueryClient()
  const myBranch = useAuth((s) => s.profile?.branch_id) ?? ''
  const { data: employees } = useActiveEmployees()
  const [f, setF] = useState<any | null>(null)
  const [stops, setStops] = useState<{ id: string; name: string }[]>([])
  const [q, setQ] = useState('')
  const [busy, setBusy] = useState(false)
  const { data, isLoading } = useQuery({
    queryKey: ['sales-routes'],
    queryFn: async () => { const { data, error } = await supabase.from('sales_routes').select('*, rep:employees(full_name), branch:branches(name), customers(count)').order('name'); if (error) throw error; return (data ?? []) as any[] },
  })
  const { data: customers } = useQuery({
    queryKey: ['route-customers-pick'], enabled: !!f,
    queryFn: async () => { const { data, error } = await supabase.from('customers').select('id,name,address,route_id,visit_order,route:sales_routes(name)').eq('is_active', true).order('name').limit(5000); if (error) throw error; return (data ?? []) as any[] },
  })
  const open = async (r?: any) => {
    setQ(''); setStops([])
    setF(r ? { id: r.id, name: r.name, branch_id: r.branch_id, rep_id: r.rep_id ?? '', visit_days: r.visit_days, is_active: r.is_active } : { id: '', name: '', branch_id: myBranch, rep_id: '', visit_days: [], is_active: true })
    if (r) { const { data } = await supabase.from('customers').select('id,name').eq('route_id', r.id).order('visit_order'); setStops(data ?? []) }
  }
  const move = (i: number, d: number) => setStops((s) => { const n = [...s]; const [x] = n.splice(i, 1); n.splice(i + d, 0, x); return n })
  const save = async () => {
    if (!f.name.trim() || !f.branch_id) return toast.error('اكتب اسم الخط واختر الفرع')
    if (!f.visit_days.length) return toast.error('اختر يوماً واحداً على الأقل')
    setBusy(true)
    const row = { name: f.name.trim(), branch_id: f.branch_id, rep_id: f.rep_id || null, visit_days: f.visit_days, is_active: f.is_active }
    const res = f.id ? await supabase.from('sales_routes').update(row).eq('id', f.id).select('id').single() : await supabase.from('sales_routes').insert(row).select('id').single()
    const e2 = res.error ? null : (await supabase.rpc('fn_set_route_customers', { p_route: res.data!.id, p_customers: stops.map((s) => s.id) })).error
    setBusy(false)
    if (res.error || e2) return toast.error(errMsg(res.error ?? e2))
    toast.success('تم حفظ الخط'); setF(null)
    ;['sales-routes', 'route-sheet', 'route-customers-pick'].forEach((k) => qc.invalidateQueries({ queryKey: [k] }))
  }
  const found = q.trim().length >= 2 ? (customers ?? []).filter((c) => !stops.some((s) => s.id === c.id) && `${c.name} ${c.address ?? ''}`.toLowerCase().includes(q.trim().toLowerCase())).slice(0, 15) : []
  const cols: Column<any>[] = [
    { key: 'name', header: 'الخط', render: (r) => <b>{r.name}</b> }, { key: 'rep', header: 'المندوب', render: (r) => r.rep?.full_name ?? <span className="text-amber-700">بلا مندوب</span> },
    { key: 'days', header: 'الأيام', render: (r) => r.visit_days.map((d: number) => DAYS[d]).join('، ') }, { key: 'c', header: 'العملاء', render: (r) => fmtNum(r.customers?.[0]?.count ?? 0) },
    { key: 'branch', header: 'الفرع', render: (r) => r.branch?.name }, { key: 'is_active', header: 'الحالة', render: (r) => <Badge tone={r.is_active ? 'green' : 'gray'}>{r.is_active ? 'نشط' : 'موقوف'}</Badge> },
  ]
  return (
    <>
      {manage && <div className="mb-3 flex justify-end"><Button onClick={() => open()}><Plus className="h-4 w-4" /> خط جديد</Button></div>}
      <DataTable columns={cols} rows={data} loading={isLoading} onRowClick={manage ? open : undefined} empty="لا توجد خطوط توزيع بعد" />
      <Modal open={!!f} onClose={() => setF(null)} size="lg" title={f?.id ? 'تعديل الخط' : 'خط توزيع جديد'} footer={<><Button variant="secondary" onClick={() => setF(null)}>إلغاء</Button><Button loading={busy} onClick={save}>حفظ</Button></>}>
        {f && <>
          <div className="grid gap-3 sm:grid-cols-3">
            <Field label="اسم الخط *"><Input value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} /></Field>
            <Field label="المندوب"><Select value={f.rep_id} onChange={(e) => setF({ ...f, rep_id: e.target.value })}><option value="">— اختر —</option>{employees?.map((e: any) => <option key={e.id} value={e.id}>{e.full_name}</option>)}</Select></Field>
            <Field label="الفرع *"><BranchSelect value={f.branch_id} onChange={(v) => setF({ ...f, branch_id: v })} /></Field>
          </div>
          <div className="mt-3 text-xs font-semibold text-stone-600">أيام الزيارة *</div>
          <div className="mt-1 flex flex-wrap gap-2">{DAYS.map((d, i) => { const on = f.visit_days.includes(i); return <button key={d} type="button" aria-pressed={on} onClick={() => setF({ ...f, visit_days: on ? f.visit_days.filter((x: number) => x !== i) : [...f.visit_days, i].sort() })} className={`rounded-full border px-3 py-1.5 text-sm ${on ? 'border-brand-700 bg-brand-700 text-cream-50' : 'border-cream-300 text-stone-600'}`}>{d}</button> })}</div>
          <Field label="إضافة عميل للخط" className="mt-4"><Input placeholder="ابحث بالاسم أو العنوان" value={q} onChange={(e) => setQ(e.target.value)} /></Field>
          {found.length > 0 && <div className="mt-1 max-h-40 overflow-y-auto rounded-lg border border-cream-300">{found.map((c) => <button key={c.id} type="button" className="flex w-full justify-between gap-2 px-3 py-2 text-start text-sm hover:bg-brand-50" onClick={() => { setStops([...stops, { id: c.id, name: c.name }]); setQ('') }}><span>{c.name}</span>{c.route_id && c.route_id !== f.id && <span className="text-xs text-amber-700">ينتقل من {c.route?.name ?? 'خط آخر'}</span>}</button>)}</div>}
          <ol className="mt-3 space-y-1.5">{stops.map((s, i) => (
            <li key={s.id} className="flex items-center gap-2 rounded-lg bg-cream-50 px-3 py-2 text-sm"><span className="w-5 text-xs text-stone-500">{i + 1}</span><span className="min-w-0 flex-1 truncate">{s.name}</span>
              <button type="button" aria-label={`تقديم ${s.name}`} disabled={!i} className="p-1 disabled:opacity-30" onClick={() => move(i, -1)}><ArrowUp className="h-4 w-4" /></button>
              <button type="button" aria-label={`تأخير ${s.name}`} disabled={i === stops.length - 1} className="p-1 disabled:opacity-30" onClick={() => move(i, 1)}><ArrowDown className="h-4 w-4" /></button>
              <button type="button" aria-label={`إزالة ${s.name}`} className="p-1 text-red-600" onClick={() => setStops(stops.filter((x) => x.id !== s.id))}><X className="h-4 w-4" /></button></li>))}</ol>
          <label className="mt-3 flex items-center gap-2 text-sm"><input type="checkbox" className="h-5 w-5 accent-brand-700" checked={f.is_active} onChange={(e) => setF({ ...f, is_active: e.target.checked })} /> الخط نشط</label>
        </>}
      </Modal>
    </>
  )
}

function Performance() {
  const now = new Date()
  const [from, setFrom] = useState(toISODate(new Date(now.getFullYear(), now.getMonth(), 1)))
  const [to, setTo] = useState(toISODate(now))
  const { data, isLoading } = useQuery({ queryKey: ['rep-performance', from, to], queryFn: async () => { const { data, error } = await supabase.rpc('fn_rep_performance', { p_from: from, p_to: to }); if (error) throw error; return (data ?? []) as any[] } })
  return (
    <>
      <div className="mb-4 flex gap-2"><Input type="date" value={from} onChange={(e) => setFrom(e.target.value)} className="w-40" /><Input type="date" value={to} onChange={(e) => setTo(e.target.value)} className="w-40" /></div>
      <DataTable rows={data} loading={isLoading} rowKey={(r: any) => r.rep_id} empty="لا يوجد مندوبون. عيّن مندوباً لخط، أو أنشئ مستخدماً بدور «مندوب مبيعات»" columns={[
        { key: 'rep_name', header: 'المندوب', render: (r: any) => <b>{r.rep_name}</b> }, { key: 'customers', header: 'عملاؤه', render: (r: any) => fmtNum(r.customers) }, { key: 'visits', header: 'الزيارات', render: (r: any) => fmtNum(r.visits) },
        { key: 'orders', header: 'الطلبات', render: (r: any) => `${fmtNum(r.orders)} · ${fmtMoney(r.orders_total, false)}` }, { key: 'sales_total', header: 'الفواتير', render: (r: any) => `${fmtNum(r.invoices)} · ${fmtMoney(r.sales_total, false)}` },
        { key: 'collected', header: 'التحصيل', render: (r: any) => <b className="text-emerald-700">{fmtMoney(r.collected)}</b> }] as Column<any>[]} />
    </>
  )
}
