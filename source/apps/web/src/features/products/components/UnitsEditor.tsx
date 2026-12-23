import { Plus, Trash2 } from 'lucide-react'
import { Button } from '@/components/ui/Button'
import { Field, Input } from '@/components/ui/Field'

export interface UnitRow {
  id?: string; name: string; factor: string; barcode: string; retail_price: string; wholesale_price: string
  is_purchase_default: boolean; is_wholesale_default: boolean
}
export const unitsToPayload = (rows: UnitRow[]) => rows.map((u) => ({ ...u, id: u.id ?? null, name: u.name.trim(), barcode: u.barcode.trim() }))

/** وحدات أكبر من الأساسية: كرتون، شدة، كيس... لكل منها باركود وسعر */
export function UnitsEditor({ units, onChange, baseUnit, showWholesale, className }: {
  units: UnitRow[]; onChange: (u: UnitRow[]) => void; baseUnit: string; showWholesale: boolean; className?: string
}) {
  const upd = (i: number, patch: Partial<UnitRow>) => onChange(units.map((u, k) => (k === i ? { ...u, ...patch }
    // وحدة افتراضية واحدة لكل غرض
    : { ...u, ...(patch.is_purchase_default ? { is_purchase_default: false } : {}), ...(patch.is_wholesale_default ? { is_wholesale_default: false } : {}) })))
  const add = () => onChange([...units, { name: units.length ? '' : 'كرتون', factor: '', barcode: '', retail_price: '', wholesale_price: '', is_purchase_default: !units.length, is_wholesale_default: !units.length }])
  return (
    <div className={`rounded-xl border border-cream-300 p-3 ${className ?? ''}`}>
      <div className="mb-2 flex items-center justify-between gap-2">
        <div><div className="text-sm font-bold text-brand-800">وحدات أخرى</div><div className="text-xs text-stone-500">كرتون أو شدة أو كيس، بباركود وسعر مستقلين</div></div>
        <Button size="sm" variant="secondary" onClick={add}><Plus className="h-4 w-4" /> وحدة</Button>
      </div>
      {!units.length && <div className="rounded-lg bg-cream-100 p-3 text-center text-xs text-stone-500">يُباع ويُشترى بـ«{baseUnit}» فقط</div>}
      <div className="space-y-3">
        {units.map((u, i) => (
          <div key={u.id ?? i} className="rounded-lg bg-cream-50 p-3">
            <div className="grid grid-cols-2 gap-3 sm:grid-cols-3">
              <Field label="اسم الوحدة *"><Input value={u.name} placeholder="كرتون" onChange={(e) => upd(i, { name: e.target.value })} /></Field>
              <Field label={`كم «${baseUnit}» فيها؟ *`}><Input type="number" min={0} step="any" value={u.factor} onChange={(e) => upd(i, { factor: e.target.value })} /></Field>
              <Field label="الباركود" className="col-span-2 sm:col-span-1"><Input dir="ltr" value={u.barcode} onKeyDown={(e) => { if (e.key === 'Enter') e.preventDefault() }} onChange={(e) => upd(i, { barcode: e.target.value })} /></Field>
              <Field label="سعر التجزئة" hint="فارغ = سعر الوحدة الأساسية × العدد"><Input type="number" min={0} step="any" value={u.retail_price} onChange={(e) => upd(i, { retail_price: e.target.value })} /></Field>
              {showWholesale && <Field label="سعر الجملة" hint="فارغ = سعر الجملة × العدد"><Input type="number" min={0} step="any" value={u.wholesale_price} onChange={(e) => upd(i, { wholesale_price: e.target.value })} /></Field>}
            </div>
            <div className="mt-2 flex flex-wrap items-center gap-x-4 gap-y-2 text-xs">
              <label className="flex items-center gap-1.5"><input type="checkbox" className="h-4 w-4 accent-brand-700" checked={u.is_purchase_default} onChange={(e) => upd(i, { is_purchase_default: e.target.checked })} /> وحدة الشراء المعتادة</label>
              <label className="flex items-center gap-1.5"><input type="checkbox" className="h-4 w-4 accent-brand-700" checked={u.is_wholesale_default} onChange={(e) => upd(i, { is_wholesale_default: e.target.checked })} /> وحدة الجملة المعتادة</label>
              <button type="button" aria-label="حذف الوحدة" className="ms-auto p-1 text-red-600" onClick={() => onChange(units.filter((_, k) => k !== i))}><Trash2 className="h-4 w-4" /></button>
            </div>
          </div>
        ))}
      </div>
    </div>
  )
}
