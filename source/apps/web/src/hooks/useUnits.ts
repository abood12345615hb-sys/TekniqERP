import { useMemo } from 'react'
import { useQuery } from '@tanstack/react-query'
import { supabase } from '@/lib/supabase'
import { withCache } from '@/lib/offline'
import { fmtNum } from '@/lib/formatters'

export interface ProductUnit {
  id: string; product_id: string; name: string; factor: number; barcode: string | null; retail_price: number | null
  is_purchase_default: boolean; is_wholesale_default: boolean
}

/** وحدات كل المنتجات (كرتون، شدة...) مجمّعة حسب المنتج، ومحفوظة محلياً للبيع دون اتصال */
export function useProductUnits() {
  const { data } = useQuery({
    queryKey: ['product-units'], staleTime: 5 * 60_000, networkMode: 'always',
    queryFn: () => withCache('product-units', async () => {
      const all: ProductUnit[] = []
      for (let from = 0; ; from += 1000) {   // الخادم يعيد 1000 صف كحد أقصى في الطلب
        const { data, error } = await supabase.from('product_units')
          .select('id,product_id,name,factor,barcode,retail_price,is_purchase_default,is_wholesale_default').eq('is_active', true).order('id').range(from, from + 999)
        if (error) throw error
        all.push(...(data ?? []).map((u: any) => ({ ...u, factor: Number(u.factor), retail_price: u.retail_price == null ? null : Number(u.retail_price) })))
        if ((data ?? []).length < 1000) return all
      }
    }),
  })
  return useMemo(() => {
    const byProduct: Record<string, ProductUnit[]> = {}, byId: Record<string, ProductUnit> = {}, byBarcode: Record<string, ProductUnit> = {}
    ;(data ?? []).forEach((u) => { (byProduct[u.product_id] ??= []).push(u); byId[u.id] = u; if (u.barcode) byBarcode[u.barcode] = u })
    Object.values(byProduct).forEach((l) => l.sort((a, b) => a.factor - b.factor))
    return { byProduct, byId, byBarcode }
  }, [data])
}

/** كمية بند محفوظ كما بيعت: «2 كرتون» مع ما يساويها بالوحدة الأساسية */
export function lineQty(i: { qty: number; unit_name?: string | null; unit_factor?: number | null; unit_qty?: number | null }) {
  const f = Number(i.unit_factor ?? 1)
  return f !== 1 && i.unit_qty != null ? `${fmtNum(i.unit_qty)} ${i.unit_name ?? ''} (${fmtNum(i.qty)})` : `${fmtNum(i.qty)}${i.unit_name ? ` ${i.unit_name}` : ''}`
}
/** كمية أساسية معروضة بوحدتها إن قبلت القسمة */
export function baseQty(qty: number, name?: string | null, factor?: number | null) {
  const f = Number(factor ?? 1)
  if (f === 1 || !name) return `${fmtNum(qty)}${name ? ` ${name}` : ''}`
  const n = qty / f
  return Number.isInteger(Math.round(n * 1000) / 1000) ? `${fmtNum(n)} ${name}` : `${fmtNum(qty)} (${name} = ${fmtNum(f)})`
}
