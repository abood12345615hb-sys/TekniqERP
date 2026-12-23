import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { withCache } from '@/lib/offline'

export const FEATURES = { cartons: false, multi_barcode: false, scale: false, offline: true, scale_prefix: '21' }
export type Features = typeof FEATURES

export function useFeatures(): Features {
  const { data } = useQuery({
    queryKey: ['setting', 'features', 'pos'],
    queryFn: () => withCache('features', async () => {
      const { data, error } = await supabase.from('settings').select('value').eq('key', 'features').is('branch_id', null).maybeSingle()
      if (error) throw error
      return (data?.value ?? {}) as Partial<Features>
    }),
  })
  return { ...FEATURES, ...data }
}

export function useExtraBarcodes() {
  const { data } = useQuery({
    queryKey: ['product-barcodes'],
    queryFn: () => withCache('product-barcodes', async () => {
      const { data, error } = await supabase.from('product_barcodes').select('barcode,qty,product_id,product:products(name)').limit(10000)
      if (error) throw error
      return data as any[]
    }),
  })
  return data ?? []
}

/** باركود الميزان EAN-13: بادئة (خانتان) + رمز الصنف (5) + الوزن بالغرام (5) + خانة تحقق */
export function parseScale(code: string, prefix: string) {
  if (!/^\d{13}$/.test(code) || !code.startsWith(prefix)) return null
  const sum = [...code.slice(0, 12)].reduce((a, d, i) => a + Number(d) * (i % 2 ? 3 : 1), 0)
  if ((10 - (sum % 10)) % 10 !== Number(code[12])) return null
  const qty = Number(code.slice(7, 12)) / 1000
  return qty > 0 ? { item: code.slice(2, 7), qty } : null
}
