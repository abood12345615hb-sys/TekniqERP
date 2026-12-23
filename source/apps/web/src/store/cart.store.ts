import { create } from 'zustand'
import { round2 } from '@/lib/formatters'

export interface CartItem {
  /** منتج + وحدة: نفس المنتج بالحبة والكرتون سطران */
  key: string
  product_id: string
  name: string
  barcode: string | null
  /** السعر والكمية بالوحدة المختارة */
  unit_price: number
  qty: number
  discount: number // خصم السطر (قيمة)
  tax_rate: number
  max_qty: number // المتاح في الفرع بالوحدة الأساسية
  product_unit_id: string | null
  unit_name: string | null
  factor: number
  base_unit?: string | null
  /** سعر الوحدة الأساسية للمفرق، لحساب سعر الوحدات محلياً */
  base_price?: number
  order_item_id?: number | null
}
export type NewCartItem = Omit<CartItem, 'qty' | 'discount' | 'key'>

export interface CartCustomer { id: string | null; name: string; phone: string | null; type?: string | null }

export interface CartSnapshot { items: CartItem[]; headerDiscount: number; customer: CartCustomer | null; salesOrder: { id: string; no: string } | null }
interface CartState extends CartSnapshot {
  /** أمر بيع/عرض سعر محمَّل في السلة: يُحدَّث تلقائياً عند إتمام البيع */
  loadOrder: (o: { id: string; no: string; customer: CartCustomer | null; headerDiscount: number; items: Omit<CartItem, 'max_qty' | 'key'>[] }) => void
  add: (item: NewCartItem, qty?: number) => string | null
  setQty: (key: string, qty: number) => void
  setDiscount: (key: string, d: number) => void
  setPrices: (prices: Record<string, number>) => void
  setUnit: (key: string, unit: { id: string | null; name: string | null; factor: number }, price: number) => string | null
  remove: (key: string) => void
  setHeaderDiscount: (d: number) => void
  setCustomer: (c: CartState['customer']) => void
  restore: (s: CartSnapshot) => void
  clear: () => void
}

const r3 = (n: number) => Math.round(n * 1000) / 1000
const keyOf = (product: string, unit: string | null) => `${product}|${unit ?? ''}`
/** ما في السلة من المنتج بالوحدة الأساسية (عدا سطراً) */
const used = (items: CartItem[], product: string, except?: string) => items.reduce((n, i) => (i.product_id === product && i.key !== except ? n + i.qty * i.factor : n), 0)
const NO_STOCK = 'الكمية المتاحة غير كافية'
const EMPTY: CartSnapshot = { items: [], headerDiscount: 0, customer: null, salesOrder: null }

export const useCart = create<CartState>((set, get) => ({
  ...EMPTY,
  loadOrder: (o) => set({
    salesOrder: { id: o.id, no: o.no }, customer: o.customer, headerDiscount: o.headerDiscount,
    items: o.items.map((i) => ({ ...i, key: keyOf(i.product_id, i.product_unit_id), max_qty: Number.MAX_SAFE_INTEGER })),
  }),
  add: (item, qty = 1) => {
    const { items } = get()
    const key = keyOf(item.product_id, item.product_unit_id)
    const ex = items.find((i) => i.key === key)
    const nextQty = r3((ex?.qty ?? 0) + qty)
    if (r3(used(items, item.product_id, key) + nextQty * item.factor) > item.max_qty) return NO_STOCK
    set({ items: ex ? items.map((i) => (i.key === key ? { ...i, qty: nextQty } : i)) : [...items, { ...item, key, qty: r3(qty), discount: 0 }] })
    return null
  },
  setQty: (key, qty) => set({ items: get().items.map((i) => {
    if (i.key !== key) return i
    const max = Math.floor(((i.max_qty - used(get().items, i.product_id, key)) / i.factor) * 1000) / 1000
    return { ...i, qty: Math.max(0, Math.min(qty, max)) }
  }) }),
  setDiscount: (key, d) => set({ items: get().items.map((i) => (i.key === key ? { ...i, discount: Math.max(0, d) } : i)) }),
  setPrices: (prices) => {
    const { items } = get()
    if (items.some((i) => prices[i.key] != null && prices[i.key] !== i.unit_price)) set({ items: items.map((i) => (prices[i.key] != null ? { ...i, unit_price: prices[i.key] } : i)) })
  },
  setUnit: (key, unit, price) => {
    const { items } = get()
    const cur = items.find((i) => i.key === key)
    if (!cur) return null
    const next = keyOf(cur.product_id, unit.id)
    if (next === key) return null
    const same = items.find((i) => i.key === next)
    const qty = r3((same?.qty ?? 0) + cur.qty)
    if (r3(used(items.filter((i) => i.key !== next), cur.product_id, key) + qty * unit.factor) > cur.max_qty) return NO_STOCK
    const line: CartItem = { ...cur, key: next, product_unit_id: unit.id, unit_name: unit.name, factor: unit.factor, unit_price: price, qty, discount: cur.discount + (same?.discount ?? 0) }
    set({ items: items.filter((i) => i.key !== next).map((i) => (i.key === key ? line : i)) })
    return null
  },
  remove: (key) => set({ items: get().items.filter((i) => i.key !== key) }),
  setHeaderDiscount: (d) => set({ headerDiscount: Math.max(0, d) }),
  setCustomer: (customer) => set({ customer }),
  restore: (s) => set({ items: s.items, headerDiscount: s.headerDiscount, customer: s.customer, salesOrder: s.salesOrder }),
  clear: () => set(EMPTY),
}))

/** نفس معادلات دالة fn_create_sale في قاعدة البيانات (patch_27)
 *  inclusive = true: الأسعار شاملة الضريبة · total = gross − الخصم، والضريبة مستخرجة منه
 *  inclusive = false: الضريبة تُضاف فوق السعر · total = gross − الخصم + الضريبة
 *  subtotal: المجموع قبل الضريبة (total + discount − tax) */
export function computeTotals(items: Pick<CartItem, 'qty' | 'unit_price' | 'discount' | 'tax_rate'>[], headerDiscount: number, inclusive = true) {
  let gross = 0, lineDiscount = 0, tax = 0
  for (const i of items) {
    const line = round2(i.qty * i.unit_price)   // الخادم يقرّب كل سطر
    const net = line - i.discount
    gross += line
    lineDiscount += i.discount
    tax += inclusive ? round2((net * i.tax_rate) / (100 + i.tax_rate)) : round2((net * i.tax_rate) / 100)
  }
  const discount = lineDiscount + headerDiscount
  if (!inclusive) {
    tax = round2(tax)
    return { gross: round2(gross), subtotal: round2(gross), discount: round2(discount), tax, total: round2(gross - discount + tax), inclusive }
  }
  const total = gross - discount
  const linesNet = gross - lineDiscount
  if (headerDiscount > 0 && linesNet > 0) tax = (tax * total) / linesNet
  tax = round2(tax)
  return { gross: round2(gross), subtotal: round2(gross - tax), discount: round2(discount), tax, total: round2(total), inclusive }
}
