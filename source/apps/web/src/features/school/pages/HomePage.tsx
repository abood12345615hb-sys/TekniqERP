import { Link } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { AlertTriangle, Banknote, BookOpenCheck, CalendarDays, ClipboardCheck, DoorOpen, FileInput, GraduationCap, UserPlus, Users, type LucideIcon } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { useAuth } from '@/store/auth.store'
import { usePermission } from '@/hooks/usePermission'
import { fmtMoney, fmtNum } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { Panel } from '@/components/shared/Panel'
import { StatCard } from '@/components/shared/StatCard'
import { DAYS, must, useMyTeaching, usePeriods, useSections, useYears } from '../data'

/** رئيسية المدرسة: كل موظف يرى ما يخصه حسب صلاحياته */
export default function HomePage() {
  const { can } = usePermission(); const profile = useAuth((s) => s.profile)
  const { data: d, isLoading } = useQuery({ queryKey: ['school-home'], queryFn: async () => { const { data, error } = await supabase.rpc('school_dashboard', { p_branch: null }); if (error) throw error; return data as any } })
  const { data: years } = useYears(); const year = years?.find((y) => y.is_current)
  const todo = d ? ([[d.no_section, 'طالب بلا شعبة', '/school/students?none=1', Users], [d.admissions_new, 'طلب قبول ينتظر', '/school/admissions', FileInput], [d.exit_pending, 'طلب استئذان ينتظر', '/school/attendance', DoorOpen], [d.discounts_pending, 'خصم ينتظر الاعتماد', '/school/fees', Banknote]] as [number, string, string, LucideIcon][]).filter((x) => Number(x[0]) > 0) : []
  const quick = ([['students', 'create', 'تسجيل طالب', '/school/students', UserPlus], ['fees', 'create', 'تحصيل رسوم', '/school/guardians', Banknote], ['attendance_students', 'create', 'تحضير الطلاب', '/school/attendance', ClipboardCheck], ['marks', 'approve', 'اعتماد الدرجات', '/school/marks', BookOpenCheck], ['timetable', 'update', 'الجدول', '/school/timetable', CalendarDays]] as [string, string, string, string, LucideIcon][]).filter((q) => can(q[0], q[1]))
  const pct = Number(d?.fees_net) > 0 ? Math.round((Number(d.fees_paid) / Number(d.fees_net)) * 100) : 0
  const max = Math.max(1, ...(d?.months ?? []).map((m: any) => Number(m.paid)))
  return (
    <>
      <PageHeader title={`أهلاً ${profile?.full_name ?? ''}`} subtitle={d?.year ? `العام ${d.year}` : undefined} />
      {d && !d.ready && <div className="card mb-4 flex flex-wrap items-center justify-between gap-3 border-amber-300 p-5"><span><b>المدرسة غير مجهّزة بعد.</b> أنشئ العام والصفوف والشعب والمواد بخطوة واحدة.</span>{can('academic', 'create') && <Link className="btn-primary rounded-xl bg-brand-800 px-4 py-2 text-sm font-semibold text-white" to="/school/setup">ابدأ الإعداد</Link>}</div>}
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        {can('students') && <StatCard label="الطلاب المقيّدون" icon={GraduationCap} value={fmtNum(d?.students ?? 0)} loading={isLoading} />}
        {can('attendance_students') && <StatCard label="غياب اليوم" tone="red" icon={AlertTriangle} value={fmtNum(d?.absent_today ?? 0)} sub={d ? `حُضِّر ${fmtNum(d.marked_today)} · متأخر ${fmtNum(d.late_today)}` : undefined} loading={isLoading} />}
        {can('fees') && <><StatCard label="المحصّل من الرسوم" tone="green" value={fmtMoney(d?.fees_paid ?? 0)} sub={`${pct}% من ${fmtMoney(d?.fees_net ?? 0)}`} loading={isLoading} /><StatCard label="رسوم متأخرة" tone="red" value={fmtMoney(d?.fees_overdue ?? 0)} sub={`يستحق خلال 30 يوماً ${fmtMoney(d?.due_30 ?? 0)}`} loading={isLoading} /></>}
      </div>
      {quick.length > 0 && <div className="mt-4 flex flex-wrap gap-2">{quick.map(([m, , l, to, I]) => <Link key={m} to={to} className="card card-hover flex items-center gap-2 px-4 py-3 text-sm font-semibold"><I className="h-4 w-4 text-gold-600" />{l}</Link>)}</div>}
      <div className="mt-4 grid gap-4 lg:grid-cols-2">
        {profile?.employee_id && year && <MyDay yearId={year.id} />}
        {todo.length > 0 && <Panel title="ينتظر إجراءً">{todo.map(([n, l, to, I]) => <Link key={l} to={to} className="flex items-center gap-3 border-b border-cream-200 py-3 text-sm last:border-0"><I className="h-4 w-4 text-gold-600" /><b>{fmtNum(n)}</b> {l}</Link>)}</Panel>}
        {can('fees') && d?.months?.some((m: any) => Number(m.paid) > 0) && <Panel title="التحصيل في آخر 6 أشهر"><div className="flex h-40 items-end gap-3">{d.months.map((m: any) => <div key={m.m} className="flex h-full flex-1 flex-col items-center justify-end gap-1 text-xs"><span className="text-[10px] tabular-nums">{Number(m.paid) ? fmtNum(Number(m.paid)) : ''}</span><div className="w-full rounded-t-md bg-gold-500" style={{ height: `${Math.max(2, (Number(m.paid) / max) * 100)}%` }} /><span dir="ltr">{m.m.slice(2)}</span></div>)}</div></Panel>}
        {can('students') && !!d?.by_stage?.length && <Panel title="الطلاب حسب المرحلة">{d.by_stage.map((s: any) => <div key={s.name} className="py-1.5 text-sm"><div className="mb-1 flex justify-between"><span>{s.name}</span><b>{fmtNum(s.n)}</b></div><div className="h-2 rounded-full bg-cream-200"><div className="h-2 rounded-full bg-brand-700" style={{ width: `${(s.n / Math.max(1, d.students)) * 100}%` }} /></div></div>)}</Panel>}
      </div>
    </>
  )
}
function MyDay({ yearId }: { yearId: string }) {
  const me = useAuth((s) => s.profile?.employee_id); const today = new Date().getDay(); const { data: periods } = usePeriods(); const { data: sections } = useSections(yearId); const { data: mine } = useMyTeaching(yearId)
  const { data } = useQuery({ queryKey: ['timetable', 'today', me], enabled: !!me, queryFn: () => must(supabase.from('timetable_slots').select('id,section_id,period_id,subject:subjects(name)').eq('academic_year_id', yearId).eq('teacher_id', me!).eq('day_of_week', today)) as Promise<any[]> })
  if (!mine?.length && !data?.length) return null
  const nm = Object.fromEntries((sections ?? []).map((s) => [s.id, s.label]))
  return <Panel title={`حصصي اليوم · ${DAYS[today]}`} actions={<Link className="text-xs font-semibold text-brand-700 underline" to="/school/attendance">التحضير</Link>}>{(periods ?? []).map((p) => { const s = data?.find((x) => x.period_id === p.id); return s && <div key={p.id} className="flex justify-between border-b border-cream-200 py-2.5 text-sm last:border-0"><span><b>{nm[s.section_id]}</b> · {(s.subject as any)?.name}</span><span className="text-stone-500">{p.name} <span dir="ltr">{p.start_time.slice(0, 5)}</span></span></div> })}{!data?.length && <div className="py-6 text-center text-sm text-stone-500">لا حصص اليوم</div>}</Panel>
}
