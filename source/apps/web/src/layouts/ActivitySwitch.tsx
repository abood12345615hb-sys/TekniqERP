import { useState } from 'react'
import clsx from 'clsx'
import { useAuth } from '@/store/auth.store'
import { ACTIVITY_NAME, type Activity } from '@/lib/edition'
import { ACTIVITY_INFO } from '@/components/shared/activities'
import { toast } from '@/store/toast.store'
import { errMsg } from '@/lib/errors'

/** مبدّل النشاط بنفس الحساب: لمدير النظام ولمن له أكثر من نشاط */
export function ActivitySwitch() {
  const profile = useAuth((s) => s.profile); const switchTo = useAuth((s) => s.switchActivity); const [busy, setBusy] = useState<Activity | null>(null)
  if ((profile?.activities?.length ?? 0) < 2) return null
  const go = async (a: Activity) => {
    if (a === profile!.activity || busy) return
    setBusy(a)
    try { await switchTo(a); window.location.assign('/') }   // تحميل جديد: لا تبقى بيانات نشاط على شاشة نشاط آخر
    catch (e) { toast.error(errMsg(e)); setBusy(null) }
  }
  return (
    <div role="group" aria-label="النشاط" className="mx-3 flex gap-1 rounded-xl bg-white/5 p-1">
      {profile!.activities!.map((a) => { const Icon = ACTIVITY_INFO[a].icon; const on = a === profile!.activity; return (
        <button key={a} type="button" aria-pressed={on} disabled={!!busy} onClick={() => void go(a)}
          className={clsx('flex min-h-12 min-w-0 flex-1 flex-col items-center justify-center gap-1 rounded-lg px-1 text-[11px] font-semibold transition', on ? 'bg-gold-500/20 text-gold-200' : 'text-cream-300/80 hover:bg-white/5 hover:text-cream-50', busy === a && 'animate-pulse')}>
          <Icon className="h-4 w-4" /><span className="truncate">{ACTIVITY_NAME[a]}</span>
        </button>) })}
    </div>
  )
}
