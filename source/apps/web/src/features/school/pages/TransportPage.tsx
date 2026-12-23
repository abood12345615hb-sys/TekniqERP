import { useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Plus, Printer } from 'lucide-react'
import { supabase } from '@/lib/supabase'
import { toast } from '@/store/toast.store'
import { useRun } from '@/hooks/useRun'
import { usePermission } from '@/hooks/usePermission'
import { fmtDate, fmtMoney, toISODate } from '@/lib/formatters'
import { CrudPage } from '@/components/shared/CrudPage'
import { PageHeader } from '@/components/shared/PageHeader'
import { DataTable } from '@/components/data/DataTable'
import { Modal } from '@/components/ui/Modal'
import { Button } from '@/components/ui/Button'
import { Badge } from '@/components/ui/Badge'
import { Tabs } from '@/components/ui/Tabs'
import { Field, Input, Select } from '@/components/ui/Field'
import { NeedYear, Nothing } from '../components/bits'
import { StudentPicker, type Picked } from '../components/StudentPicker'
import { FEE_KEYS } from '../components/ChargesTable'
import { must, useCurrentYear } from '../data'

const DIR: Record<string, string> = { both: 'ذهاب وعودة', to: 'ذهاب فقط', from: 'عودة فقط' }
const useRoutes = () => useQuery({ queryKey: ['bus_routes', 'list'], queryFn: () => must(supabase.from('bus_routes').select('id,name,monthly_fee,is_active,bus:buses(plate_no,capacity)').order('name')) as Promise<any[]> })
const useStops = (r: string) => useQuery({ queryKey: ['route_stops', r], enabled: !!r, queryFn: () => must(supabase.from('route_stops').select('*').eq('route_id', r).order('stop_no')) as Promise<any[]> })
export default function TransportPage() { return <NeedYear><Inner /></NeedYear> }
function Inner() {
  const [tab, setTab] = useState<'riders' | 'routes' | 'stops' | 'buses'>('riders'); const soon = (d?: string) => d && d < toISODate(new Date(Date.now() + 30 * 864e5))
  return (<><Tabs tabs={[['riders', 'المشتركون'], ['routes', 'الخطوط'], ['stops', 'المواقف'], ['buses', 'الحافلات']] as const} value={tab} onChange={setTab} />
    {tab === 'riders' && <Riders />}
    {tab === 'routes' && <CrudPage key="r" title="خطوط النقل" subtitle="الذهاب فقط أو العودة فقط يُحسب 60% من الرسم الشهري" table="bus_routes" module="transport" select="*,bus:buses(plate_no),branch:branches(name)" orderBy="name" ascending searchKeys={['name']} columns={[{ key: 'name', label: 'الخط' }, { key: 'bus', label: 'الحافلة', render: (r) => r.bus?.plate_no ?? '—' }, { key: 'monthly_fee', label: 'الشهري', render: (r) => fmtMoney(r.monthly_fee) }, { key: 'depart_time', label: 'الانطلاق', render: (r) => r.depart_time?.slice(0, 5) ?? '—' }, { key: 'is_active', label: 'الحالة' }]}
      fields={[{ name: 'name', label: 'اسم الخط', required: true }, { name: 'branch_id', label: 'المبنى', type: 'select', required: true, optionsFrom: { table: 'branches' } }, { name: 'bus_id', label: 'الحافلة', type: 'select', optionsFrom: { table: 'buses', label: 'plate_no' } }, { name: 'monthly_fee', label: 'الرسم الشهري', type: 'number', required: true }, { name: 'depart_time', label: 'وقت الانطلاق', type: 'time' }, { name: 'return_time', label: 'وقت العودة', type: 'time' }, { name: 'is_active', label: 'نشط', type: 'checkbox' }]} />}
    {tab === 'stops' && <Stops />}
    {tab === 'buses' && <CrudPage key="b" title="الحافلات" table="buses" module="transport" select="*,branch:branches(name)" orderBy="plate_no" ascending searchKeys={['plate_no', 'model']} columns={[{ key: 'plate_no', label: 'اللوحة' }, { key: 'model', label: 'الطراز' }, { key: 'capacity', label: 'المقاعد' }, { key: 'insurance_expiry', label: 'انتهاء التأمين', render: (r) => <span className={soon(r.insurance_expiry) ? 'font-bold text-red-700' : ''}>{fmtDate(r.insurance_expiry)}</span> }, { key: 'license_expiry', label: 'انتهاء الترخيص', render: (r) => <span className={soon(r.license_expiry) ? 'font-bold text-red-700' : ''}>{fmtDate(r.license_expiry)}</span> }]}
      fields={[{ name: 'plate_no', label: 'رقم اللوحة', required: true }, { name: 'branch_id', label: 'المبنى', type: 'select', required: true, optionsFrom: { table: 'branches' } }, { name: 'model', label: 'الطراز' }, { name: 'capacity', label: 'عدد المقاعد', type: 'number', required: true }, { name: 'insurance_expiry', label: 'انتهاء التأمين', type: 'date' }, { name: 'license_expiry', label: 'انتهاء الترخيص', type: 'date' }, { name: 'status', label: 'الحالة', type: 'select', default: 'active', options: [{ value: 'active', label: 'تعمل' }, { value: 'maintenance', label: 'صيانة' }, { value: 'retired', label: 'خارج الخدمة' }] }]} />}
  </>)
}
function Riders() {
  const run = useRun(); const { can } = usePermission(); const { year } = useCurrentYear(); const { data: routes } = useRoutes(); const [r, setR] = useState(''); const [add, setAdd] = useState(false); const [stop, setStop] = useState<any>(null)
  const { data, isLoading } = useQuery({ queryKey: ['student_transport', year!.id, r], queryFn: () => { let q = supabase.from('student_transport').select('*,student:students(full_name,guardian:guardians(customer:customers(phone))),route:bus_routes(name),stop:route_stops(name,stop_no,pickup_time)').eq('academic_year_id', year!.id); if (r) q = q.eq('route_id', r); return must(q.order('status').limit(1000)) as Promise<any[]> } })
  const active = (data ?? []).filter((x) => x.status === 'active'); const route = routes?.find((x) => x.id === r)
  const rows = [...(data ?? [])].sort((a, b) => a.status.localeCompare(b.status) || (a.stop?.stop_no ?? 99) - (b.stop?.stop_no ?? 99))
  return (<><PageHeader title="المشتركون في النقل" subtitle={route ? `${active.length} من ${route.bus?.capacity ?? '؟'} مقعد` : `${active.length} طالب`} actions={<><Select aria-label="الخط" value={r} onChange={(e) => setR(e.target.value)}><option value="">كل الخطوط</option>{(routes ?? []).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select>{r && <Button variant="secondary" onClick={() => window.print()}><Printer className="h-4 w-4" /> كشف السائق</Button>}{can('transport', 'create') && <Button onClick={() => setAdd(true)}><Plus className="h-4 w-4" /> اشتراك</Button>}</>} />
    <div id="report-print">{route && <div className="mb-2 hidden text-center font-bold print:block">كشف خط {route.name} · {route.bus?.plate_no}</div>}<DataTable loading={isLoading} rows={rows} columns={[{ key: 'n', header: 'الطالب', render: (x: any) => <><b>{x.student?.full_name}</b><span className="block text-xs text-stone-500"><bdi dir="ltr">{x.student?.guardian?.customer?.phone}</bdi></span></> }, { key: 'r', header: 'الخط والموقف', render: (x: any) => <>{x.route?.name}<span className="block text-xs text-stone-500">{x.stop ? `${x.stop.stop_no}. ${x.stop.name} ${x.stop.pickup_time?.slice(0, 5) ?? ''}` : 'بلا موقف'}</span></> }, { key: 'd', header: 'الاتجاه', render: (x: any) => DIR[x.direction] }, { key: 'f', header: 'الشهري', render: (x: any) => fmtMoney(x.fee_amount) },
      { key: 's', header: '', render: (x: any) => (x.status !== 'active' ? <Badge>متوقف</Badge> : can('transport', 'update') && <button className="text-xs text-red-700 underline print:hidden" onClick={() => setStop({ ...x, d: toISODate(new Date()), why: '' })}>إيقاف</button>) }]} /></div>
    {add && <Subscribe routes={(routes ?? []).filter((x) => x.is_active)} def={r} onClose={() => setAdd(false)} />}
    {stop && <Modal open onClose={() => setStop(null)} title={`إيقاف نقل ${stop.student?.full_name}`} footer={<><Button variant="secondary" onClick={() => setStop(null)}>رجوع</Button><Button variant="danger" onClick={() => (stop.why.trim() ? run(supabase.rpc('stop_transport', { p_sub: stop.id, p_date: stop.d, p_reason: stop.why }), { success: (x) => `أُوقف. أُلغي ${x.cancelled} قسط قادم${x.needs_accountant ? `، و${x.needs_accountant} ينتظر المحاسب` : ''}`, keys: ['student_transport', ...FEE_KEYS], done: () => setStop(null) }) : toast.error('اكتب السبب'))}>إيقاف</Button></>}><div className="space-y-3"><Field label="آخر يوم"><Input type="date" value={stop.d} onChange={(e) => setStop({ ...stop, d: e.target.value })} /></Field><Field label="السبب *"><Input value={stop.why} onChange={(e) => setStop({ ...stop, why: e.target.value })} /></Field></div></Modal>}
  </>)
}
function Subscribe({ routes, def, onClose }: { routes: any[]; def: string; onClose: () => void }) {
  const run = useRun(); const { year } = useCurrentYear(); const today = toISODate(new Date())
  const [s, setS] = useState<Picked | null>(null); const [f, setF] = useState({ route: def, stop: '', dir: 'both', months: String(Math.min(12, Math.max(1, Math.round((new Date(year!.end_date).getTime() - Math.max(Date.now(), new Date(year!.start_date).getTime())) / 2.63e9)))), first: today > year!.start_date ? today : year!.start_date }); const { data: stops } = useStops(f.route); const r = routes.find((x) => x.id === f.route); const fee = Number(r?.monthly_fee ?? 0) * (f.dir === 'both' ? 1 : 0.6)
  const save = () => (s && f.route ? run(supabase.rpc('subscribe_transport', { p_student: s.id, p_route: f.route, p_stop: f.stop || null, p_direction: f.dir, p_year: year!.id, p_months: Number(f.months), p_first: f.first }), { success: 'سُجّل الاشتراك وصدرت أقساطه', keys: ['student_transport', ...FEE_KEYS], done: onClose }) : toast.error('اختر الطالب والخط'))
  return <Modal open onClose={onClose} title="اشتراك نقل" footer={<><Button variant="secondary" onClick={onClose}>إلغاء</Button><Button onClick={save}>تسجيل</Button></>}><div className="space-y-3"><Field label="الطالب *"><StudentPicker yearId={year!.id} value={s} onChange={setS} /></Field><div className="grid grid-cols-2 gap-3"><Field label="الخط *"><Select value={f.route} onChange={(e) => setF({ ...f, route: e.target.value, stop: '' })}><option value="">— اختر —</option>{routes.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select></Field><Field label="الموقف"><Select value={f.stop} onChange={(e) => setF({ ...f, stop: e.target.value })}><option value="">—</option>{(stops ?? []).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select></Field><Field label="الاتجاه"><Select value={f.dir} onChange={(e) => setF({ ...f, dir: e.target.value })}>{Object.entries(DIR).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</Select></Field><Field label="عدد الأشهر"><Input type="number" min={1} max={12} value={f.months} onChange={(e) => setF({ ...f, months: e.target.value })} /></Field><Field label="أول قسط" className="col-span-2"><Input type="date" value={f.first} onChange={(e) => setF({ ...f, first: e.target.value })} /></Field></div>{r && <p className="text-sm text-stone-600">{f.months} أقساط، كل شهر {fmtMoney(fee)}</p>}</div></Modal>
}
function Stops() {
  const { data: routes } = useRoutes(); const [r, setR] = useState(''); const v = r || routes?.[0]?.id || ''
  if (routes && !routes.length) return <Nothing>أضف خطاً أولاً</Nothing>
  return <><Select aria-label="الخط" className="mb-4 max-w-xs" value={v} onChange={(e) => setR(e.target.value)}>{(routes ?? []).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select>{v && <CrudPage key={v} title="مواقف الخط" table="route_stops" module="transport" filter={{ route_id: v }} fixed={{ route_id: v }} orderBy="stop_no" ascending searchKeys={['name', 'area']} canDelete columns={[{ key: 'stop_no', label: 'الترتيب' }, { key: 'name', label: 'الموقف' }, { key: 'area', label: 'المنطقة' }, { key: 'pickup_time', label: 'الصعود', render: (x) => x.pickup_time?.slice(0, 5) ?? '—' }, { key: 'dropoff_time', label: 'النزول', render: (x) => x.dropoff_time?.slice(0, 5) ?? '—' }]} fields={[{ name: 'stop_no', label: 'الترتيب', type: 'number', required: true }, { name: 'name', label: 'الموقف', required: true }, { name: 'area', label: 'المنطقة' }, { name: 'pickup_time', label: 'وقت الصعود', type: 'time' }, { name: 'dropoff_time', label: 'وقت النزول', type: 'time' }]} />}</>
}
