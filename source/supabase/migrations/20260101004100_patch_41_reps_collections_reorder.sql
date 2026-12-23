-- ============================================================================
-- patch 41: المندوبون وخطوط التوزيع، التحصيل على عدة فواتير، أوامر شراء من النواقص
-- ============================================================================

-- ───────── دور المندوب والصلاحيات ─────────
insert into public.roles (code, name, description, is_system, all_branches)
values ('sales_rep', 'مندوب مبيعات', 'خطوط التوزيع: زيارات وطلبات وتحصيل', true, false)
on conflict (code) do nothing;
insert into public.permissions (module, action)
select m, a from unnest(array['routes','collections']) m, unnest(array['view','create','update','delete','print','export','approve','cancel']) a
on conflict (module, action) do nothing;
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id from public.roles r join public.permissions p on p.module in ('routes','collections')
 where r.code in ('super_admin','head_office')
    or (r.code = 'accountant' and ((p.module = 'collections' and p.action in ('view','create','print','export')) or (p.module = 'routes' and p.action in ('view','export'))))
    or (r.code = 'branch_manager' and p.action in ('view','create','update','print'))
on conflict do nothing;
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id from public.roles r join public.permissions p on (p.module, p.action) in (
  ('routes','view'), ('routes','create'), ('collections','view'), ('collections','create'), ('collections','print'),
  ('customers','view'), ('customers','create'), ('sales_orders','view'), ('sales_orders','create'), ('sales_orders','update'), ('sales_orders','print'),
  ('products','view'), ('inventory','view'), ('sales','view'), ('deliveries','view'))
 where r.code = 'sales_rep'
on conflict do nothing;

-- ───────── الخطوط والزيارات ─────────
create table if not exists public.sales_routes (
  id         uuid primary key default gen_random_uuid(),
  name       text not null unique check (btrim(name) <> ''),
  branch_id  uuid not null references public.branches(id),
  rep_id     uuid references public.employees(id),
  visit_days smallint[] not null default '{}' check (visit_days <@ array[0,1,2,3,4,5,6]::smallint[]),   -- 0 = الأحد
  note       text,
  is_active  boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid default auth.uid()
);
create index if not exists idx_routes_branch on public.sales_routes (branch_id);
create index if not exists idx_routes_rep on public.sales_routes (rep_id);
alter table public.customers
  add column if not exists route_id    uuid references public.sales_routes(id) on delete set null,
  add column if not exists visit_order int not null default 0;
create index if not exists idx_customers_route on public.customers (route_id, visit_order) where route_id is not null;

create table if not exists public.rep_visits (
  id             uuid primary key default gen_random_uuid(),
  visit_date     date not null default current_date,
  route_id       uuid references public.sales_routes(id) on delete set null,
  branch_id      uuid not null references public.branches(id),
  rep_id         uuid not null references public.employees(id),
  customer_id    uuid not null references public.customers(id),
  result         text not null check (result in ('order','collection','no_order','closed')),
  sales_order_id uuid references public.sales_orders(id) on delete set null,
  note           text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid default auth.uid()
);
create index if not exists idx_visits_rep_date on public.rep_visits (rep_id, visit_date desc);
create index if not exists idx_visits_customer on public.rep_visits (customer_id, visit_date desc);
create index if not exists idx_visits_route on public.rep_visits (route_id);
create index if not exists idx_visits_branch on public.rep_visits (branch_id, visit_date desc);
create index if not exists idx_visits_order on public.rep_visits (sales_order_id) where sales_order_id is not null;

alter table public.sales_orders add column if not exists rep_id uuid references public.employees(id);
create index if not exists idx_so_rep on public.sales_orders (rep_id, order_date desc) where rep_id is not null;

-- التحصيل: رقم إيصال واحد لدفعة موزعة على عدة فواتير
alter table public.customer_payments
  add column if not exists receipt_no text,
  add column if not exists rep_id     uuid references public.employees(id),
  add column if not exists note       text;
create index if not exists idx_cp_receipt on public.customer_payments (receipt_no) where receipt_no is not null;
create index if not exists idx_cp_rep on public.customer_payments (rep_id, paid_at desc) where rep_id is not null;

-- المندوب يرى خطوطه وزياراته فقط؛ من يملك «تعديل الخطوط» أو «تصديرها» يرى خطوط فروعه كلها
create or replace function public.internal_my_employee() returns uuid
language sql stable security definer set search_path = public as $$ select employee_id from public.profiles where id = auth.uid() and is_active $$;
create or replace function public.internal_all_routes() returns boolean
language sql stable security definer set search_path = public as $$ select public.has_permission('routes','update') or public.has_permission('routes','export') $$;
do $$
declare t text;
begin
  foreach t in array array['sales_routes','rep_visits'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('create policy sel on public.%I for select to authenticated using (branch_id = any ((select public.my_branch_ids())::uuid[]) and (select public.has_permission(''routes'',''view'')) and ((select public.internal_all_routes()) or rep_id = (select public.internal_my_employee())))', t);
    execute format('create trigger set_updated_at before update on public.%I for each row execute function public.trg_set_updated_at()', t);
    execute format('create trigger audit after insert or update or delete on public.%I for each row execute function public.trg_audit(''routes'')', t);
  end loop;
end $$;
grant select, insert, update on public.sales_routes to authenticated;
grant select on public.rep_visits to authenticated;
create policy ins on public.sales_routes for insert to authenticated
  with check (branch_id = any ((select public.my_branch_ids())::uuid[]) and (select public.has_permission('routes','create')) and (select public.has_permission('routes','update')));
create policy upd on public.sales_routes for update to authenticated
  using (branch_id = any ((select public.my_branch_ids())::uuid[]) and (select public.has_permission('routes','update')))
  with check (branch_id = any ((select public.my_branch_ids())::uuid[]) and (select public.has_permission('routes','update')));

-- عملاء الخط وترتيب الزيارة
create or replace function public.fn_set_route_customers(p_route uuid, p_customers uuid[]) returns int
language plpgsql security definer set search_path = public as $$
declare v_branch uuid; v_n int;
begin
  if not public.has_permission('routes','update') then raise exception 'FORBIDDEN'; end if;
  select branch_id into v_branch from public.sales_routes where id = p_route for update;
  if v_branch is null or not public.can_access_branch(v_branch) then raise exception 'NOT_FOUND'; end if;
  update public.customers set route_id = null, visit_order = 0 where route_id = p_route and not (id = any (coalesce(p_customers, '{}')));
  update public.customers c set route_id = p_route, visit_order = x.ord from unnest(coalesce(p_customers, '{}')) with ordinality x(id, ord) where c.id = x.id;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- كشف الزيارات ليوم: عملاء خطوط هذا اليوم مع الرصيد وآخر فاتورة وحالة الزيارة
create or replace function public.fn_route_sheet(p_date date default current_date, p_rep uuid default null)
returns table (route_id uuid, route_name text, rep_id uuid, rep_name text, customer_id uuid, customer_name text, phone text, address text,
               visit_order int, balance_due numeric, overdue numeric, last_invoice_at timestamptz, visit_id uuid, visit_result text)
language plpgsql stable security definer set search_path = public as $$
declare v_all boolean := public.internal_all_routes(); v_me uuid := public.internal_my_employee(); v_branches uuid[] := public.my_branch_ids();
begin
  if not public.has_permission('routes','view') then raise exception 'FORBIDDEN'; end if;
  return query
    select r.id, r.name, r.rep_id, e.full_name, c.id, c.name, c.phone, c.address, c.visit_order,
           coalesce((select sum(jl.debit - jl.credit) from public.journal_lines jl where jl.party_type = 'customer' and jl.party_id = c.id), 0),
           coalesce((select sum(i.remaining) from public.sales_invoices i where i.customer_id = c.id and i.remaining > 0 and i.status <> 'cancelled' and i.due_date < p_date), 0),
           (select max(i.invoice_date) from public.sales_invoices i where i.customer_id = c.id and i.status <> 'cancelled'),
           v.id, v.result
      from public.sales_routes r
      join public.customers c on c.route_id = r.id and c.is_active
      left join public.employees e on e.id = r.rep_id
      left join lateral (select rv.id, rv.result from public.rep_visits rv where rv.customer_id = c.id and rv.visit_date = p_date order by rv.created_at desc limit 1) v on true
     where r.is_active and r.branch_id = any (v_branches) and extract(dow from p_date)::smallint = any (r.visit_days)
       and (v_all or r.rep_id = v_me) and (p_rep is null or r.rep_id = p_rep)
     order by r.name, c.visit_order, c.name;
end $$;

create or replace function public.fn_log_visit(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_c public.customers%rowtype; v_r public.sales_routes%rowtype; v_rep uuid; v_me uuid := public.internal_my_employee(); v_id uuid; v_date date := coalesce(nullif(p ->> 'visit_date', '')::date, current_date);
begin
  if not public.has_permission('routes','create') then raise exception 'FORBIDDEN'; end if;
  select * into v_c from public.customers where id = (p ->> 'customer_id')::uuid;
  if not found or v_c.route_id is null then raise exception 'CUSTOMER_NOT_FOUND'; end if;
  select * into v_r from public.sales_routes where id = v_c.route_id;
  if not public.can_access_branch(v_r.branch_id) then raise exception 'FORBIDDEN_BRANCH'; end if;
  if not public.internal_all_routes() and v_r.rep_id is distinct from v_me then raise exception 'FORBIDDEN'; end if;
  if v_date > current_date + 1 or v_date < current_date - 7 then raise exception 'INVALID_DATES'; end if;
  v_rep := coalesce(v_r.rep_id, v_me);
  if v_rep is null then raise exception 'REP_REQUIRED'; end if;
  -- زيارة واحدة لكل عميل في اليوم: التكرار يحدّث نتيجتها
  select id into v_id from public.rep_visits where customer_id = v_c.id and visit_date = v_date and rep_id = v_rep limit 1;
  if v_id is null then
    insert into public.rep_visits (visit_date, route_id, branch_id, rep_id, customer_id, result, sales_order_id, note)
    values (v_date, v_r.id, v_r.branch_id, v_rep, v_c.id, p ->> 'result', nullif(p ->> 'sales_order_id', '')::uuid, nullif(btrim(p ->> 'note'), ''))
    returning id into v_id;
  else
    update public.rep_visits set result = p ->> 'result', sales_order_id = coalesce(nullif(p ->> 'sales_order_id', '')::uuid, sales_order_id),
           note = coalesce(nullif(btrim(p ->> 'note'), ''), note) where id = v_id;
  end if;
  return v_id;
end $$;

create or replace function public.fn_rep_performance(p_from date, p_to date)
returns table (rep_id uuid, rep_name text, visits bigint, orders bigint, orders_total numeric, invoices bigint, sales_total numeric, collected numeric, customers bigint)
language plpgsql stable security definer set search_path = public as $$
declare v_all boolean := public.internal_all_routes(); v_me uuid := public.internal_my_employee(); v_branches uuid[] := public.my_branch_ids();
begin
  if not public.has_permission('routes','view') then raise exception 'FORBIDDEN'; end if;
  return query
    with reps as (
      select distinct e.id, e.full_name from public.employees e
       where e.branch_id = any (v_branches) and (v_all or e.id = v_me)
         and (exists (select 1 from public.sales_routes r where r.rep_id = e.id)
              or exists (select 1 from public.profiles p join public.roles ro on ro.id = p.role_id where p.employee_id = e.id and ro.code = 'sales_rep')))
    select x.id, x.full_name,
      (select count(*) from public.rep_visits v where v.rep_id = x.id and v.visit_date between p_from and p_to),
      (select count(*) from public.sales_orders o where o.rep_id = x.id and o.doc_kind = 'order' and o.status <> 'cancelled' and o.order_date between p_from and p_to),
      coalesce((select sum(o.total) from public.sales_orders o where o.rep_id = x.id and o.doc_kind = 'order' and o.status <> 'cancelled' and o.order_date between p_from and p_to), 0),
      (select count(*) from public.sales_invoices i where i.sold_by = x.id and i.status <> 'cancelled' and i.invoice_date >= p_from and i.invoice_date < p_to + 1),
      coalesce((select sum(i.total) from public.sales_invoices i where i.sold_by = x.id and i.status <> 'cancelled' and i.invoice_date >= p_from and i.invoice_date < p_to + 1), 0),
      coalesce((select sum(cp.amount) from public.customer_payments cp where cp.rep_id = x.id and cp.paid_at between p_from and p_to), 0),
      (select count(*) from public.customers c join public.sales_routes r on r.id = c.route_id where r.rep_id = x.id and c.is_active)
      from reps x order by 7 desc, 2;
end $$;

-- أمر البيع يُنسب لمندوبه: مندوب الخط، أو من أنشأه إن كان مندوباً
create or replace function public.trg_order_rep() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.rep_id is null then
    if public.auth_role_code() = 'sales_rep' then new.rep_id := public.internal_my_employee();
    elsif new.customer_id is not null then
      select r.rep_id into new.rep_id from public.customers c join public.sales_routes r on r.id = c.route_id where c.id = new.customer_id;
    end if;
  end if;
  return new;
end $$;
create trigger order_rep before insert on public.sales_orders for each row execute function public.trg_order_rep();

-- ───────── تحصيل موزّع على عدة فواتير ─────────
-- p: {customer_id, amount, payment_method_id, paid_at, branch_id, rep_id, note, allocations?: [{invoice_id, amount}]}
-- بلا توزيع محدد: يُسدَّد الأقدم استحقاقاً أولاً، والزائد يبقى على حساب العميل
create or replace function public.fn_collect_payment(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_cust public.customers%rowtype; v_amount numeric := round((p ->> 'amount')::numeric, 3); v_method uuid := nullif(p ->> 'payment_method_id', '')::uuid;
  v_shift public.shifts%rowtype; v_branch uuid; v_date date := coalesce(nullif(p ->> 'paid_at', '')::date, current_date);
  v_rep uuid := coalesce(nullif(p ->> 'rep_id', '')::uuid, public.internal_my_employee()); v_base text := public.internal_base_currency();
  v_no text; v_left numeric; v_take numeric; r record; v_rows jsonb := '[]'::jsonb; v_manual boolean := coalesce(jsonb_typeof(p -> 'allocations') = 'array', false); v_branches uuid[] := public.my_branch_ids();
begin
  if not (public.has_permission('collections','create') or public.has_permission('customers','update')) then raise exception 'FORBIDDEN'; end if;
  if v_amount is null or v_amount <= 0 then raise exception 'INVALID_PAYMENT'; end if;
  select * into v_cust from public.customers where id = (p ->> 'customer_id')::uuid for update;
  if not found then raise exception 'CUSTOMER_NOT_FOUND'; end if;
  if coalesce(v_cust.currency_code, v_base) <> v_base or exists (select 1 from public.payment_methods where id = v_method and coalesce(currency_code, v_base) <> v_base) then
    raise exception 'USE_VOUCHER_FC';
  end if;
  if not exists (select 1 from public.payment_methods where id = v_method and is_active) then raise exception 'INVALID_PAYMENT'; end if;
  select * into v_shift from public.shifts where user_id = auth.uid() and status = 'open';
  v_branch := coalesce(v_shift.branch_id, nullif(p ->> 'branch_id', '')::uuid, public.auth_branch_id());
  if v_branch is null or not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  perform public.internal_assert_open(v_date);
  if v_manual and (select coalesce(sum((x ->> 'amount')::numeric), 0) from jsonb_array_elements(p -> 'allocations') x) > v_amount + 0.0005 then raise exception 'ALLOCATION_EXCEEDS_AMOUNT'; end if;

  v_no := public.internal_next_doc_no('receipt', v_branch);
  v_left := v_amount;
  for r in select i.id, i.invoice_no, i.remaining, a.amount as want
             from public.sales_invoices i
             left join (select (x ->> 'invoice_id')::uuid as id, sum(round((x ->> 'amount')::numeric, 3)) as amount
                          from jsonb_array_elements(case when v_manual then p -> 'allocations' else '[]'::jsonb end) x group by 1) a on a.id = i.id
            where i.customer_id = v_cust.id and i.status <> 'cancelled' and i.remaining > 0 and i.branch_id = any (v_branches) and (not v_manual or a.amount > 0)
            order by i.due_date nulls last, i.invoice_date, i.invoice_no for update of i
  loop
    exit when v_left <= 0;
    if v_manual and r.want > r.remaining then raise exception 'PAYMENT_EXCEEDS_REMAINING'; end if;
    v_take := case when v_manual then least(r.want, v_left) else least(r.remaining, v_left) end;
    insert into public.customer_payments (customer_id, invoice_id, branch_id, shift_id, amount, payment_method_id, paid_at, receipt_no, rep_id, note)
    values (v_cust.id, r.id, v_branch, v_shift.id, v_take, v_method, v_date, v_no, v_rep, nullif(btrim(p ->> 'note'), ''));
    v_rows := v_rows || jsonb_build_object('invoice_id', r.id, 'invoice_no', r.invoice_no, 'amount', v_take, 'remaining', r.remaining - v_take);
    v_left := v_left - v_take;
  end loop;
  -- فاتورة طُلب تسديدها ولم تُجد (ليست للعميل، أو مسددة): نرفض بدل تحويلها بصمت إلى الحساب
  if v_manual and jsonb_array_length(v_rows) <> (select count(distinct x ->> 'invoice_id') from jsonb_array_elements(p -> 'allocations') x where (x ->> 'amount')::numeric > 0) then
    raise exception 'INVALID_INVOICE';
  end if;
  if v_left > 0 then
    insert into public.customer_payments (customer_id, branch_id, shift_id, amount, payment_method_id, paid_at, receipt_no, rep_id, note)
    values (v_cust.id, v_branch, v_shift.id, v_left, v_method, v_date, v_no, v_rep, nullif(btrim(p ->> 'note'), ''));
  end if;
  return jsonb_build_object('receipt_no', v_no, 'amount', v_amount, 'on_account', v_left, 'allocations', v_rows, 'customer', v_cust.name, 'paid_at', v_date);
end $$;

-- ───────── النواقص وأوامر الشراء ─────────
-- المتوقع = المتاح + المطلوب من الموردين. من نزل عن الحد الأدنى يُقترح شراؤه حتى الحد الأعلى (أو ضعف الأدنى)،
-- ولا يقل عن بيع 14 يوماً، مقرَّباً لأعلى إلى وحدة الشراء.
create or replace function public.fn_reorder_suggestions(p_branch uuid default null)
returns table (product_id uuid, product_name text, sku text, on_hand numeric, reserved numeric, on_order numeric, min_stock numeric, max_stock numeric,
               sold_30 numeric, supplier_id uuid, supplier_name text, product_unit_id uuid, unit_name text, unit_factor numeric, suggest_units numeric, unit_cost numeric)
language plpgsql stable security definer set search_path = public as $$
declare v_branches uuid[] := public.my_branch_ids(); v_cost boolean := public.has_permission('costs','view');
begin
  if not public.has_permission('purchase_orders','create') then raise exception 'FORBIDDEN'; end if;
  if p_branch is not null then
    if not public.can_access_branch(p_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
    v_branches := array[p_branch];
  end if;
  return query
    with s as (select b.product_id as pid, sum(b.qty_on_hand) as oh, sum(b.qty_reserved) as rs from public.stock_balances b where b.branch_id = any (v_branches) group by 1),
    po as (select i.product_id as pid, sum(greatest(i.qty - i.received_qty, 0)) as q from public.purchase_order_items i join public.purchase_orders o on o.id = i.po_id
            where o.status in ('draft','approved','partially_received') and o.branch_id = any (v_branches) group by 1),
    sold as (select i.product_id as pid, sum(i.qty) as q from public.sales_invoice_items i join public.sales_invoices v on v.id = i.invoice_id
              where v.status <> 'cancelled' and v.invoice_date >= now() - interval '30 days' and v.branch_id = any (v_branches) group by 1),
    last_buy as (select distinct on (i.product_id) i.product_id as pid, v.supplier_id as sid, i.unit_cost as cost
                   from public.purchase_invoice_items i join public.purchase_invoices v on v.id = i.invoice_id
                  where v.status = 'posted' order by i.product_id, v.invoice_date desc, v.created_at desc),
    c as (select p.id, p.name, p.sku, p.min_stock as mn, p.max_stock as mx, coalesce(s.oh, 0) as oh, coalesce(s.rs, 0) as rs, coalesce(po.q, 0) as oo, coalesce(sold.q, 0) as s30,
                 coalesce(p.supplier_id, lb.sid) as sid, coalesce(lb.cost, p.cost_price) as cost, u.id as uid, coalesce(u.name, bu.name) as uname, coalesce(u.factor, 1) as f
            from public.products p
            left join s on s.pid = p.id left join po on po.pid = p.id left join sold on sold.pid = p.id left join last_buy lb on lb.pid = p.id
            left join public.product_units u on u.product_id = p.id and u.is_active and u.is_purchase_default
            left join public.units bu on bu.id = p.unit_id
           where p.is_active and p.min_stock > 0)
    select c.id, c.name, c.sku, c.oh, c.rs, c.oo, c.mn, c.mx, c.s30, c.sid, sp.name, c.uid, c.uname, c.f,
           ceil(greatest(greatest(coalesce(c.mx, c.mn * 2), c.mn, c.s30 * 14 / 30) - (c.oh - c.rs + c.oo), 0) / c.f),
           case when v_cost then round(c.cost * c.f, 4) end
      from c left join public.suppliers sp on sp.id = c.sid
     where c.oh - c.rs + c.oo <= c.mn
     order by sp.name nulls last, c.name;
end $$;

-- p_items: [{supplier_id, product_id, product_unit_id, qty, unit_cost}] ← أمر شراء (مسودة) لكل مورد
create or replace function public.fn_create_reorder_pos(p_branch uuid, p_items jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_sup uuid; v_res jsonb := '[]'::jsonb; v_po jsonb;
begin
  if not public.has_permission('purchase_orders','create') then raise exception 'FORBIDDEN'; end if;
  if jsonb_array_length(coalesce(p_items, '[]'::jsonb)) = 0 then raise exception 'NO_ITEMS'; end if;
  if exists (select 1 from jsonb_array_elements(p_items) x where nullif(x ->> 'supplier_id', '') is null) then raise exception 'PARTY_REQUIRED'; end if;
  for v_sup in select distinct (x ->> 'supplier_id')::uuid from jsonb_array_elements(p_items) x loop
    v_po := public.fn_save_purchase_order(jsonb_build_object('supplier_id', v_sup, 'branch_id', p_branch, 'note', 'أُنشئ من النواقص',
      'items', (select jsonb_agg(jsonb_build_object('product_id', x ->> 'product_id', 'product_unit_id', x ->> 'product_unit_id', 'qty', x ->> 'qty',
                  'unit_cost', coalesce(nullif(x ->> 'unit_cost', '')::numeric,
                    (select p.cost_price from public.products p where p.id = (x ->> 'product_id')::uuid) * (select u.factor from public.internal_unit((x ->> 'product_id')::uuid, nullif(x ->> 'product_unit_id', '')::uuid) u))))
                  from jsonb_array_elements(p_items) x where (x ->> 'supplier_id')::uuid = v_sup)));
    v_res := v_res || (v_po || jsonb_build_object('supplier_id', v_sup, 'supplier', (select name from public.suppliers where id = v_sup)));
  end loop;
  return v_res;
end $$;

-- ───────── صلاحيات التنفيذ ─────────
revoke execute on function public.trg_order_rep() from public, anon, authenticated;
revoke execute on function public.internal_my_employee(), public.internal_all_routes(), public.fn_set_route_customers(uuid, uuid[]), public.fn_route_sheet(date, uuid), public.fn_log_visit(jsonb),
  public.fn_rep_performance(date, date), public.fn_collect_payment(jsonb), public.fn_reorder_suggestions(uuid), public.fn_create_reorder_pos(uuid, jsonb) from public, anon;
grant execute on function public.internal_my_employee(), public.internal_all_routes(), public.fn_set_route_customers(uuid, uuid[]), public.fn_route_sheet(date, uuid), public.fn_log_visit(jsonb),
  public.fn_rep_performance(date, date), public.fn_collect_payment(jsonb), public.fn_reorder_suggestions(uuid), public.fn_create_reorder_pos(uuid, jsonb) to authenticated;
