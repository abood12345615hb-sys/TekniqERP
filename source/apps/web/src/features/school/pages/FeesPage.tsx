import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { Plus, Printer, Trash2 } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { askConfirm } from '@/store/confirm.store'
import { useDeleteRecord, useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate, fmtMoney, sumBy } from '@/lib/formatters'
import { CrudPage } from '@/components/shared/CrudPage'
import { PageHeader } from '@/components/shared/PageHeader'
import { Panel } from '@/components/shared/Panel'
import { DataTable } from '@/components/data/DataTable'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Badge } from '@/components/ui/Badge'
import { Tabs } from '@/components/ui/Tabs'
import { Field, Input, Select } from '@/components/ui/Field'
import { FEE_KEYS } from '../components/ChargesTable'
import { NeedYear, SectionSelect } from '../components/bits'
import { FEE_KIND, must, useCurrentYear, useGrades } from '../data'

type T = 'late' | 'issue' | 'plans' | 'disc' | 'policy' | 'types'
export default function FeesPage() { return <NeedYear><Inner /></NeedYear> }
function Inner() {
  const { year } = useCurrentYear(); const [tab, setTab] = useState<T>('late')
  return (<>
    <Tabs tabs={[['late', 'المتأخرات'], ['issue', 'إصدار الرسوم'], ['plans', 'خطط الرسوم'], ['disc', 'الخصومات والمنح'], ['policy', 'خصم الإخوة'], ['types', 'أنواع الرسوم']] as const} value={tab} onChange={setTab} />
    {tab === 'late' && <Arrears yearId={year!.id} />}
    {tab === 'issue' && <Issue yearId={year!.id} yearName={year!.name} />}
    {tab === 'plans' && <Plans yearId={year!.id} start={year!.start_date} />}
    {tab === 'disc' && <Discounts yearId={year!.id} />}
    {tab === 'policy' && <CrudPage key="po" title="خصم الإخوة" subtitle="يُطبَّق تلقائياً عند إصدار الرسوم، ويأخذ الطالب أعلى نسبة تنطبق على ترتيبه بين إخوته" table="discount_policies" module="fees" filter={{ kind: 'sibling' }} fixed={{ kind: 'sibling' }} canDelete
      columns={[{ key: 'name', label: 'الاسم' }, { key: 'sibling_order', label: 'من الابن رقم' }, { key: 'pct', label: 'الخصم', render: (r) => `${Number(r.pct)}%` }, { key: 'applies_to_fee_kind', label: 'على رسوم', render: (r) => FEE_KIND[r.applies_to_fee_kind] ?? 'الكل' }, { key: 'is_active', label: 'الحالة' }]}
      fields={[{ name: 'name', label: 'الاسم', required: true, default: 'خصم الأخ الثاني' }, { name: 'sibling_order', label: 'من الابن رقم', type: 'number', required: true, default: 2 }, { name: 'pct', label: 'النسبة %', type: 'number', required: true }, { name: 'applies_to_fee_kind', label: 'على رسوم', type: 'select', default: 'tuition', options: Object.entries(FEE_KIND).map(([value, label]) => ({ value, label })) }, { name: 'is_active', label: 'نشط', type: 'checkbox' }]} />}
    {tab === 'types' && <CrudPage key="ty" title="أنواع الرسوم" subtitle="النوع بلا ضريبة معفى. إن اخترت ضريبة فالمبالغ التي تكتبها شاملة لها" table="fee_types" module="fees" select="*,tax:tax_rates(name,rate)" orderBy="name" ascending searchKeys={['name', 'code']}
      columns={[{ key: 'name', label: 'الاسم' }, { key: 'kind', label: 'التصنيف', render: (r) => FEE_KIND[r.kind] }, { key: 'tax', label: 'الضريبة', render: (r) => (Number(r.tax?.rate) > 0 ? `${Number(r.tax.rate)}% شاملة` : 'معفى') }, { key: 'is_active', label: 'الحالة' }]}
      fields={[{ name: 'code', label: 'الرمز', required: true }, { name: 'name', label: 'الاسم', required: true }, { name: 'kind', label: 'التصنيف', type: 'select', required: true, options: Object.entries(FEE_KIND).map(([value, label]) => ({ value, label })) }, { name: 'tax_rate_id', label: 'الضريبة', type: 'select', optionsFrom: { table: 'tax_rates', filter: { is_active: true } } }, { name: 'is_active', label: 'نشط', type: 'checkbox' }]} />}
  </>)
}

function Arrears({ yearId }: { yearId: string }) {
  const nav = useNavigate(); const run = useRun(); const { can } = usePermission()
  const { data, isLoading } = useQuery({ queryKey: ['arrears', yearId], queryFn: () => must(supabase.from('v_guardian_aging').select('*').order('total_due', { ascending: false }).limit(1000)) as Promise<any[]> })
  const { data: home } = useQuery({ queryKey: ['school-home', 'fees'], queryFn: async () => { const { data, error } = await supabase.rpc('school_dashboard', { p_branch: null }); if (error) throw error; return data as any } })
  return (<>
    <PageHeader title="المتأخرات" subtitle={data ? `${data.length === 1000 ? 'أعلى 1000' : data.length} أسرة · ${fmtMoney(sumBy(data, 'total_due'))}` : undefined} actions={<>{can('messaging', 'create') && <Button variant="secondary" onClick={() => run(supabase.rpc('queue_fee_reminders', { p_days_before: 3 }), { success: (n) => `أُرسل ${n} تذكير إلى البوابة` })}>تذكير في البوابة</Button>}<Button variant="secondary" onClick={() => window.print()}><Printer className="h-4 w-4" /> طباعة</Button></>} />
    {Number(home?.to_recognize) > 0 && can('fees', 'create') && <div className="card mb-4 flex flex-wrap items-center justify-between gap-3 p-4 text-sm"><span>{home.to_recognize} قسط حان موعده ولم يُرحَّل إلى الإيرادات بعد.</span><Button size="sm" onClick={() => run(supabase.rpc('recognize_fee_revenue', {}), { success: (n) => `رُحّل ${n} قسط إلى الإيرادات`, keys: ['school-home', 'journal'] })}>ترحيل الإيراد</Button></div>}
    <div id="report-print"><DataTable loading={isLoading} rows={(data ?? []).map((r) => ({ ...r, id: r.guardian_id }))} onRowClick={(r: any) => nav(`/school/guardians/${r.guardian_id}`)} columns={[{ key: 'n', header: 'ولي الأمر', render: (r: any) => <><b>{r.guardian_name}</b><span className="block text-xs"><bdi dir="ltr">{r.guardian_phone}</bdi></span></> }, { key: 'a', header: 'حتى 30 يوماً', render: (r: any) => fmtMoney(r.b_0_30, false) }, { key: 'b', header: '31-60', render: (r: any) => fmtMoney(r.b_31_60, false) }, { key: 'c', header: '61-90', render: (r: any) => fmtMoney(r.b_61_90, false) }, { key: 'd', header: 'أكثر من 90', render: (r: any) => <span className={Number(r.b_90_plus) ? 'font-bold text-red-700' : ''}>{fmtMoney(r.b_90_plus, false)}</span> }, { key: 't', header: 'الإجمالي', render: (r: any) => <b>{fmtMoney(r.total_due)}</b> }]} /></div>
  </>)
}

function Issue({ yearId, yearName }: { yearId: string; yearName: string }) {
  const run = useRun(); const { can } = usePermission(); const { data: grades } = useGrades()
  const { data: plans } = useQuery({ queryKey: ['fee_plans', yearId], queryFn: () => must(supabase.from('fee_plans').select('id,grade_id,track,items:fee_plan_items(amount)').eq('academic_year_id', yearId).eq('is_active', true)) as Promise<any[]> })
  const [g, setG] = useState(''); const [s, setS] = useState(''); const [pre, setPre] = useState<any>(null); const [busy, setBusy] = useState(false)
  const has = (id: string) => (plans ?? []).find((p) => p.grade_id === id && p.track === 'general' && p.items.length)
  const args = { p_year: yearId, p_grade: g, p_section: s || null, p_track: 'general' }
  const preview = async () => { setBusy(true); const { data, error } = await supabase.rpc('generate_charges_bulk', { ...args, p_dry: true }); setBusy(false); if (error) return void run(Promise.resolve({ data: null, error })); setPre(data) }
  const go = async () => { if (!(await askConfirm({ title: `إصدار رسوم ${pre.issued} طالب؟`, description: `بصافي ${fmtMoney(pre.net)}. تُسجَّل الأقساط وقيودها المحاسبية على أولياء الأمور.`, confirmLabel: 'إصدار' }))) return; setBusy(true); await run(supabase.rpc('generate_charges_bulk', args), { success: (r) => `صدرت رسوم ${r.issued} طالب`, keys: FEE_KEYS, done: () => setPre(null) }); setBusy(false) }
  if (!can('fees', 'create')) return <div className="card p-10 text-center text-sm">الإصدار لمحاسب الرسوم</div>
  return (<><PageHeader title="إصدار الرسوم" subtitle={yearName} />
    <div className="card mx-auto max-w-xl space-y-4 p-5">
      <div className="grid grid-cols-2 gap-3"><Field label="الصف"><Select value={g} onChange={(e) => { setG(e.target.value); setS(''); setPre(null) }}><option value="">— اختر —</option>{(grades ?? []).map((x) => <option key={x.id} value={x.id} disabled={!has(x.id)}>{x.name}{has(x.id) ? '' : ' (بلا خطة)'}</option>)}</Select></Field><Field label="الشعبة"><SectionSelect yearId={yearId} gradeId={g || 'x'} value={s} onChange={(v) => { setS(v); setPre(null) }} all="كل الشعب" /></Field></div>
      {!pre ? <Button className="w-full" loading={busy} disabled={!g} onClick={preview}>معاينة</Button> : <>
        <div className="grid grid-cols-2 gap-2 text-center text-sm sm:grid-cols-4">{[['طلاب ستصدر لهم', pre.issued], ['صدرت سابقاً', pre.skipped], ['الخصومات', fmtMoney(pre.discount)], ['الصافي', fmtMoney(pre.net)]].map(([l, v]) => <div key={l as string} className="rounded-lg bg-cream-100 p-3"><div className="text-xs text-stone-500">{l}</div><b>{v}</b></div>)}</div>
        <Button size="lg" className="w-full" loading={busy} disabled={!pre.issued} onClick={go}>{pre.issued ? 'إصدار الرسوم' : 'لا أحد ينتظر الإصدار'}</Button></>}
      <p className="text-sm leading-7 text-stone-600">من صدرت رسومه يُتخطى، فيمكنك الإعادة بعد كل دفعة تسجيل. خصم الإخوة والمنح المعتمدة تُحسب هنا. القسط يصبح إيراداً يوم استحقاقه.</p>
    </div></>)
}

function Plans({ yearId, start }: { yearId: string; start: string }) {
  const run = useRun(); const del = useDeleteRecord(); const { can } = usePermission(); const { data: grades } = useGrades()
  const { data } = useQuery({ queryKey: ['fee_plans', yearId, 'full'], queryFn: () => must(supabase.from('fee_plans').select('*,grade:grades(name,sort_order),items:fee_plan_items(*,type:fee_types(name))').eq('academic_year_id', yearId)) as Promise<any[]> })
  const [item, setItem] = useState<any>(null); const [copy, setCopy] = useState<any>(null); const [g, setG] = useState('')
  const rows = [...(data ?? [])].sort((a, b) => (a.grade?.sort_order ?? 0) - (b.grade?.sort_order ?? 0)); const free = (grades ?? []).filter((x) => !rows.some((r) => r.grade_id === x.id)); const edit = can('fees', 'update')
  const K = ['fee_plans']
  const copyTo = async () => { const { data: p, error } = await supabase.from('fee_plans').insert(copy.to.map((id: string) => ({ academic_year_id: yearId, grade_id: id, name: grades?.find((x) => x.id === id)?.name }))).select('id'); if (error) return void run(Promise.resolve({ data: null, error })); await run(supabase.from('fee_plan_items').insert((p ?? []).flatMap((x) => copy.from.items.map((i: any) => ({ plan_id: x.id, fee_type_id: i.fee_type_id, amount: i.amount, installments_count: i.installments_count, first_due_date: i.first_due_date, interval_months: i.interval_months })))), { success: 'نُسخت الخطة', keys: K, done: () => setCopy(null) }) }
  return (<><PageHeader title="خطط الرسوم" subtitle="رسوم كل صف وعدد أقساطها. تعديل الخطة لا يغيّر ما صدر" actions={can('fees', 'create') && free.length > 0 && <><Select value={g} onChange={(e) => setG(e.target.value)}><option value="">— صف جديد —</option>{free.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select><Button disabled={!g} onClick={() => run(supabase.from('fee_plans').insert({ academic_year_id: yearId, grade_id: g, name: grades?.find((x) => x.id === g)?.name }), { success: 'أُنشئت الخطة', keys: K, done: () => setG('') })}><Plus className="h-4 w-4" /> خطة</Button></>} />
    <div className="grid gap-4 lg:grid-cols-2">{rows.map((p) => <Panel key={p.id} title={p.grade?.name} subtitle={fmtMoney(sumBy(p.items, 'amount'))} actions={edit && <>{p.items.length > 0 && free.length > 0 && <button className="text-xs font-semibold text-brand-700 underline" onClick={() => setCopy({ from: p, to: [] })}>نسخ لصفوف أخرى</button>}<Button size="sm" onClick={() => setItem({ plan_id: p.id, amount: '', installments_count: 1, interval_months: 1, first_due_date: start, fee_type_id: '' })}>بند</Button></>}>
      {p.items.map((i: any) => <div key={i.id} className="flex items-center justify-between gap-3 border-b border-cream-200 py-2.5 text-sm last:border-0"><button disabled={!edit} className="text-start" onClick={() => setItem(i)}><b>{i.type?.name}</b><span className="block text-xs text-stone-500">{i.installments_count > 1 ? `${i.installments_count} أقساط كل ${i.interval_months} شهر، أولها` : 'دفعة واحدة'} {fmtDate(i.first_due_date)}</span></button><span className="flex items-center gap-3"><b>{fmtMoney(i.amount)}</b>{can('fees', 'delete') && <button aria-label="حذف البند" className="text-red-600" onClick={() => del('حذف البند من الخطة؟', () => supabase.from('fee_plan_items').delete().eq('id', i.id), { keys: K })}><Trash2 className="h-4 w-4" /></button>}</span></div>)}
      {!p.items.length && <div className="py-4 text-center text-sm text-stone-500">أضف البنود: دراسية، كتب...</div>}</Panel>)}{!rows.length && <div className="card p-10 text-center text-sm text-stone-500 lg:col-span-2">لا خطط بعد. اختر صفاً وابدأ، ثم انسخها لبقية الصفوف</div>}</div>
    {item && <ItemDialog i={item} onClose={() => setItem(null)} run={run} />}
    {copy && <Modal open onClose={() => setCopy(null)} title={`نسخ خطة ${copy.from.grade?.name}`} footer={<><Button variant="secondary" onClick={() => setCopy(null)}>إلغاء</Button><Button disabled={!copy.to.length} onClick={copyTo}>نسخ إلى {copy.to.length} صف</Button></>}><div className="grid grid-cols-2 gap-2">{free.map((x) => <label key={x.id} className="flex items-center gap-2 text-sm"><input type="checkbox" className="h-5 w-5 accent-brand-700" checked={copy.to.includes(x.id)} onChange={(e) => setCopy({ ...copy, to: e.target.checked ? [...copy.to, x.id] : copy.to.filter((v: string) => v !== x.id) })} />{x.name}</label>)}</div></Modal>}
  </>)
}
function ItemDialog({ i, onClose, run }: any) {
  const [f, setF] = useState({ ...i }); const t = (k: string) => (e: any) => setF({ ...f, [k]: e.target.value })
  const { data: types } = useQuery({ queryKey: ['fee_types'], queryFn: () => must(supabase.from('fee_types').select('id,name,kind').eq('is_active', true).order('name')) as Promise<any[]> })
  const n = Number(f.installments_count) || 1; const ft = f.fee_type_id || types?.find((x) => x.kind === 'tuition')?.id || ''
  const save = () => { if (!ft || !(Number(f.amount) > 0) || !f.first_due_date) return toast.error('أكمل النوع والمبلغ وتاريخ الاستحقاق'); const p = { plan_id: f.plan_id, fee_type_id: ft, amount: Number(f.amount), installments_count: n, interval_months: Number(f.interval_months) || 1, first_due_date: f.first_due_date }; void run(i.id ? supabase.from('fee_plan_items').update(p).eq('id', i.id) : supabase.from('fee_plan_items').insert(p), { success: 'تم الحفظ', keys: ['fee_plans'], done: onClose }) }
  return <Modal open onClose={onClose} title="بند رسوم" footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button onClick={save}>حفظ</Button></>}><div className="grid grid-cols-2 gap-3"><Field label="النوع *"><Select value={ft} onChange={t('fee_type_id')}>{(types ?? []).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select></Field><Field label="المبلغ السنوي *"><Input type="number" min={0} step="any" value={f.amount} onChange={t('amount')} /></Field><Field label="عدد الأقساط"><Input type="number" min={1} max={24} value={f.installments_count} onChange={t('installments_count')} /></Field><Field label="كل كم شهر"><Input type="number" min={1} max={12} value={f.interval_months} onChange={t('interval_months')} /></Field><Field label="أول استحقاق *" className="col-span-2"><Input type="date" value={f.first_due_date} onChange={t('first_due_date')} /></Field></div>{n > 1 && Number(f.amount) > 0 && <p className="mt-3 text-sm text-stone-600">{n} أقساط، كل قسط {fmtMoney(Number(f.amount) / n)}</p>}</Modal>
}
function Discounts({ yearId }: { yearId: string }) {
  const run = useRun(); const nav = useNavigate(); const { can } = usePermission()
  const { data, isLoading } = useQuery({ queryKey: ['pending-discounts', yearId], queryFn: () => must(supabase.from('student_discounts').select('*,student:students(full_name)').eq('academic_year_id', yearId).order('created_at', { ascending: false }).limit(1000)) as Promise<any[]> })
  const set = (id: string, status: string) => run(supabase.from('student_discounts').update({ status }).eq('id', id), { success: 'تم', keys: FEE_KEYS })
  return (<><PageHeader title="الخصومات والمنح" subtitle="تُضاف من ملف الطالب، وتُعتمد هنا قبل إصدار رسومه" />
    <DataTable loading={isLoading} rows={data ?? []} onRowClick={(r: any) => nav(`/school/students/${r.student_id}`)} columns={[{ key: 's', header: 'الطالب', render: (r: any) => <b>{r.student?.full_name}</b> }, { key: 'v', header: 'الخصم', render: (r: any) => (Number(r.pct) ? `${Number(r.pct)}%` : fmtMoney(r.fixed_amount)) }, { key: 'k', header: 'على', render: (r: any) => FEE_KIND[r.applies_to_fee_kind] ?? 'الكل' }, { key: 'n', header: 'السبب', render: (r: any) => r.note ?? '—' },
      { key: 'st', header: 'الحالة', render: (r: any) => (r.status === 'pending' && can('fees', 'approve') ? <span className="flex gap-2" onClick={(e) => e.stopPropagation()}><Button size="sm" onClick={() => set(r.id, 'approved')}>اعتماد</Button><Button size="sm" variant="ghost" onClick={() => set(r.id, 'rejected')}>رفض</Button></span> : <Badge tone={r.status === 'approved' ? 'green' : r.status === 'rejected' ? 'red' : 'amber'}>{r.status === 'approved' ? 'معتمد' : r.status === 'rejected' ? 'مرفوض' : 'بانتظار الاعتماد'}</Badge>) }]} /></>)
}
