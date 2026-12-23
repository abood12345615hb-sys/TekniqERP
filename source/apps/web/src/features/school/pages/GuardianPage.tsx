import { useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { Banknote, KeyRound, UserPlus } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate, fmtMoney, toISODate } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { Panel } from '@/components/shared/Panel'
import { StatCard } from '@/components/shared/StatCard'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Badge, StatusBadge } from '@/components/ui/Badge'
import { Skeleton } from '@/components/ui/Skeleton'
import { Field, Input, Select } from '@/components/ui/Field'
import { ChargesTable, FEE_KEYS } from '../components/ChargesTable'
import { CollectFees, FeeReceipt } from '../components/FeeDialogs'
import { RegisterDialog } from '../components/RegisterDialog'
import { PortalDialog } from '../components/PortalDialog'
import { Line } from '../components/bits'
import { REL, STUDENT, must, useCurrentYear } from '../data'

/** ملف الأسرة: الأبناء والأقساط والتحصيل وحساب البوابة */
export default function GuardianPage() {
  const { id } = useParams(); const nav = useNavigate(); const run = useRun(); const { can } = usePermission(); const { year } = useCurrentYear()
  const [dlg, setDlg] = useState<'pay' | 'edit' | 'portal' | 'child' | null>(null); const [rec, setRec] = useState<any>(null); const [rev, setRev] = useState<any>(null); const [all, setAll] = useState(false)
  const fees = can('fees')
  const { data: g } = useQuery({ queryKey: ['guardian', id], queryFn: async () => (await must(supabase.from('guardians').select('*,customer:customers(name,phone,address)').eq('id', id!).single())) as any })
  const { data: kids } = useQuery({ queryKey: ['guardian', id, 'kids'], queryFn: () => must(supabase.from('students').select('id,full_name,student_no,status').eq('guardian_id', id!).order('student_no')) as Promise<any[]> })
  const { data: charges, isLoading } = useQuery({ queryKey: ['guardian', id, 'charges'], enabled: fees, queryFn: () => must(supabase.from('v_fee_charges').select('*').eq('guardian_id', id!).neq('status', 'cancelled').order('due_date').limit(1000)) as Promise<any[]> })
  const { data: credit } = useQuery({ queryKey: ['guardian', id, 'credit'], enabled: fees, queryFn: async () => { const { data, error } = await supabase.rpc('guardian_credit', { p_guardian: id }); if (error) throw error; return Number(data ?? 0) } })
  const { data: receipts } = useQuery({ queryKey: ['guardian', id, 'receipts'], enabled: fees, queryFn: () => must(supabase.from('v_fee_receipts').select('*').eq('guardian_id', id!).order('created_at', { ascending: false }).limit(100)) as Promise<any[]> })
  if (!g) return <Skeleton className="h-64 w-full" />
  const name = g.customer?.name; const today = toISODate(new Date())
  const open = (charges ?? []).filter((c) => ['open', 'partial'].includes(c.status)); const sum = (l: any[]) => l.reduce((s, c) => s + Number(c.balance), 0)
  const openReceipt = async (r: any) => { const a = (await must(supabase.from('fee_payments').select('amount,charge:student_fee_charges(description,installment_no,installments_total,student_id)').eq('voucher_id', r.id))) as any[]; const nm = Object.fromEntries((kids ?? []).map((k) => [k.id, k.full_name])); setRec({ ...r, guardian: name, date: r.voucher_date, method: r.method_name, unallocated: r.reversed ? 0 : Number(r.amount) - Number(r.allocated), allocations: a.map((x) => ({ student: nm[x.charge?.student_id], fee: x.charge?.description, no: x.charge?.installment_no, of: x.charge?.installments_total, amount: x.amount })) }) }
  return (
    <>
      <PageHeader title={name} subtitle={g.customer?.phone ?? ''} actions={<>{can('guardians', 'update') && <Button variant="secondary" onClick={() => setDlg('edit')}>تعديل</Button>}{can('users', 'create') && <Button variant="secondary" onClick={() => setDlg('portal')}><KeyRound className="h-4 w-4" /> حساب البوابة</Button>}{can('fees', 'create') && <Button onClick={() => setDlg('pay')}><Banknote className="h-4 w-4" /> تحصيل</Button>}</>} />
      {fees && <div className="mb-4 grid grid-cols-2 gap-3 lg:grid-cols-4"><StatCard label="متأخر" tone="red" value={fmtMoney(sum(open.filter((c) => c.due_date < today)))} loading={isLoading} /><StatCard label="المتبقي كله" value={fmtMoney(sum(open))} loading={isLoading} /><StatCard label="المسدد" tone="green" value={fmtMoney((charges ?? []).reduce((s, c) => s + Number(c.paid_amount), 0))} loading={isLoading} /><StatCard label="رصيد غير موزّع" tone="blue" value={fmtMoney(credit ?? 0)} /></div>}
      {(credit ?? 0) > 0 && open.length > 0 && can('fees', 'create') && <div className="card mb-4 flex flex-wrap items-center justify-between gap-3 border-amber-300 p-4 text-sm"><span>لولي الأمر {fmtMoney(credit)} لم توزَّع على أقساط.</span><Button size="sm" onClick={() => run(supabase.rpc('allocate_guardian_credit', { p_guardian: id }), { success: (r) => `وُزّع ${fmtMoney(r.allocated)}`, keys: FEE_KEYS })}>وزّعها على الأقساط</Button></div>}
      <div className="grid gap-4 lg:grid-cols-[1fr_340px]">
        <div className="space-y-4">
          {fees && <Panel title="الأقساط" pad={false} actions={<button className="text-xs font-semibold text-brand-700 underline" onClick={() => setAll(!all)}>{all ? 'المفتوحة فقط' : 'عرض الكل'}</button>}><ChargesTable rows={all ? charges ?? [] : open} loading={isLoading} /></Panel>}
          {fees && <Panel title="الإيصالات" pad={false}>{(receipts ?? []).map((r) => <div key={r.id} className="flex items-center justify-between gap-3 border-b border-cream-200 px-4 py-3 text-sm last:border-0"><button className="text-start" onClick={() => void openReceipt(r)}><b dir="ltr">{r.voucher_no}</b><span className="block text-xs text-stone-500">{fmtDate(r.voucher_date)} · {r.method_name}</span></button><span className="flex items-center gap-3"><b>{fmtMoney(r.amount)}</b>{r.reversed ? <Badge tone="red">معكوس</Badge> : can('fees', 'cancel') && <button className="text-xs text-red-700 underline" onClick={() => setRev(r)}>عكس</button>}</span></div>)}{!receipts?.length && <div className="p-6 text-center text-sm text-stone-500">لا إيصالات بعد</div>}</Panel>}
        </div>
        <div className="space-y-4">
          <Panel title="الأبناء" actions={can('students', 'create') && year && <button aria-label="إضافة ابن" onClick={() => setDlg('child')}><UserPlus className="h-4 w-4 text-brand-700" /></button>}>{(kids ?? []).map((k) => <Link key={k.id} to={`/school/students/${k.id}`} className="flex items-center justify-between border-b border-cream-200 py-2.5 text-sm last:border-0"><span><b>{k.full_name}</b><span className="block text-xs text-stone-500"><bdi dir="ltr">{k.student_no}</bdi></span></span><StatusBadge map={STUDENT} value={k.status} /></Link>)}</Panel>
          <Panel title="البيانات"><Line k="الصلة" v={REL[g.relation] ?? g.relation} /><Line k="الهوية" v={g.national_id} /><Line k="جوال آخر" v={g.phone2} /><Line k="البريد" v={g.email} /><Line k="العمل" v={g.job} /><Line k="العنوان" v={g.customer?.address} />{can('accounting') && <Link className="mt-2 block text-sm font-semibold text-brand-700 underline" to="/accounting/party-statement">كشف الحساب المحاسبي</Link>}</Panel>
        </div>
      </div>
      {dlg === 'pay' && <CollectFees guardian={{ id, name }} charges={charges ?? []} credit={credit ?? 0} onClose={() => setDlg(null)} />}
      {dlg === 'edit' && <EditGuardian g={g} onClose={() => setDlg(null)} run={run} />}
      {dlg === 'portal' && <PortalDialog kind="guardian" id={g.id} name={name} login={g.customer?.phone} onClose={() => setDlg(null)} />}
      {dlg === 'child' && <RegisterDialog yearId={year!.id} guardian={{ id, name, phone: g.customer?.phone }} onClose={() => setDlg(null)} onDone={(r) => nav(`/school/students/${r.student_id}`)} />}
      {rec && <FeeReceipt r={rec} onClose={() => setRec(null)} />}
      {rev && <ReverseDialog r={rev} onClose={() => setRev(null)} run={run} />}
    </>
  )
}
function ReverseDialog({ r, onClose, run }: any) {
  const [why, setWhy] = useState('')
  return <Modal open onClose={onClose} title={`عكس الإيصال ${r.voucher_no}`} footer={<><Button variant="secondary" onClick={onClose}>رجوع</Button><Button variant="danger" onClick={() => (why.trim() ? run(supabase.rpc('reverse_fee_receipt', { p_voucher: r.id, p_reason: why }), { success: 'عُكس الإيصال وعادت الأقساط غير مسددة', keys: FEE_KEYS, done: onClose }) : toast.error('اكتب السبب'))}>عكس {fmtMoney(r.amount)}</Button></>}><Field label="السبب *"><Input autoFocus value={why} onChange={(e) => setWhy(e.target.value)} /></Field><p className="mt-3 text-sm leading-7 text-stone-600">يُسجَّل سند صرف بنفس المبلغ من نفس طريقة الدفع، وتعود أقساطه مفتوحة. لا يمكن التراجع.</p></Modal>
}
function EditGuardian({ g, onClose, run }: any) {
  const [f, setF] = useState<any>({ name: g.customer?.name ?? '', phone: g.customer?.phone ?? '', address: g.customer?.address ?? '', national_id: g.national_id ?? '', relation: g.relation, job: g.job ?? '', phone2: g.phone2 ?? '', email: g.email ?? '' })
  const t = (k: string) => (e: any) => setF({ ...f, [k]: e.target.value })
  return <Modal open onClose={onClose} title="تعديل ولي الأمر" footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button onClick={() => run(supabase.rpc('update_guardian', { p_id: g.id, p: f }), { success: 'تم الحفظ', keys: ['guardian', 'guardians'], done: onClose })}>حفظ</Button></>}><div className="grid grid-cols-2 gap-3"><Field label="الاسم *" className="col-span-2"><Input value={f.name} onChange={t('name')} /></Field><Field label="الجوال"><Input dir="ltr" value={f.phone} onChange={t('phone')} /></Field><Field label="جوال آخر"><Input dir="ltr" value={f.phone2} onChange={t('phone2')} /></Field><Field label="الهوية"><Input value={f.national_id} onChange={t('national_id')} /></Field><Field label="الصلة"><Select value={f.relation} onChange={t('relation')}>{Object.entries(REL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</Select></Field><Field label="العمل"><Input value={f.job} onChange={t('job')} /></Field><Field label="البريد"><Input dir="ltr" value={f.email} onChange={t('email')} /></Field><Field label="العنوان" className="col-span-2"><Input value={f.address} onChange={t('address')} /></Field></div></Modal>
}
