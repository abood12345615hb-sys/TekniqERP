import type { Config } from 'tailwindcss'

// الهوية البصرية: تكنيك: كحلي + سماوي + رمادي مزرق. الألوان متغيّرات CSS (انظر src/styles/index.css) لتبديل الوضع الداكن دون تغيير الأصناف.
const v = (name: string) => `rgb(var(--${name}) / <alpha-value>)`
const scale = (name: string, steps: number[]) => Object.fromEntries(steps.map((n) => [n, v(`${name}-${n}`)]))

export default {
  darkMode: 'class',
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        brand: scale('brand', [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]),
        gold: scale('gold', [50, 100, 200, 300, 400, 500, 600, 700, 800, 900]),
        cream: scale('cream', [50, 100, 200, 300, 400]),
        surface: v('surface'),   // سطح البطاقات: أبيض في الفاتح، بني فحمي في الداكن
      },
      fontFamily: {
        sans: ['"IBM Plex Sans Arabic"', 'Tajawal', 'Segoe UI', 'Tahoma', 'system-ui', 'sans-serif'],
      },
      boxShadow: {
        soft: '0 1px 2px rgba(27,52,100,.05), 0 10px 28px -14px rgba(27,52,100,.18)',
        gold: '0 6px 18px -6px rgba(14,108,176,.55)',
        lux: '0 1px 0 rgba(255,255,255,.6) inset, 0 18px 40px -20px rgba(11,23,48,.35)',
      },
      borderRadius: { '2xl': '1.1rem' },
    },
  },
  plugins: [],
} satisfies Config
