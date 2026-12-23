import { GraduationCap, ShoppingBasket, Store, type LucideIcon } from 'lucide-react'
import type { Activity } from '@/lib/edition'

/** أيقونة كل نشاط ووصفه: لشاشة الدخول ومبدّل القائمة وشاشة الأنشطة */
export const ACTIVITY_INFO: Record<Activity, { icon: LucideIcon; desc: string }> = {
  general: { icon: Store, desc: 'تجزئة وجملة وفروع لأي نشاط تجاري' },
  food: { icon: ShoppingBasket, desc: 'كراتين وميزان وصلاحية ومندوبون' },
  school: { icon: GraduationCap, desc: 'طلاب ورسوم ودرجات وبوابة لولي الأمر' },
}
