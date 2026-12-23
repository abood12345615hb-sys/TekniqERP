import { hasPermission } from '@/lib/permissions'
import { create } from 'zustand'
import { isNetworkError } from '@/lib/offline'
import { errMsg } from '@/lib/errors'
import type { Session } from '@supabase/supabase-js'
import { supabase } from '@/lib/supabase'
import { toLatinDigits } from '@/lib/digits'
import { ACTIVITY_KEY, asActivity, chooseActivity, chosenActivity, type Activity } from '@/lib/edition'
import { deviceLabel, devicePlatform, getDeviceId } from '@/lib/device'

export interface Profile {
  id: string
  full_name: string
  branch_id: string
  role_id: string
  employee_id: string | null
  is_active: boolean
  role: { code: string; name: string; all_branches: boolean }
  branch: { name: string; type: string }
  /** أقسام أوقفها قالب النشاط */
  disabled_modules?: string[]
  activity?: Activity
  /** الأنشطة التي يحق له دخولها: أكثر من واحد يُظهر مبدّل النشاط */
  activities?: Activity[]
  /** نشاط الحساب المسجل في ملفه. فارغ = كل الأنشطة */
  home_activity?: Activity | null
  /** حساب بوابة (ولي أمر أو طالب) وليس موظفاً: لا يصل إلا إلى /portal */
  portal?: { kind: 'guardian' | 'student'; guardian_id: string | null; student_id: string | null; name: string; school: { name: string; logo_url: string | null; phone: string | null } | null }
}

interface AuthState {
  session: Session | null
  profile: Profile | null
  permissions: Set<string>
  loading: boolean
  /** حالة هذا الجهاز لدى الإدارة: trusted | pending (بانتظار الموافقة) | blocked (محظور) */
  deviceStatus: 'trusted' | 'pending' | 'blocked' | null
  registerSession: (event: 'login' | 'resume') => Promise<void>
  init: () => Promise<void>
  signIn: (identifier: string, password: string, expectedRole?: string, activity?: Activity) => Promise<void>
  /** تبديل النشاط بنفس الحساب دون خروج. بلا قيمة: يعيد قراءة أقسام النشاط الحالي */
  switchActivity: (a?: Activity) => Promise<void>
  signOut: () => Promise<void>
  can: (module: string, action?: string) => boolean
}

// اسم المستخدم/الهاتف يتحول إلى بريد داخلي (انظر ملاحظة ملف SQL)
const PORTAL_ROLES = ['guardian', 'student']
const toEmail = (id: string, role?: string) => {
  if (role && PORTAL_ROLES.includes(role)) return `${toLatinDigits(id).toLowerCase().replace(/[^a-z0-9]/g, '')}@portal.tekniq.local`
  return id.includes('@') ? id.trim() : `${id.trim().toLowerCase()}@tekniq.local`
}

let initialized = false

// نسخة محلية من الملف والصلاحيات: تسمح بفتح نقطة البيع دون اتصال بعد آخر دخول ناجح
const PKEY = (uid: string) => `hashim.profile.${uid}`
function cachedProfile(uid: string) {
  try {
    const c = JSON.parse(localStorage.getItem(PKEY(uid)) ?? 'null')
    return c ? { profile: c.profile as Profile, permissions: new Set<string>(c.perms) } : null
  } catch { return null }
}

async function loadProfile(uid: string, activity?: Activity) {
  try {
    const r = await loadProfileRemote(uid, activity)
    try { localStorage.setItem(PKEY(uid), JSON.stringify({ profile: r.profile, perms: [...r.permissions] })) } catch { /* ممتلئ */ }
    return r
  } catch (e) {
    const c = isNetworkError(e) ? cachedProfile(uid) : null
    if (c) return c
    throw e
  }
}

/** يثبّت النشاط في الخادم ويعيد أقسامه. دون طلب صريح: النشاط المحفوظ في الجهاز إن بقي مسموحاً، وإلا ما يختاره الخادم */
async function enterActivity(want?: Activity) {
  const saved = chosenActivity()
  let r = await supabase.rpc('fn_enter_activity', { p_code: want ?? saved })
  if (r.error && !want && saved && /ACTIVITY_NOT_ALLOWED/.test(r.error.message)) r = await supabase.rpc('fn_enter_activity', { p_code: null })
  if (r.error) throw isNetworkError(r.error) ? r.error : new Error(errMsg(r.error))
  const d = r.data as { code: Activity; disabled_modules: string[]; allowed: Activity[] }
  chooseActivity(d.code)
  return { activity: asActivity(d.code), disabled_modules: d.disabled_modules ?? [], activities: d.allowed ?? [] }
}

async function loadProfileRemote(uid: string, want?: Activity) {
  const { data: p, error } = await supabase
    .from('profiles')
    .select('*, role:roles(code,name,all_branches), branch:branches(name,type)')
    .eq('id', uid)
    .maybeSingle()
  if (error && isNetworkError(error)) throw error
  const act = error || (p && !p.is_active) ? null : await enterActivity(want)
  if (!p && !error) {
    const { data: m, error: e2 } = await supabase.rpc('my_portal')
    if (e2 && isNetworkError(e2)) throw e2
    if (m) return { permissions: new Set<string>(), profile: { id: uid, full_name: m.name ?? '', branch_id: '', role_id: '', employee_id: null, is_active: true, portal: m, activity: 'school', activities: ['school'], disabled_modules: [],
      role: { code: m.kind, name: m.kind === 'guardian' ? 'ولي الأمر' : 'الطالب', all_branches: false }, branch: { name: m.school?.name ?? '', type: '' } } as Profile }
  }
  if (error || !p) throw new Error('لا يوجد ملف مستخدم مرتبط بهذا الحساب')
  if (!p.is_active) throw new Error('هذا الحساب موقوف')

  const { data: rp } = await supabase
    .from('role_permissions')
    .select('permission:permissions(module,action)')
    .eq('role_id', p.role_id)
  const perms = new Set<string>(
    (rp ?? []).map((r: any) => `${r.permission?.module}:${r.permission?.action}`),
  )
  // صلاحيات خاصة بهذا المستخدم: grant تضيف، deny تسحب (نفس منطق has_permission في الخادم)
  const { data: up } = await supabase.from('user_permissions').select('effect, permission:permissions(module,action)').eq('user_id', uid)
  ;(up ?? []).forEach((r: any) => {
    const k = `${r.permission?.module}:${r.permission?.action}`
    if (r.effect === 'grant') perms.add(k); else perms.delete(k)
  })
  return { profile: { ...p, home_activity: p.activity, ...act } as Profile, permissions: perms }
}

export const useAuth = create<AuthState>((set, get) => ({
  session: null,
  profile: null,
  permissions: new Set(),
  loading: true,
  deviceStatus: null,

  registerSession: async (event) => {
    if (get().profile?.portal) return   // أجهزة أولياء الأمور لا تخضع لاعتماد الإدارة
    try {
      const { data, error } = await supabase.rpc('fn_register_session', { p_device_id: getDeviceId(), p_platform: devicePlatform(), p_label: deviceLabel(), p_event: event })
      if (!error && data) set({ deviceStatus: (data as any).status })
    } catch { /* دون اتصال: يُعاد التسجيل لاحقاً */ }
  },

  init: async () => {
    if (initialized) return
    initialized = true
    // نافذة أخرى في نفس الجهاز بدّلت النشاط: تُحدَّث هذه حتى لا تعرض أقسام نشاط وترسل باسم آخر
    window.addEventListener('storage', (e) => { const p = get().profile; if (e.key === ACTIVITY_KEY && p && !p.portal && e.newValue && e.newValue !== p.activity) window.location.assign('/') })
    try {
      // مهلة 10 ثوانٍ حتى لا يبقى التطبيق معلّقاً إن تعذّر الوصول إلى Supabase
      const { data } = await Promise.race([
        supabase.auth.getSession(),
        new Promise<never>((_, rej) => setTimeout(() => rej(new Error('auth timeout')), 10000)),
      ])
      if (data.session) {
        try {
          const { profile, permissions } = await loadProfile(data.session.user.id)
          set({ session: data.session, profile, permissions })
          void get().registerSession('resume')
        } catch (e) {
          if (!isNetworkError(e)) await supabase.auth.signOut().catch(() => {})
        }
      }
    } catch (e) {
      console.error('[auth.init]', e)
    } finally {
      set({ loading: false })
    }

    supabase.auth.onAuthStateChange(async (event, session) => {
      if (event === 'SIGNED_OUT') set({ session: null, profile: null, permissions: new Set(), deviceStatus: null })
      else if (event === 'TOKEN_REFRESHED' && session) set({ session })
    })
  },

  signIn: async (identifier, password, expectedRole, activity) => {
    const { data, error } = await supabase.auth.signInWithPassword({ email: toEmail(identifier, expectedRole), password })
    if (error) throw error
    try {
      const { profile, permissions } = await loadProfile(data.user.id, activity)
      // الدخول حسب الدور: يجب أن يطابق دور الحساب الدور المختار في الشاشة
      if (expectedRole && profile.role.code !== expectedRole) {
        throw new Error(`الدور المختار لا يطابق حسابك. دور حسابك هو «${profile.role.name}». اختر الدور الصحيح.`)
      }
      set({ session: data.session, profile, permissions })
      await get().registerSession('login')
    } catch (e) {
      await supabase.auth.signOut()
      throw e
    }
  },

  switchActivity: async (a) => {
    const act = await enterActivity(a)
    const { session, profile, permissions } = get()
    if (!session || !profile) return
    const next = { ...profile, ...act }
    try { localStorage.setItem(PKEY(session.user.id), JSON.stringify({ profile: next, perms: [...permissions] })) } catch { /* ممتلئ */ }
    set({ profile: next })
  },

  signOut: async () => {
    const uid = get().session?.user.id
    if (uid) try { localStorage.removeItem(PKEY(uid)) } catch { /* */ }
    try { await supabase.rpc('fn_log_event', { p_action: 'logout', p_module: 'security' }) } catch { /* دون اتصال */ }
    await supabase.auth.signOut()
    set({ session: null, profile: null, permissions: new Set(), deviceStatus: null })
  },

  can: (module, action = 'view') => {
    const { profile, permissions } = get()
    return hasPermission(profile, permissions, module, action)
  },
}))
