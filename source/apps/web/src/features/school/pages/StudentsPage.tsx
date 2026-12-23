import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { FileUp, UserPlus } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { useDebounce } from '@/hooks/useDebounce'
import { usePermission } from '@/hooks/usePermission'
import { useRun } from '@/hooks/useRun'
import { fmtNum } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { DataTable } from '@/components/data/DataTable'
import { Button } from '@/components/ui/Button'
import { StatusBadge } from '@/components/ui/Badge'
import { Input, Select } from '@/components/ui/Field'
import { RegisterDialog } from '../components/RegisterDialog'
import { GradeSelect, NeedYear, SectionSelect, YearSelect } from '../components/bits'
import { ENROLL, useCurrentYear, useSections } from '../data'

const PAGE = 50
export default function StudentsPage() { return <NeedYear><List /></NeedYear> }

function List() {
  const nav = useNavigate(); const run = useRun()
  const { can } = usePermission()
  const { year } = useCurrentYear()
  const [y, setY] = useState(''); const [g, setG] = useState(''); const [s, setS] = useState(() => (new URLSearchParams(window.location.search).get('none') ? 'none' : '')); const [st, setSt] = useState('enrolled')
  const [q, setQ] = useState(''); const [page, setPage] = useState(0); const [add, setAdd] = useState(false)
  const yid = y || year!.id; const dq = useDebounce(q, 300)
  const { data: sections } = useSections(yid)
  const { data, isLoading } = useQuery({
    queryKey: ['enrollments', yid, g, s, st, dq, page],
    queryFn: async () => {
      let r = supabase.from('v_enrollments').select('*', { count: 'exact' }).eq('academic_year_id', yid)
      if (g) r = r.eq('grade_id', g)
      if (s === 'none') r = r.is('section_id', null); else if (s) r = r.eq('section_id', s)
      if (st) r = r.eq('status', st)
      const t = dq.trim().replace(/[,()%*]/g, ' ').trim()
      if (t) r = r.or(`full_name.ilike.%${t}%,student_no.ilike.%${t}%`)
      const { data, error, count } = await r.order('full_name').range(page * PAGE, page * PAGE + PAGE - 1)
      if (error) throw error
      return { rows: (data ?? []) as any[], count: count ?? 0 }
    },
  })
  const f = (fn: (v: string) => void) => (v: string) => { fn(v); setPage(0) }
  const canMove = can('students', 'update')
  return (
    <>
      <PageHeader title="الطلاب" subtitle={data ? `${fmtNum(data.count)} طالب` : undefined}
        actions={<>{can('students', 'create') && <><Button variant="secondary" onClick={() => nav('/school/import')}><FileUp className="h-4 w-4" /> استيراد</Button><Button onClick={() => setAdd(true)}><UserPlus className="h-4 w-4" /> تسجيل طالب</Button></>}</>} />
      <div className="mb-4 grid grid-cols-2 gap-2 lg:grid-cols-5">
        <Input className="col-span-2 lg:col-span-1" placeholder="الاسم أو رقم الطالب" value={q} onChange={(e) => { setQ(e.target.value); setPage(0) }} />
        <YearSelect value={yid} onChange={(v) => { f(setY)(v); setS('') }} />
        <GradeSelect all="كل الصفوف" value={g} onChange={(v) => { f(setG)(v); setS('') }} />
        <Select aria-label="الشعبة" value={s} onChange={(e) => f(setS)(e.target.value)}><option value="">كل الشعب</option><option value="none">بلا شعبة</option>{(sections ?? []).filter((x) => !g || x.grade_id === g).map((x) => <option key={x.id} value={x.id}>{g ? x.name : x.label}</option>)}</Select>
        <Select aria-label="حالة القيد" value={st} onChange={(e) => f(setSt)(e.target.value)}><option value="">كل الحالات</option>{Object.entries(ENROLL).map(([k, v]) => <option key={k} value={k}>{v[0]}</option>)}</Select>
      </div>
      <DataTable loading={isLoading} rows={data?.rows ?? []} onRowClick={(r: any) => nav(`/school/students/${r.student_id}`)} columns={[
        { key: 'n', header: 'الطالب', render: (r: any) => <><b>{r.full_name}</b><span className="block text-xs text-stone-500"><bdi dir="ltr">{r.student_no}</bdi></span></> },
        { key: 'g', header: 'الصف', render: (r: any) => r.grade_name },
        { key: 's', header: 'الشعبة', render: (r: any) => (canMove && !r.section_id && r.status === 'enrolled'
          ? <span onClick={(e) => e.stopPropagation()}><SectionSelect yearId={yid} gradeId={r.grade_id} value="" all="وزّع" onChange={(v) => void run(supabase.from('student_enrollments').update({ section_id: v }).eq('id', r.id), { success: 'تم التوزيع', keys: ['enrollments', 'school-home'] })} /></span>
          : r.section_name ?? '—') },
        ...(can('fees', 'view') ? [{ key: 'c', header: 'الرسوم', render: (r: any) => (r.charges_count ? 'صدرت' : <span className="text-amber-700">لم تصدر</span>) }] : []),
        { key: 'st', header: 'الحالة', render: (r: any) => <StatusBadge map={ENROLL} value={r.status} /> },
      ]} />
      {!!data && data.count > PAGE && <div className="mt-3 flex items-center justify-center gap-3 text-sm"><Button size="sm" variant="secondary" disabled={!page} onClick={() => setPage(page - 1)}>السابق</Button><span>{page + 1} من {Math.ceil(data.count / PAGE)}</span><Button size="sm" variant="secondary" disabled={(page + 1) * PAGE >= data.count} onClick={() => setPage(page + 1)}>التالي</Button></div>}
      {add && <RegisterDialog yearId={yid} onClose={() => setAdd(false)} onDone={(r) => nav(`/school/students/${r.student_id}`)} />}
    </>
  )
}
