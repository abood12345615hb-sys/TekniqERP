import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { useAuth } from '@/store/auth.store'

export const REL: Record<string, string> = { father: 'الأب', mother: 'الأم', brother: 'الأخ', uncle: 'العم أو الخال', other: 'أخرى' }
export const GENDER: Record<string, string> = { male: 'ذكر', female: 'أنثى' }
export const DAYS = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت']
export const ENROLL: Record<string, [string, any]> = { enrolled: ['مقيَّد', 'green'], promoted: ['رُفِّع', 'blue'], repeated: ['أعاد الصف', 'amber'], transferred: ['نُقل', 'gray'], withdrawn: ['انسحب', 'red'], graduated: ['تخرّج', 'purple'] }
export const STUDENT: Record<string, [string, any]> = { applicant: ['متقدم', 'gray'], active: ['منتظم', 'green'], suspended: ['موقوف', 'amber'], withdrawn: ['منسحب', 'red'], transferred: ['منقول', 'gray'], graduated: ['متخرج', 'purple'] }
export const CHARGE: Record<string, [string, any]> = { open: ['غير مسدد', 'amber'], partial: ['جزئي', 'blue'], paid: ['مسدد', 'green'], cancelled: ['ملغى', 'gray'] }
export const ATT: Record<string, [string, any]> = { present: ['حاضر', 'green'], absent: ['غائب', 'red'], late: ['متأخر', 'amber'], excused: ['بعذر', 'blue'] }
export const RESULT: Record<string, [string, any]> = { pass: ['ناجح', 'green'], fail: ['راسب', 'red'], second_round: ['دور ثانٍ', 'amber'], incomplete: ['غير مكتمل', 'gray'] }
export const FEE_KIND: Record<string, string> = { tuition: 'دراسية', books: 'كتب', uniform: 'زي', activities: 'أنشطة', registration: 'تسجيل', transport: 'نقل', other: 'أخرى' }

export const must = async <T,>(p: PromiseLike<{ data: T; error: any }>): Promise<NonNullable<T>> => { const { data, error } = await p; if (error) throw error; return (data ?? []) as NonNullable<T> }
const REF = 5 * 60_000

export interface Year { id: string; name: string; start_date: string; end_date: string; status: string; is_current: boolean }
export const useYears = () => useQuery({ queryKey: ['academic_years'], staleTime: REF, queryFn: () => must(supabase.from('academic_years').select('*').order('start_date', { ascending: false })) as Promise<Year[]> })
export const useCurrentYear = () => { const q = useYears(); return { ...q, year: q.data?.find((y) => y.is_current) ?? q.data?.[0] } }
export const useTerms = (yearId?: string) => useQuery({ queryKey: ['terms', yearId], enabled: !!yearId, staleTime: REF, queryFn: () => must(supabase.from('terms').select('*').eq('academic_year_id', yearId!).order('start_date')) as Promise<any[]> })
export const useGrades = () => useQuery({ queryKey: ['grades'], staleTime: REF, queryFn: () => must(supabase.from('grades').select('id,name,sort_order,stage_id,next_grade_id,stage:stages(name)').eq('is_active', true).order('sort_order')) as Promise<any[]> })
export const useSections = (yearId?: string) => useQuery({ queryKey: ['sections', yearId], enabled: !!yearId, staleTime: 60_000,
  queryFn: async () => ((await must(supabase.from('sections').select('id,name,capacity,grade_id,branch_id,homeroom_teacher_id,room_id,grade:grades(name,sort_order),branch:branches(name)').eq('academic_year_id', yearId!).eq('is_active', true))) as any[])
    .sort((a, b) => (a.grade?.sort_order ?? 0) - (b.grade?.sort_order ?? 0) || String(a.name).localeCompare(b.name)).map((s) => ({ ...s, label: `${s.grade?.name} / ${s.name}` })) })
export const useSubjects = () => useQuery({ queryKey: ['subjects'], staleTime: REF, queryFn: () => must(supabase.from('subjects').select('id,code,name').eq('is_active', true).order('name')) as Promise<any[]> })
export const usePeriods = () => useQuery({ queryKey: ['periods'], staleTime: REF, queryFn: () => must(supabase.from('periods').select('*').order('period_no')) as Promise<any[]> })
export const useStaff = () => useQuery({ queryKey: ['staff-names'], staleTime: REF, queryFn: () => must(supabase.rpc('staff_names')) as Promise<{ id: string; name: string; is_teacher: boolean; weekly_load: number | null }[]> })

/** شعب المعلم ومواده (يفرضها الخادم أيضاً) */
export function useMyTeaching(yearId?: string) {
  const emp = useAuth((s) => s.profile?.employee_id)
  return useQuery({ queryKey: ['my-teaching', emp, yearId], enabled: !!emp && !!yearId, staleTime: REF,
    queryFn: () => must(supabase.from('teacher_assignments').select('section_id,subject_id,subject:subjects(name)').eq('academic_year_id', yearId!).eq('employee_id', emp!)) as Promise<any[]> })
}
