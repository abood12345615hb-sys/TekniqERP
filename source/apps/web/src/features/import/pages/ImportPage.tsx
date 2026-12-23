import { useMemo, useRef, useState } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { Download, FileSpreadsheet, Upload } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { usePermission } from '@/hooks/usePermission'
import { useAuth } from '@/store/auth.store'
import { PageHeader } from '@/components/shared/PageHeader'
import { BranchSelect } from '@/components/shared/BranchSelect'
import { Button } from '@/components/ui/Button'
import { Field } from '@/components/ui/Field'
import { Tabs } from '@/components/ui/Tabs'

type Kind = 'products' | 'customers'
interface Col { key: string; label: string; type?: 'num' | 'bool' | 'date' | 'ctype'; required?: boolean; hint?: string }
const COLS: Record<Kind, Col[]> = {
  products: [
    { key: 'name', label: 'اسم المنتج', required: true }, { key: 'sku', label: 'الرمز' }, { key: 'barcode', label: 'الباركود' }, { key: 'category', label: 'التصنيف' }, { key: 'unit', label: 'الوحدة الأساسية', hint: 'حبة' },
    { key: 'cost_price', label: 'سعر الشراء', type: 'num' }, { key: 'retail_price', label: 'سعر التجزئة', type: 'num', required: true }, { key: 'wholesale_price', label: 'سعر الجملة', type: 'num' }, { key: 'min_price', label: 'أقل سعر بيع', type: 'num' }, { key: 'tax_rate', label: 'الضريبة %', type: 'num' },
    { key: 'min_stock', label: 'الحد الأدنى', type: 'num' }, { key: 'max_stock', label: 'المستوى المستهدف', type: 'num' }, { key: 'supplier', label: 'المورد' },
    { key: 'unit2_name', label: 'الوحدة الكبرى' }, { key: 'unit2_factor', label: 'العدد في الوحدة الكبرى', type: 'num' }, { key: 'unit2_barcode', label: 'باركود الوحدة الكبرى' }, { key: 'unit2_retail', label: 'تجزئة الوحدة الكبرى', type: 'num' }, { key: 'unit2_wholesale', label: 'جملة الوحدة الكبرى', type: 'num' },
    { key: 'track_expiry', label: 'له تاريخ انتهاء', type: 'bool' }, { key: 'opening_qty', label: 'الرصيد الافتتاحي', type: 'num' }, { key: 'expiry_date', label: 'تاريخ الانتهاء', type: 'date' }, { key: 'batch_no', label: 'رقم الدفعة' },
  ],
  customers: [
    { key: 'name', label: 'اسم العميل', required: true }, { key: 'phone', label: 'الهاتف' }, { key: 'customer_type', label: 'التصنيف', type: 'ctype' }, { key: 'price_list', label: 'قائمة الأسعار' }, { key: 'route', label: 'خط التوزيع' }, { key: 'address', label: 'العنوان' },
    { key: 'tax_number', label: 'الرقم الضريبي' }, { key: 'credit_limit', label: 'حد الائتمان', type: 'num' }, { key: 'payment_terms_days', label: 'مدة السداد بالأيام', type: 'num' }, { key: 'opening_balance', label: 'الرصيد الافتتاحي', type: 'num' },
  ],
}
const SAMPLE: Record<Kind, (string | number)[]> = {
  products: ['أرز بسمتي 1 كجم', '', '6281000000011', 'أرز وحبوب', 'حبة', 0.8, 1.05, 0.95, 0.9, 5, 50, 240, '', 'كرتون', 24, '16281000000018', 24, 22.5, 'لا', 480, '', ''],
  customers: ['بقالة المثال', '99990000', 'جملة', '', '', 'السوق المركزي', '', 500, 30, 0],
}
const norm = (s: string) => s.replace(/[*\s_%]+/g, '').replace(/[أإآ]/g, 'ا').replace(/ة/g, 'ه').toLowerCase()
interface Result { ok: boolean; dry: boolean; created: number; updated: number; opening?: number; errors: { row: number; name: string; error: string }[] }

/** استيراد المنتجات والعملاء: فحص كامل أولاً، ثم حفظ كل الصفوف أو لا شيء */
export default function ImportPage() {
  const qc = useQueryClient()
  const { can } = usePermission()
  const myBranch = useAuth((s) => s.profile?.branch_id) ?? ''
  const kinds = ([['products', 'المنتجات'], ['customers', 'العملاء']] as const).filter(([k]) => can(k, 'create') && can(k, 'update'))
  const [kind, setKind] = useState<Kind>(kinds[0]?.[0] ?? 'products')
  const [rows, setRows] = useState<Record<string, string>[]>([])
  const [lineNo, setLineNo] = useState<number[]>([])
  const [file, setFile] = useState('')
  const [unknown, setUnknown] = useState<string[]>([])
  const [bad, setBad] = useState<{ row: number; name: string; error: string }[]>([])
  const [res, setRes] = useState<Result | null>(null)
  const [branch, setBranch] = useState(myBranch)
  const [busy, setBusy] = useState(false)
  const input = useRef<HTMLInputElement>(null)
  const cols = COLS[kind]
  const hasOpening = useMemo(() => kind === 'products' && rows.some((r) => Number(r.opening_qty) > 0), [rows, kind])
  const reset = () => { setRows([]); setFile(''); setRes(null); setBad([]); setUnknown([]) }

  const template = async () => {
    const { exportRowsToXlsx } = await import('@/lib/exportXlsx')
    exportRowsToXlsx(kind === 'products' ? 'قالب المنتجات' : 'قالب العملاء', cols.map((c) => c.label), [SAMPLE[kind]])
  }
  const check = async (list: Record<string, string>[], dry: boolean, br = branch) => {
    setBusy(true)
    const { data, error } = kind === 'products' ? await supabase.rpc('fn_import_products', { p_rows: list, p_dry: dry, p_branch: br || null }) : await supabase.rpc('fn_import_customers', { p_rows: list, p_dry: dry })
    setBusy(false)
    if (error) { toast.error(errMsg(error)); return null }
    setRes(data as Result)
    return data as Result
  }
  const load = async (f?: File) => {
    if (!f) return
    reset()
    try {
      const { readSheet } = await import('@/lib/readSheet')
      const [head, ...body] = await readSheet(f)
      if (!head) return toast.error('الملف فارغ')
      const map = head.map((h) => cols.find((c) => norm(c.label) === norm(h)) ?? null)
      const missing = cols.filter((c) => c.key === 'name' && !map.includes(c))
      if (missing.length) return toast.error(`لم أجد عمود «${missing[0].label}». استخدم القالب وأبقِ صف العناوين كما هو`)
      setUnknown(head.filter((h, i) => h && !map[i]))
      const errs: typeof bad = [], out: Record<string, string>[] = [], nos: number[] = []
      body.forEach((r, k) => {
        if (r.every((c) => c === '')) return
        const o: Record<string, string> = {}
        const row = k + 2
        map.forEach((c, i) => {
          if (!c) return
          let v = r[i] ?? ''
          if (v && c.type === 'num') { v = v.replace(/,/g, ''); if (!Number.isFinite(Number(v)) || Number(v) < 0) errs.push({ row, name: r[0], error: `«${c.label}» ليس رقماً صحيحاً: ${r[i]}` }) }
          if (v && c.type === 'bool') v = /^(نعم|1|true|yes|y)$/i.test(v) ? 'true' : 'false'
          if (v && c.type === 'date' && !/^\d{4}-\d{2}-\d{2}$/.test(v)) errs.push({ row, name: r[0], error: `«${c.label}» يجب أن يكون تاريخاً مثل 2027-06-30` })
          if (v && c.type === 'ctype') { if (/^(جمله|جملة|wholesale)$/i.test(v)) v = 'wholesale'; else if (/^(تجزئه|تجزئة|مفرق|retail)$/i.test(v)) v = 'retail'; else errs.push({ row, name: r[0], error: `التصنيف: جملة أو تجزئة، وليس «${v}»` }) }
          if (v !== '') o[c.key] = v
        })
        out.push(o); nos.push(row)
      })
      if (!out.length) return toast.error('لا صفوف تحت العناوين')
      if (out.length > 1000) return toast.error('1000 صف كحد أقصى في كل ملف. قسّم الملف')
      setFile(f.name); setRows(out); setLineNo(nos); setBad(errs)
      if (!errs.length) await check(out, true)
    } catch (e) { toast.error(errMsg(e)) } finally { if (input.current) input.current.value = '' }
  }
  const commit = async () => {
    const r = await check(rows, false)
    if (!r?.ok) return
    toast.success(`تم الاستيراد: ${r.created} جديد، ${r.updated} محدَّث`)
    ;['products', 'product-picker', 'product-units', 'customers', 'party-select', 'stock-status', 'categories'].forEach((k) => qc.invalidateQueries({ queryKey: [k] }))
    setRows([]); setFile('')
  }
  const errors = bad.length ? bad : (res?.errors ?? []).map((e) => ({ ...e, row: lineNo[e.row - 1] ?? e.row, error: errMsg({ message: e.error }) }))

  if (!kinds.length) return <div className="card p-10 text-center text-sm">الاستيراد لمن يملك إضافة وتعديل المنتجات أو العملاء</div>
  return (
    <>
      <PageHeader title="استيراد من Excel" subtitle="يُفحص الملف كاملاً قبل الحفظ، ولا يُحفظ شيء إن وُجد خطأ" />
      <Tabs tabs={kinds} value={kind} onChange={(k) => { setKind(k); reset() }} />
      <div className="grid gap-4 lg:grid-cols-[1fr_320px]">
        <div className="card space-y-4 p-5">
          <div className="flex flex-wrap gap-2">
            <Button variant="secondary" onClick={template}><Download className="h-4 w-4" /> تنزيل القالب</Button>
            <Button loading={busy && !rows.length} onClick={() => input.current?.click()}><Upload className="h-4 w-4" /> اختيار ملف Excel</Button>
            <input ref={input} type="file" accept=".xlsx" className="hidden" onChange={(e) => void load(e.target.files?.[0])} />
          </div>
          {!file && !res && <div className="rounded-xl border border-dashed border-cream-400 p-8 text-center text-sm text-stone-500"><FileSpreadsheet className="mx-auto mb-2 h-8 w-8 text-brand-300" />نزّل القالب، املأه، ثم اختره من هنا</div>}
          {file && <div className="text-sm"><b>{file}</b> · {rows.length} صف</div>}
          {unknown.length > 0 && <div className="rounded-lg bg-amber-50 p-3 text-xs text-amber-800">أعمدة غير معروفة لن تُستورد: {unknown.join('، ')}</div>}
          {errors.length > 0 && <div className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm"><b className="text-red-800">{errors.length} خطأ. صحّحها في الملف ثم اختره من جديد</b>
            <ul className="mt-2 max-h-72 space-y-1 overflow-y-auto text-xs text-red-800">{errors.slice(0, 200).map((e, i) => <li key={i}>صف {e.row}{e.name ? ` (${e.name})` : ''}: {e.error}</li>)}</ul></div>}
          {file && res?.ok && res.dry && <div className="rounded-lg bg-emerald-50 p-3 text-sm text-emerald-900">الملف سليم: {res.created} جديد، {res.updated} موجود سيُحدَّث{res.opening ? `، ${res.opening} رصيد افتتاحي` : ''}</div>}
          {!file && res?.ok && !res.dry && <div className="rounded-lg bg-emerald-50 p-3 text-sm text-emerald-900">تم الاستيراد: {res.created} جديد، {res.updated} محدَّث.</div>}
          {hasOpening && <Field label="الأرصدة الافتتاحية تدخل إلى"><BranchSelect value={branch} onChange={(b) => { setBranch(b); void check(rows, true, b) }} /></Field>}
          {file && !errors.length && <Button size="lg" loading={busy} disabled={!res?.ok} onClick={commit}>استيراد {rows.length} صف</Button>}
        </div>
        <div className="card p-4 text-sm"><b>كيف يُطابَق الصف؟</b>
          <p className="mt-1 text-xs leading-6 text-stone-600">{kind === 'products' ? 'بالرمز، ثم الباركود، وإلا بالاسم. إن وُجد المنتج يُحدَّث، والخلية الفارغة لا تمسح قيمته. التصنيف والوحدة يُنشآن إن لم يوجدا، أما المورد فيجب أن يكون معرّفاً.' : 'برقم الهاتف، وإلا بالاسم. الرصيد الافتتاحي يُؤخذ للعميل الجديد فقط. قائمة الأسعار وخط التوزيع يجب أن يكونا معرّفين.'}</p>
          <b className="mt-3 block">الأعمدة</b><p className="mt-1 text-xs leading-6 text-stone-600">{cols.map((c) => c.label + (c.required ? ' *' : '')).join('، ')}</p></div>
      </div>
    </>
  )
}
