import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { USERS_FUNCTION, chosenActivity } from '@/lib/edition'
import { toast } from '@/store/toast.store'
import { useRun } from '@/hooks/useRun'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Field, Input } from '@/components/ui/Field'
import { must } from '../data'

const call = async (body: any) => {
  await supabase.rpc('fn_enter_activity', { p_code: chosenActivity() })   // الدالة تعتمد آخر نشاط محفوظ في الخادم
  const { data, error } = await supabase.functions.invoke(USERS_FUNCTION, { body })
  if (error) { const m = await (error as any).context?.json?.().catch(() => null); return { data: null, error: { message: m?.error ?? 'تعذر الاتصال بدالة المستخدمين' } } }
  return { data, error: data?.error ? { message: data.error } : null }
}
/** فتح حساب البوابة لولي أمر أو طالب، وتغيير كلمة مروره وإيقافه */
export function PortalDialog({ kind, id, name, login, onClose }: { kind: 'guardian' | 'student'; id: string; name: string; login?: string | null; onClose: () => void }) {
  const run = useRun(); const [pw, setPw] = useState(''); const who = { [`${kind}_id`]: id }; const K = ['portal-account']
  const { data: acc, isLoading } = useQuery({ queryKey: ['portal-account', kind, id], queryFn: async () => ((await must(supabase.from('portal_accounts').select('id,is_active').eq(`${kind}_id`, id).eq('kind', kind))) as any[])[0] ?? null })
  if (isLoading) return null
  const save = () => { if (!login) return toast.error('سجّل جوال ولي الأمر أولاً، فهو اسم الدخول'); if (pw.length < 8) return toast.error('كلمة المرور 8 أحرف على الأقل'); void run(call({ action: acc ? 'portal_reset' : 'portal_create', ...who, password: pw }), { success: acc ? 'تغيّرت كلمة المرور' : 'فُتح الحساب', keys: K, done: onClose }) }
  return <Modal open onClose={onClose} title={`بوابة ${name}`} footer={<><Button variant="secondary" onClick={onClose}>إغلاق</Button>{acc && <Button variant={acc.is_active ? 'danger' : 'secondary'} onClick={() => run(call({ action: 'portal_active', ...who, active: !acc.is_active }), { success: 'تم', keys: K, done: onClose })}>{acc.is_active ? 'إيقاف' : 'تفعيل'}</Button>}<Button onClick={save}>{acc ? 'تغيير كلمة المرور' : 'فتح الحساب'}</Button></>}>
    <div className="space-y-3 text-sm"><p className="leading-7">يدخل من نفس الموقع باختيار «{kind === 'guardian' ? 'ولي أمر' : 'طالب'}»، واسم الدخول {kind === 'guardian' ? 'رقم جواله' : 'رقم الطالب'} <b dir="ltr">{login ?? '—'}</b>. {kind === 'guardian' ? 'إن تغيّر الجوال لاحقاً فغيّر كلمة المرور من هنا ليتغيّر اسم الدخول معها.' : 'لا يرى الطالب الرسوم.'}</p><Field label={acc ? 'كلمة مرور جديدة' : 'كلمة المرور الأولى'} hint="8 أحرف على الأقل"><Input dir="ltr" autoComplete="new-password" value={pw} onChange={(e) => setPw(e.target.value)} /></Field></div></Modal>
}
