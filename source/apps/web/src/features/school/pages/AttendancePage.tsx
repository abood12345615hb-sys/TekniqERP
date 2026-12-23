import { useEffect, useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import clsx from 'clsx'
import { supabase } from '@/lib/supabase'
import { useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate, toISODate } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { DataTable } from '@/components/data/DataTable'
import { Button } from '@/components/ui/Button'
import { Badge, StatusBadge } from '@/components/ui/Badge'
import { Tabs } from '@/components/ui/Tabs'
import { Input } from '@/components/ui/Field'
import { NeedYear, Nothing, SectionSelect } from '../components/bits'
import { ATT, must, useCurrentYear, useSections } from '../data'

export default function AttendancePage() { return <NeedYear><Inner /></NeedYear> }
function Inner() {
  const { can } = usePermission(); const staff = can('attendance_students')
  const [tab, setTab] = useState<'sheet' | 'absent' | 'exit'>('sheet')
  return <>{staff && <Tabs tabs={[['sheet', 'تحضير الشعبة'], ['absent', 'غياب اليوم'], ['exit', 'الاستئذان']] as const} value={tab} onChange={setTab} />}{tab === 'sheet' ? <Sheet /> : tab === 'absent' ? <Absent /> : <Exits />}</>
}
const OPT: [string, string][] = [['present', 'bg-emerald-600'], ['absent', 'bg-red-600'], ['late', 'bg-amber-500'], ['excused', 'bg-sky-600']]
function Sheet() {
  const run = useRun(); const { year } = useCurrentYear(); const { data: sections } = useSections(year!.id)
  const [sec, setSec] = useState(''); const [d, setD] = useState(toISODate(new Date())); const [v, setV] = useState<Record<string, string>>({}); const [busy, setBusy] = useState(false)
  useEffect(() => { if (!sec && sections?.length === 1) setSec(sections[0].id) }, [sections, sec])
  const { data, isLoading } = useQuery({ queryKey: ['att-sheet', sec, d], enabled: !!sec, queryFn: async () => { const [e, a] = await Promise.all([must(supabase.from('v_enrollments').select('student_id,full_name,student_no').eq('section_id', sec).eq('status', 'enrolled').order('full_name')), must(supabase.from('student_attendance').select('student_id,status').eq('section_id', sec).eq('att_date', d).is('period_id', null))]); return { st: e as any[], done: Object.fromEntries((a as any[]).map((x) => [x.student_id, x.status])) as Record<string, string> } } })
  useEffect(() => { if (data) setV(Object.fromEntries(data.st.map((s) => [s.student_id, data.done[s.student_id] ?? 'present']))) }, [data])
  const saved = data && Object.keys(data.done).length > 0; const n = (k: string) => Object.values(v).filter((x) => x === k).length
  const save = async () => { setBusy(true); await run(supabase.rpc('save_attendance', { p_section: sec, p_date: d, p_rows: Object.entries(v).map(([student_id, status]) => ({ student_id, status })) }), { success: `حُفظ تحضير ${Object.keys(v).length} طالب`, keys: ['att-sheet', 'school-home', 'student-attendance', 'absent-today'] }); setBusy(false) }
  return (<><PageHeader title="حضور الطلاب" subtitle={saved ? 'محفوظ، ويمكن تعديله' : sec ? 'لم يُحفظ بعد. الكل حاضر حتى تغيّره' : undefined} actions={<><SectionSelect yearId={year!.id} value={sec} onChange={setSec} /><Input type="date" max={toISODate(new Date())} value={d} onChange={(e) => setD(e.target.value)} /></>} />
    {!sec ? <Nothing>اختر الشعبة</Nothing> : !isLoading && !data?.st.length ? <Nothing>لا طلاب في هذه الشعبة</Nothing> : <>
      <div className="card divide-y divide-cream-200">{(data?.st ?? []).map((s) => <div key={s.student_id} className="flex flex-wrap items-center justify-between gap-2 p-3"><b className="min-w-0 flex-1 truncate text-sm">{s.full_name}</b><div role="radiogroup" aria-label={s.full_name} className="flex gap-1">{OPT.map(([k, c]) => <button key={k} role="radio" aria-checked={v[s.student_id] === k} onClick={() => setV({ ...v, [s.student_id]: k })} className={clsx('min-h-10 rounded-lg px-2.5 text-xs font-semibold', v[s.student_id] === k ? `${c} text-white` : 'bg-cream-100 text-stone-600')}>{ATT[k][0]}</button>)}</div></div>)}</div>
      <div className="sticky bottom-3 mt-4 flex items-center justify-between gap-3 rounded-2xl bg-brand-900 p-3 text-sm text-cream-50 shadow-lg"><span>غائب {n('absent')} · متأخر {n('late')} · من {Object.keys(v).length}</span><Button variant="gold" loading={busy} onClick={save}>{saved ? 'حفظ التعديل' : 'حفظ التحضير'}</Button></div></>}</>)
}
function Absent() {
  const [d, setD] = useState(toISODate(new Date())); const { year } = useCurrentYear(); const { data: sections } = useSections(year!.id)
  const { data, isLoading } = useQuery({ queryKey: ['absent-today', d], queryFn: () => must(supabase.from('student_attendance').select('id,status,note,section_id,student:students(full_name)').eq('att_date', d).neq('status', 'present').limit(1000)) as Promise<any[]> })
  const { data: un } = useQuery({ queryKey: ['absent-today', d, 'unmarked'], queryFn: async () => new Set(((await must(supabase.rpc('sections_unmarked', { p_date: d }))) as any[]).map((x) => x.section_id)) })
  const nm = Object.fromEntries((sections ?? []).map((s) => [s.id, s.label])); const miss = (sections ?? []).filter((s) => un?.has(s.id))
  return (<><PageHeader title="الغياب والتأخر" actions={<Input type="date" max={toISODate(new Date())} value={d} onChange={(e) => setD(e.target.value)} />} />{miss.length > 0 && <div className="mb-3 rounded-lg bg-amber-50 p-3 text-sm text-amber-900">لم تُحضَّر بعد: {miss.map((s) => s.label).join('، ')}</div>}
    <DataTable loading={isLoading} rows={data ?? []} columns={[{ key: 'n', header: 'الطالب', render: (r: any) => <b>{r.student?.full_name}</b> }, { key: 's', header: 'الشعبة', render: (r: any) => nm[r.section_id] ?? '—' }, { key: 't', header: 'الحالة', render: (r: any) => <StatusBadge map={ATT} value={r.status} /> }]} /></>)
}
const EX: Record<string, [string, any]> = { pending: ['بانتظار الموافقة', 'amber'], approved: ['موافق عليه', 'green'], rejected: ['مرفوض', 'red'], used: ['خرج', 'gray'] }
function Exits() {
  const run = useRun(); const { can } = usePermission()
  const { data, isLoading } = useQuery({ queryKey: ['exit_permits'], queryFn: () => must(supabase.from('exit_permits').select('*,student:students(full_name)').order('created_at', { ascending: false }).limit(200)) as Promise<any[]> })
  const set = (id: string, status: string) => run(supabase.from('exit_permits').update({ status }).eq('id', id), { success: 'تم', keys: ['exit_permits', 'school-home'] })
  return (<><PageHeader title="طلبات الاستئذان" subtitle="يرسلها ولي الأمر من البوابة، ويصله القرار فيها" /><DataTable loading={isLoading} rows={data ?? []} columns={[{ key: 'n', header: 'الطالب', render: (r: any) => <b>{r.student?.full_name}</b> }, { key: 'd', header: 'اليوم', render: (r: any) => <>{fmtDate(r.permit_date)}{r.leave_time && <span className="block text-xs text-stone-500">الساعة <bdi dir="ltr">{r.leave_time.slice(0, 5)}</bdi></span>}</> }, { key: 'r', header: 'السبب', render: (r: any) => <>{r.reason ?? '—'} {r.requested_by_guardian && <Badge tone="blue">من ولي الأمر</Badge>}</> },
    { key: 's', header: 'الحالة', render: (r: any) => (can('attendance_students', 'update') && r.status === 'pending' ? <span className="flex gap-2"><Button size="sm" onClick={() => set(r.id, 'approved')}>موافقة</Button><Button size="sm" variant="ghost" onClick={() => set(r.id, 'rejected')}>رفض</Button></span> : can('attendance_students', 'update') && r.status === 'approved' ? <Button size="sm" variant="secondary" onClick={() => set(r.id, 'used')}>سجّل الخروج</Button> : <StatusBadge map={EX} value={r.status} />) }]} /></>)
}
