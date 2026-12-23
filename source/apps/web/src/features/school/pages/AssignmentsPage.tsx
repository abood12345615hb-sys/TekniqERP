import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Plus } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate, toISODate } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { DataTable } from '@/components/data/DataTable'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Field, Input, Select, Textarea } from '@/components/ui/Field'
import { NeedYear, Nothing } from '../components/bits'
import { must, useCurrentYear, useMyTeaching, useSections } from '../data'

export default function AssignmentsPage() { return <NeedYear><Inner /></NeedYear> }
function Inner() {
  const run = useRun(); const { can } = usePermission(); const me = useAuth((s) => s.profile?.employee_id); const { year } = useCurrentYear(); const { data: sections } = useSections(year!.id); const { data: mine } = useMyTeaching(year!.id)
  const [f, setF] = useState<any>(null); const [open, setOpen] = useState<any>(null); const nm = Object.fromEntries((sections ?? []).map((s) => [s.id, s.label]))
  const { data, isLoading } = useQuery({ queryKey: ['assignments', year!.id], queryFn: () => must(supabase.from('assignments').select('*,subject:subjects(name),subs:assignment_submissions(id,score)').eq('academic_year_id', year!.id).order('created_at', { ascending: false }).limit(300)) as Promise<any[]> })
  const save = () => {
    if (!f.key || !f.title.trim()) return toast.error('اختر الشعبة والمادة واكتب العنوان')
    const [section_id, subject_id] = f.key.split(':'); const p = { title: f.title.trim(), description: f.description || null, due_date: f.due_date || null }
    void run(f.id ? supabase.from('assignments').update(p).eq('id', f.id) : supabase.from('assignments').insert({ ...p, academic_year_id: year!.id, section_id, subject_id, teacher_id: me }), { success: f.id ? 'تم الحفظ' : 'نُشر الواجب في بوابة الشعبة', keys: ['assignments'], done: () => setF(null) })
  }
  if (open) return <Submissions a={open} label={nm[open.section_id]} onBack={() => setOpen(null)} />
  return (<><PageHeader title="الواجبات" subtitle="تظهر للطلاب وأولياء الأمور في البوابة" actions={!!mine?.length && <Button onClick={() => setF({ key: mine.length === 1 ? `${mine[0].section_id}:${mine[0].subject_id}` : '', title: '', description: '', due_date: toISODate(new Date(Date.now() + 2 * 864e5)) })}><Plus className="h-4 w-4" /> واجب جديد</Button>} />
    {mine && !mine.length && !can('assignments', 'approve') && !data?.length ? <Nothing>لم تُسند إليك شعبة ومادة بعد</Nothing> :
    <DataTable loading={isLoading} rows={data ?? []} onRowClick={setOpen} columns={[{ key: 't', header: 'الواجب', render: (r: any) => <><b>{r.title}</b><span className="block text-xs text-stone-500">{r.subject?.name} · {nm[r.section_id]}</span></> }, { key: 'd', header: 'التسليم', render: (r: any) => fmtDate(r.due_date) }, { key: 's', header: 'سلّموا', render: (r: any) => `${r.subs.length}${r.subs.some((x: any) => x.score == null) ? ` (${r.subs.filter((x: any) => x.score == null).length} بلا تصحيح)` : ''}` }, { key: 'e', header: '', render: (r: any) => r.teacher_id === me && <button className="text-xs font-semibold text-brand-700 underline" onClick={(e) => { e.stopPropagation(); setF({ ...r, key: `${r.section_id}:${r.subject_id}`, description: r.description ?? '', due_date: r.due_date ?? '' }) }}>تعديل</button> }]} />}
    {f && <Modal open onClose={() => setF(null)} title={f.id ? 'تعديل الواجب' : 'واجب جديد'} footer={<><Button variant="secondary" onClick={() => setF(null)}>إلغاء</Button><Button onClick={save}>{f.id ? 'حفظ' : 'نشر'}</Button></>}><div className="space-y-3"><Field label="الشعبة والمادة *"><Select disabled={!!f.id} value={f.key} onChange={(e) => setF({ ...f, key: e.target.value })}><option value="">— اختر —</option>{(mine ?? []).map((m) => <option key={`${m.section_id}:${m.subject_id}`} value={`${m.section_id}:${m.subject_id}`}>{nm[m.section_id]} · {m.subject?.name}</option>)}</Select></Field><Field label="العنوان *"><Input value={f.title} onChange={(e) => setF({ ...f, title: e.target.value })} /></Field><Field label="المطلوب"><Textarea rows={4} value={f.description} onChange={(e) => setF({ ...f, description: e.target.value })} /></Field><Field label="آخر موعد"><Input type="date" value={f.due_date} onChange={(e) => setF({ ...f, due_date: e.target.value })} /></Field></div></Modal>}
  </>)
}
function Submissions({ a, label, onBack }: { a: any; label: string; onBack: () => void }) {
  const run = useRun(); const me = useAuth((s) => s.profile?.employee_id); const { can } = usePermission(); const [g, setG] = useState<any>(null); const edit = a.teacher_id === me || can('assignments', 'update')
  const { data: st } = useQuery({ queryKey: ['assignments', a.id, 'st'], queryFn: () => must(supabase.from('v_enrollments').select('student_id,full_name').eq('section_id', a.section_id).eq('status', 'enrolled').order('full_name')) as Promise<any[]> })
  const { data: subs, isLoading } = useQuery({ queryKey: ['assignments', a.id, 'subs'], queryFn: () => must(supabase.from('assignment_submissions').select('*').eq('assignment_id', a.id)) as Promise<any[]> })
  const rows = (st ?? []).map((s) => ({ ...s, id: s.student_id, sub: subs?.find((x) => x.student_id === s.student_id) }))
  return (<><PageHeader title={a.title} subtitle={`${a.subject?.name} · ${label} · ${fmtDate(a.due_date)}`} actions={<Button variant="secondary" onClick={onBack}>رجوع</Button>} />{a.description && <div className="card mb-4 whitespace-pre-wrap p-4 text-sm">{a.description}</div>}
    <DataTable loading={isLoading} rows={rows} onRowClick={(r: any) => r.sub && setG({ ...r.sub, name: r.full_name, score: r.sub.score ?? '', feedback: r.sub.feedback ?? '' })} columns={[{ key: 'n', header: 'الطالب', render: (r: any) => <b>{r.full_name}</b> }, { key: 's', header: 'التسليم', render: (r: any) => (r.sub ? fmtDate(r.sub.submitted_at) : <span className="text-stone-400">لم يسلّم</span>) }, { key: 'g', header: 'الدرجة', render: (r: any) => r.sub?.score ?? '—' }]} />
    {g && <Modal open onClose={() => setG(null)} title={g.name} footer={<><Button variant="secondary" onClick={() => setG(null)}>إغلاق</Button>{edit && <Button onClick={() => run(supabase.from('assignment_submissions').update({ score: g.score === '' ? null : Number(g.score), feedback: g.feedback || null }).eq('id', g.id), { success: 'حُفظ التصحيح', keys: ['assignments'], done: () => setG(null) })}>حفظ التصحيح</Button>}</>}><div className="space-y-3"><div className="whitespace-pre-wrap rounded-lg bg-cream-100 p-3 text-sm">{g.answer_text || 'بلا نص'}</div><Field label="الدرجة"><Input type="number" min={0} step="any" disabled={!edit} value={g.score} onChange={(e) => setG({ ...g, score: e.target.value })} /></Field><Field label="ملاحظة للطالب"><Input disabled={!edit} value={g.feedback} onChange={(e) => setG({ ...g, feedback: e.target.value })} /></Field></div></Modal>}</>)
}
