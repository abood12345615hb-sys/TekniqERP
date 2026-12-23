import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { LogOut } from 'lucide-react'
import clsx from 'clsx'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { useRun } from '@/hooks/useRun'
import { fmtDate, fmtDateTime, fmtMoney, fmtNum, sumBy, toISODate } from '@/lib/formatters'
import { LangToggle } from '@/components/shared/LangToggle'
import { ThemeToggle } from '@/components/shared/ThemeToggle'
import { Panel } from '@/components/shared/Panel'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { StatusBadge } from '@/components/ui/Badge'
import { Skeleton } from '@/components/ui/Skeleton'
import { Field, Input, Textarea } from '@/components/ui/Field'
import { ChargesTable } from '../components/ChargesTable'
import { ATT, DAYS, RESULT, must } from '../data'

const PERMIT: Record<string, [string, any]> = { pending: ['بانتظار الموافقة', 'amber'], approved: ['موافق عليه', 'green'], rejected: ['مرفوض', 'red'], used: ['خرج', 'gray'] }
type T = 'home' | 'work' | 'plan' | 'result' | 'fees' | 'msg'
const Empty = ({ children }: { children: string }) => <div className="py-6 text-center text-sm text-stone-500">{children}</div>
/** بوابة ولي الأمر والطالب */
export default function PortalPage() {
  const me = useAuth((s) => s.profile); const out = useAuth((s) => s.signOut); const nav = useNavigate(); const p = me?.portal; const guardian = p?.kind === 'guardian'
  const [kid, setKid] = useState(''); const [tab, setTab] = useState<T>('home')
  const { data: kids, isLoading } = useQuery({ queryKey: ['portal', 'kids'], queryFn: async () => { const { data, error } = await supabase.rpc('portal_overview'); if (error) throw error; return data as any[] } })
  const id = kid || kids?.[0]?.student_id; const k = kids?.find((x) => x.student_id === id)
  const { data: c } = useQuery({ queryKey: ['portal', 'child', id], enabled: !!id, queryFn: async () => { const { data, error } = await supabase.rpc('portal_child', { p_student: id }); if (error) throw error; return data as any } })
  const tabs = ([['home', 'الرئيسية'], ['work', 'الواجبات'], ['plan', 'الجدول'], ['result', 'النتائج'], ...(guardian ? [['fees', 'الرسوم'], ['msg', 'الرسائل']] : [])] as [T, string][])
  return (
    <div className="min-h-screen bg-cream-100">
      <header className="bg-brand-900 text-cream-50"><div className="mx-auto max-w-3xl px-4 pb-3 pt-4"><div className="flex items-center justify-between gap-3"><div className="flex min-w-0 items-center gap-3">{p?.school?.logo_url && <img src={p.school.logo_url} alt="" className="h-10 w-10 rounded-lg bg-white object-contain p-1" />}<div className="min-w-0"><b className="block truncate">{p?.school?.name ?? 'بوابة المدرسة'}</b><span className="block truncate text-xs text-cream-300">{me?.full_name}</span></div></div><div className="flex items-center [&_button]:!text-cream-100"><ThemeToggle /><LangToggle /><button aria-label="خروج" className="rounded-xl p-2" onClick={async () => { await out(); nav('/login') }}><LogOut className="h-5 w-5" /></button></div></div>
        {(kids?.length ?? 0) > 1 && <div className="mt-3 flex gap-2 overflow-x-auto pb-1">{kids!.map((x) => <button key={x.student_id} onClick={() => setKid(x.student_id)} className={clsx('min-h-10 shrink-0 rounded-full px-4 text-sm font-semibold', x.student_id === id ? 'bg-gold-300 text-brand-950' : 'bg-white/10')}>{x.name.split(' ')[0]}</button>)}</div>}</div></header>
      <nav className="sticky top-0 z-10 border-b border-cream-300 bg-surface"><div className="mx-auto flex max-w-3xl overflow-x-auto px-2">{tabs.map(([t, l]) => <button key={t} aria-current={tab === t} onClick={() => setTab(t)} className={clsx('min-h-12 shrink-0 grow border-b-2 px-2.5 text-[13px] sm:px-4 sm:text-sm font-semibold', tab === t ? 'border-gold-500 text-brand-800' : 'border-transparent text-stone-500')}>{l}</button>)}</div></nav>
      <main className="mx-auto max-w-3xl space-y-4 p-4 pb-16">
        {tab === 'msg' ? <Messages /> : isLoading || (id && !c) ? <Skeleton className="h-64 w-full" /> : !k ? <div className="card p-10 text-center text-sm">لا يوجد أبناء مسجلون على هذا الحساب. راجع إدارة المدرسة.</div> :
          tab === 'home' ? <Home k={k} c={c} guardian={guardian} go={setTab} /> : tab === 'work' ? <Work c={c} id={id!} /> : tab === 'plan' ? <Plan c={c} /> : tab === 'result' ? <ResultsTab c={c} /> : <Fees c={c} phone={p?.school?.phone ?? undefined} />}
      </main>
    </div>)
}
function Home({ k, c, guardian, go }: { k: any; c: any; guardian: boolean; go: (t: T) => void }) {
  const [ask, setAsk] = useState(false); const e = c.enrollment; const today = c.timetable.filter((s: any) => s.day === new Date().getDay()); const late = c.fees.filter((f: any) => f.due_date < toISODate(new Date()) && ['open', 'partial'].includes(f.status)); const due = c.assignments.filter((a: any) => !a.submitted_at && (!a.due || a.due >= toISODate(new Date())))
  return (<>
    <div className="card p-5"><b className="text-lg">{k.name}</b><div className="text-sm text-stone-600">{e ? `${e.grade}${e.section ? ` / ${e.section}` : ''} · ${e.year}` : 'غير مقيَّد'}{e?.homeroom && ` · رائد الصف ${e.homeroom}`}</div>
      <div className="mt-4 grid grid-cols-3 gap-2 text-center text-sm">{([['حضر', c.days_present], ['غاب', c.attendance.filter((a: any) => a.status === 'absent').length], ['تأخر', c.attendance.filter((a: any) => a.status === 'late').length]] as [string, number][]).map(([l, v]) => <div key={l} className="rounded-xl bg-cream-100 p-3"><b className="block text-lg">{fmtNum(v)}</b>{l}</div>)}</div></div>
    {late.length > 0 && <button className="card flex w-full items-center justify-between border-red-200 bg-red-50 p-4 text-start text-sm text-red-900" onClick={() => go('fees')}><span>رسوم متأخرة</span><b>{fmtMoney(late.reduce((s: number, f: any) => s + Number(f.net_amount) - Number(f.paid_amount), 0))}</b></button>}
    {due.length > 0 && <button className="card flex w-full items-center justify-between p-4 text-start text-sm" onClick={() => go('work')}><span>واجبات لم تُسلَّم</span><b>{due.length}</b></button>}
    <Panel title={`حصص اليوم · ${DAYS[new Date().getDay()]}`}>{today.map((s: any) => <div key={s.no} className="flex justify-between border-b border-cream-200 py-2.5 text-sm last:border-0"><b>{s.subject}</b><span className="text-stone-500" dir="ltr">{s.from}</span></div>)}{!today.length && <Empty>لا حصص اليوم</Empty>}</Panel>
    {c.transport && <Panel title="النقل المدرسي"><div className="space-y-1 text-sm"><div><b>{c.transport.route}</b>{c.transport.stop && ` · ${c.transport.stop}`}</div>{c.transport.pickup && <div>الصعود <span dir="ltr">{c.transport.pickup}</span></div>}{c.transport.dropoff && <div>النزول <span dir="ltr">{c.transport.dropoff}</span></div>}{c.transport.plate && <div>الحافلة <span dir="ltr">{c.transport.plate}</span></div>}</div></Panel>}
    {guardian && <Panel title="الاستئذان" actions={e && <Button size="sm" onClick={() => setAsk(true)}>طلب استئذان</Button>}>{c.permits.map((x: any) => <div key={x.id} className="flex items-center justify-between gap-3 border-b border-cream-200 py-2.5 text-sm last:border-0"><span>{fmtDate(x.date)} {x.time && <span dir="ltr">{x.time}</span>}<span className="block text-xs text-stone-500">{x.reason}</span></span><StatusBadge map={PERMIT} value={x.status} /></div>)}{!c.permits.length && <Empty>لا طلبات</Empty>}</Panel>}
    {c.attendance.length > 0 && <Panel title="الغياب والتأخر">{c.attendance.slice(0, 30).map((a: any) => <div key={a.date + a.status} className="flex justify-between border-b border-cream-200 py-2 text-sm last:border-0">{fmtDate(a.date)}<StatusBadge map={ATT} value={a.status} /></div>)}</Panel>}
    {c.behavior.length > 0 && <Panel title="ملاحظات سلوكية">{c.behavior.map((b: any, i: number) => <div key={i} className="border-b border-cream-200 py-2.5 text-sm last:border-0"><b>{b.category}</b> <span className="text-xs text-stone-500">{fmtDate(b.date)}</span>{b.action && <div className="text-stone-600">{b.action}</div>}</div>)}</Panel>}
    {ask && <ExitDialog id={k.student_id} name={k.name} onClose={() => setAsk(false)} />}
  </>)
}
function ExitDialog({ id, name, onClose }: { id: string; name: string; onClose: () => void }) {
  const run = useRun(); const [f, setF] = useState({ d: toISODate(new Date()), t: '', r: '' })
  return <Modal open onClose={onClose} title={`استئذان ${name}`} footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button onClick={() => (f.t && f.r.trim() ? run(supabase.rpc('request_exit', { p_student: id, p_date: f.d, p_time: f.t, p_reason: f.r }), { success: 'أُرسل الطلب إلى المدرسة', keys: ['portal'], done: onClose }) : toast.error('حدد وقت الخروج والسبب'))}>إرسال</Button></>}><div className="grid grid-cols-2 gap-3"><Field label="اليوم"><Input type="date" min={toISODate(new Date())} value={f.d} onChange={(e) => setF({ ...f, d: e.target.value })} /></Field><Field label="وقت الخروج *"><Input type="time" value={f.t} onChange={(e) => setF({ ...f, t: e.target.value })} /></Field><Field label="السبب *" className="col-span-2"><Input value={f.r} onChange={(e) => setF({ ...f, r: e.target.value })} /></Field></div></Modal>
}
function Work({ c, id }: { c: any; id: string }) {
  const run = useRun(); const [a, setA] = useState<any>(null); const [t, setT] = useState('')
  return <Panel title="الواجبات">{c.assignments.map((x: any) => <button key={x.id} className="block w-full border-b border-cream-200 py-3 text-start text-sm last:border-0" onClick={() => { setA(x); setT(x.answer ?? '') }}><span className="flex justify-between gap-3"><b>{x.title}</b><span className="shrink-0 text-xs font-semibold">{x.score != null ? `الدرجة ${Number(x.score)}` : x.submitted_at ? <span className="text-emerald-700">سُلّم</span> : x.due && x.due < toISODate(new Date()) ? <span className="text-red-700">فات موعده</span> : <span className="text-amber-700">مطلوب</span>}</span></span><span className="text-xs text-stone-500">{x.subject}{x.due && ` · حتى ${fmtDate(x.due)}`}</span></button>)}{!c.assignments.length && <Empty>لا واجبات</Empty>}
    {a && <Modal open onClose={() => setA(null)} title={a.title} footer={<><Button variant="secondary" onClick={() => setA(null)}>إغلاق</Button>{a.score == null && <Button onClick={() => (t.trim() ? run(supabase.rpc('submit_assignment', { p_assignment: a.id, p_student: id, p_answer: t }), { success: 'سُلّم الواجب', keys: ['portal'], done: () => setA(null) }) : toast.error('اكتب الإجابة'))}>تسليم</Button>}</>}><div className="space-y-3 text-sm">{a.description && <p className="whitespace-pre-wrap leading-7">{a.description}</p>}<Field label="الإجابة"><Textarea rows={6} disabled={a.score != null} value={t} onChange={(e) => setT(e.target.value)} /></Field>{a.feedback && <div className="rounded-lg bg-cream-100 p-3">ملاحظة المعلم: {a.feedback}</div>}</div></Modal>}</Panel>
}
const Plan = ({ c }: { c: any }) => !c.timetable.length ? <div className="card p-10 text-center text-sm">لم يُنشر الجدول بعد</div> : <>{[0, 1, 2, 3, 4, 5, 6].map((d) => { const l = c.timetable.filter((s: any) => s.day === d); return l.length > 0 && <Panel key={d} title={DAYS[d]}>{l.map((s: any) => <div key={s.no} className="flex justify-between gap-3 border-b border-cream-200 py-2 text-sm last:border-0"><span><b>{s.subject}</b><span className="block text-xs text-stone-500">{[s.teacher, s.room].filter(Boolean).join(' · ')}</span></span><span dir="ltr" className="text-stone-500">{s.from} - {s.to}</span></div>)}</Panel> })}</>
const ResultsTab = ({ c }: { c: any }) => !c.results.length ? <div className="card p-10 text-center text-sm">لم تُنشر نتائج بعد</div> : <>{c.results.map((r: any) => <Panel key={r.term_id} title={`${r.term} · ${r.year}`} actions={<StatusBadge map={RESULT} value={r.status} />}><div className="mb-3 flex justify-between rounded-xl bg-cream-100 p-3 font-bold"><span>{[`${Number(r.percentage)}%`, r.letter].filter(Boolean).join(' · ')}</span><span>الترتيب {r.rank}</span></div>{r.subjects.map((s: any) => <div key={s.subject} className="flex justify-between border-b border-cream-200 py-2 text-sm last:border-0">{s.subject}<b>{Number(s.score)} <span className="font-normal text-stone-500">من {Number(s.max)}</span></b></div>)}</Panel>)}</>
function Fees({ c, phone }: { c: any; phone?: string }) {
  const open = c.fees.filter((f: any) => ['open', 'partial'].includes(f.status))
  return <><div className="card grid grid-cols-2 gap-2 p-4 text-center text-sm"><div><b className="block text-lg text-emerald-700">{fmtMoney(sumBy(c.fees, 'paid_amount'))}</b>المسدد</div><div><b className="block text-lg">{fmtMoney(open.reduce((s: number, f: any) => s + Number(f.net_amount) - Number(f.paid_amount), 0))}</b>المتبقي</div></div><Panel title="الأقساط" pad={false}><ChargesTable rows={c.fees} hideStudent readOnly /></Panel>{phone && <p className="text-center text-sm text-stone-600">للسداد أو الاستفسار: <a dir="ltr" className="font-semibold" href={`tel:${phone}`}>{phone}</a></p>}</>
}
function Messages() {
  const { data } = useQuery({ queryKey: ['portal', 'msg'], queryFn: () => must(supabase.from('message_outbox').select('id,body,queued_at').order('queued_at', { ascending: false }).limit(100)) as Promise<any[]> })
  return <Panel title="رسائل المدرسة">{(data ?? []).map((m) => <div key={m.id} className="border-b border-cream-200 py-3 text-sm last:border-0"><p className="whitespace-pre-wrap leading-7">{String(m.body).replace(/\d{4}-\d\d-\d\d/g, (x) => fmtDate(x))}</p><span className="text-xs text-stone-500">{fmtDateTime(m.queued_at)}</span></div>)}{data && !data.length && <Empty>لا رسائل</Empty>}</Panel>
}
