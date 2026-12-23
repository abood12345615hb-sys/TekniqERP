import type { ReactNode } from 'react'
import { Select } from '@/components/ui/Field'
import { useCurrentYear, useGrades, useSections, useYears } from '../data'

export function YearSelect({ value, onChange, className }: { value: string; onChange: (v: string) => void; className?: string }) {
  const { data } = useYears()
  return <Select aria-label="العام الدراسي" className={className} value={value} onChange={(e) => onChange(e.target.value)}>{(data ?? []).map((y) => <option key={y.id} value={y.id}>{y.name}{y.is_current ? ' (الحالي)' : ''}</option>)}</Select>
}
export function GradeSelect({ value, onChange, all, className }: { value: string; onChange: (v: string) => void; all?: string; className?: string }) {
  const { data } = useGrades()
  return <Select aria-label="الصف" className={className} value={value} onChange={(e) => onChange(e.target.value)}><option value="">{all ?? '— اختر الصف —'}</option>{(data ?? []).map((g) => <option key={g.id} value={g.id}>{g.name}</option>)}</Select>
}
export function SectionSelect({ yearId, gradeId, value, onChange, all, only, className }: { yearId?: string; gradeId?: string; value: string; onChange: (v: string) => void; all?: string; only?: string[]; className?: string }) {
  const { data } = useSections(yearId)
  const list = (data ?? []).filter((s) => (!gradeId || s.grade_id === gradeId) && (!only || only.includes(s.id)))
  return <Select aria-label="الشعبة" className={className} value={value} onChange={(e) => onChange(e.target.value)}><option value="">{all ?? '— اختر الشعبة —'}</option>{list.map((s) => <option key={s.id} value={s.id}>{gradeId ? s.name : s.label}</option>)}</Select>
}
export const Line = ({ k, v }: { k: string; v: ReactNode }) => <div className="flex justify-between gap-4 border-b border-cream-200 py-2 text-sm last:border-0"><span className="text-stone-500">{k}</span><span className="min-w-0 text-end font-semibold">{v || '—'}</span></div>
export const Nothing = ({ children }: { children: ReactNode }) => <div className="card p-10 text-center text-sm text-stone-500">{children}</div>
/** يظهر بدل الشاشة إن لم يُنشأ عام دراسي بعد */
export function NeedYear({ children }: { children: ReactNode }) {
  const { year, isLoading } = useCurrentYear()
  if (isLoading) return null
  return year ? <>{children}</> : <Nothing>لا يوجد عام دراسي بعد. ابدأ من «الإعداد الدراسي»</Nothing>
}
