import { useEffect, useMemo, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { ArrowRight, Trash2 } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { usePermission } from '@/hooks/usePermission'
import { useProductUnits } from '@/hooks/useUnits'
import { useTaxInclusive } from '@/hooks/useTaxMode'
import { useCanViewCost } from '@/lib/costs'
import { fmtMoney, fmtNum } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { ProductPicker, type PickedProduct } from '@/components/shared/ProductPicker'
import { UnitSelect } from '@/components/shared/UnitSelect'
import { Button } from '@/components/ui/Button'
import { Field, Input, Textarea } from '@/components/ui/Field'
import { DetailSkeleton } from '@/components/ui/Skeleton'
import { askConfirm } from '@/store/confirm.store'
import { KIND_LABEL, netPrice, useRecipe, type ProductKind } from '../lib'

interface Line { id: string; name: string; unit: string | null; unitId: string | null; qty: string; waste: string; cost: number | null; saved: number | null }

/** مكونات منتج واحد: كمياتها وفاقدها، والتكلفة والهامش يُحسبان أثناء الكتابة */
export default function RecipeFormPage() {
  const { id } = useParams(); const nav = useNavigate(); const qc = useQueryClient(); const { can } = usePermission(); const canCost = useCanViewCost(); const edit = can('production', 'update')
  const { byProduct, byId } = useProductUnits(); const incl = useTaxInclusive()
  const { data: p, isLoading } = useQuery({ queryKey: ['recipe-product', id], queryFn: async () => { const { data, error } = await supabase.from('products').select('id,name,kind,retail_price,unit:units(name),tax:tax_rates(rate)').eq('id', id!).single(); if (error) throw error; return data as any } })
  const recipe = useRecipe(id)
  const [lines, setLines] = useState<Line[]>([]); const [yieldQty, setYield] = useState('1'); const [extra, setExtra] = useState(''); const [note, setNote] = useState(''); const [busy, setBusy] = useState(false)
  useEffect(() => { const r = recipe.data; if (!r) return
    setLines(r.items.map((i) => ({ id: i.component_id, name: i.name, unit: i.unit, unitId: i.product_unit_id, qty: String(Number(i.unit_qty)), waste: Number(i.waste_pct) ? String(Number(i.waste_pct)) : '', cost: i.cost == null ? null : Number(i.cost), saved: i.cost_at_save == null ? null : Number(i.cost_at_save) })))
    setYield(String(Number(r.yield_qty))); setExtra(Number(r.extra_cost) ? String(Number(r.extra_cost)) : ''); setNote(r.note ?? '') }, [recipe.data])
  const kit = p?.kind === 'kit'; const unit = p?.unit?.name ?? 'وحدة'
  const base = (l: Line) => Number(l.qty || 0) * (l.unitId ? byId[l.unitId]?.factor ?? 1 : 1)
  const lineCost = (l: Line) => base(l) * (1 + Number(l.waste || 0) / 100) * Number(l.cost ?? 0)
  const total = useMemo(() => lines.reduce((s, l) => s + lineCost(l), 0) + (kit ? 0 : Number(extra || 0)), [lines, extra, kit]) // eslint-disable-line
  const y = Number(yieldQty) > 0 ? Number(yieldQty) : 1; const unitCost = total / y
  const net = p ? netPrice({ price: p.retail_price, tax_rate: p.tax?.rate, tax_included: incl }) : 0
  const upd = (k: number, patch: Partial<Line>) => setLines((c) => c.map((l, i) => (i === k ? { ...l, ...patch } : l)))
  const add = (x: PickedProduct, unitId?: string) => {
    if (x.id === id) return toast.error('المنتج لا يدخل في نفسه')
    if (lines.some((l) => l.id === x.id)) return toast.info('المكوّن مضاف مسبقاً')
    setLines((c) => [...c, { id: x.id, name: x.name, unit: x.unit_name ?? null, unitId: unitId ?? null, qty: '', waste: '', cost: canCost ? Number(x.cost_price) : null, saved: null }])
  }
  const send = async (items: Line[]) => {
    setBusy(true)
    const { error } = await supabase.rpc('fn_save_recipe', { p_product: id, p: { yield_qty: y, extra_cost: kit ? 0 : Number(extra || 0), note, items: items.map((l) => ({ component_id: l.id, product_unit_id: l.unitId, qty: Number(l.qty), waste_pct: Number(l.waste || 0) })) } })
    setBusy(false)
    if (error) return toast.error(errMsg(error))
    toast.success(items.length ? 'حُفظت المكونات' : 'حُذفت المكونات')
    ;['recipe', 'recipe-report', 'products', 'pos-stock', 'product-picker'].forEach((k) => void qc.invalidateQueries({ queryKey: [k] })); nav('/production/recipes')
  }
  const save = () => {
    if (!lines.length) return toast.error('أضف مكوّناً واحداً على الأقل')
    if (!(Number(yieldQty) > 0)) return toast.error('أدخل الكمية التي تنتجها هذه المكونات')
    const bad = lines.find((l) => !(Number(l.qty) > 0)); if (bad) return toast.error(`أدخل كمية ${bad.name}`)
    void send(lines)
  }
  const remove = async () => { if (await askConfirm({ title: `حذف مكونات «${p.name}»؟`, description: kit ? 'لن يُباع المنتج حتى تضيف له مكونات من جديد. الفواتير السابقة لا تتأثر.' : 'لا تُنشأ له أوامر تصنيع حتى تضيف مكونات من جديد. الأوامر السابقة لا تتأثر.', confirmLabel: 'حذف المكونات', tone: 'danger' })) void send([]) }
  if (isLoading || recipe.isLoading || !p) return <DetailSkeleton />
  if (p.kind === 'service') return <div className="card p-10 text-center text-sm">«{p.name}» خدمة، والخدمة بلا مكونات. غيّر نوعها من <Link className="font-bold underline" to={`/products/${id}/edit`}>بيانات المنتج</Link>.</div>
  return (
    <>
      <PageHeader title={`مكونات ${p.name}`} subtitle={kit ? KIND_LABEL.kit : 'يُصنع للمخزون بأمر تصنيع'} actions={<Link to="/production/recipes" className="btn border border-stone-300 bg-surface text-stone-700"><ArrowRight className="h-4 w-4" /> رجوع</Link>} />
      <div className="grid items-start gap-5 lg:grid-cols-[1fr_300px]">
        <fieldset disabled={!edit} className="card min-w-0 space-y-5 p-5">
          <div className="grid gap-4 sm:grid-cols-2">
            <Field label={`هذه المكونات تكفي لإنتاج (${unit}) *`} hint="مثال: خلطة تنتج 10 كيلو، أو 1 لمنتج مفرد"><Input type="number" min={0} step="any" inputMode="decimal" value={yieldQty} onChange={(e) => setYield(e.target.value)} /></Field>
            {!kit && canCost && <Field label="أجور ومصاريف الدفعة" hint="عمالة وكهرباء وتغليف. تُضاف إلى تكلفة المنتج"><Input type="number" min={0} step="any" inputMode="decimal" value={extra} onChange={(e) => setExtra(e.target.value)} /></Field>}
          </div>
          <div className="space-y-2">
            {!lines.length && <div className="rounded-xl border border-dashed border-cream-400 p-6 text-center text-sm text-stone-500">لم تُضف مكونات بعد</div>}
            {lines.map((l, k) => { const up = l.saved != null && l.cost != null && l.saved > 0 && l.cost > l.saved * 1.005; return (
              <div key={l.id} className="rounded-xl border border-cream-300 p-3">
                <div className="flex items-start gap-2"><div className="min-w-0 flex-1"><b className="text-sm">{l.name}</b>{canCost && <div className="text-xs text-stone-500">{fmtMoney(l.cost)} لكل {l.unit ?? 'وحدة'}{up && <span className="font-semibold text-amber-700"> · كانت {fmtMoney(l.saved)}</span>}</div>}</div>
                  {canCost && <b className="whitespace-nowrap text-sm text-brand-700">{fmtMoney(lineCost(l))}</b>}
                  {edit && <button type="button" aria-label={`حذف ${l.name}`} className="p-1 text-red-600" onClick={() => setLines((c) => c.filter((_, i) => i !== k))}><Trash2 className="h-4 w-4" /></button>}</div>
                <div className="mt-2 grid grid-cols-3 gap-2">
                  <Field label="الكمية"><Input type="number" min={0} step="any" inputMode="decimal" value={l.qty} onChange={(e) => upd(k, { qty: e.target.value })} /></Field>
                  <Field label="الوحدة"><div className="flex min-h-10 items-center"><UnitSelect className="w-full" units={byProduct[l.id]} baseName={l.unit} value={l.unitId} onChange={(u) => upd(k, { unitId: u })} /></div></Field>
                  <Field label="فاقد ٪"><Input type="number" min={0} max={100} step="any" inputMode="decimal" placeholder="0" value={l.waste} onChange={(e) => upd(k, { waste: e.target.value })} /></Field>
                </div>
              </div>) })}
          </div>
          {edit && <Field label="إضافة مكوّن"><ProductPicker onPick={add} maxHeight="max-h-48" /></Field>}
          <Field label="ملاحظات وطريقة العمل"><Textarea value={note} onChange={(e) => setNote(e.target.value)} /></Field>
          {edit && <div className="flex flex-wrap justify-end gap-2">{!!recipe.data && <Button variant="danger" disabled={busy} onClick={remove}>حذف المكونات</Button>}<Button loading={busy} onClick={save}>حفظ المكونات</Button></div>}
        </fieldset>
        {canCost && <aside className="card space-y-3 p-5 text-sm lg:sticky lg:top-24">
          <b className="block">التكلفة</b>
          <div className="flex justify-between"><span>تكلفة الكمية كلها</span><b>{fmtMoney(total)}</b></div>
          <div className="flex justify-between border-t border-cream-300 pt-3 text-base"><span>تكلفة {unit}</span><b className="text-brand-800">{fmtMoney(unitCost)}</b></div>
          <div className="flex justify-between"><span>سعر البيع قبل الضريبة</span><b>{fmtMoney(net)}</b></div>
          <div className={`flex justify-between ${net - unitCost < 0 ? 'text-red-700' : 'text-emerald-700'}`}><span>الربح في {unit}</span><b>{fmtMoney(net - unitCost)}{net > 0 && ` (${fmtNum(Math.round(((net - unitCost) / net) * 1000) / 10)}%)`}</b></div>
          <p className="text-xs leading-6 text-stone-500">بمتوسط تكلفة المكونات الآن. الفاتورة وأمر التصنيع يسجلان تكلفة الدفعة التي صُرفت فعلاً.</p>
        </aside>}
      </div>
    </>
  )
}
