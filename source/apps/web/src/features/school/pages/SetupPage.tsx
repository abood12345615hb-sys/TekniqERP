import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Sparkles, Trash2 } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { fmtDate } from '@/lib/formatters'
import { toast } from '@/store/toast.store'
import { askConfirm } from '@/store/confirm.store'
import { useAuth } from '@/store/auth.store'
import { useDeleteRecord, useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { CrudPage } from '@/components/shared/CrudPage'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { PageHeader } from '@/components/shared/PageHeader'
import { Tabs } from '@/components/ui/Tabs'
import { Button } from '@/components/ui/Button'
import { Badge } from '@/components/ui/Badge'
import { Field, Input, Select } from '@/components/ui/Field'
import { GradeSelect, SectionSelect, YearSelect } from '../components/bits'
import { must, useCurrentYear, useGrades, useStaff, useSubjects, useYears } from '../data'

const TABS = [['years', 'الأعوام'], ['terms', 'الفصول'], ['grades', 'الصفوف'], ['sections', 'الشُّعب'], ['subjects', 'المواد'], ['plan', 'مواد الصف'], ['teach', 'توزيع المعلمين'], ['rooms', 'القاعات'], ['periods', 'الحصص'], ['assess', 'أوزان التقييم'], ['scale', 'التقديرات']] as const
type T = (typeof TABS)[number][0]
const YKEYS = ['academic_years', 'terms', 'grades', 'sections', 'subjects', 'periods', 'stages', 'grade_subjects', 'assessment_types', 'school-home']

/** الإعداد الدراسي: مرة في أول العام، ثم تعديلات قليلة */
export default function SetupPage() {
  const { data: years, isLoading } = useYears()
  const { year } = useCurrentYear()
  const [tab, setTab] = useState<T>('years')
  if (isLoading) return null
  if (!years?.length) return <QuickStart />
  return (
    <>
      <Tabs tabs={TABS} value={tab} onChange={setTab} />
      {tab === 'years' && <Years />}
      {tab === 'terms' && <CrudPage key="t" title="الفصول الدراسية" table="terms" module="academic" select="*,year:academic_years(name)" orderBy="start_date"
        columns={[{ key: 'year', label: 'العام', render: (r) => r.year?.name }, { key: 'name', label: 'الفصل' }, { key: 'start_date', label: 'من', render: (r) => fmtDate(r.start_date) }, { key: 'end_date', label: 'إلى', render: (r) => fmtDate(r.end_date) }, { key: 'is_locked', label: 'الرصد', render: (r) => <Badge tone={r.is_locked ? 'red' : 'green'}>{r.is_locked ? 'مقفل' : 'مفتوح'}</Badge> }]}
        fields={[{ name: 'academic_year_id', label: 'العام', type: 'select', required: true, optionsFrom: { table: 'academic_years' }, default: year?.id }, { name: 'name', label: 'الاسم', required: true }, { name: 'term_type', label: 'النوع', type: 'select', required: true, default: 'first', options: [{ value: 'first', label: 'الأول' }, { value: 'second', label: 'الثاني' }, { value: 'summer', label: 'الصيفي' }] },
          { name: 'start_date', label: 'من', type: 'date', required: true }, { name: 'end_date', label: 'إلى', type: 'date', required: true }, { name: 'is_locked', label: 'إقفال رصد الدرجات', type: 'checkbox', default: false }]} />}
      {tab === 'grades' && <CrudPage key="g" title="الصفوف" table="grades" module="academic" select="*,stage:stages(name),next:next_grade_id(name)" orderBy="sort_order" ascending
        columns={[{ key: 'name', label: 'الصف' }, { key: 'stage', label: 'المرحلة', render: (r) => r.stage?.name }, { key: 'next', label: 'يُرفَّع إلى', render: (r) => r.next?.name ?? 'تخرّج' }, { key: 'is_active', label: 'الحالة' }]}
        fields={[{ name: 'name', label: 'الاسم', required: true }, { name: 'stage_id', label: 'المرحلة', type: 'select', required: true, optionsFrom: { table: 'stages' } }, { name: 'sort_order', label: 'الترتيب', type: 'number', default: 1 }, { name: 'next_grade_id', label: 'يُرفَّع إلى', type: 'select', optionsFrom: { table: 'grades' } }, { name: 'is_active', label: 'نشط', type: 'checkbox' }]} />}
      {tab === 'sections' && year && <Sections yearId={year.id} />}
      {tab === 'subjects' && <CrudPage key="s" title="المواد" table="subjects" module="academic" orderBy="name" ascending searchKeys={['name', 'code']}
        columns={[{ key: 'code', label: 'الرمز' }, { key: 'name', label: 'المادة' }, { key: 'is_active', label: 'الحالة' }]} fields={[{ name: 'code', label: 'الرمز', required: true }, { name: 'name', label: 'الاسم', required: true }, { name: 'is_active', label: 'نشط', type: 'checkbox' }]} />}
      {tab === 'plan' && <GradePlan />}
      {tab === 'teach' && year && <Teaching yearId={year.id} />}
      {tab === 'rooms' && <CrudPage key="r" title="القاعات" table="rooms" module="academic" select="*,branch:branches(name)" orderBy="name" ascending
        columns={[{ key: 'name', label: 'القاعة' }, { key: 'branch', label: 'المبنى', render: (r) => r.branch?.name }, { key: 'capacity', label: 'السعة' }, { key: 'is_active', label: 'الحالة' }]}
        fields={[{ name: 'name', label: 'الاسم', required: true }, { name: 'branch_id', label: 'المبنى', type: 'select', required: true, optionsFrom: { table: 'branches', filter: { is_active: true } } }, { name: 'kind', label: 'النوع', type: 'select', default: 'classroom', options: [{ value: 'classroom', label: 'فصل' }, { value: 'lab', label: 'معمل' }, { value: 'library', label: 'مكتبة' }, { value: 'hall', label: 'صالة' }, { value: 'other', label: 'أخرى' }] }, { name: 'capacity', label: 'السعة', type: 'number' }, { name: 'is_active', label: 'نشط', type: 'checkbox' }]} />}
      {tab === 'periods' && <CrudPage key="p" title="الحصص" table="periods" module="timetable" orderBy="period_no" ascending
        columns={[{ key: 'period_no', label: '#' }, { key: 'name', label: 'الاسم' }, { key: 'start_time', label: 'من', render: (r) => <span dir="ltr">{r.start_time.slice(0, 5)}</span> }, { key: 'end_time', label: 'إلى', render: (r) => <span dir="ltr">{r.end_time.slice(0, 5)}</span> }]}
        fields={[{ name: 'period_no', label: 'الرقم', type: 'number', required: true }, { name: 'name', label: 'الاسم', required: true }, { name: 'start_time', label: 'من', type: 'time', required: true }, { name: 'end_time', label: 'إلى', type: 'time', required: true }]} />}
      {tab === 'assess' && year && <CrudPage key="a" title="أوزان التقييم" subtitle="مجموع أوزان كل صف يجب أن يساوي 100. بلا صف = لكل الصفوف" table="assessment_types" module="marks" select="*,grade:grades(name)" filter={{ academic_year_id: year.id }} fixed={{ academic_year_id: year.id }} canDelete
        columns={[{ key: 'name', label: 'التقييم' }, { key: 'grade', label: 'الصف', render: (r) => r.grade?.name ?? 'كل الصفوف' }, { key: 'weight', label: 'الوزن %' }, { key: 'max_score', label: 'الدرجة العظمى' }]}
        fields={[{ name: 'name', label: 'الاسم', required: true }, { name: 'kind', label: 'النوع', type: 'select', default: 'coursework', options: [{ value: 'coursework', label: 'أعمال الفصل' }, { value: 'monthly', label: 'شهري' }, { value: 'final', label: 'نهائي' }, { value: 'other', label: 'أخرى' }] }, { name: 'grade_id', label: 'الصف', type: 'select', optionsFrom: { table: 'grades' } }, { name: 'weight', label: 'الوزن %', type: 'number', required: true }, { name: 'max_score', label: 'الدرجة العظمى', type: 'number', required: true, default: 100 }]} />}
      {tab === 'scale' && <CrudPage key="c" title="سلم التقديرات" table="grade_scales" module="marks" orderBy="min_pct" searchKeys={['letter', 'remark']}
        columns={[{ key: 'letter', label: 'التقدير' }, { key: 'min_pct', label: 'من %' }, { key: 'max_pct', label: 'إلى %' }, { key: 'remark', label: 'الوصف' }]}
        fields={[{ name: 'letter', label: 'التقدير', required: true }, { name: 'min_pct', label: 'من %', type: 'number', required: true }, { name: 'max_pct', label: 'إلى %', type: 'number', required: true }, { name: 'remark', label: 'الوصف' }]} />}
    </>
  )
}

function QuickStart() {
  const run = useRun()
  const { can } = usePermission()
  const y = new Date().getMonth() >= 5 ? new Date().getFullYear() : new Date().getFullYear() - 1
  const [f, setF] = useState({ year_name: `${y}/${y + 1}`, start: `${y}-08-25`, end: `${y + 1}-06-15`, sections: '1', branch_id: useAuth((s) => s.profile?.branch_id) ?? '' })
  const [busy, setBusy] = useState(false)
  const set = (k: string) => (e: any) => setF({ ...f, [k]: e.target.value })
  if (!can('academic', 'create')) return <div className="card p-10 text-center text-sm">لم يُجهَّز العام الدراسي بعد. يجهّزه مدير المدرسة أو الوكيل الأكاديمي</div>
  return (
    <>
      <PageHeader title="الإعداد الدراسي" subtitle="خطوة واحدة تجهّز المدرسة من الروضة إلى الثاني عشر" />
      <div className="card mx-auto max-w-xl space-y-4 p-5">
        <div className="grid grid-cols-2 gap-3">
          <Field label="العام الدراسي *" className="col-span-2"><Input value={f.year_name} onChange={set('year_name')} /></Field>
          <Field label="بداية العام *"><Input type="date" value={f.start} onChange={set('start')} /></Field>
          <Field label="نهاية العام *"><Input type="date" value={f.end} onChange={set('end')} /></Field>
          <Field label="المبنى"><BranchSelect value={f.branch_id} onChange={(b) => setF({ ...f, branch_id: b })} /></Field>
          <Field label="عدد الشعب لكل صف"><Select value={f.sections} onChange={set('sections')}>{[1, 2, 3, 4, 5, 6].map((n) => <option key={n}>{n}</option>)}</Select></Field>
        </div>
        <p className="text-sm leading-7 text-stone-600">يُنشئ فصلين، و14 صفاً مرتبة للترفيع، والشعب، والمواد الأساسية، و7 حصص، وأوزان تقييم 40/60. كل ذلك قابل للتعديل بعدها.</p>
        <Button size="lg" className="w-full" loading={busy} onClick={async () => { setBusy(true); await run(supabase.rpc('seed_school_defaults', { p: f }), { success: 'جُهّز العام الدراسي', keys: YKEYS }); setBusy(false) }}><Sparkles className="h-4 w-4" /> جهّز المدرسة</Button>
      </div>
    </>
  )
}

function Years() {
  const run = useRun()
  const { can } = usePermission()
  const { data: years } = useYears()
  const [to, setTo] = useState('')
  const cur = years?.find((y) => y.is_current)
  const later = (years ?? []).filter((y) => cur && y.start_date > cur.start_date)
  const promote = async () => {
    const t = years?.find((y) => y.id === to)
    if (!cur || !t) return toast.error('اختر العام الجديد')
    if (!(await askConfirm({ title: `ترفيع الطلاب إلى ${t.name}؟`, description: `كل طالب مقيَّد في ${cur.name} ينتقل إلى الصف التالي بلا شعبة، والراسب يبقى في صفه، وآخر صف يتخرج. وزّع الشعب بعدها من قائمة الطلاب.`, confirmLabel: 'رفّع الطلاب', hold: true }))) return
    await run(supabase.rpc('promote_students', { p_from_year: cur.id, p_to_year: to }), { success: (n) => `عولج ${n} طالب`, keys: ['enrollments', 'students', 'school-home'] })
  }
  return (
    <>
      <CrudPage title="الأعوام الدراسية" table="academic_years" module="academic" orderBy="start_date"
        columns={[{ key: 'name', label: 'العام' }, { key: 'start_date', label: 'من', render: (r) => fmtDate(r.start_date) }, { key: 'end_date', label: 'إلى', render: (r) => fmtDate(r.end_date) },
          { key: 'is_current', label: '', render: (r) => r.is_current ? <Badge tone="green">الحالي</Badge> : can('academic', 'update') ? <Button size="sm" variant="secondary" onClick={async () => { if (await askConfirm({ title: `جعل ${r.name} العام الحالي؟`, description: 'تنتقل كل الشاشات إليه، وتبقى سجلات العام السابق محفوظة.' })) void run(supabase.rpc('set_current_academic_year', { p_year: r.id }), { success: 'تم', keys: YKEYS }) }}>اجعله الحالي</Button> : null }]}
        fields={[{ name: 'name', label: 'الاسم', required: true }, { name: 'start_date', label: 'من', type: 'date', required: true }, { name: 'end_date', label: 'إلى', type: 'date', required: true }]} />
      {later.length > 0 && can('students', 'update') && can('academic', 'update') && (
        <div className="card mt-4 flex flex-wrap items-end gap-3 p-4"><Field label="ترفيع طلاب العام الحالي إلى"><Select value={to} onChange={(e) => setTo(e.target.value)}><option value="">— اختر —</option>{later.map((y) => <option key={y.id} value={y.id}>{y.name}</option>)}</Select></Field><Button onClick={promote}>ترفيع</Button></div>)}
    </>
  )
}

function Sections({ yearId }: { yearId: string }) {
  const { data: staff } = useStaff()
  const names = Object.fromEntries((staff ?? []).map((s) => [s.id, s.name]))
  return <CrudPage title="الشُّعب" table="sections" module="academic" select="*,grade:grades(name,sort_order),branch:branches(name),room:rooms(name)" filter={{ academic_year_id: yearId }} fixed={{ academic_year_id: yearId }} orderBy="created_at" ascending canDelete
    columns={[{ key: 'grade', label: 'الصف', render: (r) => r.grade?.name }, { key: 'name', label: 'الشعبة' }, { key: 'branch', label: 'المبنى', render: (r) => r.branch?.name }, { key: 'capacity', label: 'السعة' }, { key: 'homeroom_teacher_id', label: 'رائد الشعبة', render: (r) => names[r.homeroom_teacher_id] ?? '—' }]}
    fields={[{ name: 'grade_id', label: 'الصف', type: 'select', required: true, optionsFrom: { table: 'grades' } }, { name: 'name', label: 'الشعبة', required: true }, { name: 'branch_id', label: 'المبنى', type: 'select', required: true, optionsFrom: { table: 'branches', filter: { is_active: true } } }, { name: 'capacity', label: 'السعة', type: 'number', default: 30 },
      { name: 'homeroom_teacher_id', label: 'رائد الشعبة', type: 'select', options: (staff ?? []).map((s) => ({ value: s.id, label: s.name })) }, { name: 'room_id', label: 'القاعة', type: 'select', optionsFrom: { table: 'rooms' } }]} />
}

function GradePlan() {
  const run = useRun(); const del = useDeleteRecord()
  const { can } = usePermission()
  const { data: grades } = useGrades(); const { data: subjects } = useSubjects()
  const [g, setG] = useState(''); const [s, setS] = useState('')
  const grade = g || grades?.find((x) => x.name === 'الأول')?.id || grades?.[0]?.id || ''
  const { data } = useQuery({ queryKey: ['grade_subjects', grade], enabled: !!grade, queryFn: () => must(supabase.from('grade_subjects').select('*,subject:subjects(name)').eq('grade_id', grade).order('created_at')) as Promise<any[]> })
  const edit = can('academic', 'update')
  const upd = (id: string, k: string, v: string) => run(supabase.from('grade_subjects').update({ [k]: Number(v) }).eq('id', id), { success: 'تم الحفظ', keys: ['grade_subjects'] })
  return (
    <>
      <PageHeader title="مواد الصف" subtitle="النصاب الأسبوعي والدرجة العظمى ودرجة النجاح" actions={<GradeSelect value={grade} onChange={setG} />} />
      <div className="card divide-y divide-cream-200">
        <div className="grid grid-cols-[1fr_4.5rem_4.5rem_4.5rem_2rem] gap-2 p-3 text-xs font-semibold text-stone-500"><span>المادة</span><span>حصص</span><span>العظمى</span><span>النجاح</span><span /></div>
        {(data ?? []).map((r) => (
          <div key={r.id} className="grid grid-cols-[1fr_4.5rem_4.5rem_4.5rem_2rem] items-center gap-2 p-2 px-3 text-sm">
            <span className="font-semibold">{r.subject?.name}</span>
            {(['weekly_periods', 'max_score', 'min_score'] as const).map((k) => <Input key={k} aria-label={k} type="number" min={0} disabled={!edit} defaultValue={r[k]} onBlur={(e) => { if (Number(e.target.value) !== Number(r[k])) void upd(r.id, k, e.target.value) }} />)}
            {can('academic', 'delete') && <button aria-label="حذف" className="text-red-600" onClick={() => del(`حذف ${r.subject?.name} من الصف؟`, () => supabase.from('grade_subjects').delete().eq('id', r.id), { keys: ['grade_subjects'] })}><Trash2 className="h-4 w-4" /></button>}
          </div>))}
        {!data?.length && <div className="p-6 text-center text-sm text-stone-500">لا مواد لهذا الصف</div>}
        {can('academic', 'create') && <div className="flex gap-2 p-3"><Select value={s} onChange={(e) => setS(e.target.value)}><option value="">— أضف مادة —</option>{(subjects ?? []).filter((x) => !data?.some((d) => d.subject_id === x.id)).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select>
          <Button disabled={!s} onClick={() => run(supabase.from('grade_subjects').insert({ grade_id: grade, subject_id: s }), { success: 'أُضيفت', keys: ['grade_subjects'], done: () => setS('') })}>إضافة</Button></div>}
      </div>
    </>
  )
}

function Teaching({ yearId }: { yearId: string }) {
  const run = useRun()
  const { can } = usePermission()
  const { data: staff } = useStaff()
  const [y, setY] = useState(yearId); const [sec, setSec] = useState('')
  const { data: rows } = useQuery({ queryKey: ['teacher_assignments', sec], enabled: !!sec, queryFn: () => must(supabase.from('teacher_assignments').select('id,subject_id,employee_id').eq('section_id', sec)) as Promise<any[]> })
  const { data: subs } = useQuery({ queryKey: ['section-subjects', sec], enabled: !!sec, queryFn: async () => { const s = (await must(supabase.from('sections').select('grade_id').eq('id', sec).single())) as any; return (await must(supabase.from('grade_subjects').select('subject_id,weekly_periods,subject:subjects(name)').eq('grade_id', s.grade_id))) as any[] } })
  const teachers = [...(staff ?? [])].sort((a, b) => Number(b.is_teacher) - Number(a.is_teacher))
  const set = (subject: string, emp: string) => {
    const cur = rows?.find((r) => r.subject_id === subject)
    const q = !emp ? supabase.from('teacher_assignments').delete().eq('id', cur?.id) : cur ? supabase.from('teacher_assignments').update({ employee_id: emp }).eq('id', cur.id) : supabase.from('teacher_assignments').insert({ academic_year_id: y, section_id: sec, subject_id: subject, employee_id: emp })
    return run(q, { success: 'تم الحفظ', keys: ['teacher_assignments', 'my-teaching', 'section-teachers'] })
  }
  return (
    <>
      <PageHeader title="توزيع المعلمين" subtitle="المعلم يحضّر ويرصد لشعبه ومواده المسندة هنا فقط" actions={<><YearSelect value={y} onChange={(v) => { setY(v); setSec('') }} /><SectionSelect yearId={y} value={sec} onChange={setSec} /></>} />
      {!sec ? <div className="card p-10 text-center text-sm text-stone-500">اختر الشعبة</div> : (
        <div className="card divide-y divide-cream-200">{(subs ?? []).map((s) => (
          <div key={s.subject_id} className="grid gap-2 p-3 sm:grid-cols-[1fr_18rem] sm:items-center"><span className="font-semibold">{s.subject?.name} <span className="text-xs font-normal text-stone-500">{s.weekly_periods} حصص</span></span>
            <Select aria-label={`معلم ${s.subject?.name}`} disabled={!can('academic', 'update')} value={rows?.find((r) => r.subject_id === s.subject_id)?.employee_id ?? ''} onChange={(e) => void set(s.subject_id, e.target.value)}><option value="">— بلا معلم —</option>{teachers.map((t) => <option key={t.id} value={t.id}>{t.name}</option>)}</Select></div>))}
          {!subs?.length && <div className="p-6 text-center text-sm text-stone-500">لا مواد لهذا الصف. أضفها من «مواد الصف»</div>}</div>)}
    </>
  )
}
