import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Plus } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate, fmtDateTime, toISODate } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { DataTable } from '@/components/data/DataTable'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Badge, StatusBadge } from '@/components/ui/Badge'
import { Tabs } from '@/components/ui/Tabs'
import { Field, Input, Select, Textarea } from '@/components/ui/Field'
import { NeedYear } from '../components/bits'
import { StudentPicker, type Picked } from '../components/StudentPicker'
import { must, useCurrentYear } from '../data'

const SEV: Record<string, [string, any]> = { minor: ['بسيطة', 'gray'], moderate: ['متوسطة', 'amber'], serious: ['جسيمة', 'red'] }
/** السلوك والعيادة: سجل واحد لكل واقعة، ويظهر لولي الأمر ما أُبلغ به فقط */
export default function StudentCarePage() { return <NeedYear><Inner /></NeedYear> }
function Inner() {
  const { can } = usePermission(); const tabs = ([['behavior', 'السلوك'], ['clinic', 'العيادة']] as const).filter(([k]) => can(k)); const [tab, setTab] = useState<'behavior' | 'clinic'>(tabs[0]?.[0] ?? 'behavior')
  return <><Tabs tabs={tabs} value={tab} onChange={setTab} /><Log key={tab} kind={tab} /></>
}
function Log({ kind }: { kind: 'behavior' | 'clinic' }) {
  const b = kind === 'behavior'; const table = b ? 'behavior_incidents' : 'clinic_visits'; const run = useRun(); const { can } = usePermission(); const { year } = useCurrentYear()
  const [s, setS] = useState<Picked | null>(null); const [f, setF] = useState<any>(null)
  const { data, isLoading } = useQuery({ queryKey: [table, year!.id], queryFn: () => must(supabase.from(table).select('*,student:students(full_name)').eq('academic_year_id', year!.id).order(b ? 'incident_date' : 'visit_at', { ascending: false }).limit(300)) as Promise<any[]> })
  const t = (k: string) => (e: any) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value })
  const save = () => { if (!s || !(b ? f.category : f.complaint)?.trim()) return toast.error(b ? 'اختر الطالب واكتب المخالفة' : 'اختر الطالب واكتب الشكوى'); void run(supabase.from(table).insert({ ...f, student_id: s.id, academic_year_id: year!.id }), { success: 'تم التسجيل', keys: [table], done: () => setF(null) }) }
  return (<><PageHeader title={b ? 'سجل السلوك' : 'زيارات العيادة'} subtitle={b ? 'ما عُلّم «أُبلغ ولي الأمر» يظهر له في البوابة' : undefined} actions={can(kind, 'create') && <Button onClick={() => { setS(null); setF(b ? { incident_date: toISODate(new Date()), category: '', severity: 'minor', action_taken: '', description: '', guardian_notified: false } : { complaint: '', treatment: '', medication_given: '', sent_home: false, guardian_notified: false }) }}><Plus className="h-4 w-4" /> تسجيل</Button>} />
    <DataTable loading={isLoading} rows={data ?? []} columns={b ? [{ key: 'n', header: 'الطالب', render: (r: any) => <><b>{r.student?.full_name}</b><span className="block text-xs text-stone-500">{fmtDate(r.incident_date)}</span></> }, { key: 'c', header: 'المخالفة', render: (r: any) => <>{r.category}{r.description && <span className="block text-xs text-stone-500">{r.description}</span>}</> }, { key: 's', header: 'الدرجة', render: (r: any) => <StatusBadge map={SEV} value={r.severity} /> }, { key: 'a', header: 'الإجراء', render: (r: any) => r.action_taken ?? '—' }, { key: 'g', header: '', render: (r: any) => (r.guardian_notified ? <Badge tone="blue">أُبلغ ولي الأمر</Badge> : can('behavior', 'update') && <button className="text-xs font-semibold text-brand-700 underline" onClick={() => run(supabase.from(table).update({ guardian_notified: true }).eq('id', r.id), { success: 'يظهر الآن لولي الأمر', keys: [table] })}>إظهار لولي الأمر</button>) }]
      : [{ key: 'n', header: 'الطالب', render: (r: any) => <><b>{r.student?.full_name}</b><span className="block text-xs text-stone-500">{fmtDateTime(r.visit_at)}</span></> }, { key: 'c', header: 'الشكوى', render: (r: any) => r.complaint }, { key: 't', header: 'العلاج', render: (r: any) => [r.treatment, r.medication_given].filter(Boolean).join(' · ') || '—' }, { key: 'h', header: '', render: (r: any) => r.sent_home && <Badge tone="amber">أُرسل للمنزل</Badge> }]} />
    {f && <Modal open onClose={() => setF(null)} title={b ? 'تسجيل واقعة' : 'تسجيل زيارة'} footer={<><Button variant="secondary" onClick={() => setF(null)}>إلغاء</Button><Button onClick={save}>حفظ</Button></>}><div className="space-y-3"><Field label="الطالب *"><StudentPicker yearId={year!.id} value={s} onChange={setS} /></Field>{b ? <><div className="grid grid-cols-2 gap-3"><Field label="المخالفة *" className="col-span-2"><Input value={f.category} onChange={t('category')} /></Field><Field label="الدرجة"><Select value={f.severity} onChange={t('severity')}>{Object.entries(SEV).map(([k, v]) => <option key={k} value={k}>{v[0]}</option>)}</Select></Field><Field label="التاريخ"><Input type="date" value={f.incident_date} onChange={t('incident_date')} /></Field></div><Field label="التفاصيل (للمدرسة فقط)"><Textarea value={f.description} onChange={t('description')} /></Field><Field label="الإجراء المتخذ"><Input value={f.action_taken} onChange={t('action_taken')} /></Field></> : <><Field label="الشكوى *"><Input value={f.complaint} onChange={t('complaint')} /></Field><Field label="ما قُدّم له"><Input value={f.treatment} onChange={t('treatment')} /></Field><Field label="دواء أُعطي"><Input value={f.medication_given} onChange={t('medication_given')} /></Field><label className="flex items-center gap-2 text-sm"><input type="checkbox" className="h-5 w-5 accent-brand-700" checked={f.sent_home} onChange={t('sent_home')} /> أُرسل إلى المنزل</label></>}<label className="flex items-center gap-2 text-sm"><input type="checkbox" className="h-5 w-5 accent-brand-700" checked={f.guardian_notified} onChange={t('guardian_notified')} /> أُبلغ ولي الأمر</label></div></Modal>}</>)
}
