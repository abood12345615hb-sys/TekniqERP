import { useEffect, useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Printer } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { askConfirm } from '@/store/confirm.store'
import { useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { useCompany } from '@/hooks/useLookups'
import { fmtDate, fmtNum } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { DataTable } from '@/components/data/DataTable'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Badge, StatusBadge } from '@/components/ui/Badge'
import { Tabs } from '@/components/ui/Tabs'
import { Field, Input, Select } from '@/components/ui/Field'
import { NeedYear, Nothing, SectionSelect } from '../components/bits'
import { RESULT, must, useCurrentYear, useSections, useTerms } from '../data'

export default function MarksPage() { return <NeedYear><Inner /></NeedYear> }
function Inner() {
  const { can } = usePermission(); const { year } = useCurrentYear(); const { data: terms } = useTerms(year!.id)
  const [tab, setTab] = useState<'entry' | 'results'>('entry'); const [t, setT] = useState('')
  const term = terms?.find((x) => x.id === t) ?? terms?.find((x) => !x.is_locked && x.end_date >= new Date().toISOString().slice(0, 10)) ?? terms?.[0]
  if (terms && !term) return <Nothing>أضف الفصول الدراسية من «الإعداد الدراسي»</Nothing>
  if (!term) return null
  const pick = <Select aria-label="الفصل" value={term.id} onChange={(e) => setT(e.target.value)}>{terms!.map((x) => <option key={x.id} value={x.id}>{x.name}{x.is_locked ? ' (مقفل)' : ''}</option>)}</Select>
  return <>{can('marks') && <Tabs tabs={[['entry', 'الرصد والاعتماد'], ['results', 'النتائج والشهادات']] as const} value={tab} onChange={setTab} />}{tab === 'entry' ? <Progress term={term} pick={pick} /> : <Results term={term} pick={pick} />}</>
}

function Progress({ term, pick }: { term: any; pick: React.ReactNode }) {
  const { year } = useCurrentYear(); const { data: sections } = useSections(year!.id); const [sec, setSec] = useState(''); const [open, setOpen] = useState<any>(null)
  const { data, isLoading } = useQuery({ queryKey: ['marks-progress', term.id], queryFn: () => must(supabase.rpc('marks_progress', { p_term: term.id })) as Promise<any[]> })
  const nm = Object.fromEntries((sections ?? []).map((s) => [s.id, s.label])); const rows = (data ?? []).filter((r) => !sec || r.section_id === sec).map((r) => ({ ...r, id: `${r.section_id}:${r.subject_id}` })).sort((a, b) => Number(Number(b.submitted) > 0) - Number(Number(a.submitted) > 0))
  if (open) return <Sheet term={term} row={open} label={nm[open.section_id]} onBack={() => setOpen(null)} />
  return (<><PageHeader title="رصد الدرجات" subtitle="افتح شعبة ومادة للرصد أو الاعتماد" actions={<>{pick}<SectionSelect yearId={year!.id} value={sec} onChange={setSec} all="كل الشعب" /></>} />
    <DataTable loading={isLoading} rows={rows} onRowClick={setOpen} columns={[{ key: 's', header: 'الشعبة', render: (r: any) => <b>{nm[r.section_id]}</b> }, { key: 'm', header: 'المادة', render: (r: any) => <>{r.subject}<span className="block text-xs text-stone-500">{r.teacher ?? 'بلا معلم'}</span></> },
      { key: 'p', header: 'المرصود', render: (r: any) => { const n = Number(r.draft) + Number(r.submitted) + Number(r.approved); return `${n} من ${r.expected}` } },
      { key: 'st', header: 'الحالة', render: (r: any) => { const e = Number(r.expected); return !e ? <Badge>لا طلاب</Badge> : Number(r.approved) >= e ? <Badge tone="green">معتمد</Badge> : Number(r.submitted) ? <Badge tone="amber">{r.submitted} بانتظار الاعتماد</Badge> : Number(r.draft) ? <Badge tone="blue">مسودة</Badge> : <Badge>لم يبدأ</Badge> } }]} /></>)
}

function Sheet({ term, row, label, onBack }: { term: any; row: any; label: string; onBack: () => void }) {
  const run = useRun(); const { can } = usePermission(); const { year } = useCurrentYear(); const { data: sections } = useSections(year!.id); const grade = sections?.find((s) => s.id === row.section_id)?.grade_id
  const [v, setV] = useState<Record<string, string>>({}); const [busy, setBusy] = useState(false)
  const { data } = useQuery({ queryKey: ['marks-sheet', term.id, row.id], enabled: !!grade, queryFn: async () => {
    const [st, ty, mk] = await Promise.all([must(supabase.from('v_enrollments').select('student_id,full_name').eq('section_id', row.section_id).eq('status', 'enrolled').order('full_name')), must(supabase.from('assessment_types').select('*').eq('academic_year_id', year!.id).or(`grade_id.is.null,grade_id.eq.${grade}`).order('created_at')), must(supabase.from('marks').select('student_id,assessment_type_id,score,status').eq('section_id', row.section_id).eq('subject_id', row.subject_id).eq('term_id', term.id).limit(2000))])
    return { st: st as any[], ty: ty as any[], mk: Object.fromEntries((mk as any[]).map((m) => [`${m.student_id}:${m.assessment_type_id}`, m])) as Record<string, any> } } })
  useEffect(() => { if (data) setV(Object.fromEntries(Object.entries(data.mk).map(([k, m]) => [k, String(Number(m.score))]))) }, [data])
  if (!data) return null
  const lockCell = (k: string) => term.is_locked || ['approved', 'locked'].includes(data.mk[k]?.status)
  const st = Object.values(data.mk).map((m) => m.status); const has = (s: string) => st.includes(s)
  const total = (id: string) => data.ty.reduce((s, t) => s + (Number(v[`${id}:${t.id}`] || 0) / Number(t.max_score)) * Number(t.weight), 0)
  const over = (id: string, t: any) => Number(v[`${id}:${t.id}`] || 0) > Number(t.max_score)
  const missing = data.st.length * data.ty.length - Object.values(v).filter((x) => x !== '').length
  const save = async (submit: boolean) => {
    if (data.st.some((s) => data.ty.some((t) => over(s.student_id, t)))) return toast.error('توجد درجة أعلى من العظمى')
    if (submit && missing > 0 && !(await askConfirm({ title: `${missing} خانة فارغة`, description: 'الطالب الذي تنقصه درجة لا تُحسب نتيجته. هل ترسل الموجود؟', confirmLabel: 'إرسال' }))) return
    const rows = data.st.flatMap((s) => data.ty.map((t) => ({ k: `${s.student_id}:${t.id}`, student_id: s.student_id, type_id: t.id }))).filter((r) => !lockCell(r.k) && (v[r.k] || data.mk[r.k])).map((r) => ({ student_id: r.student_id, type_id: r.type_id, score: v[r.k] === '' || v[r.k] == null ? null : Number(v[r.k]) }))
    setBusy(true); await run(supabase.rpc('save_marks', { p_section: row.section_id, p_term: term.id, p_subject: row.subject_id, p_rows: rows, p_submit: submit }), { success: submit ? 'أُرسلت للاعتماد' : 'حُفظت مسودة', keys: ['marks-sheet', 'marks-progress'] }); setBusy(false)
  }
  const review = (ok: boolean) => run(supabase.rpc('review_marks', { p_section: row.section_id, p_term: term.id, p_subject: row.subject_id, p_approve: ok }), { success: (n) => (ok ? `اعتُمدت ${n} درجة` : `أُعيدت ${n} درجة للمعلم`), keys: ['marks-sheet', 'marks-progress'] })
  const locked = has('locked') || term.is_locked
  return (<><PageHeader title={`${row.subject} · ${label}`} subtitle={`${term.name}${row.teacher ? ` · ${row.teacher}` : ''}${has('submitted') ? ' · أُرسلت وتنتظر الاعتماد' : ''}`} actions={<Button variant="secondary" onClick={onBack}>رجوع</Button>} />
    {!data.ty.length ? <Nothing>عرّف أوزان التقييم في «الإعداد الدراسي» أولاً</Nothing> : !data.st.length ? <Nothing>لا طلاب في الشعبة</Nothing> : <>
      <div className="card overflow-x-auto"><table className="w-full sm:min-w-[34rem] text-sm"><thead><tr className="bg-cream-100 text-xs text-stone-600"><th className="sticky start-0 bg-cream-100 p-2 text-start">الطالب</th>{data.ty.map((t) => <th key={t.id} className="p-2">{t.name}<span className="block font-normal">من {Number(t.max_score)} · وزن {Number(t.weight)}%</span></th>)}<th className="p-2">المجموع</th></tr></thead>
        <tbody>{data.st.map((s) => <tr key={s.student_id} className="border-t border-cream-200"><td className="sticky start-0 bg-surface p-2 font-semibold">{s.full_name}</td>{data.ty.map((t) => { const k = `${s.student_id}:${t.id}`; return <td key={t.id} className="p-1.5 text-center"><Input aria-label={`${t.name}: ${s.full_name}`} className={`mx-auto !w-16 !px-1 text-center sm:!w-20 ${over(s.student_id, t) ? '!border-red-500' : ''}`} inputMode="decimal" type="number" min={0} max={Number(t.max_score)} step="any" disabled={lockCell(k)} value={v[k] ?? ''} onChange={(e) => setV({ ...v, [k]: e.target.value })} /></td> })}<td className="p-2 text-center font-bold">{fmtNum(Math.round(total(s.student_id) * 10) / 10)}%</td></tr>)}</tbody></table></div>
      <div className="mt-4 flex flex-wrap items-center justify-end gap-2">{locked ? <span className="text-sm text-stone-600">الدرجات مقفلة لأن النتائج منشورة أو الفصل مقفل</span> : <>
        {can('marks', 'approve') && (has('submitted') || has('approved')) && <Button variant="secondary" onClick={() => review(false)}>إعادة للمعلم</Button>}
        {can('marks', 'approve') && has('submitted') && <Button onClick={() => review(true)}>اعتماد</Button>}
        {data.st.some((s) => data.ty.some((t) => !lockCell(`${s.student_id}:${t.id}`))) && <><Button variant="secondary" loading={busy} onClick={() => save(false)}>حفظ مسودة</Button><Button loading={busy} onClick={() => save(true)}>إرسال للاعتماد</Button></>}</>}</div></>}</>)
}

function Results({ term, pick }: { term: any; pick: React.ReactNode }) {
  const run = useRun(); const { can } = usePermission(); const { year } = useCurrentYear(); const [sec, setSec] = useState(''); const [cert, setCert] = useState<any>(null); const [un, setUn] = useState<string | null>(null)
  const K = ['term-results', 'term-ready', 'marks-progress', 'marks-sheet']
  const { data: ready } = useQuery({ queryKey: ['term-ready', term.id], queryFn: () => must(supabase.rpc('term_readiness', { p_term: term.id })) as Promise<any[]> })
  const { data, isLoading } = useQuery({ queryKey: ['term-results', term.id, sec], queryFn: () => { let q = supabase.from('term_results').select('*,student:students(full_name,student_no),section:sections(name,grade:grades(name))').eq('term_id', term.id); if (sec) q = q.eq('section_id', sec); return must(q.order('percentage', { ascending: false }).limit(1000)) as Promise<any[]> } })
  const { data: n } = useQuery({ queryKey: ['term-results', term.id, sec, 'n'], queryFn: async () => { const c = async (f: (q: any) => any) => { let q = supabase.from('term_results').select('id', { count: 'exact', head: true }).eq('term_id', term.id); if (sec) q = q.eq('section_id', sec); const { count, error } = await f(q); if (error) throw error; return Number(count ?? 0) }; const [pub, inc, wait] = await Promise.all([c((q) => q.not('published_at', 'is', null)), c((q) => q.eq('result_status', 'incomplete')), c((q) => q.is('published_at', null).neq('result_status', 'incomplete'))]); return { pub, inc, wait } } })
  const pub = n?.pub ?? 0, inc = n?.inc ?? 0, wait = n?.wait ?? 0; const appr = can('marks', 'approve')
  const bad = (ready ?? []).filter((r) => Number(r.weights) !== 100); const left = (ready ?? []).filter((r) => Number(r.approved) < Number(r.expected))
  return (<><PageHeader title="النتائج" subtitle={data?.length ? `${pub} منشورة · ${wait} جاهزة للنشر · ${inc} غير مكتملة` : 'احسب النتائج بعد اعتماد الدرجات'} actions={<>{pick}<SectionSelect yearId={year!.id} value={sec} onChange={setSec} all="كل الشعب" /></>} />
    {bad.length > 0 && <div className="mb-3 rounded-lg bg-red-50 p-3 text-sm text-red-800">أوزان التقييم لا تساوي 100 في: {bad.map((r) => `${r.grade_name} (${Number(r.weights)})`).join('، ')}. صحّحها قبل حساب النتائج.</div>}
    {left.length > 0 && <div className="mb-3 rounded-lg bg-amber-50 p-3 text-sm text-amber-900">درجات لم تكتمل أو لم تُعتمد: {left.map((r) => `${r.grade_name} (${Number(r.expected) - Number(r.approved)})`).join('، ')}</div>}
    {appr && <div className="mb-4 flex flex-wrap gap-2"><Button disabled={bad.length > 0} onClick={() => run(supabase.rpc('compute_term_results', { p_term: term.id }), { success: (n) => `حُسبت نتائج ${n} طالب`, keys: K })}>حساب النتائج</Button>
      <Button variant="gold" disabled={!wait} onClick={async () => { if (await askConfirm({ title: 'نشر النتائج لأولياء الأمور؟', description: 'تظهر في البوابة وتُقفل الدرجات. غير المكتملة لا تُنشر. النشر لكل الشعب.', confirmLabel: 'نشر' })) void run(supabase.rpc('publish_term_results', { p_term: term.id }), { success: (n) => `نُشرت ${n} نتيجة`, keys: K }) }}>نشر النتائج</Button>
      {pub > 0 && <Button variant="secondary" onClick={() => setUn('')}>إلغاء النشر</Button>}</div>}
    <DataTable loading={isLoading} rows={data ?? []} columns={[{ key: 'n', header: 'الطالب', render: (r: any) => <><b>{r.student?.full_name}</b><span className="block text-xs text-stone-500">{r.section?.grade?.name} / {r.section?.name}</span></> }, { key: 'p', header: 'النسبة', render: (r: any) => <b>{Number(r.percentage ?? 0)}% {r.grade_letter}</b> }, { key: 'k', header: 'الترتيب', render: (r: any) => r.rank_in_section }, { key: 's', header: 'النتيجة', render: (r: any) => <StatusBadge map={RESULT} value={r.result_status} /> },
      { key: 'c', header: '', render: (r: any) => (r.published_at ? can('certificates', 'create') && <Button size="sm" variant="secondary" onClick={() => setCert(r)}>شهادة</Button> : <Badge>غير منشورة</Badge>) }]} />
    {cert && <Certificate r={cert} term={term} yearName={year!.name} onClose={() => setCert(null)} />}
    {un !== null && <Modal open onClose={() => setUn(null)} title="إلغاء نشر النتائج" footer={<><Button variant="secondary" onClick={() => setUn(null)}>رجوع</Button><Button variant="danger" onClick={() => (un.trim() ? run(supabase.rpc('unpublish_term_results', { p_term: term.id, p_reason: un }), { success: 'أُلغي النشر وفُتحت الدرجات للتصحيح', keys: K, done: () => setUn(null) }) : toast.error('اكتب السبب'))}>إلغاء النشر</Button></>}><Field label="السبب *"><Input autoFocus value={un} onChange={(e) => setUn(e.target.value)} /></Field></Modal>}
  </>)
}

function Certificate({ r, term, yearName, onClose }: { r: any; term: any; yearName: string; onClose: () => void }) {
  const run = useRun(); const { data: company } = useCompany(); const [sign, setSign] = useState(''); const [c, setC] = useState<any>(null)
  const { data: old } = useQuery({ queryKey: ['certificate', r.student_id, term.id], queryFn: async () => ((await must(supabase.from('certificates').select('serial_no,qr_token,issued_at,signed_by').eq('student_id', r.student_id).eq('term_id', term.id).order('issued_at', { ascending: false }).limit(1))) as any[])[0] ?? null })
  const { data: subs } = useQuery({ queryKey: ['certificate-subjects', r.student_id, term.id], queryFn: async () => {
    const grade = ((await must(supabase.from('sections').select('grade_id').eq('id', r.section_id).single())) as any).grade_id
    const [m, gs, ty] = await Promise.all([must(supabase.from('marks').select('subject_id,assessment_type_id,score').eq('student_id', r.student_id).eq('term_id', term.id)), must(supabase.from('grade_subjects').select('subject_id,max_score,min_score,subject:subjects(name)').eq('grade_id', grade)), must(supabase.from('assessment_types').select('id,weight,max_score').eq('academic_year_id', r.academic_year_id))])
    const w = Object.fromEntries((ty as any[]).map((t) => [t.id, Number(t.weight) / Number(t.max_score)]))
    return (gs as any[]).map((g) => ({ name: g.subject?.name, max: Number(g.max_score), min: Number(g.min_score), score: Math.round((((m as any[]).filter((x) => x.subject_id === g.subject_id).reduce((s, x) => s + Number(x.score) * (w[x.assessment_type_id] ?? 0), 0)) / 100) * Number(g.max_score) * 10) / 10 })) } })
  const doc = c ?? old
  return <Modal open onClose={onClose} size="lg" title={`شهادة ${r.student?.full_name}`} footer={<><Button variant="secondary" onClick={onClose}>إغلاق</Button>{doc ? <Button onClick={() => window.print()}><Printer className="h-4 w-4" /> طباعة</Button> : <Button onClick={() => run(supabase.rpc('issue_certificate', { p_student: r.student_id, p_term: term.id, p_kind: 'term', p_signed_by: sign || null }), { success: 'صدرت الشهادة', keys: ['certificate'], done: (d) => setC({ ...d, issued_at: new Date().toISOString(), signed_by: sign }) })}>إصدار</Button>}</>}>
    {!doc && <Field label="الموقّع" className="mb-4"><Input placeholder="مثال: مدير المدرسة" value={sign} onChange={(e) => setSign(e.target.value)} /></Field>}
    <div id="report-print" className="space-y-4 text-sm"><div className="text-center">{company?.logo_url && <img src={company.logo_url} alt="" className="mx-auto mb-2 h-16 object-contain" />}<div className="text-xl font-bold text-brand-800">{company?.name}</div><b>شهادة نتائج {term.name}</b><div>العام الدراسي {yearName}</div></div>
      <div className="flex flex-wrap justify-between gap-2"><span>الطالب: <b>{r.student?.full_name}</b></span><span>{r.section?.grade?.name} / {r.section?.name}</span><span dir="ltr">{r.student?.student_no}</span></div>
      <table className="w-full"><thead><tr className="bg-cream-100"><th className="p-2 text-start">المادة</th><th className="p-2">العظمى</th><th className="p-2">الدرجة</th></tr></thead><tbody>{(subs ?? []).map((s) => <tr key={s.name} className="border-t border-cream-300"><td className="p-2">{s.name}</td><td className="p-2 text-center">{s.max}</td><td className={`p-2 text-center font-bold ${s.score < s.min ? 'text-red-700' : ''}`}>{s.score}</td></tr>)}</tbody></table>
      <div className="flex flex-wrap justify-between gap-2 rounded-lg bg-cream-100 p-3 font-bold"><span>المجموع {Number(r.total)} من {Number(r.max_total)}</span><span>{[`${Number(r.percentage)}%`, r.grade_letter].filter(Boolean).join(' · ')}</span><span>{RESULT[r.result_status]?.[0]}</span><span>الترتيب {r.rank_in_section}</span></div>
      {doc && <div className="flex justify-between gap-3 pt-6 text-xs"><span>الرقم: <b dir="ltr">{doc.serial_no}</b><br />تاريخ الإصدار: {fmtDate(doc.issued_at)}</span><span className="text-center">{doc.signed_by || 'إدارة المدرسة'}<br /><br />.....................</span></div>}</div></Modal>
}
