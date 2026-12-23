import { useRef, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { Download, FileSpreadsheet, Upload } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { PageHeader } from '@/components/shared/PageHeader'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { Button } from '@/components/ui/Button'
import { Field } from '@/components/ui/Field'
import { NeedYear } from '../components/bits'
import { useCurrentYear } from '../data'

const COLS: [string, string, boolean?][] = [['full_name', 'اسم الطالب', true], ['gender', 'الجنس', true], ['grade', 'الصف', true], ['section', 'الشعبة'], ['guardian_name', 'ولي الأمر', true], ['guardian_phone', 'جوال ولي الأمر', true], ['guardian_national_id', 'هوية ولي الأمر'], ['birth_date', 'تاريخ الميلاد'], ['national_id', 'هوية الطالب'], ['nationality', 'الجنسية'], ['address', 'العنوان']]
const norm = (s: string) => s.replace(/[*\s_]+/g, '').replace(/[أإآ]/g, 'ا').replace(/ة/g, 'ه')
export default function ImportStudentsPage() { return <NeedYear><Inner /></NeedYear> }
function Inner() {
  const qc = useQueryClient(); const { year } = useCurrentYear(); const mine = useAuth((s) => s.profile?.branch_id) ?? ''
  const [branch, setBranch] = useState(mine); const [file, setFile] = useState(''); const [rows, setRows] = useState<Record<string, string>[]>([]); const [nos, setNos] = useState<number[]>([]); const [res, setRes] = useState<any>(null); const [busy, setBusy] = useState(false); const input = useRef<HTMLInputElement>(null)
  const call = async (list: any[], dry: boolean, b = branch) => { setBusy(true); const { data, error } = await supabase.rpc('fn_import_students', { p_rows: list, p_year: year!.id, p_branch: b, p_dry: dry }); setBusy(false); if (error) { toast.error(errMsg(error)); return null } setRes({ ...(data as any), dry }); return data as any }
  const template = async () => { const { exportRowsToXlsx } = await import('@/lib/exportXlsx'); exportRowsToXlsx('قالب الطلاب', COLS.map((c) => c[1]), [['أحمد سالم الحارثي', 'ذكر', 'الأول', 'أ', 'سالم الحارثي', '90000000', '', '2020-03-15', '', '', '']]) }
  const load = async (f?: File) => {
    if (!f) return; setRes(null); setRows([]); setFile('')
    try {
      const { readSheet } = await import('@/lib/readSheet'); const [head, ...body] = await readSheet(f); if (!head) return toast.error('الملف فارغ')
      const map = head.map((h) => COLS.find((c) => norm(c[1]) === norm(h))?.[0]); const miss = COLS.filter((c) => c[2] && !map.includes(c[0])); if (miss.length) return toast.error(`لم أجد عمود «${miss[0][1]}». استخدم القالب وأبقِ صف العناوين كما هو`)
      const out: Record<string, string>[] = [], ln: number[] = []; body.forEach((r, i) => { if (r.every((c) => c === '')) return; out.push(Object.fromEntries(map.map((k, j) => [k, r[j] ?? '']).filter(([k, v]) => k && v !== ''))); ln.push(i + 2) })
      if (!out.length) return toast.error('لا صفوف تحت العناوين'); if (out.length > 1000) return toast.error('1000 صف كحد أقصى في كل ملف. قسّم الملف')
      setFile(f.name); setRows(out); setNos(ln); await call(out, true)
    } catch (e) { toast.error(errMsg(e)) } finally { if (input.current) input.current.value = '' }
  }
  const commit = async () => { const r = await call(rows, false); if (!r?.ok) return; toast.success(`سُجّل ${r.created} طالب`); ['enrollments', 'guardians', 'school-home', 'sections'].forEach((k) => qc.invalidateQueries({ queryKey: [k] })); setFile(''); setRows([]) }
  const errors = (res?.errors ?? []) as any[]
  return (<><PageHeader title="استيراد الطلاب من Excel" subtitle={`${year!.name} · يُفحص الملف كاملاً، ولا يُحفظ شيء إن وُجد خطأ`} /><div className="card mx-auto max-w-2xl space-y-4 p-5">
    <Field label="المبنى"><BranchSelect value={branch} onChange={(b) => { setBranch(b); if (rows.length) void call(rows, true, b) }} /></Field>
    <div className="flex flex-wrap gap-2"><Button variant="secondary" onClick={template}><Download className="h-4 w-4" /> تنزيل القالب</Button><Button loading={busy && !file} onClick={() => input.current?.click()}><Upload className="h-4 w-4" /> اختيار ملف Excel</Button><input ref={input} type="file" accept=".xlsx" className="hidden" onChange={(e) => void load(e.target.files?.[0])} /></div>
    {!file && !res && <div className="rounded-xl border border-dashed border-cream-400 p-8 text-center text-sm text-stone-500"><FileSpreadsheet className="mx-auto mb-2 h-8 w-8 text-brand-300" />نزّل القالب، املأه، ثم اختره من هنا</div>}
    {file && <div className="text-sm"><b>{file}</b> · {rows.length} طالب</div>}
    {errors.length > 0 && <div className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800"><b>{errors.length} خطأ. صحّحها في الملف ثم اختره من جديد</b><ul className="mt-2 max-h-72 space-y-1 overflow-y-auto text-xs">{errors.slice(0, 200).map((e, i) => <li key={i}>صف {nos[e.row - 1] ?? e.row}{e.name ? ` (${e.name})` : ''}: {errMsg({ message: e.error })}</li>)}</ul></div>}
    {file && res?.ok && res.dry && <div className="rounded-lg bg-emerald-50 p-3 text-sm text-emerald-900">الملف سليم: {res.created} طالب من {res.families} أسرة جديدة</div>}
    {file && res?.ok && res.dry && <Button size="lg" className="w-full" loading={busy} onClick={commit}>تسجيل {rows.length} طالب</Button>}
    {!file && res?.ok && !res.dry && <div className="rounded-lg bg-emerald-50 p-3 text-sm text-emerald-900">تم تسجيل {res.created} طالب.</div>}
    <p className="text-sm leading-7 text-stone-600">الإخوة يُجمعون تحت ولي أمر واحد برقم الجوال. أسماء الصفوف والشعب كما في «الإعداد الدراسي»: الأول، الثاني...</p></div></>)
}
