/** نظام واحد يتبدل حسب النشاط المختار عند الدخول. الأنشطة الظاهرة وأقسامها من «الإعدادات ← الأنشطة» */
export type Activity = 'general' | 'food' | 'school'
export const ACTIVITY_NAME: Record<Activity, string> = { general: 'نظام عام', food: 'مواد غذائية', school: 'مدارس' }
export const ACTIVITIES: Activity[] = ['general', 'food', 'school']
export const asActivity = (v: unknown): Activity => (v === 'food' || v === 'school' ? v : 'general')

/** النشاط المختار عند الدخول: يُحفظ في الجهاز ويُرسل مع كل طلب، والخادم يتحقق أنه مسموح لهذا الحساب */
export const ACTIVITY_KEY = 'hashim.activity'
export const chosenActivity = (): Activity | null => { try { const v = localStorage.getItem(ACTIVITY_KEY) as Activity; return ACTIVITIES.includes(v) ? v : null } catch { return null } }
export const chooseActivity = (a: Activity) => { try { localStorage.setItem(ACTIVITY_KEY, a) } catch { /* تخزين معطل: الخادم يعتمد آخر نشاط */ } }

export const BUCKET_ATTACHMENTS = 'attachments'
export const BUCKET_IMAGES = 'product-images'
export const USERS_FUNCTION = 'manage-user'

/** أدوار تخص نشاطاً دون غيره: لا تُعرض في شاشات المستخدمين والأدوار لغيره */
export const SCHOOL_ROLES = ['principal', 'academic_deputy', 'student_affairs', 'counselor', 'teacher', 'fees_accountant', 'transport_supervisor', 'storekeeper', 'guardian', 'student']
export const STORE_ROLES = ['sales_staff', 'sales_rep', 'kiosk', 'warehouse_manager']
/** guardian و student حسابات بوابة تُفتح من ملف الأسرة، فلا تظهر في أي قائمة أدوار */
export const roleFits = (code: string, a: Activity = 'general', off: string[] = []) => !['guardian', 'student'].includes(code)
  && (a === 'school' ? !STORE_ROLES.includes(code) || (code === 'sales_staff' && !off.includes('pos')) : !SCHOOL_ROLES.includes(code) || !off.includes('students'))
