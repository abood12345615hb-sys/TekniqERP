import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Plus } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { usePermission } from '@/hooks/usePermission'
import { useActiveEmployees } from '@/hooks/useLookups'
import { baseQty } from '@/hooks/useUnits'
import { useRun } from '@/hooks/useRun'
import { toast } from '@/store/toast.store'
import { fmtDate, toISODate } from '@/lib/formatters'
import { DELIVERY_STATUS } from '@/lib/status'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { StatusBadge } from '@/components/ui/Badge'
import { Field, Input, Select } from '@/components/ui/Field'
import { DeliveryModal } from './DeliveryModal'

/** سندات تسليم الفاتورة وما بقي منها للتسليم */
export function InvoiceDeliveries({ invoiceId }: { invoiceId: string }) {
  const run = useRun()
  const { can } = usePermission()
  const { data: employees } = useActiveEmployees()
  const [open, setOpen] = useState<string | null>(null)
  const [add, setAdd] = useState(false)
  const [q, setQ] = useState<Record<string, string>>({})
  const [d, setD] = useState({ driver_id: '', vehicle: '', scheduled_date: toISODate(new Date()) })
  const { data: notes } = useQuery({ queryKey: ['invoice-deliveries', invoiceId], queryFn: async () => { const { data, error } = await supabase.from('delivery_notes').select('id,note_no,status,scheduled_date,received_by').eq('invoice_id', invoiceId).order('created_at'); if (error) throw error; return data ?? [] } })
  const { data: left } = useQuery({ queryKey: ['undelivered', invoiceId], queryFn: async () => { const { data, error } = await supabase.rpc('fn_invoice_undelivered', { p_invoice: invoiceId }); if (error) throw error; return (data ?? []) as any[] } })
  const pending = (left ?? []).filter((i) => Number(i.remaining) > 0)
  // فاتورة تجزئة بلا سندات: لا حاجة لإظهار القسم إلا كزر
  const start = () => { setQ(Object.fromEntries(pending.map((i) => [i.invoice_item_id, String(Number(i.remaining))]))); setAdd(true) }
  const save = async () => {
    const items = pending.map((i) => ({ invoice_item_id: i.invoice_item_id, qty: Number(q[i.invoice_item_id]) || 0 })).filter((i) => i.qty > 0)
    if (!items.length) return toast.error('حدد كمية بند واحد على الأقل')
    await run(supabase.rpc('fn_create_delivery_note', { p: { invoice_id: invoiceId, ...d, items } }), { success: (r) => `صدر السند ${r.note_no}`, keys: ['invoice-deliveries', 'undelivered', 'deliveries'], done: () => setAdd(false) })
  }
  return (
    <div className="card mt-4 p-4">
      <div className="mb-2 flex items-center justify-between"><h3 className="text-sm font-bold">التسليم</h3>
        {can('deliveries', 'create') && pending.length > 0 && <Button size="sm" variant="secondary" onClick={start}><Plus className="h-4 w-4" /> سند تسليم</Button>}</div>
      {!notes?.length && <div className="text-sm text-stone-500">لا سندات تسليم لهذه الفاتورة</div>}
      {notes?.map((n: any) => <button key={n.id} onClick={() => setOpen(n.id)} className="flex w-full items-center justify-between gap-2 border-t border-cream-200 py-2 text-start text-sm first:border-0 hover:bg-cream-50"><b dir="ltr">{n.note_no}</b><span className="text-xs text-stone-500">{fmtDate(n.scheduled_date)}{n.received_by && ` · ${n.received_by}`}</span><StatusBadge map={DELIVERY_STATUS} value={n.status} /></button>)}
      {!!notes?.length && pending.length > 0 && <div className="mt-2 rounded-lg bg-amber-50 p-2 text-xs text-amber-800">لم يُسلَّم بعد: {pending.map((i) => `${i.product_name} ${baseQty(Number(i.remaining), i.unit_name, i.unit_factor)}`).join('، ')}</div>}
      {open && <DeliveryModal id={open} onClose={() => setOpen(null)} />}
      <Modal open={add} onClose={() => setAdd(false)} title="سند تسليم جديد" footer={<><Button variant="secondary" onClick={() => setAdd(false)}>إلغاء</Button><Button onClick={save}>إصدار السند</Button></>}>
        <div className="grid grid-cols-2 gap-3">
          <Field label="السائق"><Select value={d.driver_id} onChange={(e) => setD({ ...d, driver_id: e.target.value })}><option value="">—</option>{employees?.map((e: any) => <option key={e.id} value={e.id}>{e.full_name}</option>)}</Select></Field>
          <Field label="الموعد"><Input type="date" value={d.scheduled_date} onChange={(e) => setD({ ...d, scheduled_date: e.target.value })} /></Field>
        </div>
        <div className="mt-3 space-y-2">{pending.map((i) => (
          <div key={i.invoice_item_id} className="grid grid-cols-[1fr_110px] items-center gap-2 rounded-lg border border-cream-300 p-2 text-sm">
            <div>{i.product_name}<div className="text-xs text-stone-500">المتبقي: {baseQty(Number(i.remaining), i.unit_name, i.unit_factor)}</div></div>
            <Input aria-label={`كمية ${i.product_name}`} type="number" min={0} max={Number(i.remaining)} step="any" value={q[i.invoice_item_id] ?? ''} onChange={(e) => setQ({ ...q, [i.invoice_item_id]: e.target.value })} />
          </div>))}</div>
        <p className="mt-2 text-xs text-stone-500">الكمية بالوحدة الأساسية للمنتج.</p>
      </Modal>
    </div>
  )
}
