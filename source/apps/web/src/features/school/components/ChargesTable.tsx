import { useState } from 'react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate, fmtMoney, toISODate } from '@/lib/formatters'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { StatusBadge } from '@/components/ui/Badge'
import { Field, Input } from '@/components/ui/Field'
import { CHARGE } from '../data'

export const FEE_KEYS = ['student-charges', 'guardian', 'school-home', 'arrears', 'fee-receipts', 'enrollments', 'student', 'pending-discounts']
export function ChargesTable({ rows, loading, hideStudent, readOnly }: { rows: any[]; loading?: boolean; hideStudent?: boolean; readOnly?: boolean }) {
  const { can } = usePermission(); const run = useRun()
  const [c, setC] = useState<any>(null); const [why, setWhy] = useState('')
  const today = toISODate(new Date())
  if (!loading && !rows.length) return <div className="p-8 text-center text-sm text-stone-500">لا أقساط بعد</div>
  return (
    <div className="divide-y divide-cream-200">
      {rows.map((r) => { const bal = Number(r.net_amount) - Number(r.paid_amount); const late = r.due_date < today && ['open', 'partial'].includes(r.status); return (
        <div key={r.id} className={`flex items-center gap-3 px-4 py-3 text-sm ${r.status === 'cancelled' ? 'opacity-50' : ''}`}>
          <div className="min-w-0 flex-1"><b>{r.fee_name}</b>{r.installments_total > 1 && <span className="text-xs text-stone-500"> · {r.installment_no} من {r.installments_total}</span>}{!hideStudent && <span className="block truncate text-xs">{r.student_name}</span>}
            <span className={`block text-xs ${late ? 'font-semibold text-red-700' : 'text-stone-500'}`}>{late ? 'متأخر منذ' : 'يستحق'} {fmtDate(r.due_date)}{Number(r.discount_amount) > 0 && ` · خصم ${fmtMoney(r.discount_amount)}`}</span></div>
          <div className="text-end"><b>{fmtMoney(r.net_amount)}</b>{r.status === 'partial' && <span className="block text-xs text-stone-500">باقي {fmtMoney(bal)}</span>}</div>
          <StatusBadge map={CHARGE} value={r.status} />
          {!readOnly && can('fees', 'cancel') && r.status === 'open' && <button className="text-xs text-red-700 underline" onClick={() => { setC(r); setWhy('') }}>إلغاء</button>}
        </div>) })}
      {c && <Modal open onClose={() => setC(null)} title={`إلغاء ${c.fee_name}`} footer={<><Button variant="secondary" onClick={() => setC(null)}>رجوع</Button><Button variant="danger" onClick={() => (why.trim() ? run(supabase.rpc('cancel_fee_charge', { p_charge: c.id, p_reason: why }), { success: 'أُلغي القسط وعُكس قيده', keys: FEE_KEYS, done: () => setC(null) }) : toast.error('اكتب السبب'))}>إلغاء القسط</Button></>}><Field label="السبب *"><Input autoFocus value={why} onChange={(e) => setWhy(e.target.value)} /></Field></Modal>}
    </div>
  )
}
