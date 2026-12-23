import { useEffect, useLayoutEffect, useRef, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import { Printer, X } from 'lucide-react'
import { Button } from '@/components/ui/Button'
import { fmtDate } from '@/lib/formatters'
import { LetterPrint, LetterSheet } from '@/components/shared/Letterhead'

/** قوالب الخطابات الرسمية (إجازة / شكوى) على الورقة الرسمية للشركة — تُعبَّأ بحقول مضمّنة داخل النص ثم تُرسل للمدراء أو تُطبع */

const DOTS = '..........'
/** حقل نصي داخل السطر: إدخال بخط منقّط عند التعبئة، ونص بخط منقّط عند العرض/الطباعة */
export function LF({ value, onChange, editable, w = 14, type = 'text', placeholder, children }: {
  value: string; onChange?: (v: string) => void; editable: boolean; w?: number; type?: 'text' | 'date' | 'number'; placeholder?: string; children?: ReactNode
}) {
  if (editable) {
    if (children) return <select className="letter-blank" style={{ width: `${w}ch` }} value={value} onChange={(e) => onChange?.(e.target.value)}>{children}</select>
    return <input className="letter-blank" style={{ width: `${w}ch` }} type={type} value={value} placeholder={placeholder} inputMode={type === 'number' ? 'numeric' : undefined}
      onChange={(e) => onChange?.(e.target.value)} />
  }
  const shown = type === 'date' && value ? fmtDate(value) : value
  return <span style={{ borderBottom: '1px dotted #000', padding: '0 .5em', fontWeight: 700 }}>{shown || DOTS}</span>
}

/** حقل متعدد الأسطر داخل الخطاب */
export function LArea({ value, onChange, editable, rows = 3 }: { value: string; onChange?: (v: string) => void; editable: boolean; rows?: number }) {
  const ref = useRef<HTMLTextAreaElement>(null)
  useLayoutEffect(() => { const el = ref.current; if (el) { el.style.height = 'auto'; el.style.height = `${el.scrollHeight}px` } }, [value, editable])
  if (editable) return <textarea ref={ref} rows={rows} className="letter-blank letter-area" value={value} onChange={(e) => onChange?.(e.target.value)} />
  return <span style={{ whiteSpace: 'pre-wrap' }}>{value}</span>
}

export const LetterNote = () => (
  <div style={{ marginTop: '1.8em' }}>
    <div style={{ fontSize: '1.5em', color: '#23447f', fontWeight: 500 }}>ملاحظة :</div>
    <div style={{ marginTop: '.3em', border: '1px solid #3c68b0', borderRadius: '1em', padding: '.4em 1.2em', textAlign: 'center', fontWeight: 700, fontSize: '.85em' }}>
      هذا الطلب إلكتروني ولا يتطلب توقيعاً أو ختماً.
    </div>
  </div>
)

/** شاشة كاملة: الخطاب + شريط أدوات (إرسال/طباعة/إغلاق). `render(editable)` يعيد محتوى الخطاب. */
export function LetterModal({ title, editable, render, onClose, actions, printId }: {
  title: string; editable: boolean; render: (editable: boolean) => ReactNode; onClose: () => void; actions?: ReactNode; printId: string
}) {
  useEffect(() => { const k = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose() }; window.addEventListener('keydown', k); return () => window.removeEventListener('keydown', k) }, [onClose])
  return createPortal(
    <>
      <div dir="rtl" className="no-print fixed inset-0 z-[70] flex flex-col bg-stone-800">
        <div className="flex flex-wrap items-center gap-2 bg-surface p-3">
          <b className="me-2 text-brand-800">{title}</b>
          {actions}
          <Button variant="secondary" onClick={() => window.print()}><Printer className="h-4 w-4" /> طباعة / PDF</Button>
          <Button variant="ghost" className="ms-auto" onClick={onClose}><X className="h-4 w-4" /> إغلاق</Button>
        </div>
        <div className="flex-1 overflow-auto p-3">
          <div className="mx-auto w-full min-w-[640px] max-w-[794px]" style={{ containerType: 'inline-size' }}>
            <LetterSheet style={{ lineHeight: 2, textAlign: 'start' }}>{render(editable)}</LetterSheet>
          </div>
        </div>
      </div>
      {/* نسخة الطباعة: ورقة رسمية كاملة بحقول نصية ثابتة */}
      <LetterPrint id={printId} style={{ lineHeight: 2 }}>{render(false)}</LetterPrint>
    </>, document.body)
}
