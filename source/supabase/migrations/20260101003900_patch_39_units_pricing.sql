-- ============================================================================
-- patch 39: وحدات متعددة للمنتج (حبة، شدة، كرتون) وقوائم الأسعار
--  • المخزون والتكلفة يبقيان بالوحدة الأساسية؛ المستند يحفظ الوحدة التي بيعت أو اشتُريت
--  • السعر يُحسب في الخادم: قائمة العميل ← سعر الكمية ← جملة أو تجزئة
--  • حد أدنى للسعر، ومنع البيع تحت التكلفة (إعدادان اختياريان)
-- المستدعي القديم الذي لا يرسل وحدة يعمل كما هو (المعامل 1)
-- ============================================================================

-- ───────── وحدات المنتج ─────────
create table if not exists public.product_units (
  id                   uuid primary key default gen_random_uuid(),
  product_id           uuid not null references public.products(id) on delete cascade,
  name                 text not null check (btrim(name) <> ''),
  factor               numeric(14,3) not null check (factor > 0),          -- كم وحدة أساسية فيها
  barcode              text unique,
  retail_price         numeric(15,3) check (retail_price >= 0),            -- فارغ = سعر الوحدة الأساسية × المعامل
  wholesale_price      numeric(15,3) check (wholesale_price >= 0),
  is_purchase_default  boolean not null default false,
  is_wholesale_default boolean not null default false,
  is_active            boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid default auth.uid(),
  unique (product_id, name)
);
create unique index if not exists uq_product_units_purchase on public.product_units (product_id) where is_purchase_default and is_active;
create unique index if not exists uq_product_units_wholesale on public.product_units (product_id) where is_wholesale_default and is_active;

alter table public.products
  add column if not exists min_price   numeric(15,3) check (min_price >= 0),   -- أقل سعر بيع للوحدة الأساسية
  add column if not exists max_stock   numeric(14,3) check (max_stock >= 0),   -- المستوى المستهدف عند إعادة الطلب
  add column if not exists supplier_id uuid references public.suppliers(id);
create index if not exists idx_products_supplier on public.products (supplier_id);
grant select (min_price, max_stock, supplier_id) on public.products to authenticated;

-- ───────── قوائم الأسعار ─────────
create table if not exists public.price_lists (
  id             uuid primary key default gen_random_uuid(),
  name           text not null unique check (btrim(name) <> ''),
  base           text not null default 'wholesale' check (base in ('retail','wholesale')),
  adjust_percent numeric(6,2) not null default 0 check (adjust_percent between -90 and 500),
  note           text,
  is_active      boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid default auth.uid()
);
create table if not exists public.price_list_items (
  id              uuid primary key default gen_random_uuid(),
  price_list_id   uuid not null references public.price_lists(id) on delete cascade,
  product_id      uuid not null references public.products(id) on delete cascade,
  product_unit_id uuid references public.product_units(id) on delete cascade,   -- فارغ = الوحدة الأساسية
  min_qty         numeric(14,3) not null default 1 check (min_qty > 0),         -- يسري من هذه الكمية (بنفس الوحدة)
  price           numeric(15,3) not null check (price >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid default auth.uid(),
  unique nulls not distinct (price_list_id, product_id, product_unit_id, min_qty)
);
create index if not exists idx_price_list_items_product on public.price_list_items (product_id);
create index if not exists idx_price_list_items_unit on public.price_list_items (product_unit_id);

alter table public.customers
  add column if not exists customer_type text not null default 'retail' check (customer_type in ('retail','wholesale')),
  add column if not exists price_list_id uuid references public.price_lists(id);
create index if not exists idx_customers_price_list on public.customers (price_list_id);

-- ───────── الوحدة في بنود المستندات ─────────
alter table public.sales_invoice_items
  alter column unit_price type numeric(18,6),
  add column if not exists product_unit_id uuid references public.product_units(id) on delete set null,
  add column if not exists unit_name    text,
  add column if not exists unit_factor  numeric(14,3) not null default 1,
  add column if not exists unit_qty     numeric(14,3),
  add column if not exists unit_price_u numeric(15,3);
alter table public.sales_order_items
  alter column unit_price type numeric(18,6),
  add column if not exists product_unit_id uuid references public.product_units(id) on delete set null,
  add column if not exists unit_name    text,
  add column if not exists unit_factor  numeric(14,3) not null default 1,
  add column if not exists unit_qty     numeric(14,3),
  add column if not exists unit_price_u numeric(15,3);
alter table public.purchase_invoice_items
  add column if not exists product_unit_id uuid references public.product_units(id) on delete set null,
  add column if not exists unit_name    text,
  add column if not exists unit_factor  numeric(14,3) not null default 1,
  add column if not exists unit_qty     numeric(14,3),
  add column if not exists unit_cost_u  numeric(15,4);
alter table public.purchase_order_items
  add column if not exists product_unit_id uuid references public.product_units(id) on delete set null,
  add column if not exists unit_name    text,
  add column if not exists unit_factor  numeric(14,3) not null default 1,
  add column if not exists unit_qty     numeric(14,3),
  add column if not exists unit_cost_u  numeric(15,4);
create index if not exists idx_sii_unit on public.sales_invoice_items (product_unit_id) where product_unit_id is not null;
create index if not exists idx_soi_unit on public.sales_order_items (product_unit_id) where product_unit_id is not null;
create index if not exists idx_pii_unit on public.purchase_invoice_items (product_unit_id) where product_unit_id is not null;
create index if not exists idx_poi_unit on public.purchase_order_items (product_unit_id) where product_unit_id is not null;
grant select (product_unit_id, unit_name, unit_factor, unit_qty, unit_price_u) on public.sales_invoice_items to authenticated;

-- ───────── الحماية ─────────
do $$
declare t text;
begin
  foreach t in array array['product_units','price_lists','price_list_items'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('create trigger set_updated_at before update on public.%I for each row execute function public.trg_set_updated_at()', t);
    execute format('create trigger audit after insert or update or delete on public.%I for each row execute function public.trg_audit(%L)', t, case t when 'product_units' then 'products' else 'price_lists' end);
  end loop;
end $$;
-- سعر الجملة لا يُقرأ مباشرة، فقط عبر fn_product_units لمن يملك صلاحيته
grant select (id, product_id, name, factor, barcode, retail_price, is_purchase_default, is_wholesale_default, is_active, created_at, updated_at) on public.product_units to authenticated;
create policy sel on public.product_units for select to authenticated using ((select public.is_active_user()));
grant select, insert, update, delete on public.price_lists, public.price_list_items to authenticated;
create policy sel on public.price_lists for select to authenticated
  using ((select public.has_permission('price_lists','view')) or (select public.has_permission('customers','view')));
create policy sel on public.price_list_items for select to authenticated using ((select public.has_permission('price_lists','view')));
do $$
declare t text;
begin
  foreach t in array array['price_lists','price_list_items'] loop
    execute format('create policy ins on public.%I for insert to authenticated with check ((select public.has_permission(''price_lists'',''create'')))', t);
    execute format('create policy upd on public.%I for update to authenticated using ((select public.has_permission(''price_lists'',''update''))) with check ((select public.has_permission(''price_lists'',''update'')))', t);
    execute format('create policy del on public.%I for delete to authenticated using ((select public.has_permission(''price_lists'',''delete'')))', t);
  end loop;
end $$;

-- approve = البيع بأقل من السعر المحدد أو الحد الأدنى
insert into public.permissions (module, action)
select 'price_lists', a from unnest(array['view','create','update','delete','print','export','approve','cancel']) a
on conflict (module, action) do nothing;
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id from public.roles r join public.permissions p on p.module = 'price_lists'
 where r.code in ('super_admin','head_office') or (r.code in ('accountant','branch_manager') and p.action = 'view')
on conflict do nothing;

-- ───────── الوحدة: الاسم والمعامل ─────────
create or replace function public.internal_unit(p_product uuid, p_unit uuid, out name text, out factor numeric)
language plpgsql stable security definer set search_path = public as $$
begin
  if p_unit is null then
    select u.name into name from public.products p left join public.units u on u.id = p.unit_id where p.id = p_product;
    factor := 1; return;
  end if;
  select pu.name, pu.factor into name, factor from public.product_units pu where pu.id = p_unit and pu.product_id = p_product and pu.is_active;
  if not found then raise exception 'INVALID_UNIT'; end if;
end $$;

-- ───────── السعر: قائمة العميل ← سعر الكمية ← جملة/تجزئة ─────────
create or replace function public.internal_sell_price(p_product uuid, p_unit uuid, p_customer uuid, p_branch uuid, p_qty numeric, p_channel text)
returns numeric language plpgsql stable security definer set search_path = public as $$
declare
  v_prod public.products%rowtype; v_unit public.product_units%rowtype; v_factor numeric := 1;
  v_type text; v_list public.price_lists%rowtype; v_kind text; v_price numeric;
  l_retail numeric; l_wholesale numeric; v_retail numeric; v_wholesale numeric;
begin
  select * into v_prod from public.products where id = p_product;
  if not found then raise exception 'PRODUCT_NOT_FOUND: %', p_product; end if;
  if p_unit is not null then
    select * into v_unit from public.product_units where id = p_unit and product_id = p_product and is_active;
    if not found then raise exception 'INVALID_UNIT'; end if;
    v_factor := v_unit.factor;
  end if;
  if p_customer is not null then
    select customer_type into v_type from public.customers where id = p_customer;
    select pl.* into v_list from public.customers c join public.price_lists pl on pl.id = c.price_list_id and pl.is_active where c.id = p_customer;
  end if;

  if v_list.id is not null then
    -- سعر محدد لنفس الوحدة، بأعلى شريحة كمية تحققت
    select price into v_price from public.price_list_items
     where price_list_id = v_list.id and product_id = p_product and product_unit_id is not distinct from p_unit and min_qty <= coalesce(p_qty, 1)
     order by min_qty desc limit 1;
    if v_price is not null then return v_price; end if;
    if p_unit is not null then   -- أو سعر الوحدة الأساسية × المعامل
      select price * v_factor into v_price from public.price_list_items
       where price_list_id = v_list.id and product_id = p_product and product_unit_id is null and min_qty <= coalesce(p_qty, 1) * v_factor
       order by min_qty desc limit 1;
      if v_price is not null then return round(v_price, 3); end if;
    end if;
  end if;

  -- سعر الدفعة التي ستُباع أولاً (من شاشة التسعيرة) يسبق سعر المنتج
  select l.retail_price, l.wholesale_price into l_retail, l_wholesale from public.stock_layers l
   where l.branch_id = p_branch and l.product_id = p_product and l.qty_on_hand - l.qty_reserved > 0
   order by case when public.internal_lot_order() = 'lifo' then -extract(epoch from l.first_received_at) else extract(epoch from l.first_received_at) end, l.created_at
   limit 1;
  v_retail := coalesce(v_unit.retail_price, coalesce(l_retail, v_prod.retail_price) * v_factor);
  v_wholesale := coalesce(nullif(v_unit.wholesale_price, 0), nullif(coalesce(l_wholesale, v_prod.wholesale_price), 0) * v_factor, v_retail);

  v_kind := coalesce(v_list.base, case when v_type = 'wholesale' or p_channel = 'wholesale' then 'wholesale' else 'retail' end);
  return round((case v_kind when 'wholesale' then v_wholesale else v_retail end) * (1 + coalesce(v_list.adjust_percent, 0) / 100), 3);
end $$;

-- أسعار سلة كاملة: [{product_id, product_unit_id, qty}] ← سعر كل سطر بنفس الترتيب
create or replace function public.fn_sell_prices(p_items jsonb, p_customer uuid default null, p_branch uuid default null, p_channel text default 'retail')
returns table (idx int, price numeric) language plpgsql stable security definer set search_path = public as $$
declare v_branch uuid := coalesce(p_branch, public.auth_branch_id());
begin
  if not (public.has_permission('pos','create') or public.has_permission('sales_orders','create') or public.has_permission('wholesale_sales','create')) then raise exception 'FORBIDDEN'; end if;
  if p_channel = 'wholesale' and not (public.has_permission('sales_orders','create') or public.has_permission('wholesale_sales','create')) then raise exception 'FORBIDDEN'; end if;
  if v_branch is null or not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  if jsonb_array_length(coalesce(p_items, '[]'::jsonb)) > 500 then raise exception 'INVALID_INPUT'; end if;
  return query
    select (x.ord - 1)::int, public.internal_sell_price((x.v ->> 'product_id')::uuid, nullif(x.v ->> 'product_unit_id', '')::uuid,
                                                        p_customer, v_branch, coalesce((x.v ->> 'qty')::numeric, 1), p_channel)
      from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) with ordinality x(v, ord);
end $$;

create or replace function public.internal_setting_on(p_key text, p_default boolean default false) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select (value ->> 'value')::boolean from public.settings where key = p_key and branch_id is null limit 1), p_default)
$$;

-- ───────── الحد الأدنى للسعر والتكلفة ─────────
create or replace function public.internal_check_floor(p_product uuid, p_qty numeric, p_net numeric, p_net_ex_tax numeric, p_cost numeric) returns void
language plpgsql stable security definer set search_path = public as $$
declare v_min numeric; v_name text;
begin
  if coalesce(p_qty, 0) <= 0 or public.has_permission('price_lists','approve') then return; end if;
  select min_price, name into v_min, v_name from public.products where id = p_product;
  if v_min is not null and p_net / p_qty < v_min - 0.0006 then raise exception 'PRICE_BELOW_MIN: %', v_name; end if;
  if public.internal_setting_on('sales.block_below_cost') and p_net_ex_tax / p_qty < coalesce(p_cost, 0) - 0.0006 then
    raise exception 'PRICE_BELOW_COST: %', v_name;
  end if;
end $$;

-- ───────── حفظ وحدات المنتج ─────────
create or replace function public.fn_product_units(p_product uuid)
returns table (id uuid, name text, factor numeric, barcode text, retail_price numeric, wholesale_price numeric, is_purchase_default boolean, is_wholesale_default boolean)
language plpgsql stable security definer set search_path = public as $$
declare v_wh boolean := public.has_permission('wholesale','view');
begin
  if not public.has_permission('products','view') then raise exception 'FORBIDDEN'; end if;
  return query select u.id, u.name, u.factor, u.barcode, u.retail_price, case when v_wh then u.wholesale_price end, u.is_purchase_default, u.is_wholesale_default
                 from public.product_units u where u.product_id = p_product and u.is_active order by u.factor;
end $$;

create or replace function public.internal_save_product_units(p_product uuid, p_units jsonb, p_wholesale boolean) returns void
language plpgsql security definer set search_path = public as $$
declare it jsonb; v_id uuid; v_keep uuid[] := '{}'; v_name text; v_factor numeric; v_code text; v_old numeric; v_base text;
begin
  select u.name into v_base from public.products p left join public.units u on u.id = p.unit_id where p.id = p_product;
  update public.product_units set is_purchase_default = false, is_wholesale_default = false where product_id = p_product;
  for it in select * from jsonb_array_elements(coalesce(p_units, '[]'::jsonb)) loop
    v_name := btrim(it ->> 'name'); v_factor := nullif(it ->> 'factor', '')::numeric; v_code := nullif(btrim(it ->> 'barcode'), '');
    if coalesce(v_name, '') = '' or v_factor is null or v_factor <= 0 or v_factor = 1 or v_name = v_base then raise exception 'INVALID_UNIT'; end if;
    if v_code is not null and (exists (select 1 from public.products where barcode = v_code or sku = v_code)
        or exists (select 1 from public.product_barcodes where barcode = v_code)
        or exists (select 1 from public.product_units where barcode = v_code and (product_id <> p_product or name <> v_name) and id is distinct from nullif(it ->> 'id', '')::uuid)) then
      raise exception 'BARCODE_EXISTS: %', v_code;
    end if;
    v_id := null;
    select id, wholesale_price into v_id, v_old from public.product_units where product_id = p_product and (id = nullif(it ->> 'id', '')::uuid or name = v_name)
     order by (id = nullif(it ->> 'id', '')::uuid) desc nulls last limit 1;
    if v_id is null then
      insert into public.product_units (product_id, name, factor) values (p_product, v_name, v_factor) returning id into v_id; v_old := null;
    end if;
    update public.product_units
       set name = v_name, factor = v_factor, barcode = v_code, retail_price = nullif(it ->> 'retail_price', '')::numeric,
           wholesale_price = case when p_wholesale then nullif(it ->> 'wholesale_price', '')::numeric else v_old end,
           is_purchase_default = coalesce((it ->> 'is_purchase_default')::boolean, false),
           is_wholesale_default = coalesce((it ->> 'is_wholesale_default')::boolean, false), is_active = true
     where id = v_id;
    v_keep := v_keep || v_id;
  end loop;
  -- الوحدة المحذوفة تُوقف ولا تُمحى حتى تبقى المستندات القديمة صحيحة
  update public.product_units set is_active = false, barcode = null where product_id = p_product and not (id = any (v_keep));
end $$;
create or replace function public.fn_save_product_units(p_product uuid, p_units jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.has_permission('products','update') and not public.has_permission('products','create') then raise exception 'FORBIDDEN'; end if;
  perform 1 from public.products where id = p_product for update;
  if not found then raise exception 'NOT_FOUND'; end if;
  perform public.internal_save_product_units(p_product, p_units, public.has_permission('wholesale','view'));
end $$;

CREATE OR REPLACE FUNCTION public.fn_save_sales_order(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid := nullif(p ->> 'id', '')::uuid; v_kind text := coalesce(p ->> 'doc_kind', 'quote');
  v_branch uuid := coalesce(nullif(p ->> 'branch_id', '')::uuid, public.auth_branch_id());
  v_no text; v_status text; it jsonb; v_prod public.products%rowtype;
  v_qty numeric; v_price numeric; v_disc numeric; v_rate numeric; v_net numeric; v_tax numeric;
  v_sub numeric := 0; v_dsum numeric := 0; v_tsum numeric := 0; v_hdisc numeric := round(coalesce(nullif(p ->> 'discount', '')::numeric, 0), 3);
  v_incl boolean := public.internal_prices_include_tax();
  v_unit uuid; v_uname text; v_factor numeric; v_uqty numeric; v_gross numeric;
begin
  if v_kind not in ('quote','order') then raise exception 'INVALID_KIND'; end if;
  if not public.has_permission('sales_orders', case when v_id is null then 'create' else 'update' end) then raise exception 'FORBIDDEN'; end if;
  if v_branch is null or not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  if jsonb_array_length(coalesce(p -> 'items', '[]'::jsonb)) = 0 then raise exception 'NO_ITEMS'; end if;
  if v_hdisc < 0 then raise exception 'INVALID_DISCOUNT'; end if;
  if v_kind = 'order' and nullif(p ->> 'customer_id', '') is null then raise exception 'PARTY_REQUIRED'; end if;

  if v_id is not null then
    select status, order_no into v_status, v_no from public.sales_orders where id = v_id and public.can_access_branch(branch_id) for update;
    if not found then raise exception 'NOT_FOUND'; end if;
    if v_status not in ('draft','sent') then raise exception 'INVALID_STATUS: %', v_status; end if;
    delete from public.sales_order_items where order_id = v_id;
    update public.sales_orders
       set customer_id = nullif(p ->> 'customer_id', '')::uuid, customer_name = nullif(p ->> 'customer_name', ''),
           order_date = coalesce(nullif(p ->> 'order_date', '')::date, order_date), valid_until = nullif(p ->> 'valid_until', '')::date,
           delivery_date = nullif(p ->> 'delivery_date', '')::date, note = nullif(p ->> 'note', ''), terms = nullif(p ->> 'terms', '')
     where id = v_id;
  else
    v_no := public.internal_next_doc_no(case v_kind when 'quote' then 'quote' else 'sorder' end, v_branch);
    insert into public.sales_orders (order_no, doc_kind, branch_id, customer_id, customer_name, order_date, valid_until, delivery_date, note, terms,
                                     status)
    values (v_no, v_kind, v_branch, nullif(p ->> 'customer_id', '')::uuid, nullif(p ->> 'customer_name', ''),
            coalesce(nullif(p ->> 'order_date', '')::date, current_date), nullif(p ->> 'valid_until', '')::date,
            nullif(p ->> 'delivery_date', '')::date, nullif(p ->> 'note', ''), nullif(p ->> 'terms', ''),
            case v_kind when 'order' then 'accepted' else 'draft' end)
    returning id into v_id;
  end if;

  for it in select * from jsonb_array_elements(p -> 'items') loop
    select * into v_prod from public.products where id = (it ->> 'product_id')::uuid and is_active;
    if not found then raise exception 'PRODUCT_NOT_FOUND'; end if;
    -- الكمية والسعر بالوحدة المختارة (حبة أو كرتون)، والتخزين بالوحدة الأساسية
    v_unit := nullif(it ->> 'product_unit_id', '')::uuid;
    select u.name, u.factor into v_uname, v_factor from public.internal_unit(v_prod.id, v_unit) u;
    v_uqty := (it ->> 'qty')::numeric;
    if v_uqty is null or v_uqty <= 0 then raise exception 'INVALID_QTY'; end if;
    v_qty := round(v_uqty * v_factor, 3);
    v_price := round(coalesce(nullif(it ->> 'unit_price', '')::numeric,
      public.internal_sell_price(v_prod.id, v_unit, nullif(p ->> 'customer_id', '')::uuid, v_branch, v_uqty, 'retail')), 3);
    v_gross := round(v_uqty * v_price, 3);
    v_disc := round(coalesce(nullif(it ->> 'discount', '')::numeric, 0), 3);
    v_rate := coalesce((select rate from public.tax_rates where id = v_prod.tax_rate_id and is_active), 0);
    v_net := v_gross - v_disc;
    if v_net < 0 or v_disc < 0 then raise exception 'INVALID_DISCOUNT'; end if;
    v_tax := case when v_incl then round(v_net * v_rate / (100 + v_rate), 3) else round(v_net * v_rate / 100, 3) end;
    if v_kind = 'order' then
      perform public.internal_check_floor(v_prod.id, v_qty, v_net, case when v_incl then v_net - v_tax else v_net end, v_prod.cost_price);
    end if;
    insert into public.sales_order_items (order_id, product_id, qty, unit_price, discount, tax_rate, line_total,
                                          product_unit_id, unit_name, unit_factor, unit_qty, unit_price_u)
    values (v_id, v_prod.id, v_qty, round(v_price / v_factor, 6), v_disc, v_rate, case when v_incl then v_net else v_net + v_tax end,
            v_unit, v_uname, v_factor, v_uqty, v_price);
    v_sub := v_sub + v_gross; v_dsum := v_dsum + v_disc; v_tsum := v_tsum + v_tax;
  end loop;

  if v_incl then
    update public.sales_orders
       set tax_amount = case when v_sub - v_dsum > 0 then round(v_tsum * (v_sub - v_dsum - v_hdisc) / (v_sub - v_dsum), 3) else 0 end,
           discount = round(v_dsum + v_hdisc, 3),
           total = round(v_sub - v_dsum - v_hdisc, 3), prices_include_tax = true
     where id = v_id;
    update public.sales_orders set subtotal = round(v_sub, 3) - tax_amount where id = v_id;
  else
    update public.sales_orders
       set subtotal = round(v_sub, 3), discount = round(v_dsum + v_hdisc, 3), tax_amount = v_tsum,
           total = round(v_sub - v_dsum - v_hdisc + v_tsum, 3), prices_include_tax = false
     where id = v_id;
  end if;
  return jsonb_build_object('id', v_id, 'order_no', v_no);
end $function$;
CREATE OR REPLACE FUNCTION public.fn_save_purchase_order(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid := nullif(p ->> 'id', '')::uuid; v_sup public.suppliers%rowtype; v_status text;
  v_branch uuid := coalesce(nullif(p ->> 'branch_id', '')::uuid, public.internal_main_branch());
  it jsonb; v_qty numeric; v_cost numeric; v_disc numeric; v_rate numeric; v_net numeric; v_tax numeric;
  v_sub numeric := 0; v_dsum numeric := 0; v_tsum numeric := 0; v_hdisc numeric := round(coalesce(nullif(p ->> 'discount', '')::numeric, 0), 3);
  v_no text; v_unit uuid; v_uname text; v_factor numeric; v_uqty numeric; v_ucost numeric;
begin
  if not public.has_permission('purchase_orders', case when v_id is null then 'create' else 'update' end) then raise exception 'FORBIDDEN'; end if;
  if not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  select * into v_sup from public.suppliers where id = nullif(p ->> 'supplier_id', '')::uuid;
  if not found then raise exception 'PARTY_REQUIRED'; end if;
  if jsonb_array_length(coalesce(p -> 'items', '[]'::jsonb)) = 0 then raise exception 'NO_ITEMS'; end if;

  if v_id is not null then
    select status, po_no into v_status, v_no from public.purchase_orders where id = v_id for update;
    if not found then raise exception 'NOT_FOUND'; end if;
    if v_status <> 'draft' then raise exception 'INVALID_STATUS: %', v_status; end if;
    delete from public.purchase_order_items where po_id = v_id;
    update public.purchase_orders
       set supplier_id = v_sup.id, branch_id = v_branch, currency_code = v_sup.currency_code,
           order_date = coalesce(nullif(p ->> 'order_date', '')::date, order_date),
           expected_date = nullif(p ->> 'expected_date', '')::date, note = nullif(p ->> 'note', '')
     where id = v_id;
  else
    insert into public.purchase_orders (supplier_id, branch_id, order_date, expected_date, currency_code, note)
    values (v_sup.id, v_branch, coalesce(nullif(p ->> 'order_date', '')::date, current_date), nullif(p ->> 'expected_date', '')::date,
            v_sup.currency_code, nullif(p ->> 'note', ''))
    returning id, po_no into v_id, v_no;
  end if;

  for it in select * from jsonb_array_elements(p -> 'items') loop
    v_unit := nullif(it ->> 'product_unit_id', '')::uuid;
    select u.name, u.factor into v_uname, v_factor from public.internal_unit((it ->> 'product_id')::uuid, v_unit) u;
    v_uqty := (it ->> 'qty')::numeric; v_ucost := (it ->> 'unit_cost')::numeric;
    v_qty := v_uqty * v_factor; v_cost := v_ucost / v_factor;
    v_disc := round(coalesce(nullif(it ->> 'discount', '')::numeric, 0), 3);
    v_rate := coalesce(nullif(it ->> 'tax_rate', '')::numeric, 0);
    if v_qty is null or v_qty <= 0 or v_cost is null or v_cost < 0 then raise exception 'INVALID_ITEM'; end if;
    if not exists (select 1 from public.products where id = (it ->> 'product_id')::uuid and is_active) then raise exception 'PRODUCT_NOT_FOUND'; end if;
    v_net := round(v_uqty * v_ucost, 3) - v_disc; v_tax := round(v_net * v_rate / 100, 3);
    insert into public.purchase_order_items (po_id, product_id, qty, unit_cost, discount, tax_rate, line_total,
                                             product_unit_id, unit_name, unit_factor, unit_qty, unit_cost_u)
    values (v_id, (it ->> 'product_id')::uuid, v_qty, v_cost, v_disc, v_rate, round(v_net + v_tax, 3),
            v_unit, v_uname, v_factor, v_uqty, v_ucost)
    on conflict (po_id, product_id) do update set
      -- نفس المنتج مرتين: يُجمع بالوحدة الأساسية
      qty = purchase_order_items.qty + excluded.qty, line_total = purchase_order_items.line_total + excluded.line_total,
      product_unit_id = null, unit_name = null, unit_factor = 1, unit_qty = purchase_order_items.qty + excluded.qty,
      unit_cost_u = purchase_order_items.unit_cost;
    v_sub := v_sub + round(v_uqty * v_ucost, 3); v_dsum := v_dsum + v_disc; v_tsum := v_tsum + v_tax;
  end loop;
  update public.purchase_orders
     set subtotal = round(v_sub, 3), discount = round(v_dsum + v_hdisc, 3), tax_amount = v_tsum, total = round(v_sub - v_dsum - v_hdisc + v_tsum, 3)
   where id = v_id;
  return jsonb_build_object('id', v_id, 'po_no', v_no);
end $function$;
CREATE OR REPLACE FUNCTION public.fn_post_purchase(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v__sod jsonb;
  v_branch uuid := (p ->> 'branch_id')::uuid;
  v_supplier uuid := (p ->> 'supplier_id')::uuid;
  v_date date := coalesce(nullif(p ->> 'invoice_date', '')::date, current_date);
  v_base text := public.internal_base_currency();
  v_sup public.suppliers%rowtype; v_cur text; v_rate numeric;
  v_po uuid := nullif(p ->> 'purchase_order_id', '')::uuid; v_po_status text; v_po_supplier uuid;
  v_inv uuid; v_inv_no text; it jsonb; v_mv bigint; v_prod uuid; v_track boolean;
  v_hdisc numeric := coalesce((p ->> 'discount')::numeric, 0);
  v_extra numeric := coalesce((p ->> 'extra_costs')::numeric, 0);
  v_paid  numeric := coalesce((p ->> 'paid_amount')::numeric, 0);
  v_qty numeric; v_cost numeric; v_disc numeric; v_trate numeric; v_net numeric; v_tax numeric;
  v_sum_net numeric := 0; v_subtotal numeric := 0; v_ldisc numeric := 0; v_taxtotal numeric := 0;
  v_alloc numeric; v_landed numeric; v_total numeric;
  b_sub numeric; b_disc numeric; b_tax numeric; b_extra numeric; b_total numeric;
  v_batch text; v_exp date;
  v_unit uuid; v_uname text; v_factor numeric; v_uqty numeric; v_ucost numeric;
begin
  if not public.has_permission('purchases','create') then raise exception 'FORBIDDEN'; end if;
  v__sod := public.internal_sod_gate('purchase', 'fn_post_purchase', p, v_branch);
  if v__sod is not null then return v__sod; end if;
  if not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  if jsonb_array_length(coalesce(p -> 'items', '[]'::jsonb)) = 0 then raise exception 'EMPTY_INVOICE'; end if;
  select * into v_sup from public.suppliers where id = v_supplier;
  if not found then raise exception 'PARTY_REQUIRED'; end if;

  v_cur := coalesce(nullif(p ->> 'currency_code', ''), v_sup.currency_code, v_base);
  if v_cur <> coalesce(v_sup.currency_code, v_base) then raise exception 'CURRENCY_MISMATCH'; end if;
  v_rate := case when v_cur = v_base then 1
                 else coalesce(nullif(p ->> 'exchange_rate', '')::numeric, public.fn_rate(v_cur, v_date)) end;
  if v_rate is null or v_rate <= 0 then raise exception 'INVALID_RATE'; end if;

  if v_po is not null then
    select status, supplier_id into v_po_status, v_po_supplier from public.purchase_orders where id = v_po for update;
    if not found then raise exception 'PO_NOT_FOUND'; end if;
    if v_po_supplier <> v_supplier then raise exception 'INVOICE_PARTY_MISMATCH'; end if;
    if v_po_status not in ('approved','partially_received') then raise exception 'PO_NOT_APPROVED'; end if;
  end if;

  for it in select * from jsonb_array_elements(p -> 'items') loop
    v_sum_net := v_sum_net + (it ->> 'qty')::numeric * (it ->> 'unit_cost')::numeric
                 - coalesce((it ->> 'discount')::numeric, 0);
  end loop;
  v_alloc := v_extra - v_hdisc;

  insert into public.purchase_invoices (supplier_id, branch_id, invoice_date, note, status, currency_code, exchange_rate,
                                        due_date, purchase_order_id)
  values (v_supplier, v_branch, v_date, p ->> 'note', 'posted', nullif(v_cur, v_base), v_rate,
          coalesce(nullif(p ->> 'due_date', '')::date, v_date + coalesce(v_sup.payment_terms_days, 0)), v_po)
  returning id, invoice_no into v_inv, v_inv_no;

  for it in select * from jsonb_array_elements(p -> 'items') loop
    v_prod := (it ->> 'product_id')::uuid;
    -- الشراء بالكرتون: الكمية والتكلفة بالوحدة المختارة، والمخزون بالوحدة الأساسية
    v_unit := nullif(it ->> 'product_unit_id', '')::uuid;
    select u.name, u.factor into v_uname, v_factor from public.internal_unit(v_prod, v_unit) u;
    v_uqty := (it ->> 'qty')::numeric; v_ucost := (it ->> 'unit_cost')::numeric;
    v_qty  := round(v_uqty * v_factor, 3);
    v_cost := v_ucost / v_factor;
    v_disc := coalesce((it ->> 'discount')::numeric, 0);
    v_trate := coalesce((it ->> 'tax_rate')::numeric, 0);
    if v_qty is null or v_qty <= 0 or v_cost is null or v_cost < 0 then raise exception 'INVALID_ITEM'; end if;
    v_net := v_uqty * v_ucost - v_disc;
    v_tax := round(v_net * v_trate / 100, 3);
    v_landed := case when v_sum_net > 0 then (v_net + v_alloc * v_net / v_sum_net) / v_qty else v_cost end;
    v_landed := greatest(v_landed, 0) * v_rate;
    v_batch := nullif(trim(it ->> 'batch_no'), '');
    v_exp := nullif(it ->> 'expiry_date', '')::date;
    select track_expiry into v_track from public.products where id = v_prod;
    if coalesce(v_track, false) and v_exp is null then raise exception 'EXPIRY_REQUIRED'; end if;

    insert into public.purchase_invoice_items (invoice_id, product_id, qty, unit_cost, discount, tax_rate, line_total,
                                               unit_cost_fc, batch_no, expiry_date,
                                               product_unit_id, unit_name, unit_factor, unit_qty, unit_cost_u)
    values (v_inv, v_prod, v_qty, round(v_cost * v_rate, 4), round(v_disc * v_rate, 3), v_trate,
            round((v_net + v_tax) * v_rate, 3), case when v_cur <> v_base then v_cost end, v_batch, v_exp,
            v_unit, v_uname, v_factor, v_uqty, round(v_ucost * v_rate, 4));

    insert into public.stock_movements (branch_id, product_id, movement_type, qty_in, unit_cost, lot_price, ref_type, ref_id)
    values (v_branch, v_prod, 'purchase', v_qty, v_landed, round(v_net / v_qty * v_rate, 3), 'purchase_invoices', v_inv)
    returning id into v_mv;

    if v_batch is not null or v_exp is not null then
      insert into public.product_batches (branch_id, product_id, batch_no, expiry_date, qty_received, qty_remaining,
                                          movement_id, source_type, source_id)
      values (v_branch, v_prod, v_batch, v_exp, v_qty, v_qty, v_mv, 'purchase_invoices', v_inv);
    end if;

    update public.products set cost_price = round(v_landed, 3) where id = v_prod;

    if v_po is not null then
      update public.purchase_order_items set received_qty = received_qty + v_qty where po_id = v_po and product_id = v_prod;
    end if;

    v_subtotal := v_subtotal + v_uqty * v_ucost;
    v_ldisc := v_ldisc + v_disc;
    v_taxtotal := v_taxtotal + v_tax;
  end loop;

  v_ldisc := v_ldisc + v_hdisc;
  v_total := v_subtotal - v_ldisc + v_taxtotal + v_extra;
  if v_total < 0 then raise exception 'INVALID_TOTAL'; end if;
  if v_paid < 0 or v_paid > v_total then raise exception 'INVALID_PAID_AMOUNT'; end if;

  b_sub := round(v_subtotal * v_rate, 3); b_disc := round(v_ldisc * v_rate, 3);
  b_tax := round(v_taxtotal * v_rate, 3); b_extra := round(v_extra * v_rate, 3);
  b_total := b_sub - b_disc + b_tax + b_extra;

  update public.purchase_invoices
     set subtotal = b_sub, discount = b_disc, tax_amount = b_tax, extra_costs = b_extra,
         total = b_total, paid_amount = 0, remaining = b_total, payment_status = 'unpaid',
         total_fc = case when v_cur <> v_base then round(v_total, 3) end, paid_fc = 0,
         remaining_fc = case when v_cur <> v_base then round(v_total, 3) end
   where id = v_inv;

  if v_po is not null then
    update public.purchase_orders po
       set status = case when exists (select 1 from public.purchase_order_items i where i.po_id = v_po and i.received_qty < i.qty)
                         then 'partially_received' else 'received' end
     where po.id = v_po;
  end if;

  if v_paid > 0 then
    insert into public.supplier_payments (supplier_id, invoice_id, amount, payment_method_id, paid_at, currency_code, amount_fc, exchange_rate)
    values (v_supplier, v_inv, case when v_cur <> v_base then round(v_paid * v_rate, 3) else v_paid end,
            nullif(p ->> 'payment_method_id', '')::uuid, v_date,
            nullif(v_cur, v_base), case when v_cur <> v_base then round(v_paid, 3) end, case when v_cur <> v_base then v_rate end);
  end if;

  return jsonb_build_object('id', v_inv, 'invoice_no', v_inv_no, 'total', b_total, 'total_fc', case when v_cur <> v_base then v_total end,
                            'paid', v_paid, 'remaining', v_total - v_paid);
end $function$;

-- ───────── صلاحيات التنفيذ ─────────
revoke execute on function public.internal_unit(uuid, uuid), public.internal_sell_price(uuid, uuid, uuid, uuid, numeric, text),
  public.internal_setting_on(text, boolean), public.internal_check_floor(uuid, numeric, numeric, numeric, numeric),
  public.internal_save_product_units(uuid, jsonb, boolean) from public, anon, authenticated;
revoke execute on function public.fn_sell_prices(jsonb, uuid, uuid, text), public.fn_product_units(uuid), public.fn_save_product_units(uuid, jsonb) from public, anon;
grant execute on function public.fn_sell_prices(jsonb, uuid, uuid, text), public.fn_product_units(uuid), public.fn_save_product_units(uuid, jsonb) to authenticated;
