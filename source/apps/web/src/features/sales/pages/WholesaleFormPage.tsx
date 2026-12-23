import { useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { computeTotals } from '@/store/cart.store'
import { usePermission } from '@/hooks/usePermission'
import { useTaxInclusive } from '@/hooks/useTaxMode'
import { useActiveEmployees, usePaymentMethods, useCurrencyInfo } from '@/hooks/useLookups'
import { fmtMoney, round2, toISODate } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { PartySelect } from '@/components/shared/PartySelect'
import { Button } from '@/components/ui/Button'
import { Field, Input, Select, Textarea } from '@/components/ui/Field'
import { SaleLines, saleLinePayload, type SaleLine } from '../components/SaleLines'

/** فاتورة جملة من المكتب: بلا وردية كاشير، بسعر العميل، وتسليم فوري أو بسند تسليم */
export default function WholesaleFormPage() {
  const nav = useNavigate()
  const qc = useQueryClient()
  const { can } = usePermission()
  const [params] = useSearchParams()
  const orderId = params.get('order')
  const myBranch = useAuth((s) => s.profile?.branch_id) ?? ''
  const [branch, setBranch] = useState(myBranch)
  const [customer, setCustomer] = useState(params.get('customer') ?? '')
  const [rep, setRep] = useState('')
  const [lines, setLines] = useState<SaleLine[]>([])
  const [discount, setDiscount] = useState('')
  const [method, setMethod] = useState('')
  const [paid, setPaid] = useState('')
  const [note, setNote] = useState('')
  const [later, setLater] = useState(true)
  const [d, setD] = useState({ driver_id: '', vehicle: '', address: '', scheduled_date: toISODate(new Date()) })
  const [order, setOrder] = useState<{ id: string; no: string } | null>(null)
  const [busy, setBusy] = useState(false)
  const incl = useTaxInclusive()
  const { isForeign } = useCurrencyInfo()
  const { data: methods } = usePaymentMethods()
  const { data: employees } = useActiveEmployees()
  // مفتاح ثابت لهذه الفاتورة: إعادة الإرسال بعد انقطاع لا تنشئ فاتورة ثانية
  const ref = useRef(crypto.randomUUID())

  useEffect(() => {
    if (!orderId) return
    ;(async () => {
      const { data: o, error } = await supabase.from('sales_orders').select('*, items:sales_order_items(*, product:products(name,unit:units(name)))').eq('id', orderId).maybeSingle()
      if (error || !o) return toast.error('أمر البيع غير موجود')
      if (!['accepted', 'partially_delivered'].includes(o.status)) return toast.error('الأمر غير مؤكد أو مغلق')
      setOrder({ id: o.id, no: o.order_no }); setBranch(o.branch_id); setCustomer(o.customer_id); setRep(o.rep_id ?? '')
      const started = o.items.some((i: any) => Number(i.delivered_qty) > 0)
      const itemDisc = o.items.reduce((s: number, i: any) => s + Number(i.discount), 0)
      setDiscount(started ? '' : String(Math.max(round2(Number(o.discount) - itemDisc), 0) || ''))
      setLines(o.items.filter((i: any) => Number(i.qty) > Number(i.delivered_qty)).map((i: any) => {
        const f = Number(i.unit_factor ?? 1), left = Number(i.qty) - Number(i.delivered_qty)
        return { product_id: i.product_id, name: i.product?.name, base_unit: i.product?.unit?.name ?? null, product_unit_id: i.product_unit_id, qty: round2(left / f), unit_price: Number(i.unit_price_u ?? i.unit_price),
          discount: round2(Number(i.discount) * left / Number(i.qty)), tax_rate: Number(i.tax_rate), auto: false, order_item_id: i.id, reserved: Number(i.reserved_qty) }
      }))
    })()
  }, [orderId])

  const { data: cust } = useQuery({
    queryKey: ['wholesale-customer', customer], enabled: !!customer,
    queryFn: async () => {
      const [c, b] = await Promise.all([
        supabase.from('customers').select('name,phone,address,credit_limit,payment_terms_days,customer_type,price_list:price_lists(name)').eq('id', customer).maybeSingle(),
        supabase.from('v_customer_balance').select('balance_due').eq('customer_id', customer).maybeSingle(),
      ])
      if (c.error) throw c.error
      return { ...(c.data as any), balance: Number(b.data?.balance_due ?? 0) }
    },
  })

  const totals = useMemo(() => computeTotals(lines, Number(discount) || 0, incl), [lines, discount, incl])
  const paidN = Number(paid) || 0
  const remaining = round2(totals.total - paidN)
  const limit = cust?.credit_limit == null ? null : Number(cust.credit_limit)
  const over = limit != null && remaining > 0 && (cust?.balance ?? 0) + remaining > limit

  const submit = async () => {
    if (!customer) return toast.error('اختر العميل')
    if (!lines.length || lines.some((l) => !(l.qty > 0))) return toast.error('أضف المنتجات وكمياتها')
    if (remaining < 0) return toast.error('المدفوع أكبر من إجمالي الفاتورة')
    if (paidN > 0 && !method) return toast.error('اختر طريقة الدفع')
    if (remaining > 0 && cust && !cust.phone) return toast.error('أضف رقم جوال العميل من شاشة العملاء (مطلوب للبيع الآجل)')
    setBusy(true)
    const { data, error } = await supabase.rpc('fn_create_wholesale_sale', { p: {
      client_ref: ref.current, branch_id: branch, customer_id: customer, rep_id: rep || null, sales_order_id: order?.id ?? null, discount: Number(discount) || 0,
      items: lines.map(saleLinePayload), payments: paidN > 0 ? [{ payment_method_id: method, amount: paidN, received_amount: paidN }] : [],
      delivery: { ...d, note, later: later && can('deliveries', 'view') },
    } })
    setBusy(false)
    if (error) return toast.error(errMsg(error))
    toast.success(`صدرت الفاتورة ${data.invoice_no}${data.delivery ? ` وسند التسليم ${data.delivery.note_no}` : ''}`)
    ;['sales', 'sales_orders', 'stock-status', 'deliveries', 'line-stock', 'customer-balance', 'wholesale-customer'].forEach((k) => qc.invalidateQueries({ queryKey: [k] }))
    nav(`/sales/${data.id}`, { replace: true })
  }

  return (
    <>
      <PageHeader title={order ? `فاتورة وتسليم للأمر ${order.no}` : 'فاتورة جملة'} subtitle={order ? 'عدّل الكميات للتسليم الجزئي؛ الباقي يبقى محجوزاً في الأمر' : 'السعر يُحدَّد من تصنيف العميل وقائمة أسعاره'} />
      <div className="grid gap-4 lg:grid-cols-[1fr_340px]">
        <div className="card p-4 sm:p-5">
          <div className="grid gap-3 sm:grid-cols-3">
            <Field label="العميل *">{order ? <div className="py-2 font-semibold">{cust?.name ?? '...'}</div> : <PartySelect type="customer" value={customer} onChange={setCustomer} />}</Field>
            <Field label="البيع من مخزون">{order ? <div className="py-2 text-sm">فرع الأمر</div> : <BranchSelect value={branch} onChange={setBranch} />}</Field>
            <Field label="المندوب"><Select value={rep} onChange={(e) => setRep(e.target.value)}><option value="">— أنا —</option>{employees?.map((e: any) => <option key={e.id} value={e.id}>{e.full_name}</option>)}</Select></Field>
          </div>
          {cust && <div className="mt-2 flex flex-wrap gap-x-4 gap-y-1 text-xs text-stone-600">
            <span>{cust.price_list?.name ? `قائمة: ${cust.price_list.name}` : 'سعر الجملة'}</span><span>الرصيد المستحق: <b>{fmtMoney(cust.balance)}</b></span>
            <span>حد الائتمان: {limit == null ? 'بلا حد' : fmtMoney(limit)}</span>{cust.payment_terms_days > 0 && <span>السداد خلال {cust.payment_terms_days} يوماً</span>}</div>}
          <SaleLines lines={lines} setLines={setLines} customerId={customer} branchId={branch} channel="wholesale" wholesaleUnits />
        </div>

        <div className="space-y-4">
          <div className="card space-y-3 p-4">
            <b className="text-sm">الدفع</b>
            <Field label="خصم على الفاتورة"><Input type="number" min={0} step="any" value={discount} onChange={(e) => setDiscount(e.target.value)} /></Field>
            <div className="grid grid-cols-2 gap-2">
              <Field label="المدفوع الآن"><Input type="number" min={0} step="any" placeholder="0" value={paid} onChange={(e) => { setPaid(e.target.value); if (!method) setMethod(methods?.find((m) => m.is_cash && !isForeign(m.currency_code))?.id ?? '') }} /></Field>
              <Field label="الطريقة"><Select value={method} onChange={(e) => setMethod(e.target.value)}><option value="">—</option>{methods?.filter((m) => !isForeign(m.currency_code)).map((m) => <option key={m.id} value={m.id}>{m.name}</option>)}</Select></Field>
            </div>
            <div className="space-y-1 rounded-lg bg-cream-100 p-3 text-sm">
              <div className="flex justify-between"><span>المجموع</span><span>{fmtMoney(totals.gross)}</span></div>
              {totals.discount > 0 && <div className="flex justify-between text-red-700"><span>الخصم</span><span>{fmtMoney(totals.discount)}</span></div>}
              {totals.tax > 0 && <div className="flex justify-between text-stone-500"><span>{incl ? 'منها ضريبة' : 'الضريبة'}</span><span>{fmtMoney(totals.tax)}</span></div>}
              <div className="flex justify-between border-t border-cream-300 pt-1 text-lg font-bold text-brand-700"><span>الإجمالي</span><span>{fmtMoney(totals.total)}</span></div>
              {remaining > 0 && <div className="flex justify-between font-semibold text-red-700"><span>آجل</span><span>{fmtMoney(remaining)}</span></div>}
            </div>
            {over && <div className="rounded-lg bg-red-50 p-2 text-xs text-red-700">يتجاوز حد الائتمان. يلزم سداد جزء أو موافقة من يملك اعتماد المبيعات.</div>}
          </div>
          {can('deliveries', 'view') && <div className="card space-y-3 p-4">
            <label className="flex items-center gap-2 text-sm font-semibold"><input type="checkbox" className="h-5 w-5 accent-brand-700" checked={later} onChange={(e) => setLater(e.target.checked)} /> إصدار سند تسليم</label>
            {later ? <>
              <Field label="السائق"><Select value={d.driver_id} onChange={(e) => setD({ ...d, driver_id: e.target.value })}><option value="">— يُحدَّد لاحقاً —</option>{employees?.map((e: any) => <option key={e.id} value={e.id}>{e.full_name}</option>)}</Select></Field>
              <div className="grid grid-cols-2 gap-2"><Field label="المركبة"><Input value={d.vehicle} onChange={(e) => setD({ ...d, vehicle: e.target.value })} /></Field><Field label="موعد التسليم"><Input type="date" value={d.scheduled_date} onChange={(e) => setD({ ...d, scheduled_date: e.target.value })} /></Field></div>
              <Field label="العنوان"><Input placeholder={cust?.address ?? ''} value={d.address} onChange={(e) => setD({ ...d, address: e.target.value })} /></Field>
              <Field label="ملاحظة للسائق"><Textarea rows={2} value={note} onChange={(e) => setNote(e.target.value)} /></Field>
            </> : <p className="text-xs text-stone-500">العميل يستلم الآن. يمكن إصدار السند لاحقاً من صفحة الفاتورة.</p>}
          </div>}
          <Button data-hotkey="F10" size="lg" className="w-full" loading={busy} disabled={!lines.length || !customer} onClick={submit}>إصدار الفاتورة</Button>
        </div>
      </div>
    </>
  )
}
