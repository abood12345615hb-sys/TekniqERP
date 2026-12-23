import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { useDebounce } from '@/hooks/useDebounce'
import { useCart } from '@/store/cart.store'
import { Button } from '@/components/ui/Button'
import { Input } from '@/components/ui/Field'

/** اختيار عميل السلة أو إضافته بالاسم والرقم. عميل الجملة تتغير أسعار سلته تلقائياً */
export function CustomerBox() {
  const customer = useCart((s) => s.customer)
  const setCustomer = useCart((s) => s.setCustomer)
  const [cq, setCq] = useState('')
  const dcq = useDebounce(cq.trim(), 250)

  const { data: customers } = useQuery({
    queryKey: ['pos-customers', dcq],
    enabled: dcq.length >= 2,
    queryFn: async () => {
      const { data } = await supabase.from('customers').select('id,name,phone,customer_type').eq('is_active', true)
        .or(`name.ilike.%${dcq}%,phone.ilike.%${dcq}%`).order('name').limit(20)
      return data ?? []
    },
  })
  // عميل جديد: الاسم والرقم (يُنشئه الخادم تلقائياً برقمه عند البيع، ويعمل دون اتصال)
  const [newName, setNewName] = useState('')
  const [newPhone, setNewPhone] = useState('')
  const [phoneFix, setPhoneFix] = useState('')
  const cleanPhone = (v: string) => v.replace(/[^0-9+]/g, '')
  const phoneOk = (v: string) => cleanPhone(v).replace('+', '').length >= 7

  return (
    <>
    {customer ? (
      <div className="rounded-lg border border-cream-300 p-2 text-sm">
        <div className="flex items-center justify-between">
          <span><b>{customer.name}</b> {customer.phone && <span className="text-xs text-stone-500" dir="ltr">{customer.phone}</span>}{customer.type === 'wholesale' && <span className="ms-1 rounded bg-violet-100 px-1.5 text-[11px] text-violet-700">أسعار الجملة</span>}{!customer.id && <span className="ms-1 rounded bg-emerald-50 px-1.5 text-[11px] text-emerald-700">جديد</span>}</span>
          <button className="text-xs text-red-600" onClick={() => setCustomer(null)}>تغيير</button>
        </div>
        {!customer.phone && (
          <div className="mt-2 flex gap-2">
            <Input dir="ltr" inputMode="tel" placeholder="رقم الجوال" value={phoneFix} onChange={(e) => setPhoneFix(e.target.value)} />
            <Button size="sm" disabled={!phoneOk(phoneFix)} onClick={() => setCustomer({ ...customer, phone: cleanPhone(phoneFix) })}>حفظ الرقم</Button>
          </div>
        )}
      </div>
    ) : (
      <div className="space-y-2">
        <Input placeholder="ابحث برقم الجوال أو الاسم" value={cq} onChange={(e) => setCq(e.target.value)} />
        {dcq.length >= 2 && customers && (
          <div className="max-h-40 overflow-y-auto rounded-lg border border-cream-300 bg-surface">
            {customers.map((c) => <button key={c.id} className="block w-full px-3 py-2 text-start text-sm hover:bg-brand-50" onClick={() => { setCustomer({ id: c.id, name: c.name, phone: c.phone, type: c.customer_type }); setCq('') }}>{c.name} {c.customer_type === 'wholesale' && <span className="rounded bg-violet-100 px-1.5 text-[11px] text-violet-700">جملة</span>} <span className="text-xs text-stone-400" dir="ltr">{c.phone}</span></button>)}
            {!customers.length && <div className="p-3 text-center text-xs text-stone-400">لا يوجد عميل بهذا الرقم — أضفه بالأسفل</div>}
          </div>
        )}
        <div className="rounded-lg bg-cream-100 p-2">
          <div className="mb-1 text-[11px] text-stone-500">عميل جديد</div>
          <div className="grid grid-cols-[1fr_1fr_auto] gap-2">
            <Input placeholder="الاسم" value={newName} onChange={(e) => setNewName(e.target.value)} />
            <Input dir="ltr" inputMode="tel" placeholder="رقم الجوال" value={newPhone || (/^[0-9+\s]+$/.test(cq) ? cq : '')} onChange={(e) => setNewPhone(e.target.value)} />
            <Button size="sm" disabled={!newName.trim() || !phoneOk(newPhone || cq)} onClick={() => {
              const ph = cleanPhone(newPhone || cq)
              setCustomer({ id: null, name: newName.trim(), phone: ph }); setNewName(''); setNewPhone(''); setCq('')
            }}>إضافة</Button>
          </div>
        </div>
      </div>
    )}
    </>
  )
}
