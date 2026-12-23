import { Link } from 'react-router-dom'
import { useNeedsSetup } from './useNeedsSetup'

/** تنبيه أعلى شاشات الدخول: نظام جديد بلا مستخدمين، أو تعذر الاتصال */
export function SetupNotice() {
  const setup = useNeedsSetup()
  if (setup.data === true) return (
    <div className="rounded-xl border border-gold-300 bg-gold-50 p-3 text-sm text-gold-800">
      النظام جديد ولا يوجد مستخدمون. <Link to="/setup" className="font-bold underline">أنشئ حساب مدير النظام</Link>
    </div>)
  if (setup.isError) return (
    <div className="rounded-xl border border-red-200 bg-red-50 p-3 text-sm text-red-800">
      تعذر الاتصال بقاعدة البيانات. تأكد من: ١) مفاتيح <b dir="ltr">.env</b> ٢) تشغيل ملفات SQL (راجع README).
    </div>)
  return null
}
