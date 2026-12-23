import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { X } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { useDebounce } from '@/hooks/useDebounce'
import { Input } from '@/components/ui/Field'
import { must } from '../data'

export interface Picked { id: string; name: string; grade?: string }
/** بحث عن طالب مقيَّد في العام بالاسم أو الرقم */
export function StudentPicker({ yearId, value, onChange }: { yearId: string; value: Picked | null; onChange: (s: Picked | null) => void }) {
  const [q, setQ] = useState(''); const dq = useDebounce(q, 250).trim().replace(/[,()%*]/g, ' ').trim()
  const { data } = useQuery({ queryKey: ['student-picker', yearId, dq], enabled: dq.length >= 2 && !value, queryFn: () => must(supabase.from('v_enrollments').select('student_id,full_name,student_no,grade_name,section_name').eq('academic_year_id', yearId).eq('status', 'enrolled').or(`full_name.ilike.%${dq}%,student_no.ilike.%${dq}%`).order('full_name').limit(12)) as Promise<any[]> })
  if (value) return <div className="flex items-center justify-between rounded-xl bg-brand-50 px-3 py-2.5 text-sm"><b>{value.name} <span className="font-normal text-stone-500">{value.grade}</span></b><button type="button" aria-label="تغيير الطالب" onClick={() => onChange(null)}><X className="h-4 w-4" /></button></div>
  return <div><Input autoFocus placeholder="اسم الطالب أو رقمه" value={q} onChange={(e) => setQ(e.target.value)} />{dq.length >= 2 && <div className="mt-1 max-h-56 divide-y divide-cream-200 overflow-y-auto rounded-xl border border-cream-300">{(data ?? []).map((s) => { const grade = `${s.grade_name}${s.section_name ? ` / ${s.section_name}` : ''}`; return <button key={s.student_id} type="button" className="block w-full p-2.5 text-start text-sm hover:bg-cream-100" onClick={() => onChange({ id: s.student_id, name: s.full_name, grade })}><b>{s.full_name}</b> <span className="text-xs text-stone-500">{grade}</span></button> })}{data && !data.length && <div className="p-3 text-center text-xs text-stone-500">لا نتائج</div>}</div>}</div>
}
