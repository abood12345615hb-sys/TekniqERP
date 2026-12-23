import { createClient } from '@supabase/supabase-js'
import { env, envReady } from './env'
import { getDeviceId } from './device'
import { chosenActivity } from './edition'

// النشاط المختار مع طلبات البيانات فقط (دوال الحافة والتخزين تعتمد آخر نشاط محفوظ في الخادم)
const withActivity: typeof fetch = (input, init) => {
  const a = chosenActivity(); const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url
  if (!a || !url.includes('/rest/v1/')) return fetch(input, init)
  const headers = new Headers(init?.headers); headers.set('x-activity', a)
  return fetch(input, { ...init, headers })
}

// عند غياب المفاتيح نستخدم قيماً مؤقتة حتى لا ينهار التطبيق، وتظهر شاشة تعليمات الإعداد (EnvMissing)
export const supabase = createClient(
  envReady ? env.supabaseUrl : 'http://localhost:54321',
  envReady ? env.supabaseAnonKey : 'missing-anon-key',
  {
    auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true },
    // معرّف الجهاز مع كل طلب: يسجله الخادم في سجل التدقيق ويتحقق منه (الأجهزة المحظورة/غير المعتمدة)
    global: { headers: { 'x-device-id': getDeviceId() }, fetch: withActivity },
  },
)

// لتفعيل الأنواع الكاملة: npm run gen:types ثم createClient<Database>(...)
