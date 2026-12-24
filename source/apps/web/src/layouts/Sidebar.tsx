import { useEffect, useMemo, useState } from 'react'
import { NavLink, useLocation } from 'react-router-dom'
import clsx from 'clsx'
import { ChevronDown, X } from 'lucide-react'
import { navFor } from './nav.config'
import { usePermission } from '@/hooks/usePermission'
import { useCompany } from '@/hooks/useLookups'
import { useAuth } from '@/store/auth.store'
import { ActivitySwitch } from './ActivitySwitch'
import { CompanyMark } from '@/components/shared/CompanyMark'

export function Sidebar({ open, onClose }: { open: boolean; onClose: () => void }) {
  const { can, seesAllBranches, role } = usePermission()
  const { data: company } = useCompany()
  const profile = useAuth((s) => s.profile)
  const initial = (profile?.full_name ?? 'م').trim().charAt(0)

  // قائمة قابلة للطي: قسم الصفحة الحالية مفتوح، وقسم واحد فقط في كل مرة
  const { pathname } = useLocation()
  const nav = useMemo(() => navFor(profile?.activity, profile?.disabled_modules), [profile?.activity, profile?.disabled_modules])
  const active = nav.find((g) => g.items.some((i) => (i.to === '/' ? pathname === '/' : pathname === i.to || pathname.startsWith(`${i.to}/`))))?.title
  const [openGroup, setOpenGroup] = useState<string | null>(active ?? null)
  useEffect(() => { if (active) setOpenGroup(active) }, [active])

  return (
    <>
      {open && <div className="fixed inset-0 z-30 bg-brand-950/50 backdrop-blur-sm lg:hidden" onClick={onClose} />}
      <aside className={clsx(
        'fixed inset-y-0 start-0 z-40 flex w-[min(17rem,85vw)] flex-col lg:w-64 border-e border-gold-500/15 bg-gradient-to-b from-brand-900 via-brand-900 to-brand-950 text-cream-200 shadow-xl transition-[transform,visibility] duration-200 lg:sticky lg:top-0 lg:h-screen lg:translate-x-0',
        open ? 'visible translate-x-0' : 'invisible translate-x-full ltr:-translate-x-full lg:visible lg:!translate-x-0',
      )}>
        <div className="flex items-center justify-between px-3 pb-2 pt-4">
          {/* المستخدم الحالي: الاسم والدور والفرع */}
          <div className="flex min-w-0 flex-1 items-center gap-3 rounded-2xl border border-gold-500/20 bg-white/5 p-2.5 pe-4">
            <CompanyMark className="h-10 w-10 rounded-xl text-lg" fallback={initial} />
            <div className="min-w-0 leading-tight">
              <div className="truncate text-sm font-bold text-cream-50">{profile?.full_name ?? '—'}</div>
              <div className="truncate text-[11px] text-gold-300">{profile?.role.name}</div>
              <div className="truncate text-[10px] text-cream-400/80">{seesAllBranches ? 'كل الفروع' : profile?.branch.name}</div>
            </div>
          </div>
          <button className="ms-2 rounded-lg p-1 lg:hidden" onClick={onClose} aria-label="إغلاق"><X className="h-5 w-5" /></button>
        </div>

        <ActivitySwitch />
        <nav className="flex-1 space-y-1 overflow-y-auto px-3 py-4">
          {nav.map((g) => {
            const items = g.items.filter((i) => (i.module === '*' || can(i.module, i.action ?? 'view') || (i.alsoTeacher && role === 'teacher' && !profile?.disabled_modules?.includes(i.module))) && (!i.scope || seesAllBranches) && (!i.roles || i.roles.includes(role)))
            if (!items.length) return null
            const on = openGroup === g.title
            return (
              <div key={g.title}>
                <button type="button" aria-expanded={on} onClick={() => setOpenGroup(on ? null : g.title)}
                  className="flex w-full items-center gap-2 rounded-xl px-3 py-2.5 text-[13px] font-semibold text-gold-500/90 hover:bg-white/5">
                  <span className="h-1 w-1 rotate-45 bg-gold-500/80" /><span className="flex-1 text-start">{g.title}</span>
                  <ChevronDown aria-hidden className={clsx('h-4 w-4 transition-transform duration-200', on && 'rotate-180')} />
                </button>
                <div className={clsx('grid transition-[grid-template-rows] duration-200', on ? 'grid-rows-[1fr]' : 'grid-rows-[0fr]')}>
                  <div className={clsx('min-h-0 overflow-hidden transition-[visibility] duration-200', on ? 'visible' : 'invisible')}>
                {items.map((i) => (
                  <NavLink key={i.to} to={i.to} end={i.to === '/' || i.to === '/purchase-orders' || i.to === '/production'} onClick={onClose}
                    className={({ isActive }) => clsx('group relative flex items-center gap-3 rounded-xl px-3 py-2 text-[13.5px] transition',
                      isActive ? 'bg-gradient-to-l from-gold-500/20 to-gold-500/5 font-semibold text-gold-200 shadow-[inset_0_0_0_1px_rgba(65,186,255,.22)]' : 'text-cream-300/90 hover:bg-white/5 hover:text-cream-50')}>
                    {({ isActive }) => (<>
                      {isActive && <span className="absolute inset-y-1.5 end-0 w-1 rounded-full bg-gradient-to-b from-gold-300 to-gold-600" />}
                      <i.icon className={clsx('h-[18px] w-[18px] shrink-0', isActive ? 'text-gold-300' : 'text-cream-400/70 group-hover:text-gold-300')} /> {seesAllBranches ? i.label : i.branchLabel ?? i.label}
                    </>)}
                  </NavLink>
                ))}
                  </div>
                </div>
              </div>
            )
          })}
        </nav>
        <div className="flex items-center justify-center gap-2 border-t border-gold-500/20 px-4 py-3 text-[10px] text-cream-400/60">
          © {company?.name ?? 'تكنيك'}
        </div>
      </aside>
    </>
  )
}
