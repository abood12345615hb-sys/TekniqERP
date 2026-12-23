import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { Check, GraduationCap, ShoppingBasket, Store, type LucideIcon } from 'lucide-react'
import clsx from 'clsx'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { ACTIVITY_NAME, asActivity, type Activity } from '@/lib/edition'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { askConfirm } from '@/store/confirm.store'
import { saveBrandingCache, saveSetting } from '@/hooks/useLookups'
import { Button } from '@/components/ui/Button'

const CARDS: [Activity, LucideIcon, string, string][] = [
  ['general', Store, 'تجزئة وجملة لأي نشاط: كل أقسام البيع والمخزون والمالية', 'تظهر كل أقسام البيع، وتتوقف ضوابط السعر والصلاحية الخاصة بالغذائية.'],
  ['food', ShoppingBasket, 'كراتين وميزان وتواريخ صلاحية ومندوبون وخطوط توزيع', 'تُفعَّل ضوابط السعر والصلاحية وتُضاف تصنيفات الأغذية، وتختفي الهدايا والبوثات والأونلاين.'],
  ['school', GraduationCap, 'طلاب ورسوم وحضور ودرجات ونقل وبوابة لولي الأمر', 'تظهر أقسام المدرسة وأدوارها، وتختفي نقطة البيع والفواتير. المالية والمخزون والرواتب تبقى.'],
]
const GROUPS: [string, [string, string][]][] = [
  ['البيع', [['pos', 'نقطة البيع'], ['shifts', 'الورديات'], ['sales', 'الفواتير'], ['returns', 'المرتجعات'], ['exchanges', 'الاستبدال'], ['wholesale_sales', 'فواتير الجملة'], ['price_lists', 'قوائم الأسعار'], ['pricing', 'التسعيرة'], ['sales_orders', 'عروض الأسعار وأوامر البيع'], ['deliveries', 'سندات التسليم'], ['routes', 'المندوبون وخطوط التوزيع'], ['collections', 'التحصيل'], ['gifts', 'الهدايا'], ['kiosk_permits', 'أذونات البوثات'], ['online_stock', 'مخزون الأونلاين'], ['commissions', 'العمولات']]],
  ['المدارس', [['academic', 'الإعداد الدراسي'], ['students', 'الطلاب والبوابة'], ['guardians', 'أولياء الأمور'], ['admissions', 'القبول'], ['fees', 'الرسوم'], ['attendance_students', 'حضور الطلاب'], ['timetable', 'الجدول الدراسي'], ['assignments', 'الواجبات'], ['marks', 'الدرجات والنتائج'], ['certificates', 'الشهادات'], ['transport', 'النقل المدرسي'], ['behavior', 'السلوك'], ['clinic', 'العيادة']]],
  ['المخزون والمشتريات', [['inventory', 'المخزون'], ['products', 'المنتجات'], ['requests', 'طلبات البضاعة'], ['transfers', 'التحويلات'], ['purchases', 'فواتير المشتريات'], ['purchase_orders', 'أوامر الشراء'], ['suppliers', 'الموردون']]],
  ['المالية والإدارة', [['cheques', 'الشيكات'], ['custody', 'العُهد'], ['loans', 'القروض'], ['fixed_assets', 'الأصول الثابتة'], ['budgets', 'الموازنات'], ['vat_returns', 'الإقرار الضريبي'], ['zakat', 'الزكاة'], ['payroll', 'الرواتب'], ['analytics', 'تحليل الإدارة'], ['notes', 'ورقة الملاحظات']]],
]
const RULES: [string, string][] = [
  ['sales.enforce_list_price', 'الكاشير لا يبيع بأقل من السعر المحدد'], ['sales.block_below_cost', 'منع البيع تحت التكلفة'], ['inventory.block_expired', 'منع بيع المنتهي الصلاحية'],
]

/** نشاط الجهة: قالب جاهز، ثم الأقسام الظاهرة وضوابط البيع (لمدير النظام) */
export function ActivityCard() {
  const qc = useQueryClient()
  const [busy, setBusy] = useState<string | null>(null)
  const { data } = useQuery({
    queryKey: ['activity-settings'],
    queryFn: async () => {
      const { data, error } = await supabase.from('settings').select('key,value').is('branch_id', null).in('key', ['activity', ...RULES.map(([k]) => k)])
      if (error) throw error
      return Object.fromEntries((data ?? []).map((r: any) => [r.key, r.value])) as Record<string, any>
    },
  })
  const [off, setOff] = useState<string[]>([])
  const [rules, setRules] = useState<Record<string, boolean>>({})
  useEffect(() => { if (data) { setOff(data.activity?.disabled_modules ?? []); setRules(Object.fromEntries(RULES.map(([k]) => [k, !!data[k]?.value]))) } }, [data])
  const current = asActivity(data?.activity?.code)
  const refresh = (activity: Activity, disabled: string[]) => {
    const { profile } = useAuth.getState()
    if (profile) useAuth.setState({ profile: { ...profile, activity, disabled_modules: disabled } })   // القائمة تتغير فوراً لهذا المستخدم
    saveBrandingCache({ activity, pos: !disabled.includes('pos') })
    void qc.invalidateQueries()
  }
  const apply = async (code: Activity, effect: string) => {
    if (!(await askConfirm({ title: `تطبيق نشاط «${ACTIVITY_NAME[code]}»؟`, description: `${effect} لا تُحذف أي بيانات، ويمكنك الرجوع متى شئت.`, confirmLabel: 'تطبيق', tone: 'brand' }))) return
    setBusy(code)
    const { data: r, error } = await supabase.rpc('fn_apply_activity', { p_code: code })
    setBusy(null)
    if (error) return toast.error(errMsg(error))
    toast.success(`النشاط الآن: ${ACTIVITY_NAME[code]}`); refresh(code, (r as any)?.disabled_modules ?? [])
  }
  const save = async () => {
    setBusy('save')
    try {
      await saveSetting('activity', { ...(data?.activity ?? {}), code: current, disabled_modules: off })
      for (const [k] of RULES) await saveSetting(k, { value: !!rules[k] })
      toast.success('تم الحفظ. بقية المستخدمين يرون التغيير بعد إعادة فتح البرنامج'); refresh(current, off)
    } catch (e) { toast.error(errMsg(e)) } finally { setBusy(null) }
  }
  if (!data) return null
  const box = (on: boolean, change: (v: boolean) => void, label: string, key: string) => <label key={key} className="flex min-h-9 items-center gap-3 text-sm"><input type="checkbox" className="h-5 w-5 accent-brand-700" checked={on} onChange={(e) => change(e.target.checked)} />{label}</label>
  return (
    <div className="space-y-5">
      <div className="card p-5">
        <b>نشاط الجهة</b><p className="mb-4 mt-1 text-sm text-stone-600">يحدد الأقسام والقوائم وأدوار الدخول لكل المستخدمين.</p>
        <div className="grid gap-3 sm:grid-cols-3">{CARDS.map(([code, Icon, desc, effect]) => { const on = current === code; return (
          <button key={code} type="button" aria-pressed={on} disabled={!!busy} onClick={() => void apply(code, effect)} className={clsx('relative rounded-2xl border p-4 text-start transition', on ? 'border-gold-500 bg-gold-50 ring-2 ring-gold-300/60' : 'border-cream-300 bg-surface hover:border-gold-300', busy === code && 'animate-pulse')}>
            {on && <span className="absolute end-3 top-3 flex h-6 w-6 items-center justify-center rounded-full bg-gold-500 text-white"><Check className="h-4 w-4" /></span>}
            <Icon className="mb-3 h-7 w-7 text-brand-700" /><div className="font-bold text-brand-800">{ACTIVITY_NAME[code]}</div><div className="mt-1 text-xs leading-6 text-stone-600">{desc}</div>
          </button>) })}</div>
        {current === 'school' && <Link to="/school/setup" className="mt-4 inline-block text-sm font-semibold text-brand-700 underline">الإعداد الدراسي: العام والصفوف والشعب</Link>}
      </div>
      <div className="card space-y-5 p-5">
        <div><b>تخصيص الأقسام</b><p className="mt-1 text-sm text-stone-600">أضف قسماً من نشاط آخر أو أوقف ما لا تحتاجه. مثال: مدرسة تبيع الزي تفعّل نقطة البيع والورديات والفواتير.</p></div>
        {GROUPS.map(([title, items]) => <div key={title}><div className="mb-2 text-xs font-semibold text-stone-600">{title}</div><div className="grid gap-x-4 sm:grid-cols-2 lg:grid-cols-3">{items.map(([k, l]) => box(!off.includes(k), (v) => setOff(v ? off.filter((x) => x !== k) : [...off, k]), l, k))}</div></div>)}
        {!off.includes('sales') && <div><div className="mb-2 text-xs font-semibold text-stone-600">ضوابط البيع</div>{RULES.map(([k, l]) => box(!!rules[k], (v) => setRules({ ...rules, [k]: v }), l, k))}<p className="mt-1 text-xs text-stone-500">يتجاوزها من يملك «قوائم الأسعار: اعتماد»، عدا الصلاحية.</p></div>}
        <Button loading={busy === 'save'} onClick={save}>حفظ التخصيص</Button>
      </div>
    </div>
  )
}
