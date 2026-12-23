import { useEffect, useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Link } from 'react-router-dom'
import { Printer, Truck } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { askConfirm } from '@/store/confirm.store'
import { usePermission } from '@/hooks/usePermission'
import { useRun } from '@/hooks/useRun'
import { useCompany } from '@/hooks/useLookups'
import { baseQty } from '@/hooks/useUnits'
import { fmtDate, fmtDateTime, fmtNum } from '@/lib/formatters'
import { DELIVERY_STATUS } from '@/lib/status'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { StatusBadge } from '@/components/ui/Badge'
import { Field, Input } from '@/components/ui/Field'
import { DetailSkeleton } from '@/components/ui/Skeleton'

/** سند تسليم: طباعة، خروج مع السائق، ثم تأكيد الاستلام باسم المستلم والكمية الفعلية */
export function DeliveryModal({ id, onClose }: { id: string; onClose: () => void }) {
  const run = useRun()
  const { can } = usePermission()
  const { data: company } = useCompany()
  const [confirming, setConfirming] = useState(false)
  const [receiver, setReceiver] = useState('')
  const [note, setNote] = useState('')
  const [got, setGot] = useState<Record<string, string>>({})
  const { data: n } = useQuery({
    queryKey: ['deliveries', 'detail', id],
    queryFn: async () => {
      const { data, error } = await supabase.from('delivery_notes')
        .select('*, invoice:sales_invoices(id,invoice_no), customer:customers(name,phone), branch:branches(name), driver:employees!driver_id(full_name), items:delivery_note_items(*, product:products(name,barcode,unit:units(name)))').eq('id', id).single()
      if (error) throw error
      return data as any
    },
  })
  useEffect(() => { if (n) setGot(Object.fromEntries(n.items.map((i: any) => [i.id, String(Number(i.qty))]))) }, [n])

  const go = async (status: string, extra: Record<string, unknown> = {}) => {
    const ok = await run(supabase.rpc('fn_set_delivery_status', { p_id: id, p: { status, note, ...extra } }), { keys: ['deliveries', 'invoice-deliveries', 'undelivered'],
      done: (r) => { if (status === 'delivered') { if (Number(r.short_qty) > 0) toast.info('سُجّل تسليم ناقص. أصدر سنداً للباقي أو سجّل مرتجعاً من الفاتورة'); else toast.success('تم تأكيد التسليم') } else toast.success('تم تحديث السند') } })
    if (ok) { setConfirming(false); if (status !== 'out') onClose() }
  }
  const deliver = () => {
    if (!receiver.trim()) return toast.error('اكتب اسم المستلم')
    if (n.items.some((i: any) => !(Number(got[i.id]) >= 0) || Number(got[i.id]) > Number(i.qty))) return toast.error('الكمية المسلَّمة يجب ألا تتجاوز كمية السند')
    return go('delivered', { received_by: receiver, items: n.items.map((i: any) => ({ id: i.id, delivered_qty: Number(got[i.id]) })) })
  }

  return (
    <Modal open onClose={onClose} size="lg" title={`سند تسليم ${n?.note_no ?? ''}`}
      footer={n && (confirming ? <><Button variant="secondary" onClick={() => setConfirming(false)}>رجوع</Button><Button variant="success" onClick={deliver}>تأكيد الاستلام</Button></> : <>
        <Button variant="secondary" onClick={() => window.print()}><Printer className="h-4 w-4" /> طباعة</Button>
        {n.status === 'pending' && can('deliveries', 'cancel') && <Button variant="ghost" className="text-red-600" onClick={async () => { if (await askConfirm({ title: 'إلغاء السند؟', description: 'الفاتورة تبقى كما هي، ويمكن إصدار سند آخر لها.', confirmLabel: 'إلغاء السند', tone: 'danger' })) await go('cancelled') }}>إلغاء السند</Button>}
        {n.status === 'out' && can('deliveries', 'update') && <Button variant="danger" onClick={async () => { if (await askConfirm({ title: 'تعذّر التسليم؟', description: 'تعود الكمية قابلة لسند جديد.', confirmLabel: 'تسجيل التعذّر', tone: 'danger' })) await go('failed') }}>تعذّر التسليم</Button>}
        {n.status === 'pending' && can('deliveries', 'update') && <Button variant="gold" onClick={() => go('out')}><Truck className="h-4 w-4" /> خرج مع السائق</Button>}
        {['pending', 'out'].includes(n.status) && can('deliveries', 'update') && <Button variant="success" onClick={() => setConfirming(true)}>تم التسليم</Button>}
      </>)}>
      {!n ? <DetailSkeleton /> : confirming ? (
        <div className="space-y-3">
          <Field label="اسم المستلم *"><Input autoFocus value={receiver} onChange={(e) => setReceiver(e.target.value)} /></Field>
          {n.items.map((i: any) => (
            <div key={i.id} className="grid grid-cols-[1fr_110px] items-center gap-2 rounded-lg border border-cream-300 p-2 text-sm">
              <div>{i.product?.name}<div className="text-xs text-stone-500">في السند: {baseQty(Number(i.qty), i.unit_name, i.unit_factor)}</div></div>
              <Field label={`المسلَّم (${i.product?.unit?.name ?? 'حبة'})`}><Input type="number" min={0} max={Number(i.qty)} step="any" value={got[i.id] ?? ''} onChange={(e) => setGot({ ...got, [i.id]: e.target.value })} /></Field>
            </div>
          ))}
          <Field label="ملاحظة"><Input value={note} onChange={(e) => setNote(e.target.value)} /></Field>
        </div>
      ) : (
        <div id="report-print" className="space-y-3 text-sm">
          <div className="text-center">{company?.logo_url && <img src={company.logo_url} alt="" className="mx-auto mb-1 h-12 object-contain" />}<div className="text-lg font-bold text-brand-800">{company?.name}</div><div className="font-bold">سند تسليم</div><div className="font-mono text-xs" dir="ltr">{n.note_no}</div></div>
          <div className="grid grid-cols-2 gap-2">
            <div><span className="text-brand-400">العميل: </span><b>{n.customer?.name ?? '—'}</b></div><div><span className="text-brand-400">الهاتف: </span><span dir="ltr">{n.customer?.phone ?? '—'}</span></div>
            <div><span className="text-brand-400">الفاتورة: </span><Link to={`/sales/${n.invoice?.id}`} className="font-semibold text-brand-700 underline" dir="ltr">{n.invoice?.invoice_no}</Link></div><div><span className="text-brand-400">الموعد: </span>{fmtDate(n.scheduled_date)}</div>
            <div><span className="text-brand-400">من: </span>{n.branch?.name}</div><div><span className="text-brand-400">السائق: </span>{n.driver?.full_name ?? '—'}{n.vehicle && ` · ${n.vehicle}`}</div>
            {n.address && <div className="col-span-2"><span className="text-brand-400">العنوان: </span>{n.address}</div>}
            <div className="print:hidden"><span className="text-brand-400">الحالة: </span><StatusBadge map={DELIVERY_STATUS} value={n.status} /></div>
            {n.received_by && <div><span className="text-brand-400">استلمه: </span>{n.received_by} · {fmtDateTime(n.delivered_at)}</div>}
          </div>
          <table className="w-full text-xs"><thead className="bg-cream-100"><tr><th className="p-2 text-start">المنتج</th><th className="p-2 text-start">الباركود</th><th className="p-2 text-start">الكمية</th>{n.status === 'delivered' && <th className="p-2 text-start">المسلَّم</th>}</tr></thead>
            <tbody>{n.items.map((i: any) => <tr key={i.id} className="border-t border-cream-200"><td className="p-2">{i.product?.name}</td><td className="p-2" dir="ltr">{i.product?.barcode}</td><td className="p-2 font-semibold">{baseQty(Number(i.qty), i.unit_name, i.unit_factor)}</td>
              {n.status === 'delivered' && <td className={`p-2 ${Number(i.delivered_qty) < Number(i.qty) ? 'font-bold text-red-700' : ''}`}>{fmtNum(i.delivered_qty)}</td>}</tr>)}</tbody></table>
          {n.note && <div className="rounded-lg bg-cream-50 p-2 text-xs">{n.note}</div>}
          <div className="hidden grid-cols-2 gap-8 pt-10 text-center text-xs print:grid"><div className="border-t border-black pt-1">توقيع السائق</div><div className="border-t border-black pt-1">اسم وتوقيع المستلم</div></div>
        </div>
      )}
    </Modal>
  )
}
