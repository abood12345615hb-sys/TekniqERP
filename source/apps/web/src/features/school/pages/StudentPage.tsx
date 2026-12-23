import { useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { Pencil } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate, fmtMoney, sumBy, toISODate } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { Panel } from '@/components/shared/Panel'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { StatusBadge } from '@/components/ui/Badge'
import { Tabs } from '@/components/ui/Tabs'
import { Skeleton } from '@/components/ui/Skeleton'
import { Field, Input, Select, Textarea } from '@/components/ui/Field'
import { ChargesTable } from '../components/ChargesTable'
import { AddChargeDialog, DiscountDialog } from '../components/FeeDialogs'
import { PortalDialog } from '../components/PortalDialog'
import { Line, SectionSelect } from '../components/bits'
import { ATT, ENROLL, GENDER, RESULT, STUDENT, must } from '../data'

const KEYS = ['student', 'enrollments', 'student-charges', 'guardian', 'school-home']
export default function StudentPage() {
  const { id } = useParams(); const run = useRun(); const { can } = usePermission()
  const [tab, setTab] = useState('main'); const [dlg, setDlg] = useState<'edit' | 'move' | 'out' | 'charge' | 'discount' | 'portal' | null>(null)
  const { data: s, isLoading } = useQuery({ queryKey: ['student', id], queryFn: async () => (await must(supabase.from('students').select('*,branch:branches(name),enrollments:student_enrollments(*,year:academic_years(name,start_date,is_current),grade:grades(name),section:sections(name))').eq('id', id!).single())) as any })
  const { data: g } = useQuery({ queryKey: ['guardian', 'mini', s?.guardian_id], enabled: !!s, queryFn: async () => ((await must(supabase.from('v_guardians').select('id,name,phone').eq('id', s.guardian_id))) as any[])[0] ?? null })
  if (isLoading || !s) return <Skeleton className="h-64 w-full" />
  const enr = [...s.enrollments].sort((a: any, b: any) => b.year.start_date.localeCompare(a.year.start_date)); const cur = enr[0]
  const active = cur?.status === 'enrolled'
  const tabs = [['main', 'البيانات'], ...(can('fees') ? [['fees', 'الرسوم']] : []), ['att', 'الحضور'], ['res', 'النتائج']] as [string, string][]
  return (
    <>
      <PageHeader title={s.full_name} subtitle={`${s.student_no} · ${cur ? `${cur.grade?.name}${cur.section ? ` / ${cur.section.name}` : ' (بلا شعبة)'} · ${cur.year.name}` : 'بلا قيد'}`}
        actions={<>{can('users', 'create') && <Button variant="secondary" onClick={() => setDlg('portal')}>حساب البوابة</Button>}{can('students', 'update') && <><Button variant="secondary" onClick={() => setDlg('edit')}><Pencil className="h-4 w-4" /> تعديل</Button>{active && <><Button variant="secondary" onClick={() => setDlg('move')}>نقل شعبة</Button><Button variant="danger" onClick={() => setDlg('out')}>انسحاب</Button></>}</>}</>} />
      <Tabs tabs={tabs} value={tab} onChange={setTab} />
      {tab === 'main' && <div className="grid gap-4 lg:grid-cols-2">
        <Panel title="بيانات الطالب"><Line k="الحالة" v={<StatusBadge map={STUDENT} value={s.status} />} /><Line k="الجنس" v={GENDER[s.gender]} /><Line k="تاريخ الميلاد" v={fmtDate(s.birth_date)} /><Line k="رقم الهوية" v={s.national_id} /><Line k="الجنسية" v={s.nationality} /><Line k="المبنى" v={s.branch?.name} /><Line k="تاريخ الالتحاق" v={fmtDate(s.joined_date)} /><Line k="ملاحظات" v={s.notes} />
          <Line k="ولي الأمر" v={g ? (can('guardians') ? <Link className="text-brand-700 underline" to={`/school/guardians/${g.id}`}>{g.name}</Link> : g.name) : '—'} /><Line k="جواله" v={g?.phone && <a dir="ltr" href={`tel:${g.phone}`}>{g.phone}</a>} /></Panel>
        <Panel title="سجل القيد">{enr.map((e: any) => <div key={e.id} className="flex items-center justify-between gap-3 border-b border-cream-200 py-2.5 text-sm last:border-0"><span><b>{e.year.name}</b> · {e.grade?.name}{e.section ? ` / ${e.section.name}` : ''}{e.note && e.status !== 'enrolled' && <span className="block text-xs text-stone-500">{e.note}</span>}</span><StatusBadge map={ENROLL} value={e.status} /></div>)}</Panel></div>}
      {tab === 'fees' && <Panel title="أقساط الطالب" actions={can('fees', 'create') && cur && <><Button size="sm" variant="secondary" onClick={() => setDlg('discount')}>خصم</Button><Button size="sm" onClick={() => setDlg('charge')}>رسم إضافي</Button></>} pad={false}><StudentCharges studentId={s.id} />{g && <div className="border-t border-cream-200 p-4 text-sm"><Link className="font-semibold text-brand-700 underline" to={`/school/guardians/${g.id}`}>التحصيل وكشف حساب الأسرة</Link></div>}</Panel>}
      {tab === 'att' && <Attendance id={s.id} />}
      {tab === 'res' && <Results id={s.id} />}
      {dlg === 'edit' && <EditDialog s={s} onClose={() => setDlg(null)} run={run} />}
      {dlg === 'move' && <MoveDialog e={cur} onClose={() => setDlg(null)} run={run} />}
      {dlg === 'out' && <OutDialog e={cur} onClose={() => setDlg(null)} run={run} />}
      {dlg === 'portal' && <PortalDialog kind="student" id={s.id} name={s.full_name} login={s.student_no} onClose={() => setDlg(null)} />}
      {dlg === 'charge' && <AddChargeDialog enrollmentId={cur.id} name={s.full_name} onClose={() => setDlg(null)} />}
      {dlg === 'discount' && <DiscountDialog studentId={s.id} yearId={cur.academic_year_id} name={s.full_name} onClose={() => setDlg(null)} />}
    </>
  )
}
function StudentCharges({ studentId }: { studentId: string }) {
  const { data, isLoading } = useQuery({ queryKey: ['student-charges', studentId], queryFn: () => must(supabase.from('v_fee_charges').select('*').eq('student_id', studentId).order('due_date')) as Promise<any[]> })
  const live = (data ?? []).filter((c) => c.status !== 'cancelled')
  return <><div className="grid grid-cols-3 gap-2 p-4 text-center text-sm">{[['الصافي', 'net_amount'], ['المسدد', 'paid_amount'], ['المتبقي', 'balance']].map(([l, k]) => <div key={k} className="rounded-lg bg-cream-100 p-2"><div className="text-xs text-stone-500">{l}</div><b>{fmtMoney(sumBy(live, k))}</b></div>)}</div><ChargesTable rows={data ?? []} loading={isLoading} hideStudent /></>
}
function Attendance({ id }: { id: string }) {
  const { data } = useQuery({ queryKey: ['student-attendance', id], queryFn: () => must(supabase.from('student_attendance').select('id,att_date,status,note').eq('student_id', id).order('att_date', { ascending: false }).limit(400)) as Promise<any[]> })
  const n = (k: string) => (data ?? []).filter((r) => r.status === k).length
  return <Panel title="الحضور"><div className="mb-3 grid grid-cols-4 gap-2 text-center text-sm">{Object.entries(ATT).map(([k, v]) => <div key={k} className="rounded-lg bg-cream-100 p-2"><div className="text-xs text-stone-500">{v[0]}</div><b>{n(k)}</b></div>)}</div>
    {(data ?? []).filter((r) => r.status !== 'present').map((r) => <div key={r.id} className="flex justify-between border-b border-cream-200 py-2 text-sm last:border-0"><span>{fmtDate(r.att_date)}{r.note && <span className="text-xs text-stone-500"> · {r.note}</span>}</span><StatusBadge map={ATT} value={r.status} /></div>)}{!data?.length && <div className="py-6 text-center text-sm text-stone-500">لا سجلات حضور بعد</div>}</Panel>
}
function Results({ id }: { id: string }) {
  const { data } = useQuery({ queryKey: ['student-results', id], queryFn: () => must(supabase.from('term_results').select('*,term:terms(name,year:academic_years(name))').eq('student_id', id).order('created_at', { ascending: false })) as Promise<any[]> })
  return <Panel title="النتائج">{(data ?? []).map((r) => <div key={r.id} className="flex items-center justify-between gap-2 border-b border-cream-200 py-2.5 text-sm last:border-0"><span><b>{r.term?.year?.name} · {r.term?.name}</b><span className="block text-xs text-stone-500">{r.published_at ? `الترتيب ${r.rank_in_section} في الشعبة` : 'لم تُنشر'}</span></span><span className="flex items-center gap-2"><b>{Number(r.percentage ?? 0)}%</b> {r.grade_letter}<StatusBadge map={RESULT} value={r.result_status} /></span></div>)}{!data?.length && <div className="py-6 text-center text-sm text-stone-500">لا نتائج بعد</div>}</Panel>
}
function EditDialog({ s, onClose, run }: any) {
  const [f, setF] = useState<any>({ full_name: s.full_name, gender: s.gender, birth_date: s.birth_date ?? '', national_id: s.national_id ?? '', nationality: s.nationality ?? '', status: s.status, notes: s.notes ?? '' })
  const t = (k: string) => (e: any) => setF({ ...f, [k]: e.target.value })
  const save = () => (f.full_name.trim() ? run(supabase.from('students').update({ ...f, full_name: f.full_name.trim(), birth_date: f.birth_date || null, national_id: f.national_id || null, nationality: f.nationality || null, notes: f.notes || null }).eq('id', s.id), { success: 'تم الحفظ', keys: KEYS, done: onClose }) : toast.error('الاسم مطلوب'))
  return <Modal open onClose={onClose} title="تعديل الطالب" footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button onClick={save}>حفظ</Button></>}><div className="grid grid-cols-2 gap-3"><Field label="الاسم *" className="col-span-2"><Input value={f.full_name} onChange={t('full_name')} /></Field><Field label="الجنس"><Select value={f.gender} onChange={t('gender')}><option value="male">ذكر</option><option value="female">أنثى</option></Select></Field><Field label="تاريخ الميلاد"><Input type="date" value={f.birth_date} onChange={t('birth_date')} /></Field>
    <Field label="رقم الهوية"><Input value={f.national_id} onChange={t('national_id')} /></Field><Field label="الجنسية"><Input value={f.nationality} onChange={t('nationality')} /></Field>{['active', 'suspended'].includes(s.status) && <Field label="الحالة"><Select value={f.status} onChange={t('status')}><option value="active">منتظم</option><option value="suspended">موقوف</option></Select></Field>}<Field label="ملاحظات" className="col-span-2"><Textarea value={f.notes} onChange={t('notes')} /></Field></div></Modal>
}
function MoveDialog({ e, onClose, run }: any) {
  const [sec, setSec] = useState(''); const [why, setWhy] = useState('')
  return <Modal open onClose={onClose} title="نقل إلى شعبة أخرى" footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button disabled={!sec} onClick={() => run(supabase.from('student_enrollments').update({ section_id: sec, note: why || null }).eq('id', e.id), { success: 'تم النقل', keys: KEYS, done: onClose })}>نقل</Button></>}><div className="space-y-3"><Field label="الشعبة الجديدة"><SectionSelect yearId={e.academic_year_id} gradeId={e.grade_id} value={sec} onChange={setSec} /></Field><Field label="السبب"><Input value={why} onChange={(x) => setWhy(x.target.value)} /></Field></div></Modal>
}
function OutDialog({ e, onClose, run }: any) {
  const [d, setD] = useState(toISODate(new Date())); const [why, setWhy] = useState(''); const [st, setSt] = useState('withdrawn')
  return <Modal open onClose={onClose} title="انسحاب أو نقل خارج المدرسة" footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button variant="danger" onClick={() => (why.trim() ? run(supabase.rpc('withdraw_student', { p_enrollment: e.id, p_date: d, p_reason: why, p_status: st }), { success: (r: any) => `تم. أُلغي ${r.cancelled} قسط قادم${r.needs_accountant ? `، و${r.needs_accountant} ينتظر المحاسب` : ''}. المتبقي ${fmtMoney(r.balance)}`, keys: KEYS, done: onClose }) : toast.error('اكتب السبب'))}>تأكيد</Button></>}>
    <div className="space-y-3"><Field label="النوع"><Select value={st} onChange={(x) => setSt(x.target.value)}><option value="withdrawn">انسحاب</option><option value="transferred">نقل إلى مدرسة أخرى</option></Select></Field><Field label="آخر يوم دوام"><Input type="date" value={d} onChange={(x) => setD(x.target.value)} /></Field><Field label="السبب *"><Input value={why} onChange={(x) => setWhy(x.target.value)} /></Field><p className="text-sm leading-7 text-stone-600">الأقساط التي تستحق بعد هذا اليوم ولم يُدفع منها شيء تُلغى. المستحق قبله يبقى على ولي الأمر، والمدفوع لا يُمس.</p></div></Modal>
}
