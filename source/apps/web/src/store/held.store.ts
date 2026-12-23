import { create } from 'zustand'
import type { CartSnapshot } from './cart.store'

/** فاتورة معلّقة: تبقى على هذا الجهاز حتى تُسترجع أو تُحذف. لا تحجز مخزوناً */
export interface HeldCart extends CartSnapshot { id: string; label: string; at: string; total: number; note: string }
const KEY = (uid: string) => `pos.held.${uid}`
const read = (uid: string): HeldCart[] => { try { return JSON.parse(localStorage.getItem(KEY(uid)) ?? '[]') } catch { return [] } }

interface HeldState {
  uid: string; list: HeldCart[]
  load: (uid: string) => void
  hold: (c: Omit<HeldCart, 'id' | 'at'>) => boolean
  take: (id: string) => HeldCart | undefined
}
export const useHeld = create<HeldState>((set, get) => {
  const write = (list: HeldCart[]) => {
    try { localStorage.setItem(KEY(get().uid), JSON.stringify(list)); set({ list }); return true } catch { return false }   // المساحة ممتلئة
  }
  return {
    uid: '', list: [],
    load: (uid) => set({ uid, list: read(uid) }),
    hold: (c) => write([{ ...c, id: crypto.randomUUID(), at: new Date().toISOString() }, ...read(get().uid)]),
    take: (id) => {
      const list = read(get().uid)
      const hit = list.find((h) => h.id === id)
      if (hit) write(list.filter((h) => h.id !== id))
      return hit
    },
  }
})
