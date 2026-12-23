import { useEffect, useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useMainWarehouse, useSuppliers } from '@/hooks/useLookups'
import { usePermission } from '@/hooks/usePermission'
import { useCanViewCost } from '@/lib/costs'
import { useRun } from '@/hooks/useRun'
import { fmtMoney, fmtNum } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { Button } from '@/components/ui/Button'
import { Field, Input, Select } from '@/components/ui/Field'
import { TableSkeleton } from '@/components/ui/Skeleton'

interface Row { on: boolean; qty: string; supplier: string }

/** النواقص: ما نزل عن حدّه الأدنى، مجمّعاً حسب المورد، ليصبح أمر شراء لكل مورد */
export default function ReorderPage() {
  const nav = useNavigate()
  const run = useRun()
  const { seesAllBranches } = usePermission()
  const canCost = useCanViewCost()
  const { data: main } = useMainWarehouse()
  const { data: suppliers } = useSuppliers()
  const [branch, setBranch] = useState('')
  const [rows, setRows] = useState<Record<string, Row>>({})
  const { data, isLoading } = useQuery({
    queryKey: ['reorder', branch],
    queryFn: async () => { const { data, error } = await supabase.rpc('fn_reorder_suggestions', { p_branch: branch || null }); if (error) throw error; return (data ?? []) as any[] },
  })
  useEffect(() => { if (data) setRows(Object.fromEntries(data.map((r) => [r.product_id, { on: !!r.supplier_id && Number(r.suggest_units) > 0, qty: String(Number(r.suggest_units)), supplier: r.supplier_id ?? '' }]))) }, [data])
  const upd = (id: string, patch: Partial<Row>) => setRows((s) => ({ ...s, [id]: { ...s[id], ...patch } }))
  const picked = useMemo(() => (data ?? []).filter((r) => rows[r.product_id]?.on), [data, rows])
  const groups = useMemo(() => {
    const m = new Map<string, any[]>()
    ;(data ?? []).forEach((r) => { const k = r.supplier_name ?? ''; m.set(k, [...(m.get(k) ?? []), r]) })
    return [...m.entries()]
  }, [data])
  const total = picked.reduce((s, r) => s + Number(rows[r.product_id].qty || 0) * Number(r.unit_cost ?? 0), 0)
  const nSup = new Set(picked.map((r) => rows[r.product_id].supplier)).size

  const create = async () => {
    if (!picked.length) return toast.error('اختر منتجاً واحداً على الأقل')
    if (picked.some((r) => !rows[r.product_id].supplier)) return toast.error('حدّد مورد كل منتج مختار')
    if (picked.some((r) => !(Number(rows[r.product_id].qty) > 0))) return toast.error('الكميات يجب أن تكون أكبر من صفر')
    const target = branch || main?.id
    if (!target) return toast.error('حدّد الموقع المستلم')
    await run(supabase.rpc('fn_create_reorder_pos', { p_branch: target, p_items: picked.map((r) => ({ supplier_id: rows[r.product_id].supplier, product_id: r.product_id, product_unit_id: r.product_unit_id, qty: Number(rows[r.product_id].qty), unit_cost: r.unit_cost })) }),
      { success: (r) => (r.length === 1 ? `أُنشئ أمر الشراء ${r[0].po_no}` : `أُنشئت ${r.length} أوامر شراء كمسودات`), keys: ['reorder', 'purchase_orders'], done: () => nav('/purchase-orders') })
  }

  return (
    <>
      <PageHeader title="النواقص" subtitle="كل منتج وصل متاحه وما طُلب له إلى حدّه الأدنى أو أقل. الأوامر تُنشأ مسودات للمراجعة والاعتماد"
        actions={seesAllBranches && <BranchSelect includeAll value={branch} onChange={setBranch} className="w-44" />} />
      {isLoading ? <TableSkeleton cols={5} /> : !data?.length ? (
        <div className="card p-10 text-center"><b className="text-brand-800">لا نواقص الآن</b><p className="mt-1 text-sm text-stone-500">يظهر هنا المنتج الذي له «حد أدنى للمخزون» ووصل إليه.</p></div>
      ) : (
        <div className="space-y-4 pb-24">
          {groups.map(([name, list]) => (
            <section key={name} className="card p-4">
              <h3 className="mb-2 font-bold text-brand-800">{name || 'بلا مورد معروف'}</h3>
              <div className="divide-y divide-cream-200">
                {list.map((r) => { const s = rows[r.product_id]; if (!s) return null
                  return (
                    <div key={r.product_id} className="flex flex-wrap items-end gap-3 py-3">
                      <label className="flex min-w-[180px] flex-1 items-start gap-2 text-sm"><input type="checkbox" className="mt-0.5 h-5 w-5 accent-brand-700" checked={s.on} onChange={(e) => upd(r.product_id, { on: e.target.checked })} />
                        <span><b>{r.product_name}</b><span className="block text-xs text-stone-500">المتاح {fmtNum(Number(r.on_hand) - Number(r.reserved))} · الحد {fmtNum(r.min_stock)}{Number(r.on_order) > 0 && ` · مطلوب ${fmtNum(r.on_order)}`} · بيع 30 يوماً {fmtNum(r.sold_30)}</span></span></label>
                      {!r.supplier_id && <Field label="المورد" className="w-40"><Select value={s.supplier} onChange={(e) => upd(r.product_id, { supplier: e.target.value, on: !!e.target.value })}><option value="">— اختر —</option>{suppliers?.map((x: any) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select></Field>}
                      <Field label={`الكمية (${r.unit_name ?? 'حبة'}${Number(r.unit_factor) !== 1 ? ` = ${fmtNum(r.unit_factor)}` : ''})`} className="w-36"><Input type="number" min={0} step="any" value={s.qty} onChange={(e) => upd(r.product_id, { qty: e.target.value })} /></Field>
                      {canCost && <div className="w-24 pb-2 text-end text-sm font-semibold">{fmtMoney(Number(s.qty || 0) * Number(r.unit_cost ?? 0), false)}</div>}
                    </div>)
                })}
              </div>
            </section>
          ))}
          <div className="sticky bottom-3 flex items-center justify-between gap-3 rounded-2xl border border-cream-300 bg-surface p-3 shadow-lg">
            <div className="text-sm"><b>{picked.length}</b> منتج{nSup > 0 && ` · ${nSup} ${nSup === 1 ? 'مورد' : 'موردين'}`}{canCost && total > 0 && <span className="block text-xs text-stone-500">تقديري {fmtMoney(total)}</span>}</div>
            <Button disabled={!picked.length} onClick={create}>إنشاء أوامر الشراء</Button>
          </div>
        </div>
      )}
    </>
  )
}
