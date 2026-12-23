import type { Activity } from '@/lib/edition'
import { Banknote, BookOpen, Building2, Bus, Calculator, ClipboardList, GraduationCap, HeartHandshake, Users, Route, ShieldCheck, ShoppingCart, Store, Tent, Warehouse, type LucideIcon } from 'lucide-react'

export interface RoleCard {
  code: string
  name: string
  desc: string
  icon: LucideIcon
  landing: string // الصفحة التي يُوجَّه إليها بعد الدخول
}

// الأدوار المعتمدة في التحليل (نفس رموز جدول roles في قاعدة البيانات)
const SCHOOL_CARDS: RoleCard[] = [
  { code: 'guardian', name: 'ولي أمر', desc: 'أبناؤك ورسومهم', icon: Users, landing: '/portal' },
  { code: 'student', name: 'طالب', desc: 'الجدول والواجبات', icon: GraduationCap, landing: '/portal' },
  { code: 'teacher', name: 'معلم', desc: 'الحضور والدرجات', icon: BookOpen, landing: '/' },
  { code: 'principal', name: 'مدير المدرسة', desc: 'متابعة شاملة', icon: Building2, landing: '/' },
  { code: 'student_affairs', name: 'شؤون الطلاب', desc: 'القبول والتسجيل', icon: ClipboardList, landing: '/' },
  { code: 'fees_accountant', name: 'محاسب الرسوم', desc: 'التحصيل والأقساط', icon: Banknote, landing: '/school/guardians' },
  { code: 'academic_deputy', name: 'الوكيل الأكاديمي', desc: 'الجدول والنتائج', icon: Calculator, landing: '/' },
  { code: 'counselor', name: 'المرشد الطلابي', desc: 'السلوك والمتابعة', icon: HeartHandshake, landing: '/' },
  { code: 'transport_supervisor', name: 'مشرف النقل', desc: 'الحافلات والخطوط', icon: Bus, landing: '/school/transport' },
  { code: 'accountant', name: 'المحاسب', desc: 'المالية والتقارير', icon: Calculator, landing: '/' },
  { code: 'storekeeper', name: 'أمين المستودع', desc: 'المخزون والمشتريات', icon: Warehouse, landing: '/' },
  { code: 'super_admin', name: 'مدير النظام', desc: 'صلاحيات كاملة', icon: ShieldCheck, landing: '/' },
]
const STORE_CARDS: RoleCard[] = [
  { code: 'super_admin', name: 'مدير النظام', desc: 'صلاحيات كاملة', icon: ShieldCheck, landing: '/' },
  { code: 'head_office', name: 'الإدارة الرئيسية', desc: 'كل الفروع والمخزن', icon: Building2, landing: '/' },
  { code: 'accountant', name: 'المحاسب', desc: 'المالية والتقارير', icon: Calculator, landing: '/profit-loss' },
  { code: 'warehouse_manager', name: 'مدير المخزن', desc: 'المخزون والتحويلات', icon: Warehouse, landing: '/inventory/main' },
  { code: 'branch_manager', name: 'مدير الفرع', desc: 'إدارة فرع', icon: Store, landing: '/' },
  { code: 'sales_staff', name: 'موظف المبيعات', desc: 'نقطة البيع', icon: ShoppingCart, landing: '/pos' },
  { code: 'sales_rep', name: 'مندوب مبيعات', desc: 'خطوط التوزيع والتحصيل', icon: Route, landing: '/routes' },
  { code: 'kiosk', name: 'بوث / نقطة بيع', desc: 'مهرجانات ومولات', icon: Tent, landing: '/pos' },
]

/** مدرسة فعّلت نقطة البيع (مقصف أو زي) يظهر لها دور الكاشير أيضاً */
export const cardsFor = (a?: Activity | string, pos = false) => (a !== 'school' ? STORE_CARDS : pos ? [...SCHOOL_CARDS, STORE_CARDS.find((r) => r.code === 'sales_staff')!] : SCHOOL_CARDS)

export const landingFor = (roleCode?: string, a?: Activity | string) => cardsFor(a, true).find((r) => r.code === roleCode)?.landing ?? '/'
