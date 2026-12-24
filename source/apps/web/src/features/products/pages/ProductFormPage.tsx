import { BUCKET_IMAGES } from '@/lib/edition'
import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { useForm } from 'react-hook-form'
import { z } from 'zod'
import { zodResolver } from '@hookform/resolvers/zod'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { toast } from '@/store/toast.store'
import { PageHeader } from '@/components/shared/PageHeader'
import { Button } from '@/components/ui/Button'
import { Field, Input, Select } from '@/components/ui/Field'
import { DropZone } from '@/components/ui/DropZone'
import { HeaderSkeleton, Skeleton } from '@/components/ui/Skeleton'
import { fetchProductPrices, useCanViewCost, useCanViewWholesale } from '@/lib/costs'
import { prepareUpload } from '@/lib/compress'
import { usePermission } from '@/hooks/usePermission'
import { KIND_LABEL, type ProductKind } from '@/features/production/lib'
import { useSuppliers } from '@/hooks/useLookups'
import { UnitsEditor, unitsToPayload, type UnitRow } from '../components/UnitsEditor'

const num = (label: string) => z.number({ invalid_type_error: `${label}: أدخل رقماً` }).min(0, `${label}: لا يقل عن صفر`)

const schema = z.object({
  name: z.string().min(2, 'اسم المنتج مطلوب'),
  sku: z.string().optional(),
  barcode: z.string().optional(),
  category_id: z.string().min(1, 'اختر التصنيف'),
  unit_id: z.string().min(1, 'اختر الوحدة'),
  size_label: z.string().optional(),
  cost_price: num('سعر الشراء'),
  wholesale_price: num('سعر الجملة'),
  retail_price: num('سعر البيع'),
  min_stock: num('الحد الأدنى'),
  min_price: z.string().optional(),
  max_stock: z.string().optional(),
  supplier_id: z.string().optional(),
  tax_rate_id: z.string().optional(),
  is_active: z.boolean(),
  track_expiry: z.boolean(),
  kind: z.enum(['stock', 'kit', 'service']),
})
type Form = z.infer<typeof schema>

const KIND_HINT: Record<ProductKind, string> = {
  stock: 'يُشترى أو يُصنع بأمر تصنيع، وله رصيد في المخزون',
  kit: 'بلا رصيد: البيع يخصم مكوناته مباشرة، مثل وجبة أو باقة',
  service: 'بلا مخزون ولا مكونات، مثل تركيب أو توصيل',
}

export default function ProductFormPage() {
  const { id } = useParams()
  const editing = !!id
  const nav = useNavigate()
  const qc = useQueryClient()
  const [imageUrl, setImageUrl] = useState<string | null>(null)
  const [uploading, setUploading] = useState(false)
  const [units, setUnits] = useState<UnitRow[]>([])
  const { data: suppliers } = useSuppliers()

  const { register, handleSubmit, reset, watch, formState: { errors, isSubmitting } } = useForm<Form>({
    resolver: zodResolver(schema),
    defaultValues: { kind: 'stock', is_active: true, track_expiry: false, cost_price: 0, wholesale_price: 0, retail_price: 0, min_stock: 0 },
  })

  const lookups = useQuery({
    queryKey: ['product-form-lookups'],
    queryFn: async () => {
      const [c, u, t] = await Promise.all([
        supabase.from('categories').select('id,name').eq('is_active', true).order('sort_order'),
        supabase.from('units').select('id,name').eq('is_active', true).order('name'),
        supabase.from('tax_rates').select('id,name,rate').eq('is_active', true).order('name'),
      ])
      return { cats: c.data ?? [], units: u.data ?? [], taxes: t.data ?? [] }
    },
  })

  const canCost = useCanViewCost()
  const canWholesale = useCanViewWholesale()
  const { data: product, isLoading } = useQuery({
    queryKey: ['product', id, canCost, canWholesale], enabled: editing,
    queryFn: async () => {
      const { data, error } = await supabase.from('products').select('id,sku,barcode,name,category_id,unit_id,size_label,image_url,retail_price,min_stock,min_price,max_stock,supplier_id,tax_rate_id,is_active,created_at,updated_at,track_expiry,kind').eq('id', id!).single()
      if (error) throw error
      const pr = canCost || canWholesale ? (await fetchProductPrices([id!]))[id!] : undefined
      const { data: us, error: ue } = await supabase.rpc('fn_product_units', { p_product: id! })
      if (ue) throw ue
      return { ...data, units: (us ?? []) as any[], cost_price: pr?.cost_price ?? 0, wholesale_price: pr?.wholesale_price ?? 0 }
    },
  })

  useEffect(() => {
    if (product) {
      reset({ ...product, barcode: product.barcode ?? '', size_label: product.size_label ?? '', tax_rate_id: product.tax_rate_id ?? '',
        cost_price: Number(product.cost_price), wholesale_price: Number(product.wholesale_price),
        kind: (product.kind ?? 'stock') as ProductKind, retail_price: Number(product.retail_price), min_stock: Number(product.min_stock), track_expiry: !!product.track_expiry,
        min_price: product.min_price == null ? '' : String(Number(product.min_price)), max_stock: product.max_stock == null ? '' : String(Number(product.max_stock)), supplier_id: product.supplier_id ?? '' })
      setUnits(product.units.map((u: any) => ({ id: u.id, name: u.name, factor: String(Number(u.factor)), barcode: u.barcode ?? '', retail_price: u.retail_price == null ? '' : String(Number(u.retail_price)),
        wholesale_price: u.wholesale_price == null ? '' : String(Number(u.wholesale_price)), is_purchase_default: u.is_purchase_default, is_wholesale_default: u.is_wholesale_default })))
      setImageUrl(product.image_url)
    }
  }, [product, reset])

  const uploadImage = async (file: File) => {
    setUploading(true)
    const pre = await prepareUpload(file, { maxDim: 900, targetKB: 80 })
    const path = `${crypto.randomUUID()}.${pre.ext}`
    const { error } = await supabase.storage.from(BUCKET_IMAGES).upload(path, pre.blob, { contentType: pre.contentType, cacheControl: '31536000' })
    setUploading(false)
    if (error) return toast.error(errMsg(error))
    setImageUrl(supabase.storage.from(BUCKET_IMAGES).getPublicUrl(path).data.publicUrl)
  }

  const kind = watch('kind'); const { can } = usePermission(); const makes = can('production', 'view')
  const baseUnit = lookups.data?.units.find((u: any) => u.id === watch('unit_id'))?.name ?? 'حبة'
  const onSubmit = async (v: Form) => {
    const bad = units.find((u) => !u.name.trim() || !(Number(u.factor) > 0) || Number(u.factor) === 1)
    if (bad) return toast.error('أكمل اسم كل وحدة وعدد ما فيها (أكبر من صفر ولا يساوي 1)')
    const payload: Record<string, unknown> = {
      ...v, min_price: v.min_price ? Number(v.min_price) : null, max_stock: v.max_stock ? Number(v.max_stock) : null, supplier_id: v.supplier_id || null, size_label: v.size_label || null, tax_rate_id: v.tax_rate_id || null, image_url: imageUrl,
    }
    // الرمز يولّده الخادم. الباركود: باركود المصنع إن وُجد، وإن تُرك فارغاً يولّد الخادم باركوداً فريداً
    delete payload.sku
    if (!v.barcode?.trim()) delete payload.barcode
    else payload.barcode = v.barcode.trim()
    // بدون الصلاحية: لا نرسل سعر الشراء/الجملة (لا نمسحهما بصفر)
    // تكلفة المجهز عند البيع تُحسب من مكوناته، والخدمة بلا تكلفة بضاعة
    if (!canCost || v.kind !== 'stock') delete payload.cost_price
    if (!canWholesale) delete payload.wholesale_price
    const { data: saved, error } = editing
      ? await supabase.from('products').update(payload).eq('id', id!).select('id').single()
      : await supabase.from('products').insert(payload).select('id').single()
    if (error) return toast.error(errMsg(error))
    if (units.length || product?.units.length) {
      const { error: ue } = await supabase.rpc('fn_save_product_units', { p_product: saved.id, p_units: unitsToPayload(units) })
      if (ue) {
        toast.error(`حُفظ المنتج، ولم تُحفظ وحداته: ${errMsg(ue)}`)
        if (!editing) nav(`/products/${saved.id}/edit`, { replace: true })
        return
      }
      qc.invalidateQueries({ queryKey: ['product-units'] })
    }
    qc.invalidateQueries({ queryKey: ['product-picker'] })
    qc.invalidateQueries({ queryKey: ['product', saved.id] })
    toast.success('تم حفظ المنتج')
    qc.invalidateQueries({ queryKey: ['products'] })
    // منتج جديد يُجهز عند البيع لا يُباع قبل تسجيل مكوناته
    nav(v.kind === 'kit' && product?.kind !== 'kit' && can('production', 'update') ? `/production/recipes/${saved.id}` : '/products')
  }

  if (editing && isLoading) return <><HeaderSkeleton actions={1} /><div className="grid gap-5 lg:grid-cols-3"><div className="card space-y-4 p-5 lg:col-span-2">{Array.from({ length: 6 }).map((_, i) => <div key={i} className="space-y-2"><Skeleton className="h-3 w-24" /><Skeleton className="h-11 w-full !rounded-xl" /></div>)}</div><div className="card p-5"><Skeleton className="h-48 w-full !rounded-2xl" /></div></div></>
  const L = lookups.data

  return (
    <>
      <PageHeader title={editing ? 'تعديل منتج' : 'إضافة منتج'} />
      <form onSubmit={handleSubmit(onSubmit)} className="card grid gap-5 p-5 lg:grid-cols-[260px_1fr]">
        <div>
          <div className="mb-2 text-xs font-semibold text-brand-600">صورة المنتج</div>
          <DropZone accept="image/*" label={uploading ? 'جارٍ الرفع...' : 'اسحب صورة المنتج هنا'} hint="PNG أو JPG حتى 10 MB" previewUrl={imageUrl}
            onChange={(f) => f && uploadImage(f)} disabled={uploading} />
        </div>

        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="اسم المنتج *" error={errors.name?.message} className="sm:col-span-2"><Input {...register('name')} /></Field>
          <div className="sm:col-span-2">
            <div className="mb-1.5 text-xs font-semibold text-brand-600">نوع المنتج *</div>
            <div role="radiogroup" aria-label="نوع المنتج" className="grid grid-cols-1 gap-2 min-[430px]:grid-cols-3">{(['stock', 'kit', 'service'] as const).filter((k) => k !== 'kit' || makes || kind === 'kit').map((k) => (
              <label key={k} className={`flex min-h-11 cursor-pointer items-center justify-center rounded-xl border px-3 text-center text-sm font-semibold ${kind === k ? 'border-brand-600 bg-brand-50 text-brand-800' : 'border-cream-400 bg-surface text-brand-500'}`}><input type="radio" value={k} className="sr-only" {...register('kind')} />{KIND_LABEL[k]}</label>))}</div>
            <p className="mt-1.5 text-xs text-stone-500">{KIND_HINT[kind]}</p>
          </div>
          {editing && makes && kind !== 'service' && <Link to={`/production/recipes/${id}`} className="text-sm font-semibold text-brand-700 underline sm:col-span-2">{kind === 'kit' ? 'مكونات المنتج وتكلفته' : 'مكونات المنتج (إن كنت تصنعه)'}</Link>}
          <Field label="التصنيف *" error={errors.category_id?.message}>
            <Select {...register('category_id')}><option value="">— اختر —</option>{L?.cats.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}</Select>
          </Field>
          <Field label="رمز المنتج" hint={editing ? undefined : 'يُولَّد تلقائياً عند الحفظ'}>
            <Input dir="ltr" readOnly disabled placeholder="يُولَّد تلقائياً" {...register('sku')} /></Field>
          <Field label="الباركود" hint="امسح باركود المصنع، أو اتركه فارغاً ليُولَّد باركود جديد">
            <Input dir="ltr" placeholder="امسح أو اكتب الباركود" onKeyDown={(e) => { if (e.key === 'Enter') e.preventDefault() }} {...register('barcode')} /></Field>
          <Field label="الوحدة الأساسية *" hint="أصغر وحدة تُباع؛ المخزون يُحسب بها" error={errors.unit_id?.message}>
            <Select {...register('unit_id')}><option value="">— اختر —</option>{L?.units.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}</Select>
          </Field>
          <Field label="الحجم">
            <Input placeholder="مثال: 1 كجم، 500 مل" {...register('size_label')} /></Field>
          <Field label="الضريبة">
            <Select {...register('tax_rate_id')}><option value="">افتراضي (5%)</option>{L?.taxes.map((t) => <option key={t.id} value={t.id}>{t.name} ({t.rate}%)</option>)}</Select>
          </Field>
          {canCost && kind === 'stock' && <Field label="سعر الشراء" error={errors.cost_price?.message}><Input type="number" step="any" {...register('cost_price', { valueAsNumber: true })} /></Field>}
          {canWholesale && <Field label="سعر الجملة" error={errors.wholesale_price?.message}><Input type="number" step="any" {...register('wholesale_price', { valueAsNumber: true })} /></Field>}
          <Field label="سعر البيع" error={errors.retail_price?.message}><Input type="number" step="any" {...register('retail_price', { valueAsNumber: true })} /></Field>
          <Field label="أقل سعر بيع مسموح" hint="فارغ = بلا حد"><Input type="number" step="any" min={0} {...register('min_price')} /></Field>
          {kind === 'stock' && <><Field label="الحد الأدنى للمخزون" hint="تحته يظهر المنتج في النواقص" error={errors.min_stock?.message}><Input type="number" step="any" {...register('min_stock', { valueAsNumber: true })} /></Field>
          <Field label="المستوى المستهدف للمخزون" hint="يُقترح الشراء حتى هذه الكمية"><Input type="number" step="any" min={0} {...register('max_stock')} /></Field>
          <Field label="المورد المعتاد"><Select {...register('supplier_id')}><option value="">— حسب آخر شراء —</option>{suppliers?.map((s: any) => <option key={s.id} value={s.id}>{s.name}</option>)}</Select></Field></>}
          <UnitsEditor className="sm:col-span-2" baseUnit={baseUnit} units={units} onChange={setUnits} showWholesale={canWholesale} />
          <label className="flex items-center gap-2 text-sm sm:col-span-2"><input type="checkbox" className="h-5 w-5 accent-brand-700" {...register('is_active')} /> المنتج نشط</label>
          {kind === 'stock' && <label className="flex items-center gap-2 text-sm sm:col-span-2"><input type="checkbox" className="h-5 w-5 accent-brand-700" {...register('track_expiry')} /> يتطلب تاريخ انتهاء عند الشراء (تتبع الدفعات والصرف بالأقرب انتهاءً)</label>}
          <div className="flex justify-end gap-2 sm:col-span-2">
            <Button variant="secondary" onClick={() => nav('/products')}>إلغاء</Button>
            <Button type="submit" loading={isSubmitting}>حفظ</Button>
          </div>
        </div>
      </form>
    </>
  )
}
