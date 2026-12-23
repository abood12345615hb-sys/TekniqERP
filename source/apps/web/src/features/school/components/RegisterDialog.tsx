import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { useDebounce } from '@/hooks/useDebounce'
import { useRun } from '@/hooks/useRun'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Field, Input, Select } from '@/components/ui/Field'
import { GradeSelect, SectionSelect } from './bits'
import { REL, must } from '../data'

export function GuardianPicker({ onPick, placeholder = 'ابحث بالاسم أو الجوال' }: { onPick: (g: any) => void; placeholder?: string }) {
  const [q, setQ] = useState(''); const dq = useDebounce(q, 300).trim().replace(/[,()%*]/g, ' ').trim()
  const { data } = useQuery({ queryKey: ['guardian-search', dq], enabled: dq.length > 1, queryFn: () => must(supabase.from('v_guardians').select('id,name,phone').or(`name.ilike.%${dq}%,phone.ilike.%${dq}%`).limit(8)) as Promise<any[]> })
  return (
    <div><Input placeholder={placeholder} value={q} onChange={(e) => setQ(e.target.value)} />
      {dq.length > 1 && <div className="mt-1 divide-y divide-cream-200 rounded-lg border border-cream-300 bg-surface">{(data ?? []).map((g) => <button type="button" key={g.id} className="flex w-full justify-between p-2.5 text-start text-sm hover:bg-cream-100" onClick={() => { onPick(g); setQ('') }}><b>{g.name}</b><span dir="ltr">{g.phone}</span></button>)}{data && !data.length && <div className="p-3 text-center text-xs text-stone-500">لا نتائج</div>}</div>}</div>
  )
}

/** تسجيل طالب مع ولي أمره وصفه في خطوة واحدة */
export function RegisterDialog({ yearId, guardian, onClose, onDone }: { yearId: string; guardian?: any; onClose: () => void; onDone: (r: any) => void }) {
  const run = useRun()
  const myBranch = useAuth((s) => s.profile?.branch_id) ?? ''
  const [s, setS] = useState<any>({ full_name: '', gender: 'male', birth_date: '', national_id: '', nationality: '', branch_id: myBranch })
  const [g, setG] = useState<any>({ name: '', phone: '', national_id: '', relation: 'father', address: '' })
  const [pick, setPick] = useState<any>(guardian ?? null)
  const [grade, setGrade] = useState(''); const [sec, setSec] = useState(''); const [busy, setBusy] = useState(false)
  const st = (k: string) => (e: any) => setS({ ...s, [k]: e.target.value }); const gt = (k: string) => (e: any) => setG({ ...g, [k]: e.target.value })
  const save = async () => {
    if (!s.full_name.trim()) return toast.error('اكتب اسم الطالب')
    if (!grade) return toast.error('اختر الصف')
    if (!pick && (!g.name.trim() || !g.phone.trim())) return toast.error('اختر ولي أمر موجوداً أو اكتب الاسم والجوال')
    setBusy(true)
    await run(supabase.rpc('register_student', { p: { student: s, guardian_id: pick?.id, guardian: g, year_id: yearId, grade_id: grade, section_id: sec } }), { success: 'سُجّل الطالب', keys: ['enrollments', 'guardians', 'school-home', 'guardian'], done: onDone })
    setBusy(false)
  }
  return (
    <Modal open onClose={onClose} title="تسجيل طالب" size="lg" footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button loading={busy} onClick={save}>تسجيل</Button></>}>
      <div className="grid grid-cols-2 gap-3">
        <Field label="اسم الطالب *" className="col-span-2"><Input autoFocus value={s.full_name} onChange={st('full_name')} /></Field>
        <Field label="الجنس"><Select value={s.gender} onChange={st('gender')}><option value="male">ذكر</option><option value="female">أنثى</option></Select></Field>
        <Field label="تاريخ الميلاد"><Input type="date" value={s.birth_date} onChange={st('birth_date')} /></Field>
        <Field label="رقم الهوية"><Input value={s.national_id} onChange={st('national_id')} /></Field>
        <Field label="الجنسية"><Input value={s.nationality} onChange={st('nationality')} /></Field>
        <Field label="الصف *"><GradeSelect value={grade} onChange={(v) => { setGrade(v); setSec('') }} /></Field>
        <Field label="الشعبة" hint="يمكن توزيعها لاحقاً"><SectionSelect yearId={yearId} gradeId={grade || 'x'} value={sec} onChange={setSec} all="بلا شعبة" /></Field>
        {!sec && <Field label="المبنى" className="col-span-2"><BranchSelect value={s.branch_id} onChange={(b) => setS({ ...s, branch_id: b })} /></Field>}
      </div>
      <b className="mb-2 mt-5 block text-sm">ولي الأمر</b>
      {pick ? <div className="flex items-center justify-between rounded-lg bg-cream-100 p-3 text-sm"><span><b>{pick.name}</b> · <span dir="ltr">{pick.phone}</span></span>{!guardian && <button className="text-xs text-brand-700 underline" onClick={() => setPick(null)}>تغيير</button>}</div> : <>
        <GuardianPicker onPick={setPick} placeholder="له أبناء هنا؟ ابحث عنه بالاسم أو الجوال" />
        <div className="mt-3 grid grid-cols-2 gap-3">
          <Field label="الاسم *"><Input value={g.name} onChange={gt('name')} /></Field><Field label="الجوال *"><Input dir="ltr" inputMode="tel" value={g.phone} onChange={gt('phone')} /></Field>
          <Field label="صلة القرابة"><Select value={g.relation} onChange={gt('relation')}>{Object.entries(REL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</Select></Field><Field label="رقم الهوية"><Input value={g.national_id} onChange={gt('national_id')} /></Field>
          <Field label="العنوان" className="col-span-2"><Input value={g.address} onChange={gt('address')} /></Field>
        </div></>}
    </Modal>
  )
}
