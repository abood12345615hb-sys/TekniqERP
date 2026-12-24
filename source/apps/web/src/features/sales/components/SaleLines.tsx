import { useEffect, useMemo, useRef } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Trash2 } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { fetchSellPrices } from '@/lib/prices'
import { baseQty, useProductUnits } from '@/hooks/useUnits'
import { fetchSellable, UNLIMITED } from '@/features/production/lib'
import { useTaxInclusive } from '@/hooks/useTaxMode'
import { fmtMoney } from '@/lib/formatters'
import { ProductPicker, SELLABLE, type PickedProduct } from '@/components/shared/ProductPicker'
import { UnitSelect } from '@/components/shared/UnitSelect'
import { Field, Input } from '@/components/ui/Field'

export interface SaleLine {
  product_id: string; name: string; base_unit: string | null; product_unit_id: string | null
  qty: number; unit_price: number; discount: number; tax_rate: number
  /** السعر يتبع القائمة حتى يعدّله المستخدم */
  auto: boolean
  order_item_id?: number | null
  /** ما حُجز للأمر من هذا البند (بالوحدة الأساسية) */
  reserved?: number
}
export const saleLinePayload = (l: SaleLine) => ({ product_id: l.product_id, product_unit_id: l.product_unit_id, order_item_id: l.order_item_id ?? null, qty: l.qty, unit_price: l.unit_price, discount: l.discount })

export function SaleLines({ lines, setLines, customerId, branchId, channel, wholesaleUnits }: {
  lines: SaleLine[]; setLines: (f: (l: SaleLine[]) => SaleLine[]) => void
  customerId: string; branchId: string; channel: 'retail' | 'wholesale'
  /** إضافة المنتج بوحدة الجملة المعتادة */
  wholesaleUnits: boolean
}) {
  const { byProduct, byId } = useProductUnits()
  const incl = useTaxInclusive()
  const { data: taxes } = useQuery({
    queryKey: ['product-tax-rates'], staleTime: 30 * 60_000,
    queryFn: async () => {
      const { data } = await supabase.from('products').select('id,tax:tax_rates(rate)').eq('is_active', true)
      const m: Record<string, number> = {}; (data ?? []).forEach((p: any) => { m[p.id] = Number(p.tax?.rate ?? 0) }); return m
    },
  })
  const ids = useMemo(() => [...new Set(lines.map((l) => l.product_id))].sort(), [lines])
  const { data: stock } = useQuery({
    queryKey: ['line-stock', branchId, ids.join(',')], enabled: !!branchId && ids.length > 0,
    queryFn: async () => {
      const { data, error } = await supabase.from('stock_balances').select('product_id,qty_on_hand,qty_reserved').eq('branch_id', branchId).in('product_id', ids)
      if (error) throw error
      return { ...Object.fromEntries((data ?? []).map((r: any) => [r.product_id, Number(r.qty_on_hand) - Number(r.qty_reserved)])), ...(await fetchSellable(branchId)) } as Record<string, number>
    },
  })

  // تسعير تلقائي عند تغيّر العميل أو الوحدة أو الكمية
  const sig = `${customerId}|${branchId}|${channel}|${lines.map((l) => (l.auto ? `${l.product_id}:${l.product_unit_id ?? ''}:${l.qty}` : '-')).join(',')}`
  const last = useRef('')
  useEffect(() => {
    if (!branchId || sig === last.current) return
    const auto = lines.filter((l) => l.auto)
    if (!auto.length) return
    const t = setTimeout(async () => {
      last.current = sig
      try {
        const prices = await fetchSellPrices(auto, customerId || null, branchId, channel)
        if (last.current !== sig) return   // تغيّرت البنود أثناء الطلب
        setLines((cur) => cur.map((l) => { const k = auto.findIndex((a) => a.product_id === l.product_id && a.product_unit_id === l.product_unit_id); return l.auto && k >= 0 && prices[k] != null ? { ...l, unit_price: prices[k] } : l }))
      } catch (e) { last.current = ''; toast.error(errMsg(e)) }
    }, 250)
    return () => clearTimeout(t)
  }, [sig]) // eslint-disable-line

  const add = (p: PickedProduct, unitId?: string) => {
    const unit = unitId ?? (wholesaleUnits ? byProduct[p.id]?.find((u) => u.is_wholesale_default)?.id : undefined) ?? null
    if (lines.some((l) => l.product_id === p.id && l.product_unit_id === unit)) return toast.info('المنتج مضاف مسبقاً بنفس الوحدة')
    const u = unit ? byId[unit] : null
    setLines((cur) => [...cur, { product_id: p.id, name: p.name, base_unit: p.unit_name ?? null, product_unit_id: unit, qty: 1,
      unit_price: u ? u.retail_price ?? p.retail_price * u.factor : Number(p.retail_price), discount: 0, tax_rate: taxes?.[p.id] ?? 0, auto: true }])
  }
  const upd = (i: number, patch: Partial<SaleLine>) => setLines((cur) => cur.map((l, k) => (k === i ? { ...l, ...patch } : l)))
  const setUnit = (i: number, id: string | null) => {
    if (lines.some((l, k) => k !== i && l.product_id === lines[i].product_id && l.product_unit_id === id)) return toast.info('المنتج مضاف مسبقاً بهذه الوحدة')
    upd(i, { product_unit_id: id, auto: true })
  }
  const factor = (l: SaleLine) => (l.product_unit_id ? byId[l.product_unit_id]?.factor ?? 1 : 1)

  return (
    <>
      <Field label="إضافة منتج" className="mt-4"><ProductPicker kinds={SELLABLE} onPick={add} priceField="retail_price" maxHeight="max-h-40" /></Field>
      <div className="mt-3 space-y-2">
        {!lines.length && <div className="rounded-lg border border-cream-300 p-6 text-center text-sm text-stone-400">لم تُضف منتجات</div>}
        {lines.map((l, i) => {
          const f = factor(l)
          const avail = stock ? (stock[l.product_id] ?? 0) + (l.reserved ?? 0) : null
          const short = avail != null && l.qty * f > avail + 0.0005
          return (
            <div key={`${l.product_id}|${l.product_unit_id}|${l.order_item_id ?? ''}`} className={`rounded-lg border p-3 ${short ? 'border-red-300 bg-red-50/40' : 'border-cream-300'}`}>
              <div className="flex items-start gap-2">
                <div className="min-w-0 flex-1">
                  <b className="text-sm">{l.name}</b>{l.tax_rate > 0 && <span className="text-[11px] text-brand-300"> {incl ? 'شامل' : '+'}{l.tax_rate}%</span>}
                  {avail != null && avail >= UNLIMITED ? <div className="text-xs text-stone-500">خدمة</div> : avail != null && <div className={`text-xs ${short ? 'font-semibold text-red-700' : 'text-stone-500'}`}>المتاح: {baseQty(avail, l.product_unit_id ? byId[l.product_unit_id]?.name : l.base_unit, f)}</div>}
                </div>
                <b className="whitespace-nowrap text-sm text-brand-700">{fmtMoney(l.qty * l.unit_price - l.discount)}</b>
                <button type="button" aria-label={`حذف ${l.name}`} className="p-1 text-red-600" onClick={() => setLines((cur) => cur.filter((_, k) => k !== i))}><Trash2 className="h-4 w-4" /></button>
              </div>
              <div className="mt-2 grid grid-cols-2 gap-2 sm:grid-cols-4">
                <Field label="الوحدة">{l.order_item_id ? <div className="py-2 text-sm">{l.product_unit_id ? byId[l.product_unit_id]?.name : l.base_unit}</div> : <UnitSelect className="w-full" units={byProduct[l.product_id]} baseName={l.base_unit} value={l.product_unit_id} onChange={(id) => setUnit(i, id)} />}</Field>
                <Field label="الكمية"><Input type="number" min={0} step="any" value={l.qty || ''} onChange={(e) => upd(i, { qty: Number(e.target.value) })} /></Field>
                <Field label={l.auto ? 'السعر' : 'السعر (معدّل)'}><Input type="number" min={0} step="any" value={l.unit_price} onChange={(e) => upd(i, { unit_price: Number(e.target.value), auto: false })} /></Field>
                <Field label="الخصم"><Input type="number" min={0} step="any" value={l.discount || ''} onChange={(e) => upd(i, { discount: Number(e.target.value) })} /></Field>
              </div>
            </div>
          )
        })}
      </div>
    </>
  )
}
