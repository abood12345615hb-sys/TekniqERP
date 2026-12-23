import { useRun } from '@/hooks/useRun'
import { useTaxInclusive } from '@/hooks/useTaxMode'
import { useEffect, useMemo, useState } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { Ban, Check, Pencil, Plus, Printer, PackageCheck, Send, ShoppingCart, X } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { computeTotals, useCart } from '@/store/cart.store'
import { usePermission } from '@/hooks/usePermission'
import { useCompany } from '@/hooks/useLookups'
import { fmtDate, fmtMoney, fmtNum, round2, toISODate } from '@/lib/formatters'
import { ORDER_STATUS } from '@/lib/status'
import { askConfirm } from '@/store/confirm.store'
import { PageHeader } from '@/components/shared/PageHeader'
import { PartySelect } from '@/components/shared/PartySelect'
import { SaleLines, saleLinePayload, type SaleLine } from '@/features/sales/components/SaleLines'
import { lineQty } from '@/hooks/useUnits'
import { DataTable, type Column } from '@/components/data/DataTable'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { StatusBadge } from '@/components/ui/Badge'
import { Field, Input, Textarea } from '@/components/ui/Field'
import { Tabs } from '@/components/ui/Tabs'

/** عروض الأسعار وأوامر البيع: عرض ← قبول ← أمر بيع ← بيع في نقطة البيع (يُغلق الأمر تلقائياً) */
export default function SalesOrdersPage() {
  const run = useRun()
  const qc = useQueryClient()
  const nav = useNavigate()
  const { can } = usePermission()
  const myBranch = useAuth((s) => s.profile?.branch_id) ?? ''
  const loadOrder = useCart((s) => s.loadOrder)
  const { data: company } = useCompany()
  const [kind, setKind] = useState<'quote' | 'order'>('quote')
  const [open, setOpen] = useState(false)
  const [view, setView] = useState<any | null>(null)
  const [busy, setBusy] = useState(false)
  const blank = (k: 'quote' | 'order') => ({ id: '', doc_kind: k, customer_id: '', customer_name: '', order_date: toISODate(new Date()),
    valid_until: k === 'quote' ? toISODate(new Date(Date.now() + 14 * 86400000)) : '', delivery_date: '', discount: '', note: '', terms: '' })
  const [h, setH] = useState(blank('quote'))
  const [lines, setLines] = useState<SaleLine[]>([])

  const { data, isLoading } = useQuery({
    queryKey: ['sales_orders', kind],
    queryFn: async () => {
      const { data, error } = await supabase.from('sales_orders')
        .select('*, customer:customers(name,phone,customer_type), branch:branches(name), rep:employees!rep_id(full_name), items:sales_order_items(*, product:products(name,barcode,retail_price,unit:units(name)))')
        .eq('doc_kind', kind).order('order_date', { ascending: false }).order('created_at', { ascending: false }).limit(300)
      if (error) throw error
      return data ?? []
    },
  })
  const incl = useTaxInclusive()
  const { data: cust } = useQuery({ queryKey: ['customer-type', h.customer_id], enabled: !!h.customer_id, queryFn: async () => (await supabase.from('customers').select('customer_type').eq('id', h.customer_id).maybeSingle()).data?.customer_type as string | undefined })
  // نفس معادلات الخادم
  const totals = useMemo(() => computeTotals(lines, Number(h.discount) || 0, incl), [lines, h.discount, incl])
  // من كشف المندوب: أمر جديد للعميل، وتُسجَّل الزيارة بعد الحفظ
  const [params, setParams] = useSearchParams()
  const [visitOf, setVisitOf] = useState('')
  useEffect(() => {
    if (params.get('new') !== 'order') return
    const c = params.get('customer') ?? ''
    setKind('order'); setH({ ...blank('order'), customer_id: c }); setLines([]); setVisitOf(c); setOpen(true); setParams({}, { replace: true })
  }, [params]) // eslint-disable-line
  const openNew = () => {
    setVisitOf('')
    setH(blank(kind)); setLines([]); setOpen(true) }
  const openEdit = (o: any) => {
    setH({ id: o.id, doc_kind: o.doc_kind, customer_id: o.customer_id ?? '', customer_name: o.customer_name ?? '', order_date: o.order_date, valid_until: o.valid_until ?? '',
      delivery_date: o.delivery_date ?? '', discount: String(Number(o.discount) - (o.items ?? []).reduce((s: number, i: any) => s + Number(i.discount), 0) || ''), note: o.note ?? '', terms: o.terms ?? '' })
    setLines((o.items ?? []).map((i: any) => ({ product_id: i.product_id, name: i.product?.name, base_unit: i.product?.unit?.name ?? null, product_unit_id: i.product_unit_id, qty: Number(i.unit_qty ?? i.qty), unit_price: Number(i.unit_price_u ?? i.unit_price), discount: Number(i.discount), tax_rate: Number(i.tax_rate), auto: false })))
    setView(null); setOpen(true)
  }
  const save = async () => {
    if (!lines.length) return toast.error('أضف منتجاً واحداً على الأقل')
    if (h.doc_kind === 'order' && !h.customer_id) return toast.error('أمر البيع يحتاج عميلاً مسجلاً')
    if (h.doc_kind === 'quote' && !h.customer_id && !h.customer_name.trim()) return toast.error('اختر عميلاً أو اكتب اسمه')
    setBusy(true)
    const p: Record<string, unknown> = { ...h, branch_id: myBranch || undefined, discount: Number(h.discount) || 0,
      items: lines.map(saleLinePayload) }
    Object.keys(p).forEach((k) => { if (p[k] === '') delete p[k] })
    const { data: res, error } = await supabase.rpc('fn_save_sales_order', { p })
    setBusy(false)
    if (error) return toast.error(errMsg(error))
    toast.success(`تم الحفظ ${(res as any)?.order_no ?? ''}`); warnShort(res); setOpen(false)
    if (visitOf && visitOf === h.customer_id && can('routes', 'create')) {
      const v = await supabase.rpc('fn_log_visit', { p: { customer_id: visitOf, result: 'order', sales_order_id: (res as any)?.id } })
      if (v.error) toast.error(`حُفظ الأمر، ولم تُسجَّل الزيارة: ${errMsg(v.error)}`)
      qc.invalidateQueries({ queryKey: ['route-sheet'] })
    }
    qc.invalidateQueries({ queryKey: ['sales_orders'] })
  }
  // الأمر يحجز المتاح؛ وما لم يُحجز يُنبَّه عليه
  const warnShort = (res: any) => { const s = Array.isArray(res) ? res : res?.shortages; if (s?.length) toast.error(`لم تُحجز كامل الكمية: ${s.map((x: any) => x.name).join('، ')}`) }
  const reserve = async (o: any) => { await run(supabase.rpc('fn_reserve_order', { p_order: o.id }), { done: (r) => { if (r?.length) warnShort(r); else toast.success('حُجزت كامل الكمية'); setView(null) }, keys: ['sales_orders', 'line-stock'] }) }
  const setStatus = async (o: any, st: string, title: string) => {
    if (st === 'cancelled' || st === 'rejected' || st === 'closed') { if (!(await askConfirm({ title, confirmLabel: 'تأكيد', tone: 'danger' }))) return }
    await run(supabase.rpc('fn_set_sales_order_status', { p_id: o.id, p_status: st }), { done: () => setView(null), keys: ['sales_orders'] })
  }
  const toOrder = async (o: any) => {
    await run(supabase.rpc('fn_convert_quote_to_order', { p_id: o.id }), {
      success: (res) => `أُنشئ أمر البيع ${res?.order_no ?? ''}`, done: (res) => { warnShort(res); setView(null); setKind('order') }, keys: ['sales_orders'],
    })
  }
  const toPos = (o: any) => {
    const itemDisc = (o.items ?? []).reduce((s: number, i: any) => s + Number(i.discount), 0)
    loadOrder({
      id: o.id, no: o.order_no, customer: o.customer_id ? { id: o.customer_id, name: o.customer?.name ?? '', phone: o.customer?.phone ?? null, type: o.customer?.customer_type } : o.customer_name ? { id: null, name: o.customer_name, phone: null } : null,
      headerDiscount: (o.items ?? []).some((i: any) => Number(i.delivered_qty) > 0) ? 0 : Math.max(round2(Number(o.discount) - itemDisc), 0),
      // المتبقي من كل بند (ما سُلّم سابقاً لا يُحمَّل)
      items: (o.items ?? []).filter((i: any) => Number(i.qty) > Number(i.delivered_qty)).map((i: any) => {
        const f = Number(i.unit_factor ?? 1), left = Number(i.qty) - Number(i.delivered_qty)
        return { product_id: i.product_id, name: i.product?.name, barcode: i.product?.barcode ?? null, order_item_id: i.id, product_unit_id: i.product_unit_id, unit_name: i.unit_name,
          base_unit: i.product?.unit?.name ?? null, factor: f, unit_price: Number(i.unit_price_u ?? i.unit_price), qty: round2(left / f), discount: round2(Number(i.discount) * left / Number(i.qty)), tax_rate: Number(i.tax_rate) }
      }),
    })
    toast.info(`حُمّل ${o.order_no} في نقطة البيع`); nav('/pos')
  }

  const cols: Column<any>[] = [
    { key: 'order_no', header: 'الرقم', render: (r) => <span className="font-mono text-xs" dir="ltr">{r.order_no}</span> },
    { key: 'order_date', header: 'التاريخ', render: (r) => fmtDate(r.order_date) },
    { key: 'customer', header: 'العميل', render: (r) => r.customer?.name ?? r.customer_name ?? '—' },
    { key: 'items', header: 'الأصناف', render: (r) => (r.items ?? []).length },
    { key: 'total', header: 'الإجمالي', render: (r) => <b>{fmtMoney(r.total)}</b> },
    { key: kind === 'quote' ? 'valid_until' : 'delivery_date', header: kind === 'quote' ? 'صالح حتى' : 'التسليم', render: (r) => fmtDate(kind === 'quote' ? r.valid_until : r.delivery_date) },
    { key: 'status', header: 'الحالة', render: (r) => <StatusBadge map={ORDER_STATUS} value={r.status} /> },
  ]
  const editable = (o: any) => ['draft', 'sent'].includes(o.status) && can('sales_orders', 'update')

  return (
    <>
      <PageHeader title="عروض الأسعار وأوامر البيع" subtitle="عرض سعر ← أمر بيع يحجز الكمية ← فاتورة وتسليم، كاملاً أو على دفعات"
        actions={can('sales_orders', 'create') && <Button onClick={openNew}><Plus className="h-4 w-4" /> {kind === 'quote' ? 'عرض سعر' : 'أمر بيع'}</Button>} />
      <Tabs tabs={[['quote', 'عروض الأسعار'], ['order', 'أوامر البيع']] as const} value={kind} onChange={setKind} />
      <DataTable columns={cols} rows={data} loading={isLoading} onRowClick={setView} empty="لا توجد مستندات" />

      <Modal open={open} onClose={() => setOpen(false)} size="xl" title={`${h.id ? 'تعديل' : 'إنشاء'} ${h.doc_kind === 'quote' ? 'عرض سعر' : 'أمر بيع'}`}
        footer={<><Button variant="secondary" onClick={() => setOpen(false)}>إلغاء</Button><Button loading={busy} onClick={save}>حفظ</Button></>}>
        <div className="grid gap-4 sm:grid-cols-3">
          <Field label="العميل"><PartySelect type="customer" value={h.customer_id} onChange={(v) => setH((s) => ({ ...s, customer_id: v }))} placeholder="— عميل غير مسجل —" /></Field>
          {h.doc_kind === 'quote' && !h.customer_id && <Field label="اسم العميل"><Input value={h.customer_name} onChange={(e) => setH((s) => ({ ...s, customer_name: e.target.value }))} /></Field>}
          <Field label="التاريخ"><Input type="date" value={h.order_date} onChange={(e) => setH((s) => ({ ...s, order_date: e.target.value }))} /></Field>
          {h.doc_kind === 'quote'
            ? <Field label="صالح حتى"><Input type="date" value={h.valid_until} onChange={(e) => setH((s) => ({ ...s, valid_until: e.target.value }))} /></Field>
            : <Field label="تاريخ التسليم"><Input type="date" value={h.delivery_date} onChange={(e) => setH((s) => ({ ...s, delivery_date: e.target.value }))} /></Field>}
        </div>
        <SaleLines lines={lines} setLines={setLines} customerId={h.customer_id} branchId={myBranch} channel="retail" wholesaleUnits={cust === 'wholesale'} />
        <div className="mt-3 grid gap-4 lg:grid-cols-2">
          <div className="space-y-3">
            <Field label="ملاحظات"><Textarea value={h.note} onChange={(e) => setH((s) => ({ ...s, note: e.target.value }))} /></Field>
            <Field label="الشروط (تظهر في الطباعة)"><Textarea value={h.terms} onChange={(e) => setH((s) => ({ ...s, terms: e.target.value }))} placeholder="الأسعار شاملة الضريبة. التوصيل خلال 3 أيام." /></Field>
          </div>
          <div className="space-y-2 rounded-xl bg-cream-100 p-4 text-sm">
            <div className="flex justify-between"><span>المجموع</span><span>{fmtMoney(totals.gross)}</span></div>
            <div className="flex items-center justify-between"><span>خصم إضافي</span><Input type="number" min={0} step="any" className="!w-28 text-end" value={h.discount} onChange={(e) => setH((s) => ({ ...s, discount: e.target.value }))} /></div>
            <div className="flex justify-between text-stone-500"><span>{incl ? 'منها ضريبة القيمة المضافة' : 'ضريبة القيمة المضافة'}</span><span>{fmtMoney(totals.tax)}</span></div>
            <div className="flex justify-between border-t border-cream-300 pt-2 text-lg font-bold text-brand-700"><span>الإجمالي</span><span>{fmtMoney(totals.total)}</span></div>
          </div>
        </div>
      </Modal>

      <Modal open={!!view} onClose={() => setView(null)} size="lg" title={`${view?.doc_kind === 'quote' ? 'عرض سعر' : 'أمر بيع'} ${view?.order_no ?? ''}`}
        footer={view && <>
          {editable(view) && <Button variant="secondary" onClick={() => openEdit(view)}><Pencil className="h-4 w-4" /> تعديل</Button>}
          {view.status === 'draft' && can('sales_orders', 'update') && view.doc_kind === 'quote' && <Button variant="secondary" onClick={() => setStatus(view, 'sent', '')}><Send className="h-4 w-4" /> أُرسل للعميل</Button>}
          {['draft', 'sent'].includes(view.status) && view.doc_kind === 'quote' && can('sales_orders', 'update') && <>
            <Button variant="success" onClick={() => setStatus(view, 'accepted', '')}><Check className="h-4 w-4" /> قبول</Button>
            <Button variant="secondary" onClick={() => setStatus(view, 'rejected', 'تسجيل رفض العميل؟')}><X className="h-4 w-4" /> رفض</Button></>}
          {view.doc_kind === 'quote' && ['draft', 'sent', 'accepted'].includes(view.status) && view.customer_id && can('sales_orders', 'create') &&
            <Button variant="gold" onClick={() => toOrder(view)}>تحويل لأمر بيع</Button>}
          {view.doc_kind === 'order' && ['accepted', 'partially_delivered'].includes(view.status) && can('wholesale_sales', 'create') && <Button variant="gold" onClick={() => nav(`/wholesale/new?order=${view.id}`)}><PackageCheck className="h-4 w-4" /> فاتورة وتسليم</Button>}
          {view.doc_kind === 'order' && ['accepted', 'partially_delivered'].includes(view.status) && view.items.some((i: any) => Number(i.reserved_qty) < Number(i.qty) - Number(i.delivered_qty)) && can('sales_orders', 'update') && <Button variant="secondary" onClick={() => reserve(view)}>حجز الناقص</Button>}
          {view.status === 'partially_delivered' && can('sales_orders', 'cancel') && <Button variant="secondary" onClick={() => setStatus(view, 'closed', 'إغلاق الأمر دون تسليم الباقي؟')}>إغلاق دون الباقي</Button>}
          {['draft', 'sent', 'accepted', 'partially_delivered'].includes(view.status) && can('pos', 'create') && <Button variant="secondary" onClick={() => toPos(view)}><ShoppingCart className="h-4 w-4" /> بيع في نقطة البيع</Button>}
          {['draft', 'sent', 'accepted'].includes(view.status) && can('sales_orders', 'cancel') && <Button variant="danger" onClick={() => setStatus(view, 'cancelled', `إلغاء ${view.order_no}؟`)}><Ban className="h-4 w-4" /></Button>}
          <Button variant="secondary" onClick={() => window.print()}><Printer className="h-4 w-4" /></Button>
        </>}>
        {view && (
          <div id="report-print" className="space-y-3 text-sm">
            <div className="text-center">
              {company?.logo_url && <img src={company.logo_url} alt="" className="mx-auto mb-2 h-14 object-contain" />}
              <div className="text-lg font-bold text-brand-800">{company?.name}</div>
              <div className="text-base font-bold">{view.doc_kind === 'quote' ? 'عرض سعر' : 'أمر بيع'}</div>
              <div className="font-mono text-xs" dir="ltr">{view.order_no}</div>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <div><span className="text-brand-400">العميل: </span><b>{view.customer?.name ?? view.customer_name}</b></div>
              <div><span className="text-brand-400">التاريخ: </span>{fmtDate(view.order_date)}</div>
              {view.rep && <div><span className="text-brand-400">المندوب: </span>{view.rep.full_name}</div>}
              {view.valid_until && <div><span className="text-brand-400">صالح حتى: </span>{fmtDate(view.valid_until)}</div>}
              {view.delivery_date && <div><span className="text-brand-400">التسليم: </span>{fmtDate(view.delivery_date)}</div>}
            </div>
            <table className="w-full text-xs"><thead className="bg-cream-100"><tr><th className="p-2 text-start">المنتج</th><th className="p-2 text-start">الكمية</th><th className="p-2 text-start">السعر</th><th className="p-2 text-start">الخصم</th><th className="p-2 text-start">الإجمالي</th></tr></thead>
              <tbody>{(view.items ?? []).map((i: any) => <tr key={i.id} className="border-t border-cream-200"><td className="p-2">{i.product?.name}</td><td className="p-2">{lineQty(i)}{view.doc_kind === 'order' && <div className="text-[11px] text-stone-500 print:hidden">سُلّم {fmtNum(i.delivered_qty)} · محجوز {fmtNum(i.reserved_qty)}</div>}</td><td className="p-2">{fmtMoney(i.unit_price_u ?? i.unit_price, false)}</td><td className="p-2">{fmtMoney(i.discount, false)}</td><td className="p-2">{fmtMoney(i.line_total, false)}</td></tr>)}</tbody></table>
            <div className="ms-auto max-w-xs space-y-1">
              <div className="flex justify-between"><span>المجموع قبل الضريبة</span><span>{fmtMoney(view.subtotal)}</span></div>
              <div className="flex justify-between"><span>الخصم</span><span>{fmtMoney(view.discount)}</span></div>
              <div className="flex justify-between"><span>ضريبة القيمة المضافة</span><span>{fmtMoney(view.tax_amount)}</span></div>
              <div className="flex justify-between border-t border-cream-300 pt-1 text-base font-bold"><span>الإجمالي</span><span>{fmtMoney(view.total)}</span></div>
            </div>
            {view.terms && <div className="rounded-lg bg-cream-50 p-2 text-xs"><b>الشروط: </b>{view.terms}</div>}
            {view.note && <div className="text-xs text-brand-500 print:hidden">{view.note}</div>}
          </div>
        )}
      </Modal>
    </>
  )
}
