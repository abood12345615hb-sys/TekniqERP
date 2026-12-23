import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Plus } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { DataTable } from '@/components/data/DataTable'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { StatusBadge } from '@/components/ui/Badge'
import { Tabs } from '@/components/ui/Tabs'
import { Field, Input, Select, Textarea } from '@/components/ui/Field'
import { GradeSelect, NeedYear, SectionSelect } from '../components/bits'
import { must, useCurrentYear } from '../data'

const ST: Record<string, [string, any]> = { new: ['جديد', 'blue'], under_review: ['قيد الدراسة', 'amber'], accepted: ['مقبول', 'green'], rejected: ['مرفوض', 'red'], enrolled: ['سُجّل', 'purple'] }
const KEYS = ['admissions', 'school-home', 'enrollments', 'guardians']
export default function AdmissionsPage() { return <NeedYear><Inner /></NeedYear> }

function Inner() {
  const run = useRun(); const { can } = usePermission(); const { year } = useCurrentYear()
  const [tab, setTab] = useState<'open' | 'accepted' | 'done'>('open'); const [add, setAdd] = useState(false); const [cur, setCur] = useState<any>(null)
  const { data, isLoading } = useQuery({ queryKey: ['admissions', year!.id], queryFn: () => must(supabase.from('admission_applications').select('*,grade:grades(name)').eq('academic_year_id', year!.id).order('submitted_at', { ascending: false }).limit(1000)) as Promise<any[]> })
  const rows = (data ?? []).filter((r) => (tab === 'open' ? ['new', 'under_review'].includes(r.status) : tab === 'accepted' ? r.status === 'accepted' : ['enrolled', 'rejected'].includes(r.status)))
  return (
    <>
      <PageHeader title="طلبات القبول" subtitle={year!.name} actions={can('admissions', 'create') && <Button onClick={() => setAdd(true)}><Plus className="h-4 w-4" /> طلب جديد</Button>} />
      <Tabs tabs={[['open', 'بانتظار القرار'], ['accepted', 'مقبولون لم يُسجَّلوا'], ['done', 'منتهية']] as const} value={tab} onChange={setTab} />
      <DataTable loading={isLoading} rows={rows} onRowClick={(r: any) => setCur(r)} columns={[{ key: 'n', header: 'المتقدم', render: (r: any) => <b>{r.applicant_name}</b> }, { key: 'g', header: 'الصف', render: (r: any) => r.grade?.name }, { key: 'p', header: 'ولي الأمر', render: (r: any) => <>{r.guardian_name}<span className="block text-xs"><bdi dir="ltr">{r.guardian_phone}</bdi></span></> }, { key: 'd', header: 'التاريخ', render: (r: any) => fmtDate(r.submitted_at) }, { key: 's', header: 'الحالة', render: (r: any) => <StatusBadge map={ST} value={r.status} /> }]} />
      {add && <AddDialog yearId={year!.id} onClose={() => setAdd(false)} run={run} />}
      {cur && <Decide a={cur} yearId={year!.id} edit={can('admissions', 'update')} onClose={() => setCur(null)} run={run} />}
    </>
  )
}
function AddDialog({ yearId, onClose, run }: any) {
  const [f, setF] = useState<any>({ applicant_name: '', gender: 'male', birth_date: '', guardian_name: '', guardian_phone: '', guardian_national_id: '', grade_id: '', branch_id: useAuth((s) => s.profile?.branch_id) ?? '' })
  const t = (k: string) => (e: any) => setF({ ...f, [k]: e.target.value })
  const save = () => {
    if (!f.applicant_name.trim() || !f.grade_id || !f.guardian_name.trim() || !f.guardian_phone.trim()) return toast.error('أكمل الاسم والصف وولي الأمر وجواله')
    void run(supabase.from('admission_applications').insert({ ...f, birth_date: f.birth_date || null, guardian_national_id: f.guardian_national_id || null, academic_year_id: yearId }), { success: 'سُجّل الطلب', keys: KEYS, done: onClose })
  }
  return <Modal open onClose={onClose} title="طلب قبول جديد" footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button onClick={save}>حفظ</Button></>}><div className="grid grid-cols-2 gap-3">
    <Field label="اسم المتقدم *" className="col-span-2"><Input autoFocus value={f.applicant_name} onChange={t('applicant_name')} /></Field><Field label="الجنس"><Select value={f.gender} onChange={t('gender')}><option value="male">ذكر</option><option value="female">أنثى</option></Select></Field><Field label="تاريخ الميلاد"><Input type="date" value={f.birth_date} onChange={t('birth_date')} /></Field>
    <Field label="الصف *"><GradeSelect value={f.grade_id} onChange={(v) => setF({ ...f, grade_id: v })} /></Field><Field label="المبنى"><BranchSelect value={f.branch_id} onChange={(v) => setF({ ...f, branch_id: v })} /></Field>
    <Field label="ولي الأمر *"><Input value={f.guardian_name} onChange={t('guardian_name')} /></Field><Field label="جواله *"><Input dir="ltr" value={f.guardian_phone} onChange={t('guardian_phone')} /></Field><Field label="هوية ولي الأمر" className="col-span-2"><Input value={f.guardian_national_id} onChange={t('guardian_national_id')} /></Field></div></Modal>
}
function Decide({ a, yearId, edit, onClose, run }: any) {
  const [score, setScore] = useState(a.test_score ?? ''); const [note, setNote] = useState(a.decision_note ?? ''); const [sec, setSec] = useState('')
  const set = (status: string) => run(supabase.from('admission_applications').update({ status, test_score: score === '' ? null : Number(score), decision_note: note || null }).eq('id', a.id), { success: 'تم', keys: KEYS, done: onClose })
  const closed = ['enrolled', 'rejected'].includes(a.status)
  return <Modal open onClose={onClose} title={a.applicant_name} footer={edit && !closed ? <><Button variant="danger" onClick={() => (note.trim() ? set('rejected') : toast.error('اكتب سبب الرفض'))}>رفض</Button>{a.status === 'new' && <Button variant="secondary" onClick={() => set('under_review')}>قيد الدراسة</Button>}{a.status !== 'accepted' && <Button variant="secondary" onClick={() => set('accepted')}>قبول</Button>}
    <Button onClick={() => run(supabase.rpc('accept_admission', { p_app: a.id, p_section: sec || null }), { success: 'سُجّل الطالب', keys: KEYS, done: onClose })}>تسجيل كطالب</Button></> : <Button variant="secondary" onClick={onClose}>إغلاق</Button>}>
    <div className="space-y-3 text-sm"><div>{a.grade?.name} · {a.gender === 'female' ? 'أنثى' : 'ذكر'} · {fmtDate(a.birth_date)}</div><div>{a.guardian_name} · <span dir="ltr">{a.guardian_phone}</span></div>
      <div className="grid grid-cols-2 gap-3"><Field label="درجة اختبار القبول"><Input type="number" disabled={!edit || closed} value={score} onChange={(e) => setScore(e.target.value)} /></Field>{!closed && <Field label="الشعبة عند التسجيل"><SectionSelect yearId={yearId} gradeId={a.grade_id} value={sec} onChange={setSec} all="بلا شعبة" /></Field>}</div>
      <Field label="ملاحظة القرار"><Textarea disabled={!edit || closed} value={note} onChange={(e) => setNote(e.target.value)} /></Field></div></Modal>
}
