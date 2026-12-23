import { Link, Navigate, useLocation } from 'react-router-dom'
import { ChevronLeft } from 'lucide-react'
import { useAuth } from '@/store/auth.store'
import { useBranding } from '@/hooks/useLookups'
import { ACTIVITIES, ACTIVITY_NAME } from '@/lib/edition'
import { ACTIVITY_INFO } from '@/components/shared/activities'
import { Skeleton } from '@/components/ui/Skeleton'
import { landingFor } from '../roles'
import { SetupNotice } from '../SetupNotice'

/** أول شاشة: اختيار النشاط، ثم الدخول بأدواره. تُتخطى إن كان للجهة نشاط واحد */
export default function ActivityPage() {
  const session = useAuth((s) => s.session); const profile = useAuth((s) => s.profile); const loc = useLocation()
  const { data, isError, isFetching } = useBranding()
  if (session && profile) return <Navigate to={profile.portal ? '/portal' : landingFor(profile.role.code, profile.activity)} replace />
  // دون اتصال ودون نسخة محفوظة تظهر كلها، والخادم يتحقق عند الدخول
  const list = data?.activities?.map((a) => a.code) ?? (isError || !isFetching ? ACTIVITIES : null)
  if (list?.length === 1) return <Navigate to={`/login/${list[0]}`} replace state={loc.state} />
  return (
    <div className="space-y-6">
      <SetupNotice />
      <div>
        <h2 className="text-[1.7rem] font-bold text-brand-800">اختر النشاط</h2>
        <div className="mt-2 h-px w-16 bg-gradient-to-l from-gold-500 to-transparent" />
        <p className="mt-3 text-sm text-brand-400">لكل نشاط أقسامه وأدوار دخوله</p>
      </div>
      {!list ? <div className="space-y-3">{[0, 1, 2].map((i) => <Skeleton key={i} className="h-20 w-full !rounded-2xl" />)}</div> :
        <nav aria-label="الأنشطة" className="space-y-3">{list.map((a) => { const { icon: Icon, desc } = ACTIVITY_INFO[a]; return (
          <Link key={a} to={`/login/${a}`} state={loc.state} className="group flex min-h-20 items-center gap-4 rounded-2xl border border-cream-300 bg-cream-50 p-4 transition hover:border-gold-400 hover:bg-surface focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-gold-400">
            <span className="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl bg-brand-800 text-gold-300"><Icon className="h-6 w-6" /></span>
            <span className="min-w-0 flex-1"><b className="block text-base text-brand-800">{ACTIVITY_NAME[a]}</b><span className="mt-0.5 block text-xs leading-5 text-brand-400">{desc}</span></span>
            <ChevronLeft aria-hidden className="h-5 w-5 shrink-0 text-brand-300 transition group-hover:text-gold-600 ltr:rotate-180" />
          </Link>) })}</nav>}
    </div>
  )
}
