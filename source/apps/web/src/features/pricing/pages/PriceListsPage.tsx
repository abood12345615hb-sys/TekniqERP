import { useState } from 'react'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { Pencil, Plus, Trash2 } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { usePermission } from '@/hooks/usePermission'
import { useProductUnits } from '@/hooks/useUnits'
import { useDeleteRecord, useRun } from '@/hooks/useRun'
import { fmtMoney, fmtNum } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { ProductPicker, SELLABLE, type PickedProduct } from '@/components/shared/ProductPicker'
import { UnitSelect } from '@/components/shared/UnitSelect'
import { DataTable, type Column } from '@/components/data/DataTable'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Badge } from '@/components/ui/Badge'
import { Field, Input, Select } from '@/components/ui/Field'

const blank = { id: '', name: '', base: 'wholesale', adjust_percent: '0', note: '', is_active: true }

/** قوائم أسعار: نسبة عامة على سعر الجملة أو التجزئة، مع أسعار محددة لمنتجات بحسب الوحدة والكمية */
export default function PriceListsPage() {
  const qc = useQueryClient()
  const run = useRun()
  const del = useDeleteRecord()
  const { can } = usePermission()
  const { byProduct, byId } = useProductUnits()
  const [f, setF] = useState<typeof blank | null>(null)
  const [list, setList] = useState<any | null>(null)
  const [pick, setPick] = useState<{ p: PickedProduct; unit: string | null; min_qty: string; price: string } | null>(null)
  const [busy, setBusy] = useState(false)

  const { data, isLoading } = useQuery({
    queryKey: ['price-lists'],
    queryFn: async () => {
      const { data, error } = await supabase.from('price_lists').select('*, customers(count), items:price_list_items(count)').order('name')
      if (error) throw error
      return data ?? []
    },
  })
  const { data: items } = useQuery({
    queryKey: ['price-list-items', list?.id], enabled: !!list,
    queryFn: async () => {
      const { data, error } = await supabase.from('price_list_items').select('*, product:products(name,retail_price,unit:units(name))').eq('price_list_id', list.id).order('min_qty').limit(1000)
      if (error) throw error
      return (data ?? []).sort((a: any, b: any) => (a.product?.name ?? '').localeCompare(b.product?.name ?? '', 'ar') || Number(a.min_qty) - Number(b.min_qty))
    },
  })

  const save = async () => {
    if (!f!.name.trim()) return toast.error('اكتب اسم القائمة')
    const row = { name: f!.name.trim(), base: f!.base, adjust_percent: Number(f!.adjust_percent) || 0, note: f!.note || null, is_active: f!.is_active }
    setBusy(true)
    const { error } = f!.id ? await supabase.from('price_lists').update(row).eq('id', f!.id) : await supabase.from('price_lists').insert(row)
    setBusy(false)
    if (error) return toast.error(errMsg(error))
    toast.success('تم الحفظ'); setF(null); qc.invalidateQueries({ queryKey: ['price-lists'] })
  }
  const addItem = async () => {
    if (!pick || pick.price === '' || !(Number(pick.min_qty) > 0)) return toast.error('أدخل الكمية والسعر')
    const ok = await run(supabase.from('price_list_items').upsert({ price_list_id: list.id, product_id: pick.p.id, product_unit_id: pick.unit, min_qty: Number(pick.min_qty), price: Number(pick.price) },
      { onConflict: 'price_list_id,product_id,product_unit_id,min_qty' }), { success: 'تم حفظ السعر', keys: ['price-list-items', 'price-lists'] })
    if (ok) setPick(null)
  }

  const cols: Column<any>[] = [
    { key: 'name', header: 'القائمة', render: (r) => <b>{r.name}</b> },
    { key: 'base', header: 'الأساس', render: (r) => (r.base === 'wholesale' ? 'سعر الجملة' : 'سعر التجزئة') },
    { key: 'adjust_percent', header: 'النسبة', render: (r) => { const n = Number(r.adjust_percent); return n === 0 ? 'بلا تغيير' : n > 0 ? `زيادة ${n}%` : `خصم ${-n}%` } },
    { key: 'items', header: 'أسعار محددة', render: (r) => fmtNum(r.items?.[0]?.count ?? 0) },
    { key: 'customers', header: 'العملاء', render: (r) => fmtNum(r.customers?.[0]?.count ?? 0) },
    { key: 'is_active', header: 'الحالة', render: (r) => <Badge tone={r.is_active ? 'green' : 'gray'}>{r.is_active ? 'نشطة' : 'موقوفة'}</Badge> },
    ...(can('price_lists', 'update') ? [{ key: '_e', header: '', render: (r: any) => <Button size="sm" variant="ghost" aria-label="تعديل القائمة" onClick={(e) => { e.stopPropagation(); setF({ id: r.id, name: r.name, base: r.base, adjust_percent: String(Number(r.adjust_percent)), note: r.note ?? '', is_active: r.is_active }) }}><Pencil className="h-4 w-4" /></Button> }] : []),
  ]
  const unitName = (r: any) => (r.product_unit_id ? byId[r.product_unit_id]?.name ?? '—' : r.product?.unit?.name ?? 'حبة')

  return (
    <>
      <PageHeader title="قوائم الأسعار" subtitle="أنشئ قائمة، حدّد نسبتها أو أسعارها، ثم اربطها بالعميل من شاشة العملاء"
        actions={can('price_lists', 'create') && <Button onClick={() => setF(blank)}><Plus className="h-4 w-4" /> قائمة جديدة</Button>} />
      <DataTable columns={cols} rows={data} loading={isLoading} onRowClick={(r) => { setList(r); setPick(null) }} empty="لا توجد قوائم. عملاء الجملة يأخذون سعر الجملة مباشرة" />

      <Modal open={!!f} onClose={() => setF(null)} title={f?.id ? 'تعديل القائمة' : 'قائمة أسعار جديدة'}
        footer={<><Button variant="secondary" onClick={() => setF(null)}>إلغاء</Button><Button loading={busy} onClick={save}>حفظ</Button></>}>
        {f && <div className="grid gap-4 sm:grid-cols-2">
          <Field label="اسم القائمة *" className="sm:col-span-2"><Input value={f.name} placeholder="مطاعم، بقالات، موزعون..." onChange={(e) => setF({ ...f, name: e.target.value })} /></Field>
          <Field label="تُحسب من"><Select value={f.base} onChange={(e) => setF({ ...f, base: e.target.value })}><option value="wholesale">سعر الجملة</option><option value="retail">سعر التجزئة</option></Select></Field>
          <Field label="النسبة %" hint="سالب = خصم، موجب = زيادة"><Input type="number" step="any" dir="ltr" value={f.adjust_percent} onChange={(e) => setF({ ...f, adjust_percent: e.target.value })} /></Field>
          <Field label="ملاحظات" className="sm:col-span-2"><Input value={f.note} onChange={(e) => setF({ ...f, note: e.target.value })} /></Field>
          <label className="flex items-center gap-2 text-sm"><input type="checkbox" className="h-5 w-5 accent-brand-700" checked={f.is_active} onChange={(e) => setF({ ...f, is_active: e.target.checked })} /> القائمة نشطة</label>
        </div>}
      </Modal>

      <Modal open={!!list} onClose={() => setList(null)} size="lg" title={`أسعار قائمة: ${list?.name ?? ''}`} footer={<Button variant="secondary" onClick={() => setList(null)}>إغلاق</Button>}>
        <p className="mb-3 text-xs text-stone-500">المنتج الذي لا سعر محدد له هنا يأخذ نسبة القائمة. لسعر الكمية أضف المنتج أكثر من مرة بحد كمية مختلف.</p>
        {can('price_lists', 'create') && (pick ? (
          <div className="mb-4 rounded-xl border border-gold-300 bg-gold-50 p-3">
            <div className="mb-2 flex items-center justify-between text-sm"><b>{pick.p.name}</b><span className="text-xs text-stone-500">تجزئة {fmtMoney(pick.p.retail_price)}</span></div>
            <div className="grid grid-cols-3 gap-2">
              <Field label="الوحدة"><UnitSelect className="w-full" units={byProduct[pick.p.id]} baseName={pick.p.unit_name} value={pick.unit} onChange={(unit) => setPick({ ...pick, unit })} /></Field>
              <Field label="من كمية"><Input type="number" min={0} step="any" value={pick.min_qty} onChange={(e) => setPick({ ...pick, min_qty: e.target.value })} /></Field>
              <Field label="السعر"><Input autoFocus type="number" min={0} step="any" value={pick.price} onChange={(e) => setPick({ ...pick, price: e.target.value })} /></Field>
            </div>
            <div className="mt-3 flex justify-end gap-2"><Button size="sm" variant="secondary" onClick={() => setPick(null)}>إلغاء</Button><Button size="sm" onClick={addItem}>حفظ السعر</Button></div>
          </div>
        ) : <Field label="أضف سعراً لمنتج" className="mb-4"><ProductPicker kinds={SELLABLE} priceField="retail_price" maxHeight="max-h-36" onPick={(p, unit) => setPick({ p, unit: unit ?? null, min_qty: '1', price: '' })} /></Field>)}
        <DataTable rows={items} empty="لا أسعار محددة بعد" columns={[
          { key: 'p', header: 'المنتج', render: (r: any) => r.product?.name }, { key: 'u', header: 'الوحدة', render: unitName },
          { key: 'q', header: 'من كمية', render: (r: any) => fmtNum(r.min_qty) }, { key: 'pr', header: 'السعر', render: (r: any) => <b>{fmtMoney(r.price)}</b> },
          ...(can('price_lists', 'delete') ? [{ key: '_d', header: '', render: (r: any) => <Button size="sm" variant="ghost" aria-label="حذف السعر" onClick={() => del('حذف هذا السعر؟', () => supabase.from('price_list_items').delete().eq('id', r.id), { keys: ['price-list-items', 'price-lists'] }).then(() => undefined)}><Trash2 className="h-4 w-4 text-red-600" /></Button> }] : []),
        ] as Column<any>[]} />
      </Modal>
    </>
  )
}
