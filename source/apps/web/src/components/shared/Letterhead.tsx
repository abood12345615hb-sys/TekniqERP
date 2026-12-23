import { useCompany } from '@/hooks/useLookups'

/** ترويسة وتذييل الورقة الرسمية من بيانات الشركة وشعارها (الإعدادات ← بيانات الشركة) */
export function LetterheadTop({ company }: { company?: any }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: '3%', borderBottom: '2px solid #2d56a0', paddingBottom: '2.5%', lineHeight: 1.5 }}>
      <div>
        <div style={{ fontSize: '1.7em', fontWeight: 700, color: '#132549' }}>{company?.name}</div>
        {company?.name_en && <div dir="ltr" style={{ textAlign: 'end' }}>{company.name_en}</div>}
        {company?.commercial_register && <div>سجل تجاري: <span dir="ltr">{company.commercial_register}</span></div>}
        {company?.tax_number && <div>الرقم الضريبي: <span dir="ltr">{company.tax_number}</span></div>}
      </div>
      {company?.logo_url && <img src={company.logo_url} alt="" style={{ position: 'static', height: '5.5em', width: 'auto', maxWidth: '38%', objectFit: 'contain' }} />}
    </div>
  )
}
export function LetterheadBottom({ company }: { company?: any }) {
  const parts = [company?.address, company?.po_box && `ص.ب ${company.po_box}`, company?.postal_code && `الرمز البريدي ${company.postal_code}`].filter(Boolean)
  const tel = [company?.mobile, company?.phone].filter(Boolean)
  if (!parts.length && !tel.length) return null
  return <div style={{ borderTop: '2px solid #2d56a0', paddingTop: '1.5%', textAlign: 'center', fontSize: '.85em', lineHeight: 1.6 }}>{parts.join(' · ')}{tel.length > 0 && <div dir="ltr">{tel.join('  |  ')}</div>}</div>
}

/** ورقة A4 على الشاشة: ترويسة، محتوى يملأ الباقي، تذييل */
export function LetterSheet({ children, style }: { children: React.ReactNode; style?: React.CSSProperties }) {
  const { data: company } = useCompany()
  return (
    <div style={{ background: '#fff', color: '#000', minHeight: '141.4cqw', padding: '6cqw 8.5cqw', display: 'flex', flexDirection: 'column', gap: '4cqw', overflowWrap: 'anywhere', fontSize: '2.2cqw', ...style }}>
      <LetterheadTop company={company} />
      <div style={{ flex: 1 }}>{children}</div>
      <LetterheadBottom company={company} />
    </div>
  )
}

/** نسخة الطباعة: الترويسة والتذييل يتكرران في كل صفحة */
export function LetterPrint({ id, children, style }: { id: string; children: React.ReactNode; style?: React.CSSProperties }) {
  const { data: company } = useCompany()
  return (
    <div id={id} dir="rtl">
      <style>{`#${id}{display:none}
@media print{@page{size:A4;margin:12mm 14mm}html,body{margin:0!important;padding:0!important;min-height:0!important;background:#fff!important}
body>*:not(#${id}){display:none!important}#${id}{display:block;color:#000;-webkit-print-color-adjust:exact;print-color-adjust:exact}#${id} table{width:100%}}`}</style>
      <table>
        <thead><tr><td style={{ paddingBottom: '8mm', fontSize: '11pt' }}><LetterheadTop company={company} /></td></tr></thead>
        <tfoot><tr><td style={{ paddingTop: '6mm', fontSize: '10pt' }}><LetterheadBottom company={company} /></td></tr></tfoot>
        <tbody><tr><td style={{ overflowWrap: 'anywhere', fontSize: '13pt', lineHeight: 1.9, ...style }}>{children}</td></tr></tbody>
      </table>
    </div>
  )
}
