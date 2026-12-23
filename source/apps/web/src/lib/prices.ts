import { supabase } from '@/lib/supabase'

export interface PriceItem { product_id: string; product_unit_id?: string | null; qty: number }

/** سعر كل سطر كما يحسبه الخادم: قائمة العميل ← سعر الكمية ← جملة أو تجزئة */
export async function fetchSellPrices(items: PriceItem[], customerId: string | null, branchId: string | null, channel: 'retail' | 'wholesale' = 'retail'): Promise<number[]> {
  if (!items.length) return []
  const { data, error } = await supabase.rpc('fn_sell_prices', {
    p_items: items.map((i) => ({ product_id: i.product_id, product_unit_id: i.product_unit_id ?? null, qty: i.qty > 0 ? i.qty : 1 })),
    p_customer: customerId || null, p_branch: branchId || null, p_channel: channel,
  })
  if (error) throw error
  const out: number[] = []
  ;(data ?? []).forEach((r: any) => { out[r.idx] = Number(r.price) })
  return out
}
