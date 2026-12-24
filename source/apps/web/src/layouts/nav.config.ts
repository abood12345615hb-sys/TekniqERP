import type { Activity } from '@/lib/edition'
import { Factory,
  GraduationCap, HeartPulse, Bus, UsersRound, School, NotebookPen, Award, UserPlus, Percent as Fees,
  LayoutDashboard, LayoutGrid, Package, Tags, Warehouse, Store, ClipboardList, Truck, ClipboardCheck, Trash2,
  Building2, ShoppingCart, FileText, Users, RotateCcw, Repeat, Clock, Wallet, Banknote, Landmark,
  Scale, Percent, TrendingUp, UserCog, BadgeDollarSign, Gift, BarChart3, GitBranch, ShieldCheck,
  KeyRound, ScrollText, Bell, Settings, Receipt, BadgePercent, BookOpen, BookCopy, ListTree, Calculator, FileBarChart,
  Network, BookMarked, PenLine, RefreshCw, CalendarCheck, CheckCheck, Droplets, Hourglass, PieChart, Contact,
  FileCheck, Ticket, Building, Target, SlidersHorizontal, Zap, CalendarClock, PackagePlus, FileSpreadsheet, FileSignature,
  Coins, StickyNote, ArrowLeftRight, Globe, Tent, FileWarning, HandCoins, Briefcase, PiggyBank, CalendarRange, Fingerprint, Plane, MessageSquareWarning, ShieldAlert, Route, FileUp, PackageSearch, ListOrdered, HandCoins as Collect, type LucideIcon,
} from 'lucide-react'

export interface NavItem {
  label: string; to: string; module: string; icon: LucideIcon
  /** all: يظهر للإدارة (من يرى كل الفروع) فقط حتى لو مُنحت صلاحية القسم */
  scope?: 'all'
  /** اسم بديل لمستخدمي الفرع الواحد */
  branchLabel?: string
  /** الصلاحية المطلوبة (الافتراضي: عرض) */
  action?: string
  /** يظهر لهذه الأدوار فقط */
  roles?: string[]
  /** يظهر للمعلم أيضاً ولو لم يملك صلاحية القسم: الخادم يحصره في شعبه */
  alsoTeacher?: boolean
}
export interface NavGroup { title: string; items: NavItem[] }

// نفس القائمة المقترحة في التحليل
const STORE_NAV: NavGroup[] = [
  { title: 'الرئيسية', items: [
    { label: 'لوحة التحكم', to: '/', module: 'dashboard', icon: LayoutDashboard },
    { label: 'جميع الإجراءات', to: '/actions', module: '*', icon: Zap },
    { label: 'مساحة العمل المتعددة', to: '/workspace', module: 'dashboard', icon: LayoutGrid },
    { label: 'الاعتمادات', to: '/approvals', module: '*', icon: CheckCheck },
    { label: 'تحليل الإدارة', to: '/analytics', module: 'analytics', icon: PieChart },
  ] },
  { title: 'المخزون', items: [
    { label: 'المنتجات', to: '/products', module: 'products', icon: Package },
    { label: 'التصنيفات', to: '/categories', module: 'categories', icon: Tags },
    { label: 'المخزن الرئيسي', to: '/inventory/main', module: 'inventory', icon: Warehouse, scope: 'all' },
    { label: 'مخزون الفروع', branchLabel: 'مخزون فرعي', to: '/inventory/branches', module: 'inventory', icon: Store },
    { label: 'التسعيرة', to: '/pricing', module: 'pricing', icon: BadgePercent },
    { label: 'قوائم الأسعار', to: '/price-lists', module: 'price_lists', icon: ListOrdered },
    { label: 'طلبات البضاعة', to: '/requests', module: 'requests', icon: ClipboardList },
    { label: 'التحويلات', to: '/transfers', module: 'transfers', icon: Truck },
    { label: 'تحويل مخزني', to: '/inventory/warehouse-transfer', module: 'transfers', icon: ArrowLeftRight, roles: ['warehouse_manager', 'super_admin', 'head_office'] },
    { label: 'الجرد', to: '/inventory/counts', module: 'stock_counts', icon: ClipboardCheck },
    { label: 'التالف والفاقد', branchLabel: 'مصروفات البضاعة (تالف، تستر، مسروق)', to: '/inventory/damaged', module: 'damaged', icon: Trash2 },
    { label: 'مخزون الأونلاين', to: '/online-stock', module: 'online_stock', icon: Globe, scope: 'all' },
    { label: 'تسويات المخزون', to: '/inventory/adjustments', module: 'stock_adjustments', icon: SlidersHorizontal },
    { label: 'الدفعات والصلاحية', to: '/inventory/batches', module: 'inventory', icon: CalendarClock },
  ] },
  { title: 'التصنيع', items: [
    { label: 'أوامر التصنيع', to: '/production', module: 'production', icon: Factory },
    { label: 'المكونات والتكلفة', to: '/production/recipes', module: 'production', icon: ListTree },
    { label: 'استهلاك المكونات', to: '/production/consumption', module: 'production', icon: Scale },
  ] },
  { title: 'المشتريات', items: [
    { label: 'الموردون', to: '/suppliers', module: 'suppliers', icon: Building2 },
    { label: 'أوامر الشراء', to: '/purchase-orders', module: 'purchase_orders', icon: PackagePlus },
    { label: 'النواقص', to: '/purchase-orders/reorder', module: 'purchase_orders', action: 'create', icon: PackageSearch },
    { label: 'فواتير المشتريات', to: '/purchases', module: 'purchases', icon: Receipt },
    { label: 'فواتير الموردين (خدمات)', to: '/supplier-bills', module: 'supplier_bills', icon: FileSpreadsheet },
  ] },
  { title: 'المبيعات', items: [
    { label: 'نقطة البيع', to: '/pos', module: 'pos', icon: ShoppingCart },
    { label: 'فاتورة جملة', to: '/wholesale/new', module: 'wholesale_sales', action: 'create', icon: Receipt },
    { label: 'عروض الأسعار وأوامر البيع', to: '/sales-orders', module: 'sales_orders', icon: FileSignature },
    { label: 'الفواتير', to: '/sales', module: 'sales', icon: FileText },
    { label: 'سندات التسليم', to: '/deliveries', module: 'deliveries', icon: Truck },
    { label: 'المندوبون وخطوط التوزيع', to: '/routes', module: 'routes', icon: Route },
    { label: 'العملاء', to: '/customers', module: 'customers', icon: Users },
    { label: 'التحصيل من العملاء', to: '/collections', module: 'collections', icon: Collect },
    { label: 'المرتجعات', to: '/returns', module: 'returns', icon: RotateCcw },
    { label: 'الاستبدال', to: '/exchanges', module: 'exchanges', icon: Repeat },
    { label: 'الورديات', to: '/shifts', module: 'shifts', icon: Clock },
    { label: 'الهدايا', to: '/gifts', module: 'gifts', icon: Gift },
    { label: 'أذونات البوثات', to: '/kiosk-permits', module: 'kiosk_permits', icon: Tent },
  ] },
  { title: 'المالية', items: [
    { label: 'المصروفات', to: '/expenses', module: 'expenses', icon: Wallet },
    { label: 'الإيرادات الأخرى', to: '/other-income', module: 'income', icon: Banknote },
    { label: 'سندات القبض والصرف', to: '/vouchers', module: 'vouchers', icon: FileCheck },
    { label: 'الشيكات', to: '/cheques', module: 'cheques', icon: Ticket },
    { label: 'ورقة الملاحظات', to: '/notes', module: 'notes', icon: StickyNote },
    { label: 'إشعارات مدينة ودائنة', to: '/party-notes', module: 'party_notes', icon: StickyNote },
    { label: 'التحويل بين الصناديق والبنوك', to: '/fund-transfers', module: 'fund_transfers', icon: ArrowLeftRight },
    { label: 'العُهد وتسويتها', to: '/custody', module: 'custody', icon: Briefcase },
    { label: 'القروض', to: '/loans', module: 'loans', icon: HandCoins },
    { label: 'الديون المعدومة والمخصص', to: '/bad-debts', module: 'bad_debts', icon: FileWarning },
    { label: 'الإقرار الضريبي والزكاة', to: '/zakat-vat', module: 'vat_returns', icon: PiggyBank },
    { label: 'العملات وأسعار الصرف', to: '/currencies', module: 'currencies', icon: Coins },
    { label: 'الصندوق وطرق الدفع', to: '/cashbox', module: 'cashbox', icon: Landmark },
    { label: 'حسابات الفروع والتسويات', branchLabel: 'حساب الفرع والتوريد', to: '/branch-accounts', module: 'branch_accounts', icon: Scale },
    { label: 'الضرائب', to: '/taxes', module: 'taxes', icon: Percent },
    { label: 'الأرباح والخسائر', to: '/profit-loss', module: 'profit_loss', icon: TrendingUp, roles: ['super_admin', 'accountant'] },
  ] },
  { title: 'المحاسبة', items: [
    { label: 'الدليل المحاسبي', to: '/accounting/chart', module: 'accounting', icon: ListTree },
    { label: 'القيود اليومية', to: '/accounting/journal', module: 'accounting', icon: BookOpen },
    { label: 'دفتر الأستاذ', to: '/accounting/ledger', module: 'accounting', icon: BookCopy },
    { label: 'ميزان المراجعة', to: '/accounting/trial-balance', module: 'accounting', icon: Calculator },
    { label: 'الميزانية العمومية', to: '/accounting/balance-sheet', module: 'accounting', icon: FileBarChart },
    { label: 'مراكز التكلفة', to: '/accounting/cost-centers', module: 'accounting', icon: Network },
    { label: 'القيد الافتتاحي', to: '/accounting/opening', module: 'accounting', icon: BookMarked },
    { label: 'مسودات القيود', to: '/accounting/drafts', module: 'accounting', icon: PenLine },
    { label: 'القيود الدورية', to: '/accounting/recurring', module: 'accounting', icon: RefreshCw },
    { label: 'المصروفات المقدمة والإيرادات المؤجلة', to: '/accounting/amortization', module: 'amortization', icon: CalendarRange },
    { label: 'التسوية البنكية', to: '/accounting/bank-reconciliation', module: 'accounting', icon: CheckCheck },
    { label: 'السنوات المالية والإقفال', to: '/accounting/fiscal-years', module: 'accounting', icon: CalendarCheck },
  ] },
  { title: 'التقارير المالية', items: [
    { label: 'التدفقات النقدية', to: '/accounting/cash-flow', module: 'accounting', icon: Droplets },
    { label: 'أعمار الديون', to: '/accounting/aging', module: 'accounting', icon: Hourglass },
    { label: 'تقرير مراكز التكلفة', to: '/accounting/cost-center-report', module: 'accounting', icon: PieChart },
    { label: 'كشف حساب طرف', to: '/accounting/party-statement', module: 'accounting', icon: Contact },
  ] },
  { title: 'الأصول والموازنات', items: [
    { label: 'الأصول الثابتة', to: '/fixed-assets', module: 'fixed_assets', icon: Building },
    { label: 'الموازنات', to: '/budgets', module: 'budgets', icon: Target },
  ] },
  { title: 'الموظفون', items: [
    { label: 'الموظفون', to: '/employees', module: 'employees', icon: UserCog },
    { label: 'الرواتب', to: '/payroll', module: 'payroll', icon: BadgeDollarSign },
    { label: 'العمولات', to: '/commissions', module: 'commissions', icon: Gift },
    { label: 'الحضور والانصراف', to: '/hr/attendance', module: '*', icon: Fingerprint },
    { label: 'الإجازات', to: '/hr/leaves', module: '*', icon: Plane },
    { label: 'الشكاوى', to: '/hr/complaints', module: '*', icon: MessageSquareWarning },
  ] },
  { title: 'التقارير', items: [{ label: 'التقارير', to: '/reports', module: 'reports', icon: BarChart3 }] },
  { title: 'الإدارة', items: [
    { label: 'الفروع', to: '/branches', module: 'branches', icon: GitBranch, scope: 'all' },
    { label: 'المستخدمون', to: '/users', module: 'users', icon: ShieldCheck },
    { label: 'الأدوار والصلاحيات', to: '/roles', module: 'roles', icon: KeyRound },
    { label: 'سجل العمليات', to: '/audit-log', module: 'audit', icon: ScrollText },
    { label: 'فصل المهام', to: '/sod', module: 'sod', icon: ShieldCheck, scope: 'all' },
    { label: 'الأجهزة وسجل الدخول', to: '/security', module: 'users', icon: ShieldAlert, scope: 'all' },
    { label: 'الإشعارات', to: '/notifications', module: '*', icon: Bell },
    { label: 'استيراد من Excel', to: '/import', module: 'products', action: 'update', icon: FileUp },
    { label: 'الإعدادات', to: '/settings', module: 'settings', icon: Settings },
  ] },
]

// نسخة المدارس: أقسام المدرسة أولاً، ثم المالية والمخزون من النظام نفسه دون شاشات البيع
const SCHOOL_GROUPS: NavGroup[] = [
  { title: 'الرئيسية', items: [
    { label: 'الرئيسية', to: '/', module: '*', icon: LayoutDashboard },
    { label: 'الاعتمادات', to: '/approvals', module: '*', icon: CheckCheck },
  ] },
  { title: 'الطلاب', items: [
    { label: 'الطلاب', to: '/school/students', module: 'students', icon: GraduationCap },
    { label: 'القبول', to: '/school/admissions', module: 'admissions', icon: UserPlus },
    { label: 'الحضور والاستئذان', to: '/school/attendance', module: 'attendance_students', icon: ClipboardCheck, alsoTeacher: true },
    { label: 'السلوك والعيادة', to: '/school/care', module: 'behavior', icon: HeartPulse },
    { label: 'النقل المدرسي', to: '/school/transport', module: 'transport', icon: Bus },
    { label: 'استيراد الطلاب', to: '/school/import', module: 'students', action: 'create', icon: FileUp },
  ] },
  { title: 'التعليم', items: [
    { label: 'الجدول الدراسي', to: '/school/timetable', module: 'timetable', icon: CalendarRange, alsoTeacher: true },
    { label: 'الواجبات', to: '/school/assignments', module: 'assignments', icon: NotebookPen, alsoTeacher: true },
    { label: 'الدرجات والنتائج', to: '/school/marks', module: 'marks', icon: Award, alsoTeacher: true },
    { label: 'الإعداد الدراسي', to: '/school/setup', module: 'academic', icon: School },
  ] },
  { title: 'الرسوم', items: [
    { label: 'أولياء الأمور والتحصيل', to: '/school/guardians', module: 'guardians', icon: UsersRound },
    { label: 'الرسوم والخطط', to: '/school/fees', module: 'fees', icon: Fees },
  ] },
]
/** القائمة حسب النشاط. ما أوقفه المدير تخفيه الصلاحية (can)، فإن فعّل قسماً من نشاط آخر ظهر هنا */
export function navFor(activity: Activity | undefined, off: string[] = []): NavGroup[] {
  if (activity !== 'school') return [...STORE_NAV, ...SCHOOL_GROUPS.slice(1)]
  // أولياء الأمور هم عملاء المدرسة، فشاشة العملاء تظهر فقط إن فُعّل البيع
  const hide = off.includes('sales') ? ['/customers', '/import'] : []
  return [...SCHOOL_GROUPS, ...STORE_NAV.slice(1).map((g) => ({ ...g, items: g.items.filter((i) => !hide.includes(i.to)) }))]
}
