import { Trash2 } from 'lucide-react'
import { useHeld } from '@/store/held.store'
import { askConfirm } from '@/store/confirm.store'
import { fmtDateTime, fmtMoney } from '@/lib/formatters'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'

export function HeldDialog({ onRecall, onClose }: { onRecall: (id: string) => void; onClose: () => void }) {
  const { list, take } = useHeld()
  const drop = async (id: string, label: string) => { if (await askConfirm({ title: `حذف الفاتورة المعلّقة «${label}»؟`, confirmLabel: 'احذف', tone: 'danger' })) take(id) }
  return (
    <Modal open onClose={onClose} title="الفواتير المعلّقة">
      <p className="mb-3 text-xs text-stone-500">محفوظة على هذا الجهاز فقط، ولا تحجز الكمية من المخزون.</p>
      {!list.length && <div className="p-8 text-center text-sm text-stone-400">لا توجد فواتير معلّقة</div>}
      <ul className="space-y-2">
        {list.map((h) => (
          <li key={h.id} className="flex items-center gap-2 rounded-xl border border-cream-300 p-3">
            <div className="min-w-0 flex-1"><b className="block truncate">{h.label}</b><span className="text-xs text-stone-500">{h.items.length} صنف · {fmtDateTime(h.at)}</span></div>
            <b className="text-brand-700">{fmtMoney(h.total)}</b>
            <Button size="sm" onClick={() => onRecall(h.id)}>استرجاع</Button>
            <button aria-label={`حذف ${h.label}`} className="p-2 text-red-600" onClick={() => void drop(h.id, h.label)}><Trash2 className="h-4 w-4" /></button>
          </li>
        ))}
      </ul>
    </Modal>
  )
}
