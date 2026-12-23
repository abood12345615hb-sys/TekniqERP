// Edge Function: إدارة حسابات المستخدمين (إعداد أول مدير / إنشاء / إعادة تعيين كلمة المرور / إيقاف)
// تحتاج مفتاح service_role لذلك لا تعمل من الواجهة مباشرة.
// النشر:  supabase functions deploy manage-user
// المتغيرات (تُضاف تلقائياً في Supabase): SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-device-id',
}
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { ...cors, 'Content-Type': 'application/json' } })
const strong = (p: unknown) => typeof p === 'string' && p.length >= 8

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })

  const url = Deno.env.get('SUPABASE_URL')!
  const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!)
  const caller = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } },
  })

  const body = await req.json().catch(() => ({}))
  const action: string = body.action

  // 0) الإعداد الأول: إنشاء أول مدير للنظام (يعمل فقط والجدول profiles فارغ)
  if (action === 'bootstrap') {
    try {
      const { count } = await admin.from('profiles').select('id', { count: 'exact', head: true })
      if ((count ?? 0) > 0) return json({ error: 'تم إعداد النظام مسبقاً' }, 403)
      const { username, password, full_name } = body
      if (!username || !password || !strong(password) || !full_name)
        return json({ error: 'أدخل الاسم واسم المستخدم وكلمة مرور (8 أحرف على الأقل)' }, 400)

      const { data: role } = await admin.from('roles').select('id').eq('code', 'super_admin').maybeSingle()
      const { data: branch } = await admin.from('branches').select('id').order('created_at').limit(1).maybeSingle()
      if (!role || !branch) return json({ error: 'قاعدة البيانات غير مهيأة: شغّل ملفات SQL أولاً' }, 400)

      const mail = `${String(username).trim().toLowerCase()}@tekniq.local`
      const { data: created, error } = await admin.auth.admin.createUser({ email: mail, password, email_confirm: true })
      if (error || !created.user) return json({ error: error?.message ?? 'تعذر إنشاء الحساب' }, 400)
      const { error: pErr } = await admin.from('profiles').insert({
        id: created.user.id, username: String(username).trim().toLowerCase(), full_name,
        role_id: role.id, branch_id: branch.id, is_active: true,
      })
      if (pErr) { await admin.auth.admin.deleteUser(created.user.id); return json({ error: pErr.message }, 400) }
      return json({ ok: true })
    } catch (e) {
      return json({ error: String(e) }, 500)
    }
  }

  // 1) التحقق من هوية المستدعي وصلاحيته (نفس دالة RLS في قاعدة البيانات)
  const { data: u } = await caller.auth.getUser()
  if (!u.user) return json({ error: 'غير مصرح' }, 401)

  const need = action === 'create' || action === 'portal_create' ? 'create' : 'update'
  const { data: ok } = await caller.rpc('has_permission', { p_module: 'users', p_action: need })
  if (!ok) return json({ error: 'ليست لديك صلاحية على المستخدمين' }, 403)

  // هذه الدالة تعمل بمفتاح service_role فلا تحميها قيود الجداول: تُفحص هنا
  const { data: isSuper } = await caller.rpc('is_super_admin')
  const superOnly = () => json({ error: 'حساب مدير النظام لا يديره إلا مدير نظام' }, 403)

  try {
    if (action === 'reset_password' || action === 'set_active') {
      // الحساب المستهدف من مستخدمي هذا النظام فقط (المشروع قد يخدم نظاماً آخر بنفس جدول الدخول)
      const { data: target } = await admin.from('profiles').select('id, role:roles(code)').eq('id', String(body.user_id ?? '')).maybeSingle()
      if (!target) return json({ error: 'المستخدم غير موجود' }, 404)
      if ((target as any).role?.code === 'super_admin' && !isSuper) return superOnly()
    }

    // حسابات البوابة: اسم الدخول جوال ولي الأمر أو رقم الطالب
    if (action === 'portal_create' || action === 'portal_reset' || action === 'portal_active') {
      const kind = body.guardian_id ? 'guardian' : body.student_id ? 'student' : null
      if (!kind) return json({ error: 'حدد ولي الأمر أو الطالب' }, 400)
      const id = String(body[`${kind}_id`])
      // القراءة بهوية المستدعي: قيود الجداول تمنع إدارة حساب أسرة خارج فرعه
      const src = kind === 'guardian' ? caller.from('v_guardians').select('login:phone') : caller.from('students').select('login:student_no')
      const { data: owner } = await src.eq('id', id).maybeSingle()
      if (!owner) return json({ error: kind === 'guardian' ? 'ولي الأمر غير موجود' : 'الطالب غير موجود' }, 404)
      const { data: acc } = await admin.from('portal_accounts').select('id,user_id').eq('kind', kind).eq(`${kind}_id`, id).maybeSingle()

      if (action === 'portal_active') {
        if (!acc) return json({ error: 'لا يوجد حساب بوابة' }, 404)
        const { error } = await admin.from('portal_accounts').update({ is_active: !!body.active }).eq('id', acc.id)
        if (error) return json({ error: error.message }, 400)
        await admin.auth.admin.updateUserById(acc.user_id, { ban_duration: body.active ? 'none' : '876000h' })
        return json({ ok: true })
      }

      if (!strong(body.password)) return json({ error: 'كلمة المرور 8 أحرف على الأقل' }, 400)
      const login = kind === 'guardian' ? String((owner as any).login ?? '').replace(/\D/g, '') : String((owner as any).login ?? '').toLowerCase().replace(/[^a-z0-9]/g, '')
      if (login.length < (kind === 'guardian' ? 7 : 1)) return json({ error: 'سجّل جوال ولي الأمر أولاً، فهو اسم الدخول' }, 400)
      const mail = `${login}@portal.tekniq.local`

      if (action === 'portal_reset') {
        if (!acc) return json({ error: 'لا يوجد حساب بوابة' }, 404)
        const { error } = await admin.auth.admin.updateUserById(acc.user_id, { password: body.password, email: mail, email_confirm: true })
        if (error) return json({ error: /already|registered|exists/i.test(error.message) ? 'رقم الجوال مستخدم في حساب بوابة آخر' : error.message }, 400)
        return json({ ok: true, login })
      }
      if (acc) return json({ error: 'له حساب بوابة من قبل' }, 400)
      const { data: created, error } = await admin.auth.admin.createUser({ email: mail, password: body.password, email_confirm: true })
      if (error || !created.user) return json({ error: /already|registered|exists/i.test(error?.message ?? '') ? 'رقم الجوال مستخدم في حساب بوابة آخر' : error?.message ?? 'تعذر إنشاء الحساب' }, 400)
      const { error: pErr } = await admin.from('portal_accounts').insert({ user_id: created.user.id, kind, [`${kind}_id`]: id, created_by: u.user.id })
      if (pErr) { await admin.auth.admin.deleteUser(created.user.id); return json({ error: pErr.message }, 400) }
      return json({ ok: true, login })
    }

    if (action === 'create') {
      const { username, password, full_name, role_id, branch_id, employee_id, phone, email } = body
      if (!username || !password || !strong(password) || !full_name || !role_id || !branch_id)
        return json({ error: 'بيانات ناقصة (اسم المستخدم، كلمة المرور 8+، الاسم، الدور، الفرع)' }, 400)

      const { data: newRole } = await admin.from('roles').select('code').eq('id', role_id).maybeSingle()
      if (!newRole) return json({ error: 'الدور غير موجود' }, 400)
      if (['guardian', 'student'].includes(newRole.code)) return json({ error: 'حساب ولي الأمر والطالب يُفتح من ملفه' }, 400)
      if (newRole.code === 'super_admin' && !isSuper) return superOnly()

      // البريد الداخلي = username@tekniq.local ما لم يُحدَّد بريد حقيقي
      const mail = (email as string | undefined)?.trim() || `${String(username).trim().toLowerCase()}@tekniq.local`
      const { data: created, error } = await admin.auth.admin.createUser({ email: mail, password, email_confirm: true })
      if (error || !created.user) return json({ error: error?.message ?? 'تعذر إنشاء الحساب' }, 400)

      const { error: pErr } = await admin.from('profiles').insert({
        id: created.user.id, username: String(username).trim().toLowerCase(), full_name, role_id, branch_id,
        employee_id: employee_id || null, phone: phone || null, is_active: true,
      })
      if (pErr) {
        await admin.auth.admin.deleteUser(created.user.id) // تراجع كامل
        return json({ error: pErr.message }, 400)
      }
      return json({ ok: true, id: created.user.id })
    }

    if (action === 'reset_password') {
      const { user_id, password } = body
      if (!user_id || !password || !strong(password)) return json({ error: 'كلمة المرور 8 أحرف على الأقل' }, 400)
      const { error } = await admin.auth.admin.updateUserById(user_id, { password })
      if (error) return json({ error: error.message }, 400)
      return json({ ok: true })
    }

    if (action === 'set_active') {
      const { user_id, active } = body
      if (user_id === u.user.id) return json({ error: 'لا يمكنك إيقاف حسابك' }, 400)
      const { error } = await admin.from('profiles').update({ is_active: !!active }).eq('id', user_id)
      if (error) return json({ error: error.message }, 400)
      // منع الدخول فعلياً عند الإيقاف
      await admin.auth.admin.updateUserById(user_id, { ban_duration: active ? 'none' : '876000h' })
      return json({ ok: true })
    }

    return json({ error: 'إجراء غير معروف' }, 400)
  } catch (e) {
    return json({ error: String(e) }, 500)
  }
})
