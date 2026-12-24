import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'

export type ProductKind = 'stock' | 'kit' | 'service'
export const KIND_LABEL: Record<ProductKind, string> = { stock: 'له مخزون', kit: 'يُجهز عند البيع', service: 'خدمة' }
export const PROD_STATUS: Record<string, [string, 'amber' | 'green' | 'gray']> = { draft: ['مسودة', 'amber'], done: ['منفَّذ', 'green'], cancelled: ['ملغى', 'gray'] }

export interface RecipeItem { component_id: string; name: string; unit: string | null; product_unit_id: string | null; unit_name: string | null; unit_qty: number; qty: number; waste_pct: number; cost: number | null; cost_at_save: number | null; has_recipe: boolean; available: number | null }
export interface Recipe { product_id: string; yield_qty: number; extra_cost: number | null; note: string | null; items: RecipeItem[] }
export interface RecipeRow { id: string; name: string; kind: ProductKind; unit: string | null; components: number; price: number; is_active: boolean; cost?: number; saved_cost?: number; tax_rate?: number; tax_included?: boolean; raised?: { name: string; from: number; to: number }[] }

export const useRecipe = (product?: string, branch?: string) => useQuery({
  queryKey: ['recipe', product, branch ?? ''], enabled: !!product,
  queryFn: async () => { const { data, error } = await supabase.rpc('fn_recipe', { p_product: product, p_branch: branch || null }); if (error) throw error; return data as Recipe | null },
})
export const useRecipeReport = () => useQuery({
  queryKey: ['recipe-report'],
  queryFn: async () => { const { data, error } = await supabase.rpc('fn_recipe_report'); if (error) throw error; return (data ?? []) as RecipeRow[] },
})
/** احتياج المكوّن لكمية من المنتج، بنفس تقريب الخادم */
export const need = (i: { qty: number; waste_pct: number }, yieldQty: number, qty: number) => (qty > 0 ? Math.max(Math.round((Number(i.qty) * (1 + Number(i.waste_pct) / 100) / Number(yieldQty)) * qty * 1000 + 1e-7) / 1000, 0.001) : 0)
/** صافي السعر قبل الضريبة، لحساب الهامش */
export const netPrice = (r: { price: number; tax_rate?: number; tax_included?: boolean }) => (r.tax_included ? (Number(r.price) * 100) / (100 + Number(r.tax_rate ?? 0)) : Number(r.price))
/** المتاح مما لا رصيد له: المجهز بقدر مكوناته، والخدمة بلا حد (999999) */
export const UNLIMITED = 999999
export async function fetchSellable(branch: string): Promise<Record<string, number>> {
  const { data, error } = await supabase.rpc('fn_sellable', { p_branch: branch })
  if (error) throw error
  return Object.fromEntries(((data ?? []) as any[]).map((r) => [r.product_id, Number(r.qty ?? 0)]))
}
