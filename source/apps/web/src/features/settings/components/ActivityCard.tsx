import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { Eye, EyeOff } from 'lucide-react'
import clsx from 'clsx'
import { supabase } from '@/lib/supabase'
import { errMsg } from '@/lib/errors'
import { ACTIVITIES, ACTIVITY_NAME, type Activity } from '@/lib/edition'
import { ACTIVITY_INFO } from '@/components/shared/activities'
import { toast } from '@/store/toast.store'
import { useAuth } from '@/store/auth.store'
import { askConfirm } from '@/store/confirm.store'
import { useActivities } from '@/hooks/useLookups'
import { Button } from '@/components/ui/Button'

const GROUPS: [string, [string, string][]][] = [
  ['البيع', [['pos', 'نقطة البيع'], ['shifts', 'الورديات'], ['sales', 'الفواتير'], ['returns', 'المرتجعات'], ['exchanges', 'الاستبدال'], ['wholesale_sales', 'فواتير الجملة'], ['price_lists', 'قوائم الأسعار'], ['pricing', 'التسعيرة'], ['sales_orders', 'عروض الأسعار وأوامر البيع'], ['deliveries', 'سندات التسليم'], ['routes', 'المندوبون وخطوط التوزيع'], ['collections', 'التحصيل'], ['gifts', 'الهدايا'], ['kiosk_permits', 'أذونات البوثات'], ['online_stock', 'مخزون الأونلاين'], ['commissions', 'العمولات']]],
  ['المدارس', [['academic', 'الإعداد الدراسي'], ['students', 'الطلاب والبوابة'], ['guardians', 'أولياء الأمور'], ['admissions', 'القبول'], ['fees', 'الرسوم'], ['attendance_students', 'حضور الطلاب'], ['timetable', 'الجدول الدراسي'], ['assignments', 'الواجبات'], ['marks', 'الدرجات والنتائج'], ['certificates', 'الشهادات'], ['transport', 'النقل المدرسي'], ['behavior', 'السلوك'], ['clinic', 'العيادة']]],
  ['المخزون والمشتريات', [['inventory', 'المخزون'], ['products', 'المنتجات'], ['production', 'التصنيع والمكونات'], ['requests', 'طلبات البضاعة'], ['transfers', 'التحويلات'], ['purchases', 'فواتير المشتريات'], ['purchase_orders', 'أوامر الشراء'], ['suppliers', 'الموردون']]],
  ['المالية والإدارة', [['cheques', 'الشيكات'], ['custody', 'العُهد'], ['loans', 'القروض'], ['fixed_assets', 'الأصول الثابتة'], ['budgets', 'الموازنات'], ['vat_returns', 'الإقرار الضريبي'], ['zakat', 'الزكاة'], ['payroll', 'الرواتب'], ['analytics', 'تحليل الإدارة'], ['notes', 'ورقة الملاحظات']]],
]
const RULES: [string, string][] = [
  ['sales.enforce_list_price', 'الكاشير لا يبيع بأقل من السعر المحدد'], ['sales.block_below_cost', 'منع البيع تحت التكلفة'], ['inventory.block_expired', 'منع بيع المنتهي الصلاحية'],
]

/** الأنشطة: أيها يظهر في شاشة الدخول، وأقسام كل نشاط وضوابط بيعه (لمدير النظام) */
export function ActivityCard() {
  const qc = useQueryClient(); const { data } = useActivities()
  const mine = useAuth((s) => s.profile?.activity) ?? 'general'; const sync = useAuth((s) => s.switchActivity)
  const [code, setCode] = useState<Activity>(mine); const [busy, setBusy] = useState<string | null>(null)
  const [on, setOn] = useState(true); const [off, setOff] = useState<string[]>([]); const [rules, setRules] = useState<Record<string, boolean>>({})
  useEffect(() => { const c = data?.[code]; if (c) { setOn(c.on); setOff(c.off); setRules(c.rules) } }, [data, code])
  if (!data) return null
  const store = async (key: string, args: Record<string, unknown>) => {
    setBusy(key)
    try {
      const { error } = await supabase.rpc('fn_save_activity', { p_code: code, ...args }); if (error) throw error
      await sync()   // قائمة هذا المستخدم تتغير فوراً
      toast.success('تم الحفظ. بقية المستخدمين يرون التغيير بعد إعادة فتح البرنامج'); void qc.invalidateQueries()
    } catch (e) { toast.error(errMsg(e)) } finally { setBusy(null) }
  }
  const save = async () => {
    if (!on && data[code].on && !(await askConfirm({ title: `إخفاء نشاط «${ACTIVITY_NAME[code]}»؟`, description: 'يختفي من شاشة الدخول، ولا يستطيع مستخدموه الدخول حتى تعيده. لا تُحذف أي بيانات.', confirmLabel: 'إخفاء النشاط', tone: 'danger' }))) return
    await store('save', { p_on: on, p_off: off, p_rules: rules })
  }
  const reset = async () => {
    if (!(await askConfirm({ title: `إرجاع «${ACTIVITY_NAME[code]}» إلى الأقسام الافتراضية؟`, description: 'تعود الأقسام وضوابط البيع كما كانت أول مرة. لا تُحذف أي بيانات.', confirmLabel: 'إرجاع', tone: 'brand' }))) return
    await store('reset', { p_on: on, p_off: null, p_rules: null })
  }
  const box = (v: boolean, change: (v: boolean) => void, label: string, key: string) => <label key={key} className="flex min-h-9 items-center gap-3 text-sm"><input type="checkbox" className="h-5 w-5 accent-brand-700" checked={v} onChange={(e) => change(e.target.checked)} />{label}</label>
  return (
    <div className="space-y-5">
      <div className="card p-5">
        <b>الأنشطة</b><p className="mb-4 mt-1 text-sm text-stone-600">تظهر في أول شاشة الدخول، ولكل نشاط أقسامه وأدواره. مدير النظام يدخلها كلها بنفس الحساب. اختر نشاطاً لتخصيصه.</p>
        <div className="grid gap-3 sm:grid-cols-3">{ACTIVITIES.map((a) => { const { icon: Icon, desc } = ACTIVITY_INFO[a]; const sel = code === a; const shown = data[a].on; return (
          <button key={a} type="button" aria-pressed={sel} disabled={!!busy} onClick={() => setCode(a)} className={clsx('rounded-2xl border p-4 text-start transition', sel ? 'border-gold-500 bg-gold-50 ring-2 ring-gold-300/60' : 'border-cream-300 bg-surface hover:border-gold-300')}>
            <span className="mb-3 flex items-center justify-between gap-2"><Icon className="h-7 w-7 text-brand-700" /><span className={clsx('flex items-center gap-1 rounded-full px-2 py-0.5 text-xs font-semibold', shown ? 'bg-emerald-50 text-emerald-800' : 'bg-cream-200 text-stone-600')}>{shown ? <Eye className="h-3.5 w-3.5" /> : <EyeOff className="h-3.5 w-3.5" />}{shown ? 'ظاهر' : 'مخفي'}</span></span>
            <span className="block font-bold text-brand-800">{ACTIVITY_NAME[a]}</span><span className="mt-1 block text-xs leading-6 text-stone-600">{desc}</span>
          </button>) })}</div>
      </div>
      <div className="card space-y-5 p-5">
        <div><b>تخصيص «{ACTIVITY_NAME[code]}»</b><p className="mt-1 text-sm text-stone-600">أضف قسماً من نشاط آخر أو أوقف ما لا تحتاجه. مثال: مدرسة تبيع الزي تفعّل نقطة البيع والورديات والفواتير.</p>
          {code === 'school' && mine === 'school' && <Link to="/school/setup" className="mt-2 inline-block text-sm font-semibold text-brand-700 underline">الإعداد الدراسي: العام والصفوف والشعب</Link>}</div>
        <div className="rounded-xl border border-cream-300 bg-cream-50 px-4 py-2">{box(on, setOn, 'يظهر في شاشة الدخول', 'on')}</div>
        {GROUPS.map(([title, items]) => <div key={title}><div className="mb-2 text-xs font-semibold text-stone-600">{title}</div><div className="grid gap-x-4 sm:grid-cols-2 lg:grid-cols-3">{items.map(([k, l]) => box(!off.includes(k), (v) => setOff(v ? off.filter((x) => x !== k) : [...off, k]), l, k))}</div></div>)}
        {!off.includes('sales') && <div><div className="mb-2 text-xs font-semibold text-stone-600">ضوابط البيع</div>{RULES.map(([k, l]) => box(!!rules[k], (v) => setRules({ ...rules, [k]: v }), l, k))}<p className="mt-1 text-xs text-stone-500">يتجاوزها من يملك «قوائم الأسعار: اعتماد»، عدا الصلاحية.</p></div>}
        <div className="flex flex-wrap gap-2"><Button loading={busy === 'save'} disabled={!!busy} onClick={save}>حفظ التخصيص</Button><Button variant="secondary" loading={busy === 'reset'} disabled={!!busy} onClick={reset}>إرجاع إلى الافتراضي</Button></div>
      </div>
    </div>
  )
}
