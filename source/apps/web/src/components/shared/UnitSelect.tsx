import type { ProductUnit } from '@/hooks/useUnits'
import { fmtNum } from '@/lib/formatters'
import { Select } from '@/components/ui/Field'

/** وحدة البند: الأساسية أو كرتون/شدة. لا يظهر اختيار لمنتج بوحدة واحدة */
export function UnitSelect({ units, baseName, value, onChange, className = '!w-32' }: {
  units?: ProductUnit[]; baseName?: string | null; value: string | null; onChange: (id: string | null) => void; className?: string
}) {
  if (!units?.length) return <span className="text-xs text-stone-500">{baseName ?? 'حبة'}</span>
  return (
    <Select aria-label="الوحدة" value={value ?? ''} onChange={(e) => onChange(e.target.value || null)} className={className}>
      <option value="">{baseName ?? 'حبة'}</option>
      {units.map((u) => <option key={u.id} value={u.id}>{u.name} ({fmtNum(u.factor)})</option>)}
    </Select>
  )
}
