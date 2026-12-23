import { useEffect, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { FEATURES, useFeatures, useExtraBarcodes } from '@/hooks/useFeatures'

const LIST = [['cartons', 'باركودات كراتين إضافية (بسعر الحبة × العدد)'], ['multi_barcode', 'أكثر من باركود للمنتج'], ['scale', 'باركود الميزان (خضار ولحوم)'], ['offline', 'البيع دون إنترنت']] as const
const input = 'w-full rounded-xl border border-cream-200 bg-transparent p-2.5 text-sm'

export function FeaturesTab() {
  const qc = useQueryClient()
  const current = useFeatures()
  const rows = useExtraBarcodes()
  const [v, setV] = useState(FEATURES)
  const [f, setF] = useState({ product: '', barcode: '', qty: '1' })
  useEffect(() => { setV(current) }, [JSON.stringify(current)]) // eslint-disable-line

  const save = async () => {
    const q = await supabase.from('settings').select('id').eq('key', 'features').is('branch_id', null).maybeSingle()
    if (q.error) return toast.error(errMsg(q.error))
    const { error } = q.data
      ? await supabase.from('settings').update({ value: v }).eq('id', q.data.id)
      : await supabase.from('settings').insert({ key: 'features', value: v })
    if (error) return toast.error(errMsg(error))
    toast.success('تم الحفظ'); qc.invalidateQueries({ queryKey: ['setting', 'features'] })
  }
  const refresh = () => qc.invalidateQueries({ queryKey: ['product-barcodes'] })
  const add = async () => {
    const code = f.product.trim(), barcode = f.barcode.trim(), qty = Number(f.qty)
    if (!code || !barcode || !(qty > 0)) return toast.error('أكمل الحقول')
    let id: string | undefined
    for (const col of ['barcode', 'sku']) {
      const { data } = await supabase.from('products').select('id').eq(col, code).maybeSingle()
      if (data) { id = data.id; break }
    }
    if (!id) return toast.error('المنتج غير موجود')
    const { error } = await supabase.from('product_barcodes').insert({ barcode, product_id: id, qty })
    if (error) return toast.error(errMsg(error))
    setF({ product: '', barcode: '', qty: '1' }); refresh()
  }
  const remove = async (barcode: string) => {
    const { error } = await supabase.from('product_barcodes').delete().eq('barcode', barcode)
    if (error) return toast.error(errMsg(error))
    refresh()
  }

  return (
    <div className="space-y-5">
      <div className="card space-y-3 p-5">
        <b>ميزات نقطة البيع</b>
        {LIST.map(([k, l]) => (
          <label key={k} className="flex items-center gap-3 text-sm"><input type="checkbox" className="h-5 w-5" checked={v[k]} onChange={(e) => setV({ ...v, [k]: e.target.checked })} />{l}</label>
        ))}
        {v.scale && <label className="block text-sm">بادئة باركود الميزان (رقمان)<input className={input} value={v.scale_prefix} maxLength={2} onChange={(e) => setV({ ...v, scale_prefix: e.target.value })} /></label>}
        <button className="btn bg-brand-700 text-cream-50" onClick={save}>حفظ</button>
      </div>
      {(v.cartons || v.multi_barcode) && (
        <div className="card space-y-3 p-5 text-sm">
          <b>باركودات إضافية وكراتين</b>
          <input className={input} placeholder="باركود أو رمز المنتج الأصلي" value={f.product} onChange={(e) => setF({ ...f, product: e.target.value })} />
          <input className={input} placeholder="الباركود الجديد" value={f.barcode} onChange={(e) => setF({ ...f, barcode: e.target.value })} />
          <label className="block">عدد الحبات (1 = حبة، وأكثر = كرتون)<input className={input} type="number" min="0" value={f.qty} onChange={(e) => setF({ ...f, qty: e.target.value })} /></label>
          <button className="btn bg-brand-700 text-cream-50" onClick={add}>إضافة</button>
          {rows.map((r) => (
            <div key={r.barcode} className="flex justify-between gap-2 border-t border-cream-200 pt-2">
              <span>{r.product?.name} — {r.barcode} × {Number(r.qty)}</span><button onClick={() => remove(r.barcode)}>حذف</button>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
