import { useEffect } from 'react'
import { Outlet, useLocation } from 'react-router-dom'
import { useBranding } from '@/hooks/useLookups'
import { LangToggle } from '@/components/shared/LangToggle'
import { ThemeToggle } from '@/components/shared/ThemeToggle'

const STORE: [string, string[]] = ['إدارة الفروع والمخزون والمبيعات والحسابات والموظفين، في منصة واحدة ببساطة ودقة.', ['فروع وبوثات ومخزن رئيسي بمتابعة لحظية', 'صلاحيات دقيقة وسجل عمليات كامل', 'تقارير مالية وضريبية جاهزة للطباعة']]
const SIDE: Record<string, [string, string[]]> = {
  any: STORE, general: STORE,
  food: ['البيع بالحبة والكرتون والميزان، والمخزون بتواريخ صلاحيته، والمندوبون والتحصيل.', ['الأقرب انتهاءً يُصرف أولاً، والمنتهي لا يُباع', 'قوائم أسعار للجملة والتجزئة', 'خطوط توزيع وتحصيل للمندوبين']],
  school: ['الطلاب والرسوم والحضور والدرجات والحسابات، في منصة واحدة ببساطة ودقة.', ['بوابة لولي الأمر والطالب', 'أقساط وتحصيل بقيود محاسبية تلقائية', 'حضور ودرجات وشهادات من الجوال']],
}

/** شاشة الدخول: منصّة داكنة بعلامة تكنيك، ونموذج على سطح هادئ.
 *  اللوحة الداكنة ثابتة في الوضعين؛ جهة النموذج تتبع الوضع. */
export function AuthLayout() {
  const { data: company } = useBranding()
  const name = company?.name || 'تكنيك'; const at = useLocation().pathname.split('/')[2]
  const [lead, points] = SIDE[at ?? ''] ?? SIDE.any
  useEffect(() => { document.title = name }, [name])

  return (
    <div className="grid min-h-screen lg:grid-cols-[1.08fr_1fr]">
      {/* منصّة الهوية */}
      <aside className="relative hidden overflow-hidden bg-brand-950 text-cream-100 lg:flex lg:flex-col lg:justify-between lg:p-12">
        <div className="pointer-events-none absolute inset-0 bg-[radial-gradient(900px_600px_at_70%_45%,rgba(65,186,255,.16),transparent_62%),linear-gradient(160deg,#132549_0%,#0d1a36_55%,#08101f_100%)]" />
        <img src="/branding/mark.png" alt="" className="pointer-events-none absolute -end-[14%] top-1/2 w-[85%] -translate-y-1/2 opacity-[.08]" />
        <div className="pointer-events-none absolute inset-y-0 start-0 w-px bg-gradient-to-b from-transparent via-gold-500/50 to-transparent" />

        <header className="relative">
          <img src="/branding/logo-dark.png" alt={name} className="h-16 w-auto" />
        </header>


        <div className="relative max-w-lg">
          <h1 className="text-[3.4rem] font-bold leading-[1.15] text-cream-50">
            <span className="text-gold-300">{name}</span>
          </h1>
          <div className="my-6 h-px w-28 bg-gradient-to-l from-gold-400 to-transparent" />
          <p className="max-w-sm text-[15px] leading-8 text-cream-300/90">
            {lead}
          </p>
          <ul className="mt-9 space-y-3 text-sm text-cream-200">
            {points.map((t) => (
              <li key={t} className="flex items-center gap-3"><span className="h-1.5 w-1.5 rotate-45 bg-gold-400" />{t}</li>
            ))}
          </ul>
        </div>

        <footer className="relative text-xs text-cream-400/60">© {new Date().getFullYear()} {name}</footer>
      </aside>

      {/* النموذج */}
      <main className="relative flex items-center justify-center bg-cream-100 p-5 sm:p-10">
        <div className="absolute end-4 top-4 flex items-center gap-1 sm:end-8 sm:top-6">
          <ThemeToggle /><LangToggle />
        </div>
        <div className="w-full max-w-xl py-10">
          <div className="mb-7 text-center lg:hidden">
            <img src="/branding/logo-light.png" alt={name} className="mx-auto h-16 w-auto dark:hidden" />
            <img src="/branding/logo-dark.png" alt={name} className="mx-auto hidden h-16 w-auto dark:block" />
          </div>
          <div className="card p-6 shadow-lux sm:p-9">
            <Outlet />
          </div>
        </div>
      </main>
    </div>
  )
}
