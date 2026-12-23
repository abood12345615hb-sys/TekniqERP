import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { useDebounce } from '@/hooks/useDebounce'
import { fmtNum } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { DataTable } from '@/components/data/DataTable'
import { Button } from '@/components/ui/Button'
import { Input } from '@/components/ui/Field'
import { REL } from '../data'

export default function GuardiansPage() {
  const nav = useNavigate(); const [q, setQ] = useState(''); const [page, setPage] = useState(0); const dq = useDebounce(q, 300).trim().replace(/[,()%*]/g, ' ').trim()
  const { data, isLoading } = useQuery({ queryKey: ['guardians', dq, page], queryFn: async () => { let r = supabase.from('v_guardians').select('*', { count: 'exact' }); if (dq) r = r.or(`name.ilike.%${dq}%,phone.ilike.%${dq}%,national_id.ilike.%${dq}%`); const { data, error, count } = await r.order('name').range(page * 50, page * 50 + 49); if (error) throw error; return { rows: (data ?? []) as any[], count: count ?? 0 } } })
  return (
    <>
      <PageHeader title="أولياء الأمور والتحصيل" subtitle={data ? `${fmtNum(data.count)} أسرة` : undefined} actions={<Input autoFocus placeholder="الاسم أو الجوال أو الهوية" value={q} onChange={(e) => { setQ(e.target.value); setPage(0) }} />} />
      <DataTable loading={isLoading} rows={data?.rows ?? []} onRowClick={(r: any) => nav(`/school/guardians/${r.id}`)} columns={[{ key: 'n', header: 'ولي الأمر', render: (r: any) => <b>{r.name}</b> }, { key: 'p', header: 'الجوال', render: (r: any) => <span dir="ltr">{r.phone ?? '—'}</span> }, { key: 'r', header: 'الصلة', render: (r: any) => REL[r.relation] ?? r.relation }]} />
      {!!data && data.count > 50 && <div className="mt-3 flex items-center justify-center gap-3 text-sm"><Button size="sm" variant="secondary" disabled={!page} onClick={() => setPage(page - 1)}>السابق</Button>{page + 1} من {Math.ceil(data.count / 50)}<Button size="sm" variant="secondary" disabled={(page + 1) * 50 >= data.count} onClick={() => setPage(page + 1)}>التالي</Button></div>}
    </>
  )
}
