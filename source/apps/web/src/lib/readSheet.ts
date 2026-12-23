import { readSheet as readFirstSheet } from 'read-excel-file/browser'
import { toLatinDigits } from '@/lib/digits'

/** يقرأ أول ورقة من ملف Excel كصفوف نصية نظيفة (أرقام إنجليزية، تواريخ YYYY-MM-DD) */
export async function readSheet(file: File): Promise<string[][]> {
  if (!/\.xlsx$/i.test(file.name)) throw new Error('الصيغة المدعومة .xlsx فقط. افتح الملف في Excel واحفظه بهذه الصيغة')
  if (file.size > 5 * 1024 * 1024) throw new Error('حجم الملف أكبر من 5 ميجابايت')
  const rows = (await readFirstSheet(file)) as unknown[][]
  return rows.map((r) => r.map((c) => (c == null ? '' : c instanceof Date ? c.toISOString().slice(0, 10) : toLatinDigits(String(c)).trim())))
}
