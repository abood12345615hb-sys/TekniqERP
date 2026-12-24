import { useEffect, useMemo, useRef, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { ArrowRight, Printer, XCircle } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { usePermission } from '@/hooks/usePermission'
import { useCanViewCost } from '@/lib/costs'
import { fmtDate, fmtDateTime, fmtMoney, fmtNum, toISODate } from '@/lib/formatters'
import { PageHeader } from '@/components/shared/PageHeader'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { DataTable, type Column } from '@/components/data/DataTable'
import { Badge } from '@/components/ui/Badge'
import { Button } from '@/components/ui/Button'
import { Field, Input, Select, Textarea } from '@/components/ui/Field'
import { Modal } from '@/components/ui/Modal'
import { DetailSkeleton } from '@/components/ui/Skeleton'
import { need, PROD_STATUS, useRecipe, useRecipeReport } from '../lib'

const REFRESH = ['production', 'production-order', 'stock-status', 'products', 'recipe', 'recipe-report', 'pos-stock', 'consumption', 'batches']

export default function ProductionOrderPage() {
  const { id } = useParams()
  const { data, isLoading } = useQuery({ queryKey: ['production-order', id], enabled: !!id, queryFn: async () => { const { data, error } = await supabase.rpc('fn_production', { p_id: id }); if (error) throw error; return data as any } })
  if (id && (isLoading || !data)) return <DetailSkeleton />
  return data && data.status !== 'draft' ? <Done o={data} /> : <Draft key={id ?? 'new'} o={data} />
}

/** أمر جديد أو مسودة: الكميات تُقترح من المكونات المسجلة ويمكن كتابة ما صُرف فعلاً */
function Draft({ o }: { o?: any }) {
  const nav = useNavigate(); const qc = useQueryClient(); const { can, seesAllBranches } = usePermission(); const canCost = useCanViewCost(); const mine = useAuth((s) => s.profile?.branch_id) ?? ''
  const { data: report, isLoading } = useRecipeReport()
  const list = (report ?? []).filter((r) => r.kind === 'stock' && (r.is_active || r.id === o?.product_id))
  const [branch, setBranch] = useState<string>(o?.branch_id ?? mine); const [product, setProduct] = useState<string>(o?.product_id ?? ''); const [qty, setQty] = useState(o ? String(Number(o.qty)) : '')
  const [actual, setActual] = useState<Record<string, string>>(() => Object.fromEntries((o?.items ?? []).filter((i: any) => i.planned_qty == null || Number(i.planned_qty) !== Number(i.qty)).map((i: any) => [i.product_id, String(Number(i.qty))])))
  const [extra, setExtra] = useState(o?.extra_cost != null && Number(o.extra_cost) ? String(Number(o.extra_cost)) : ''); const [exp, setExp] = useState<string>(o?.expiry_date ?? ''); const [batch, setBatch] = useState<string>(o?.batch_no ?? ''); const [note, setNote] = useState<string>(o?.note ?? '')
  const [busy, setBusy] = useState(''); const ref = useRef(crypto.randomUUID())
  const recipe = useRecipe(product, branch).data
  const { data: track } = useQuery({ queryKey: ['track-expiry', product], enabled: !!product, queryFn: async () => !!(await supabase.from('products').select('track_expiry').eq('id', product).single()).data?.track_expiry })
  const q = Number(qty) > 0 ? Number(qty) : 0; const row = list.find((r) => r.id === product)
  const rows = useMemo(() => (recipe?.items ?? []).map((i) => { const plan = need(i, recipe!.yield_qty, q); const use = actual[i.component_id] !== undefined && actual[i.component_id] !== '' ? Number(actual[i.component_id]) : plan; return { ...i, plan, use, short: q > 0 && use > Number(i.available ?? 0) + 0.0005 } }), [recipe, q, actual])
  const planExtra = recipe && q ? (Number(recipe.extra_cost ?? 0) * q) / Number(recipe.yield_qty) : 0
  const cost = rows.reduce((s, r) => s + r.use * Number(r.cost ?? 0), 0) + (extra !== '' ? Number(extra) : planExtra)
  const shorts = rows.filter((r) => r.short)
  useEffect(() => { if (!o) { setActual({}); setExtra('') } }, [product]) // eslint-disable-line
  const send = async (draft: boolean) => {
    if (!product) return toast.error('اختر المنتج')
    if (!q) return toast.error('أدخل الكمية المنتجة')
    if (!draft && track && !exp) return toast.error('أدخل تاريخ انتهاء المنتج')
    setBusy(draft ? 'draft' : 'run')
    const { data, error } = await supabase.rpc('fn_post_production', { p: { id: o?.id ?? null, client_ref: o ? null : ref.current, draft, branch_id: branch, product_id: product, qty: q, extra_cost: extra === '' ? null : Number(extra), expiry_date: exp || null, batch_no: batch || null, note: note || null, items: rows.map((r) => ({ product_id: r.component_id, qty: r.use })) } })
    setBusy('')
    if (error) return toast.error(errMsg(error))
    toast.success(draft ? 'حُفظت المسودة. المخزون لم يتغير' : `نُفّذ الأمر ${(data as any).order_no}`)
    REFRESH.forEach((k) => void qc.invalidateQueries({ queryKey: [k] })); nav(`/production/${(data as any).id}`, { replace: true })
  }
  const drop = async () => { setBusy('drop'); const { error } = await supabase.rpc('fn_cancel_production', { p_id: o.id }); setBusy(''); if (error) return toast.error(errMsg(error)); toast.success('أُلغيت المسودة'); void qc.invalidateQueries({ queryKey: ['production'] }); nav('/production') }
  return (
    <>
      <PageHeader title={o ? `أمر ${o.order_no}` : 'أمر تصنيع جديد'} subtitle={o ? 'مسودة: المخزون لم يتغير بعد' : undefined} actions={<Link to="/production" className="btn border border-stone-300 bg-surface text-stone-700"><ArrowRight className="h-4 w-4" /> رجوع</Link>} />
      {!isLoading && !list.length ? <div className="card p-10 text-center text-sm leading-7">لا يوجد منتج يُصنع للمخزون وله مكونات.<br />{can('production', 'update') && <Link to="/production/recipes" className="font-bold text-brand-700 underline">أضف مكونات منتج أولاً</Link>}</div> :
        <div className="card space-y-5 p-5">
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {seesAllBranches && <Field label="الفرع / المخزن *"><BranchSelect value={branch} onChange={setBranch} /></Field>}
            <Field label="المنتج *"><Select value={product} onChange={(e) => setProduct(e.target.value)}><option value="">— اختر —</option>{list.map((r) => <option key={r.id} value={r.id}>{r.name}</option>)}</Select></Field>
            <Field label={`الكمية المنتجة${row?.unit ? ` (${row.unit})` : ''} *`}><Input type="number" min={0} step="any" inputMode="decimal" value={qty} onChange={(e) => setQty(e.target.value)} /></Field>
            {track && <><Field label="تاريخ انتهاء المنتج *"><Input type="date" min={toISODate(new Date())} value={exp} onChange={(e) => setExp(e.target.value)} /></Field><Field label="رقم الدفعة" hint="فارغ = رقم الأمر"><Input dir="ltr" value={batch} onChange={(e) => setBatch(e.target.value)} /></Field></>}
            {canCost && product && <Field label="أجور ومصاريف" hint="فارغ = حسب المكونات المسجلة"><Input type="number" min={0} step="any" inputMode="decimal" placeholder={String(Math.round(planExtra * 1000) / 1000)} value={extra} onChange={(e) => setExtra(e.target.value)} /></Field>}
          </div>
          {recipe?.note && <p className="whitespace-pre-wrap rounded-xl bg-cream-100 p-3 text-sm leading-7">{recipe.note}</p>}
          {!!rows.length && <div className="space-y-2"><b className="text-sm">المكونات التي ستُصرف</b>
            {rows.map((r) => <div key={r.component_id} className={`grid grid-cols-[1fr_110px] items-center gap-3 rounded-xl border p-3 text-sm sm:grid-cols-[1fr_130px_130px] ${r.short ? 'border-red-300 bg-red-50/50' : 'border-cream-300'}`}>
              <div className="min-w-0"><b>{r.name}</b><div className={`text-xs ${r.short ? 'font-semibold text-red-700' : 'text-stone-500'}`}>المتاح {fmtNum(r.available)} {r.unit}{r.short && ` · ينقص ${fmtNum(Math.round((r.use - Number(r.available ?? 0)) * 1000) / 1000)}`}</div></div>
              <div className="hidden text-stone-600 sm:block">المقدَّر {fmtNum(r.plan)}</div>
              <Input aria-label={`المصروف فعلاً من ${r.name}`} type="number" min={0} step="any" inputMode="decimal" placeholder={String(r.plan)} value={actual[r.component_id] ?? ''} onChange={(e) => setActual({ ...actual, [r.component_id]: e.target.value })} />
            </div>)}
            <p className="text-xs text-stone-500">اكتب ما صُرف فعلاً إن خالف المقدَّر. الفارغ يُصرف بالمقدَّر.</p></div>}
          <Field label="ملاحظات"><Textarea value={note} onChange={(e) => setNote(e.target.value)} /></Field>
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div className="text-sm">{canCost && q > 0 && !!rows.length && <>التكلفة التقديرية: <b>{fmtMoney(cost)}</b> · للوحدة <b>{fmtMoney(cost / q)}</b></>}{!!shorts.length && <div className="font-semibold text-red-700">لا يمكن التنفيذ: ينقص {shorts.map((s) => s.name).join('، ')}</div>}</div>
            {can('production', 'create') && <div className="flex flex-wrap gap-2">{o && <Button variant="danger" loading={busy === 'drop'} disabled={!!busy} onClick={drop}>إلغاء المسودة</Button>}<Button variant="secondary" loading={busy === 'draft'} disabled={!!busy} onClick={() => send(true)}>حفظ كمسودة</Button><Button loading={busy === 'run'} disabled={!!busy || !!shorts.length} onClick={() => send(false)}>تنفيذ الأمر</Button></div>}
          </div>
        </div>}
    </>
  )
}

function Done({ o }: { o: any }) {
  const qc = useQueryClient(); const { can } = usePermission(); const canCost = useCanViewCost(); const [open, setOpen] = useState(false); const [reason, setReason] = useState(''); const [busy, setBusy] = useState(false)
  const cancel = async () => {
    if (!reason.trim()) return toast.error('اكتب سبب الإلغاء')
    setBusy(true); const { error } = await supabase.rpc('fn_cancel_production', { p_id: o.id, p_reason: reason }); setBusy(false)
    if (error) return toast.error(errMsg(error))
    toast.success('أُلغي الأمر وعادت المكونات إلى المخزون'); setOpen(false); REFRESH.forEach((k) => void qc.invalidateQueries({ queryKey: [k] }))
  }
  const cols: Column<any>[] = [
    { key: 'name', header: 'المكوّن', render: (i) => <b>{i.name}</b> },
    { key: 'planned_qty', header: 'المقدَّر', render: (i) => (i.planned_qty == null ? '—' : fmtNum(i.planned_qty)) },
    { key: 'qty', header: 'المصروف', render: (i) => <span className={i.planned_qty != null && Number(i.qty) > Number(i.planned_qty) ? 'font-bold text-amber-700' : ''}>{fmtNum(i.qty)} {i.unit}</span> },
    ...(canCost ? [{ key: 'c', header: 'التكلفة', render: (i: any) => fmtMoney(Number(i.qty) * Number(i.unit_cost)) }] : []),
  ]
  const info: [string, any][] = [['الحالة', <Badge key="b" tone={PROD_STATUS[o.status][1]}>{PROD_STATUS[o.status][0]}</Badge>], ['المنتج', o.product], ['الكمية', `${fmtNum(o.qty)} ${o.unit ?? ''}`], ['الفرع', o.branch], ['نفّذه', o.by ?? '—'],
    ...(o.expiry_date ? [['ينتهي في', fmtDate(o.expiry_date)] as [string, any]] : []), ...(canCost && o.status === 'done' ? [['المكونات', fmtMoney(o.components_cost)], ['أجور ومصاريف', fmtMoney(o.extra_cost)], ['تكلفة الوحدة', <b key="u">{fmtMoney(o.unit_cost)}</b>]] as [string, any][] : [])]
  return (
    <>
      <PageHeader title={`أمر ${o.order_no}`} subtitle={fmtDateTime(o.done_at ?? o.created_at)} actions={<><Link to="/production" className="btn border border-stone-300 bg-surface text-stone-700"><ArrowRight className="h-4 w-4" /> رجوع</Link><Button variant="secondary" onClick={() => window.print()}><Printer className="h-4 w-4" /> طباعة</Button>{o.status === 'done' && can('production', 'cancel') && <Button variant="danger" onClick={() => setOpen(true)}><XCircle className="h-4 w-4" /> إلغاء الأمر</Button>}</>} />
      {o.cancel_reason && <div className="mb-4 rounded-xl border border-red-200 bg-red-50 p-3 text-sm text-red-800">سبب الإلغاء: {o.cancel_reason}</div>}
      <div className="mb-4 grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-5">{info.map(([l, v]) => <div key={l} className="card p-3"><div className="text-xs text-stone-500">{l}</div><div className="mt-1 text-sm font-semibold">{v}</div></div>)}</div>
      <DataTable columns={cols} rows={o.items} rowKey={(i) => i.product_id} />
      {o.note && <p className="card mt-4 whitespace-pre-wrap p-4 text-sm leading-7">{o.note}</p>}
      <Modal open={open} onClose={() => setOpen(false)} title={`إلغاء ${o.order_no}؟`} size="sm" footer={<><Button variant="secondary" onClick={() => setOpen(false)}>رجوع</Button><Button variant="danger" loading={busy} onClick={cancel}>إلغاء الأمر</Button></>}>
        <p className="mb-3 text-sm leading-7">يخرج {fmtNum(o.qty)} {o.unit} من المخزون وتعود المكونات، ويُعكس القيد. لا يُقبل الإلغاء إن بيع أو حُوّل شيء منها.</p>
        <Field label="السبب *"><Textarea value={reason} onChange={(e) => setReason(e.target.value)} /></Field>
      </Modal>
    </>
  )
}
