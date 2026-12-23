import { useMemo, useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Printer } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useRun } from '@/hooks/useRun'
import { useCompany, useCurrencyInfo, usePaymentMethods } from '@/hooks/useLookups'
import { fmtDate, fmtMoney, round2, toISODate } from '@/lib/formatters'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Field, Input, Select } from '@/components/ui/Field'

/** دفعة واحدة من العميل تُوزَّع على فواتيره: الأقدم استحقاقاً أولاً، أو يدوياً، والزائد يبقى على حسابه */
export function CollectDialog({ customerId, name, onClose, onDone }: { customerId: string; name: string; onClose: () => void; onDone?: () => void }) {
  const run = useRun()
  const { data: methods } = usePaymentMethods()
  const { isForeign } = useCurrencyInfo()
  const { data: company } = useCompany()
  const [amount, setAmount] = useState('')
  const [method, setMethod] = useState('')
  const [date, setDate] = useState(toISODate(new Date()))
  const [note, setNote] = useState('')
  const [manual, setManual] = useState<Record<string, string> | null>(null)
  const [done, setDone] = useState<any | null>(null)
  const { data: inv } = useQuery({
    queryKey: ['open-invoices', 'collect', customerId],
    queryFn: async () => {
      const { data, error } = await supabase.from('sales_invoices').select('id,invoice_no,invoice_date,due_date,total,remaining').eq('customer_id', customerId).neq('status', 'cancelled').gt('remaining', 0)
        .order('due_date', { nullsFirst: false }).order('invoice_date').order('invoice_no').limit(500)
      if (error) throw error
      return data ?? []
    },
  })
  const total = round2(Number(amount) || 0)
  const due = round2((inv ?? []).reduce((s, i) => s + Number(i.remaining), 0))
  // نفس ترتيب الخادم
  const auto = useMemo(() => { let left = total; return Object.fromEntries((inv ?? []).map((i) => { const t = round2(Math.min(left, Number(i.remaining))); left = round2(left - t); return [i.id, t] })) as Record<string, number> }, [inv, total])
  const part = (id: string) => (manual ? Number(manual[id]) || 0 : auto[id] ?? 0)
  const allocated = round2((inv ?? []).reduce((s, i) => s + part(i.id), 0))
  const usable = (methods ?? []).filter((m) => !isForeign(m.currency_code))
  const today = toISODate(new Date())

  const save = async () => {
    if (!(total > 0)) return toast.error('أدخل المبلغ المستلم')
    if (allocated > total) return toast.error('مجموع التوزيع أكبر من المبلغ المستلم')
    if ((inv ?? []).some((i) => part(i.id) > Number(i.remaining))) return toast.error('لا يمكن تسديد أكثر من المتبقي على الفاتورة')
    await run(supabase.rpc('fn_collect_payment', { p: { customer_id: customerId, amount: total, payment_method_id: method || usable.find((m) => m.is_cash)?.id, paid_at: date, note,
      ...(manual ? { allocations: (inv ?? []).filter((i) => part(i.id) > 0).map((i) => ({ invoice_id: i.id, amount: part(i.id) })) } : {}) } }),
      { success: (r) => `سُجّل الإيصال ${r.receipt_no}`, keys: ['customer-balance', 'customer-invoices', 'customer-payments', 'sales', 'open-invoices', 'route-sheet', 'collections', 'wholesale-customer'], done: (r) => { setDone(r); onDone?.() } })
  }

  if (done) return (
    <Modal open onClose={onClose} title={`إيصال قبض ${done.receipt_no}`} footer={<><Button variant="secondary" onClick={onClose}>إغلاق</Button><Button onClick={() => window.print()}><Printer className="h-4 w-4" /> طباعة</Button></>}>
      <div id="report-print" className="space-y-3 text-sm">
        <div className="text-center">{company?.logo_url && <img src={company.logo_url} alt="" className="mx-auto mb-1 h-12 object-contain" />}<div className="text-lg font-bold text-brand-800">{company?.name}</div><b>إيصال قبض</b><div className="font-mono text-xs" dir="ltr">{done.receipt_no}</div></div>
        <div className="flex justify-between"><span>العميل: <b>{done.customer}</b></span><span>{fmtDate(done.paid_at)}</span></div>
        <div className="rounded-lg bg-cream-100 p-3 text-center text-xl font-bold text-brand-700">{fmtMoney(done.amount)}</div>
        {done.allocations.map((a: any) => <div key={a.invoice_id} className="flex justify-between border-t border-cream-200 pt-2"><span dir="ltr">{a.invoice_no}</span><span>{fmtMoney(a.amount)} <span className="text-xs text-stone-500">(المتبقي {fmtMoney(a.remaining, false)})</span></span></div>)}
        {Number(done.on_account) > 0 && <div className="flex justify-between border-t border-cream-200 pt-2"><span>على الحساب</span><span>{fmtMoney(done.on_account)}</span></div>}
      </div>
    </Modal>
  )

  return (
    <Modal open onClose={onClose} title={`تحصيل من ${name}`} size="lg" footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button onClick={save}>تسجيل التحصيل</Button></>}>
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
        <Field label="المبلغ المستلم *" hint={due > 0 ? `المستحق ${fmtMoney(due)}` : undefined}><Input autoFocus type="number" min={0} step="any" value={amount} onChange={(e) => setAmount(e.target.value)} /></Field>
        <Field label="طريقة الدفع"><Select value={method} onChange={(e) => setMethod(e.target.value)}><option value="">نقدي</option>{usable.filter((m) => !m.is_cash).map((m) => <option key={m.id} value={m.id}>{m.name}</option>)}</Select></Field>
        <Field label="التاريخ" className="col-span-2 sm:col-span-1"><Input type="date" value={date} onChange={(e) => setDate(e.target.value)} /></Field>
      </div>
      <div className="mb-2 mt-4 flex items-center justify-between"><b className="text-sm">التوزيع على الفواتير</b>
        {!!inv?.length && <button className="text-xs font-semibold text-brand-700 underline" onClick={() => setManual(manual ? null : Object.fromEntries((inv ?? []).map((i) => [i.id, auto[i.id] ? String(auto[i.id]) : ''])))}>{manual ? 'توزيع تلقائي: الأقدم أولاً' : 'توزيع يدوي'}</button>}</div>
      {!inv?.length ? <div className="rounded-lg bg-cream-100 p-4 text-center text-sm text-stone-600">لا فواتير مستحقة، سيُسجَّل المبلغ على حساب العميل</div> : (
        <div className="max-h-72 divide-y divide-cream-200 overflow-y-auto rounded-lg border border-cream-300">
          {inv.map((i: any) => (
            <div key={i.id} className={`flex items-center gap-3 p-2.5 text-sm ${part(i.id) > 0 ? 'bg-emerald-50/50' : ''}`}>
              <div className="min-w-0 flex-1"><b dir="ltr">{i.invoice_no}</b><span className={`block text-xs ${i.due_date && i.due_date < today ? 'text-red-700' : 'text-stone-500'}`}>تستحق {fmtDate(i.due_date ?? i.invoice_date)} · المتبقي {fmtMoney(i.remaining, false)}</span></div>
              {manual ? <Input aria-label={`مبلغ ${i.invoice_no}`} type="number" min={0} max={Number(i.remaining)} step="any" className="!w-28" value={manual[i.id] ?? ''} onChange={(e) => setManual({ ...manual, [i.id]: e.target.value })} />
                : <b className={part(i.id) > 0 ? 'text-emerald-700' : 'text-stone-300'}>{fmtMoney(part(i.id), false)}</b>}
            </div>))}
        </div>)}
      {total > 0 && total - allocated > 0 && !!inv?.length && <div className="mt-2 flex justify-between text-sm"><span>يبقى على الحساب</span><b>{fmtMoney(round2(total - allocated))}</b></div>}
      {allocated > total && <div className="mt-2 text-sm text-red-700">التوزيع أكبر من المبلغ بـ {fmtMoney(round2(allocated - total))}</div>}
      <Field label="ملاحظة" className="mt-3"><Input value={note} onChange={(e) => setNote(e.target.value)} /></Field>
    </Modal>
  )
}
