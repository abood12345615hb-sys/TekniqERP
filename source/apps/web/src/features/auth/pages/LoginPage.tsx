import { useState } from 'react'
import { Link, Navigate, useLocation, useNavigate, useParams } from 'react-router-dom'
import { useForm } from 'react-hook-form'
import { z } from 'zod'
import { zodResolver } from '@hookform/resolvers/zod'
import { Check, Eye, EyeOff, Lock, User } from 'lucide-react'
import clsx from 'clsx'
import { Button } from '@/components/ui/Button'
import { Field, Input } from '@/components/ui/Field'
import { useAuth } from '@/store/auth.store'
import { errMsg } from '@/lib/errors'
import { useBranding } from '@/hooks/useLookups'
import { cardsFor, landingFor } from '../roles'
import { SetupNotice } from '../SetupNotice'
import { ACTIVITIES, ACTIVITY_NAME, chosenActivity, type Activity } from '@/lib/edition'
import { ACTIVITY_INFO } from '@/components/shared/activities'

const schema = z.object({
  identifier: z.string().min(2, 'أدخل اسم المستخدم أو رقم الهاتف'),
  password: z.string().min(6, 'كلمة المرور 6 أحرف على الأقل'),
})
type Form = z.infer<typeof schema>

const LAST_ROLE_KEY = 'hashim.lastRole'

export default function LoginPage() {
  const activity = useParams().activity as Activity
  // مفتاح مستقل لكل نشاط: الدور والحقول لا تنتقل بين الأنشطة
  return ACTIVITIES.includes(activity) ? <LoginForm key={activity} activity={activity} /> : <Navigate to="/login" replace />
}

function LoginForm({ activity }: { activity: Activity }) {
  const signIn = useAuth((s) => s.signIn)
  const session = useAuth((s) => s.session)
  const profile = useAuth((s) => s.profile)
  const nav = useNavigate()
  const loc = useLocation() as any
  const [role, setRole] = useState<string>(() => localStorage.getItem(`${LAST_ROLE_KEY}.${activity}`) ?? '')
  const [show, setShow] = useState(false)
  const [error, setError] = useState('')
  const shown = useBranding().data?.activities
  // العودة للصفحة السابقة فقط إن كانت من نفس النشاط
  const [from] = useState<string | undefined>(() => (chosenActivity() === activity ? loc.state?.from : undefined))
  const { register, handleSubmit, formState: { errors, isSubmitting } } = useForm<Form>({ resolver: zodResolver(schema) })

  if (session && profile) return <Navigate to={profile.portal ? '/portal' : from ?? landingFor(profile.role.code, profile.activity)} replace />

  if (shown && !shown.some((a) => a.code === activity)) return <Navigate to="/login" replace />

  const cards = cardsFor(activity, shown?.find((a) => a.code === activity)?.pos)
  const Icon = ACTIVITY_INFO[activity].icon
  const selected = cards.find((r) => r.code === role)

  const onSubmit = async (v: Form) => {
    if (!selected) return setError('اختر دور الدخول أولاً')
    setError('')
    try {
      await signIn(v.identifier, v.password, role, activity)
      localStorage.setItem(`${LAST_ROLE_KEY}.${activity}`, role)
      nav(from ?? landingFor(role, activity), { replace: true })
    } catch (e) {
      setError(errMsg(e))
    }
  }

  return (
    <>
    <form onSubmit={handleSubmit(onSubmit)} className="space-y-6">
      <SetupNotice />
      <div>
        {(shown?.length ?? 2) > 1 && (
          <div className="mb-5 flex items-center gap-3 rounded-2xl border border-cream-300 bg-cream-50 p-2.5">
            <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-brand-800 text-gold-300"><Icon className="h-5 w-5" /></span>
            <b className="min-w-0 flex-1 truncate text-sm text-brand-800">{ACTIVITY_NAME[activity]}</b>
            <Link to="/login" state={loc.state} className="flex min-h-10 items-center rounded-xl px-3 text-sm font-semibold text-gold-700 hover:bg-cream-200">تغيير النشاط</Link>
          </div>)}
        <h2 className="text-[1.7rem] font-bold text-brand-800">مرحباً بعودتك</h2>
        <div className="mt-2 h-px w-16 bg-gradient-to-l from-gold-500 to-transparent" />
        <p className="mt-3 text-sm text-brand-400">اختر دورك ثم أدخل بيانات الدخول</p>
      </div>

      {/* اختيار الدور */}
      <div>
        <div className="mb-2 text-xs font-semibold text-brand-600">الدخول بصفة</div>
        <div className="grid grid-cols-2 gap-2.5 sm:grid-cols-3">
          {cards.map((r) => {
            const on = role === r.code
            return (
              <button key={r.code} type="button" onClick={() => { setRole(r.code); setError('') }}
                className={clsx('relative rounded-2xl border p-3 text-start transition',
                  on ? 'border-gold-500 bg-gradient-to-br from-gold-50 to-cream-100 shadow-gold ring-2 ring-gold-300/60'
                     : 'border-cream-300 bg-cream-50 hover:border-gold-300 hover:bg-surface')}>
                {on && <span className="absolute end-2 top-2 flex h-5 w-5 items-center justify-center rounded-full bg-gold-500 text-white"><Check className="h-3 w-3" /></span>}
                <span className={clsx('mb-2 flex h-9 w-9 items-center justify-center rounded-xl', on ? 'bg-brand-800 text-gold-300' : 'bg-cream-200 text-brand-600')}>
                  <r.icon className="h-[18px] w-[18px]" />
                </span>
                <div className={clsx('text-[13px] font-bold leading-tight', on ? 'text-brand-800' : 'text-brand-700')}>{r.name}</div>
                <div className="mt-0.5 text-[11px] text-brand-300">{r.desc}</div>
              </button>
            )
          })}
        </div>
      </div>

      {/* بيانات الدخول */}
      <div className="space-y-4">
        <Field label={role === 'guardian' ? 'رقم الجوال المسجل في المدرسة' : role === 'student' ? 'رقم الطالب' : 'اسم المستخدم أو رقم الهاتف'} error={errors.identifier?.message}>
          <div className="relative">
            <User className="pointer-events-none absolute start-3 top-3 h-4 w-4 text-gold-600" />
            <Input className="ps-10" autoComplete="username" placeholder={role === 'guardian' ? 'رقم الجوال' : role === 'student' ? 'رقم الطالب' : activity === 'school' ? 'اسم المستخدم' : 'مثال: sales.riyadh'} {...register('identifier')} />
          </div>
        </Field>
        <Field label="كلمة المرور" error={errors.password?.message}>
          <div className="relative">
            <Lock className="pointer-events-none absolute start-3 top-3 h-4 w-4 text-gold-600" />
            <Input className="px-10" type={show ? 'text' : 'password'} autoComplete="current-password" {...register('password')} />
            <button type="button" tabIndex={-1} onClick={() => setShow(!show)} className="absolute end-3 top-3 text-brand-300 hover:text-brand-600">
              {show ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
            </button>
          </div>
        </Field>
      </div>

      {error && <div className="rounded-xl border border-red-200 bg-red-50 p-3 text-sm text-red-800">{error}</div>}

      <Button type="submit" variant="gold" size="lg" className="w-full" arrow loading={isSubmitting}>
        {selected ? `دخول كـ ${selected.name}` : 'تسجيل الدخول'}
      </Button>
      <div className="text-center"><Link to="/forgot-password" className="text-sm font-medium text-gold-700 hover:underline">نسيت كلمة المرور؟</Link></div>
    </form>
    </>
  )
}
