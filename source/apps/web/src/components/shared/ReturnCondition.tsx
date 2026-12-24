import { Select } from '@/components/ui/Field'

/** حالة البند المرجَع. المجهز عند البيع: مكوناته لا تعود إلا إن اختير ذلك، والخدمة لا مخزون لها */
export function ReturnCondition({ kind, value, onChange }: { kind?: string; value?: string; onChange: (v: string) => void }) {
  if (kind === 'service') return <span className="text-center text-xs text-stone-500">خدمة</span>
  const kit = kind === 'kit'
  return (
    <Select aria-label="حالة المرتجع" value={value ?? (kit ? 'damaged' : 'resalable')} onChange={(e) => onChange(e.target.value)}>
      {kit ? <><option value="damaged">لا تعود مكوناته</option><option value="resalable">تعود مكوناته للمخزون</option></>
        : <><option value="resalable">صالح للبيع</option><option value="damaged">تالف</option></>}
    </Select>
  )
}
