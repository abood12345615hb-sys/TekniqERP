import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Printer } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { useCompany, useCurrencyInfo, usePaymentMethods } from '@/hooks/useLookups'
import { fmtDate, fmtMoney, round2, toISODate } from '@/lib/formatters'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Field, Input, Select } from '@/components/ui/Field'
import { FEE_KEYS } from './ChargesTable'
import { FEE_KIND, must } from '../data'

const useFeeTypes = () => useQuery({ queryKey: ['fee_types'], queryFn: () => must(supabase.from('fee_types').select('id,name,kind').eq('is_active', true).order('name')) as Promise<any[]> })

export function AddChargeDialog({ enrollmentId, name, onClose }: { enrollmentId: string; name: string; onClose: () => void }) {
  const run = useRun(); const { data: types } = useFeeTypes()
  const [t, setT] = useState(''); const [a, setA] = useState(''); const [d, setD] = useState(toISODate(new Date())); const [n, setN] = useState('')
  return <Modal open onClose={onClose} title={`رسم إضافي: ${name}`} footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button onClick={() => (t && Number(a) > 0 ? run(supabase.rpc('add_fee_charge', { p_enrollment: enrollmentId, p_fee_type: t, p_amount: Number(a), p_due: d, p_desc: n || null }), { success: 'أُضيف الرسم', keys: FEE_KEYS, done: onClose }) : toast.error('اختر النوع واكتب المبلغ'))}>إضافة</Button></>}>
    <div className="grid grid-cols-2 gap-3"><Field label="النوع *"><Select value={t} onChange={(e) => setT(e.target.value)}><option value="">— اختر —</option>{(types ?? []).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select></Field><Field label="المبلغ *"><Input type="number" min={0} step="any" value={a} onChange={(e) => setA(e.target.value)} /></Field><Field label="الاستحقاق"><Input type="date" value={d} onChange={(e) => setD(e.target.value)} /></Field><Field label="الوصف"><Input placeholder="مثال: رحلة علمية" value={n} onChange={(e) => setN(e.target.value)} /></Field></div></Modal>
}

export function DiscountDialog({ studentId, yearId, name, onClose }: { studentId: string; yearId: string; name: string; onClose: () => void }) {
  const run = useRun(); const { can } = usePermission()
  const [mode, setMode] = useState('pct'); const [v, setV] = useState(''); const [k, setK] = useState('tuition'); const [n, setN] = useState('')
  const approve = can('fees', 'approve')
  const save = () => {
    if (!(Number(v) > 0) || (mode === 'pct' && Number(v) > 100)) return toast.error('أدخل قيمة صحيحة')
    if (mode === 'fix' && !k) return toast.error('حدد نوع الرسوم للخصم الثابت')
    void run(supabase.from('student_discounts').insert({ student_id: studentId, academic_year_id: yearId, pct: mode === 'pct' ? Number(v) : 0, fixed_amount: mode === 'fix' ? Number(v) : 0, applies_to_fee_kind: k || null, note: n || null, status: approve ? 'approved' : 'pending' }), { success: approve ? 'اعتُمد الخصم' : 'أُرسل الخصم للاعتماد', keys: FEE_KEYS, done: onClose })
  }
  return <Modal open onClose={onClose} title={`خصم أو منحة: ${name}`} footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button onClick={save}>{approve ? 'اعتماد' : 'إرسال للاعتماد'}</Button></>}>
    <div className="grid grid-cols-2 gap-3"><Field label="النوع"><Select value={mode} onChange={(e) => setMode(e.target.value)}><option value="pct">نسبة %</option><option value="fix">مبلغ ثابت</option></Select></Field><Field label="القيمة *"><Input type="number" min={0} step="any" value={v} onChange={(e) => setV(e.target.value)} /></Field><Field label="على رسوم"><Select value={k} onChange={(e) => setK(e.target.value)}>{mode === 'pct' && <option value="">كل الرسوم</option>}{Object.entries(FEE_KIND).map(([a, b]) => <option key={a} value={a}>{b}</option>)}</Select></Field><Field label="السبب"><Input value={n} onChange={(e) => setN(e.target.value)} /></Field></div>
    <p className="mt-3 text-sm leading-7 text-stone-600">يُحسب عند إصدار الرسوم. إن كانت قد صدرت فألغِ الأقساط غير المدفوعة ثم أصدرها من جديد.</p></Modal>
}

/** تحصيل من ولي الأمر: يُسدَّد الأقدم استحقاقاً أولاً بين كل الأبناء، أو أقساط محددة */
export function CollectFees({ guardian, charges, credit, onClose }: { guardian: any; charges: any[]; credit: number; onClose: () => void }) {
  const run = useRun(); const { data: methods } = usePaymentMethods(); const { isForeign } = useCurrencyInfo()
  const myBranch = useAuth((s) => s.profile?.branch_id) ?? ''
  const open = charges.filter((c) => ['open', 'partial'].includes(c.status))
  const today = toISODate(new Date()); const due = round2(open.filter((c) => c.due_date <= today).reduce((s, c) => s + Number(c.balance), 0))
  const [sel, setSel] = useState<string[] | null>(null)
  const [amount, setAmount] = useState(due > 0 ? String(due) : ''); const [m, setM] = useState(''); const [d, setD] = useState(today); const [ref, setRef] = useState(''); const [b, setB] = useState(open[0]?.branch_id ?? myBranch); const [busy, setBusy] = useState(false); const [done, setDone] = useState<any>(null)
  const usable = (methods ?? []).filter((x) => !isForeign(x.currency_code)); const total = round2(Number(amount) || 0)
  const toggle = (id: string) => { const n = (sel ?? []).includes(id) ? (sel ?? []).filter((x) => x !== id) : [...(sel ?? []), id]; setSel(n); setAmount(String(round2(open.filter((c) => n.includes(c.id)).reduce((s, c) => s + Number(c.balance), 0)))) }
  let left = total
  const part = Object.fromEntries(open.map((c) => { if (sel && !sel.includes(c.id)) return [c.id, 0]; const x = round2(Math.min(left, Number(c.balance))); left = round2(left - x); return [c.id, x] }))
  const save = async () => {
    const method = m || usable.find((x) => x.is_cash)?.id
    if (!(total > 0)) return toast.error('أدخل المبلغ المستلم'); if (!method) return toast.error('عرّف طريقة دفع أولاً'); if (sel && !sel.length) return toast.error('اختر قسطاً واحداً على الأقل')
    setBusy(true)
    await run(supabase.rpc('record_fee_payment', { p_guardian: guardian.id, p_amount: total, p_payment_method: method, p_branch: b, p_date: d, p_ref: ref || null, p_charge_ids: sel }), { success: (r) => (r.pending_approval ? `أُرسل للاعتماد ${r.request_no}` : `سُجّل الإيصال ${r.voucher_no}`), keys: FEE_KEYS, done: (r) => (r.pending_approval ? onClose() : setDone(r)) })
    setBusy(false)
  }
  if (done) return <FeeReceipt r={{ ...done, guardian: guardian.name, date: d, method: usable.find((x) => x.id === m)?.name ?? 'نقدي' }} onClose={onClose} />
  return (
    <Modal open onClose={onClose} title={`تحصيل من ${guardian.name}`} size="lg" footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button loading={busy} onClick={save}>تسجيل التحصيل</Button></>}>
      {credit > 0 && <div className="mb-3 rounded-lg bg-amber-50 p-3 text-sm text-amber-900">له رصيد غير موزّع {fmtMoney(credit)}. وزّعه من صفحته قبل قبض مبلغ جديد.</div>}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3"><Field label="المبلغ المستلم *" hint={due > 0 ? `المستحق اليوم ${fmtMoney(due)}` : undefined}><Input autoFocus type="number" min={0} step="any" value={amount} onChange={(e) => setAmount(e.target.value)} /></Field>
        <Field label="طريقة الدفع"><Select value={m} onChange={(e) => setM(e.target.value)}><option value="">نقدي</option>{usable.filter((x) => !x.is_cash).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select></Field><Field label="التاريخ"><Input type="date" max={today} value={d} onChange={(e) => setD(e.target.value)} /></Field>
        <Field label="المرجع"><Input placeholder="رقم الحوالة" value={ref} onChange={(e) => setRef(e.target.value)} /></Field><Field label="المبنى"><BranchSelect value={b} onChange={setB} /></Field></div>
      <div className="mb-2 mt-4 flex justify-between text-sm"><b>{sel ? 'أقساط محددة' : 'الأقدم استحقاقاً أولاً'}</b>{open.length > 0 && <button className="text-xs font-semibold text-brand-700 underline" onClick={() => setSel(sel ? null : [])}>{sel ? 'توزيع تلقائي' : 'أحدد الأقساط'}</button>}</div>
      <div className="max-h-72 divide-y divide-cream-200 overflow-y-auto rounded-lg border border-cream-300">{open.map((c) => <label key={c.id} className={`flex items-center gap-3 p-2.5 text-sm ${part[c.id] > 0 ? 'bg-emerald-50/50' : ''}`}>{sel && <input type="checkbox" className="h-5 w-5 accent-brand-700" checked={sel.includes(c.id)} onChange={() => toggle(c.id)} />}<span className="min-w-0 flex-1"><b>{c.student_name}</b><span className={`block text-xs ${c.due_date < today ? 'text-red-700' : 'text-stone-500'}`}>{c.fee_name} {c.installment_no}/{c.installments_total} · {fmtDate(c.due_date)} · المتبقي {fmtMoney(c.balance)}</span></span><b className={part[c.id] > 0 ? 'text-emerald-700' : 'text-stone-300'}>{fmtMoney(part[c.id], false)}</b></label>)}{!open.length && <div className="p-4 text-center text-sm text-stone-500">لا أقساط مفتوحة، سيبقى المبلغ رصيداً له</div>}</div>
      {left > 0 && total > 0 && open.length > 0 && <div className="mt-2 flex justify-between text-sm"><span>يبقى رصيداً لولي الأمر</span><b>{fmtMoney(left)}</b></div>}
    </Modal>
  )
}

export function FeeReceipt({ r, onClose }: { r: any; onClose: () => void }) {
  const { data: company } = useCompany()
  return (
    <Modal open onClose={onClose} title={`إيصال ${r.voucher_no}`} footer={<><Button variant="secondary" onClick={onClose}>إغلاق</Button><Button onClick={() => window.print()}><Printer className="h-4 w-4" /> طباعة</Button></>}>
      <div id="report-print" className="space-y-3 text-sm">
        <div className="text-center">{company?.logo_url && <img src={company.logo_url} alt="" className="mx-auto mb-1 h-12 object-contain" />}<div className="text-lg font-bold text-brand-800">{company?.name}</div><b>إيصال قبض رسوم</b><div dir="ltr">{r.voucher_no}</div></div>
        <div className="flex justify-between"><span>ولي الأمر: <b>{r.guardian}</b></span><span>{fmtDate(r.date)}</span></div>
        <div className="rounded-lg bg-cream-100 p-3 text-center text-xl font-bold text-brand-700">{fmtMoney(r.amount)}<div className="text-xs font-normal text-stone-500">{r.method}</div></div>
        {(r.allocations ?? []).map((a: any, i: number) => <div key={i} className="flex justify-between gap-3 border-t border-cream-200 pt-2"><span><b>{a.student}</b><span className="block text-xs text-stone-500">{a.fee} {a.no}/{a.of}</span></span><span className="text-end">{fmtMoney(a.amount)}{Number(a.remaining) > 0 && <span className="block text-xs text-stone-500">باقي {fmtMoney(a.remaining)}</span>}</span></div>)}
        {Number(r.unallocated) > 0 && <div className="flex justify-between border-t border-cream-200 pt-2"><span>رصيد لولي الأمر</span><span>{fmtMoney(r.unallocated)}</span></div>}
      </div>
    </Modal>
  )
}
