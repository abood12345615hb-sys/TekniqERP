-- ============================================================================
-- patch 40: البيع بالجملة
--  • فاتورة جملة من المكتب دون وردية كاشير، بنفس محرك البيع والقيود
--  • أمر البيع يحجز الكمية، ويُسلَّم على دفعات، ويُغلق عند اكتمال التسليم
--  • سند التسليم: يوثّق خروج البضاعة المفوترة واستلام العميل (لا يخصم المخزون مرة ثانية)
-- ============================================================================

alter table public.sales_invoices add column if not exists channel text not null default 'retail' check (channel in ('retail','wholesale'));
create index if not exists idx_sales_channel_date on public.sales_invoices (channel, invoice_date desc) where channel = 'wholesale';

alter table public.sales_order_items
  add column if not exists delivered_qty numeric(14,3) not null default 0 check (delivered_qty >= 0),   -- بالوحدة الأساسية
  add column if not exists reserved_qty  numeric(14,3) not null default 0 check (reserved_qty >= 0);
alter table public.sales_orders drop constraint if exists sales_orders_status_check;
alter table public.sales_orders add constraint sales_orders_status_check
  check (status in ('draft','sent','accepted','rejected','expired','converted','cancelled','partially_delivered','closed'));

insert into public.permissions (module, action)
select m, a from unnest(array['wholesale_sales','deliveries']) m, unnest(array['view','create','update','delete','print','export','approve','cancel']) a
on conflict (module, action) do nothing;
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id from public.roles r join public.permissions p on p.module in ('wholesale_sales','deliveries')
 where r.code in ('super_admin','head_office')
    or (r.code = 'accountant' and ((p.module = 'wholesale_sales' and p.action in ('view','create','print','export')) or (p.module = 'deliveries' and p.action in ('view','print'))))
    or (r.code = 'branch_manager' and p.action in ('view','create','update','print'))
    or (r.code = 'warehouse_manager' and ((p.module = 'deliveries' and p.action in ('view','create','update','print')) or (p.module = 'wholesale_sales' and p.action = 'view')))
on conflict do nothing;

-- ───────── حجز كميات أمر البيع ─────────
-- يحجز المتاح من المتبقي لكل بند، ويعيد ما نقص. الحجز على رصيد الفرع فيحترمه البيع والتحويل.
create or replace function public.internal_reserve_order(p_order uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare o public.sales_orders%rowtype; r record; v_need numeric; v_avail numeric; v_take numeric; v_short jsonb := '[]'::jsonb;
begin
  select * into o from public.sales_orders where id = p_order for update;
  if o.doc_kind <> 'order' or o.status not in ('accepted','partially_delivered') then return v_short; end if;
  for r in select i.*, p.name as pname from public.sales_order_items i join public.products p on p.id = i.product_id
            where i.order_id = p_order order by i.product_id loop
    v_need := greatest(r.qty - r.delivered_qty, 0) - r.reserved_qty;
    if v_need <= 0 then continue; end if;
    v_avail := null;
    select qty_on_hand - qty_reserved into v_avail from public.stock_balances where branch_id = o.branch_id and product_id = r.product_id for update;
    v_take := least(v_need, greatest(coalesce(v_avail, 0), 0));
    if v_take > 0 then
      update public.stock_balances set qty_reserved = qty_reserved + v_take, updated_at = now() where branch_id = o.branch_id and product_id = r.product_id;
      update public.sales_order_items set reserved_qty = reserved_qty + v_take where id = r.id;
    end if;
    if v_take < v_need then v_short := v_short || jsonb_build_object('product_id', r.product_id, 'name', r.pname, 'short', v_need - v_take); end if;
  end loop;
  return v_short;
end $$;

create or replace function public.internal_release_order(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare o public.sales_orders%rowtype; r record;
begin
  select * into o from public.sales_orders where id = p_order for update;
  for r in select id, product_id, reserved_qty from public.sales_order_items where order_id = p_order and reserved_qty > 0 order by product_id loop
    update public.stock_balances set qty_reserved = greatest(qty_reserved - r.reserved_qty, 0), updated_at = now()
     where branch_id = o.branch_id and product_id = r.product_id;
    update public.sales_order_items set reserved_qty = 0 where id = r.id;
  end loop;
end $$;

create or replace function public.fn_reserve_order(p_order uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_branch uuid;
begin
  if not (public.has_permission('sales_orders','update') or public.has_permission('wholesale_sales','create')) then raise exception 'FORBIDDEN'; end if;
  select branch_id into v_branch from public.sales_orders where id = p_order;
  if v_branch is null or not public.can_access_branch(v_branch) then raise exception 'NOT_FOUND'; end if;
  return public.internal_reserve_order(p_order);
end $$;

-- ───────── محرك البيع المشترك (نقطة البيع والجملة) ─────────
CREATE OR REPLACE FUNCTION public.internal_create_sale(p jsonb, p_channel text, p_branch uuid, p_shift uuid, p_rep uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv uuid; v_inv_no text;
  it jsonb; pay jsonb;
  v_prod public.products%rowtype; v_bal public.stock_balances%rowtype;
  v_qty numeric; v_price numeric; v_disc numeric; v_rate numeric; v_net numeric; v_tax numeric;
  v_subtotal numeric := 0; v_discount numeric := 0; v_taxtotal numeric := 0;
  v_header_disc numeric := coalesce((p ->> 'discount')::numeric, 0);
  v_total numeric; v_paid numeric := 0; v_received numeric := 0; v_amt numeric; v_recv numeric;
  v_customer uuid := nullif(p ->> 'customer_id', '')::uuid;
  v_change numeric; v_remaining numeric; v_lotcost numeric;
  v_client uuid := nullif(p ->> 'client_ref', '')::uuid;
  v_offline timestamptz := nullif(p ->> 'offline_created_at', '')::timestamptz;
  v_order uuid := nullif(p ->> 'sales_order_id', '')::uuid;
  v_base text := public.internal_base_currency(); v_pcur text; v_mcur text; v_pfc numeric; v_prate numeric;
  x record;
  v_gross numeric := 0; v_linedisc numeric := 0; v_factor numeric;
  v_cname text := nullif(btrim(coalesce(p ->> 'customer_name', '')), '');
  v_cphone text := nullif(regexp_replace(coalesce(p ->> 'customer_phone', ''), '[^0-9+]', '', 'g'), '');
  v_curphone text;
  v_ptype text; v_needs_customer boolean := false;
  v_incl boolean := public.internal_prices_include_tax();
  o public.sales_orders%rowtype; oi public.sales_order_items%rowtype; v_rel numeric;
  v_unit uuid; v_uname text; v_uqty numeric; v_line numeric; v_list numeric; v_bad numeric;
  v_enforce boolean := public.internal_setting_on('sales.enforce_list_price');
  v_expiry boolean := public.internal_setting_on('inventory.block_expired');
begin

  -- مزامنة بيع تم دون اتصال: إن سبق تسجيله يُعاد نفس الرد
  if v_client is not null then
    select id, invoice_no, total, paid_amount, change_amount, remaining into x from public.sales_invoices where client_ref = v_client;
    if found then
      return jsonb_build_object('id', x.id, 'invoice_no', x.invoice_no, 'total', x.total, 'paid', x.paid_amount,
                                'change', x.change_amount, 'remaining', x.remaining, 'duplicate', true);
    end if;
  end if;

  -- patch_26: اسم العميل ورقمه إلزاميان في كل بيع (يُنشأ العميل تلقائياً برقمه إن لم يكن مسجلاً)
  if v_customer is null and v_cphone is not null then
    select id into v_customer from public.customers where phone = v_cphone;
    if v_customer is null then
      if v_cname is null then raise exception 'CUSTOMER_REQUIRED'; end if;
      insert into public.customers (name, phone) values (v_cname, v_cphone)
      on conflict (phone) do update set phone = excluded.phone
      returning id into v_customer;
    end if;
  end if;
  if v_customer is not null then
    select phone into v_curphone from public.customers where id = v_customer;
    if not found then raise exception 'CUSTOMER_NOT_FOUND'; end if;
    if v_curphone is null and v_cphone is not null then
      update public.customers set phone = v_cphone where id = v_customer
        and not exists (select 1 from public.customers c2 where c2.phone = v_cphone);
      select phone into v_curphone from public.customers where id = v_customer;
    end if;
  end if;
  -- مبيعات دون اتصال سُجّلت قبل تفعيل الإلزام تُقبل كما هي

  if jsonb_array_length(coalesce(p -> 'items', '[]'::jsonb)) = 0 then raise exception 'EMPTY_CART'; end if;
  if v_header_disc < 0 then raise exception 'INVALID_DISCOUNT'; end if;
  if v_offline is not null and (v_offline > now() + interval '5 minutes' or v_offline < now() - interval '7 days') then
    v_offline := null;
  end if;

  -- أمر أو عرض محمَّل: يُقفل لمنع تنفيذه مرتين
  if v_order is not null then
    select * into o from public.sales_orders where id = v_order for update;
    if not found or not public.can_access_branch(o.branch_id) then raise exception 'ORDER_NOT_FOUND'; end if;
    if o.status not in ('draft','sent','accepted','partially_delivered') then raise exception 'ORDER_CLOSED: %', o.order_no; end if;
    if o.customer_id is not null and v_customer is distinct from o.customer_id then raise exception 'INVOICE_PARTY_MISMATCH'; end if;
  end if;

  insert into public.sales_invoices (branch_id, shift_id, customer_id, sold_by, client_ref, offline_created_at, invoice_date, sales_order_id, prices_include_tax, channel)
  values (p_branch, p_shift, v_customer, p_rep, v_client, v_offline, coalesce(v_offline, now()), v_order, v_incl, p_channel)
  returning id, invoice_no into v_inv, v_inv_no;

  for it in select * from jsonb_array_elements(p -> 'items') loop
    select * into v_prod from public.products where id = (it ->> 'product_id')::uuid and is_active;
    if not found then raise exception 'PRODUCT_NOT_FOUND: %', it ->> 'product_id'; end if;

    -- الكمية والسعر بالوحدة المختارة؛ المخزون بالوحدة الأساسية
    v_unit := nullif(it ->> 'product_unit_id', '')::uuid;
    select u.name, u.factor into v_uname, v_factor from public.internal_unit(v_prod.id, v_unit) u;
    v_uqty := (it ->> 'qty')::numeric;
    if v_uqty is null or v_uqty <= 0 then raise exception 'INVALID_QTY'; end if;
    v_qty := round(v_uqty * v_factor, 3);
    if v_qty <= 0 then raise exception 'INVALID_QTY'; end if;
    v_price := round((it ->> 'unit_price')::numeric, 3);
    if v_price is null or (v_enforce and p_channel = 'retail' and v_order is null) then
      v_list := public.internal_sell_price(v_prod.id, v_unit, v_customer, p_branch, v_uqty, p_channel);
      if v_price is null then v_price := v_list;
      elsif v_price < v_list - 0.0015 and not public.has_permission('price_lists','approve') then
        if v_offline is null then raise exception 'PRICE_CHANGED: %', v_prod.name; end if;
        -- بيع تم دون اتصال بسعر قديم: يُقبل ويُبلَّغ المدير
        perform public.internal_notify('price_mismatch', 'بيع دون اتصال بسعر أقل', v_prod.name || ': ' || v_price || ' بدل ' || v_list,
          'sales_invoices', v_inv, p_branch, array['head_office','branch_manager']);
      end if;
    end if;
    if v_price < 0 then raise exception 'INVALID_ITEM'; end if;
    v_line := round(v_uqty * v_price, 3);
    v_disc  := coalesce((it ->> 'discount')::numeric, 0);
    v_rate  := coalesce((select rate from public.tax_rates where id = v_prod.tax_rate_id and is_active), 0);
    v_net   := v_line - v_disc;
    if v_net < 0 or v_disc < 0 then raise exception 'INVALID_DISCOUNT'; end if;
    -- patch_27: شاملة (تُستخرج من السعر) أو مضافة فوقه حسب إعداد مدير النظام
    v_tax   := case when v_incl then round(v_net * v_rate / (100 + v_rate), 3) else round(v_net * v_rate / 100, 3) end;

    -- بند من أمر بيع: نحرّر حجزه ثم نسجّل المسلَّم
    if v_order is not null and o.doc_kind = 'order' then
      select * into oi from public.sales_order_items
       where order_id = v_order and product_id = v_prod.id and product_unit_id is not distinct from v_unit
         and (nullif(it ->> 'order_item_id', '') is null or id = (it ->> 'order_item_id')::bigint)
       order by (qty > delivered_qty) desc, id limit 1 for update;
      if found then
        v_rel := least(oi.reserved_qty, v_qty);
        if v_rel > 0 then
          update public.stock_balances set qty_reserved = greatest(qty_reserved - v_rel, 0) where branch_id = o.branch_id and product_id = v_prod.id;
        end if;
        update public.sales_order_items set reserved_qty = reserved_qty - v_rel, delivered_qty = delivered_qty + v_qty where id = oi.id;
      end if;
    end if;

    select * into v_bal from public.stock_balances
     where branch_id = p_branch and product_id = v_prod.id for update;
    if not found or (v_bal.qty_on_hand - v_bal.qty_reserved) < v_qty then
      raise exception 'INSUFFICIENT_STOCK: %', v_prod.name;
    end if;
    if v_expiry and v_prod.track_expiry then
      select coalesce(sum(qty_remaining), 0) into v_bad from public.product_batches
       where branch_id = p_branch and product_id = v_prod.id and qty_remaining > 0 and expiry_date < current_date;
      if v_bal.qty_on_hand - v_bal.qty_reserved - v_bad < v_qty then raise exception 'EXPIRED_STOCK: %', v_prod.name; end if;
    end if;

    v_lotcost := public.internal_lot_cost(p_branch, v_prod.id, v_qty, v_bal.avg_cost);
    insert into public.sales_invoice_items (invoice_id, product_id, qty, unit_price, unit_cost, discount, tax_rate, line_total, tax_amount,
                                            product_unit_id, unit_name, unit_factor, unit_qty, unit_price_u)
    values (v_inv, v_prod.id, v_qty, round(v_price / v_factor, 6), v_lotcost, v_disc, v_rate, case when v_incl then v_net else v_net + v_tax end, v_tax,
            v_unit, v_uname, v_factor, v_uqty, v_price);

    insert into public.stock_movements (branch_id, product_id, movement_type, qty_out, unit_cost, ref_type, ref_id)
    values (p_branch, v_prod.id, 'sale', v_qty, v_lotcost, 'sales_invoices', v_inv);

    v_gross := v_gross + v_line;
    v_linedisc := v_linedisc + v_disc;
    v_discount := v_discount + v_disc;
    v_taxtotal := v_taxtotal + v_tax;
  end loop;

  v_discount := v_discount + v_header_disc;
  v_total := case when v_incl then v_gross - v_discount else v_gross - v_discount + v_taxtotal end;
  if v_total < 0 then raise exception 'INVALID_TOTAL'; end if;
  -- شاملة: خصم الفاتورة يُخفّض الضريبة المشمولة بنسبته
  if v_incl and v_header_disc > 0 and v_gross - v_linedisc > 0 then
    v_factor := v_total / (v_gross - v_linedisc);
    v_taxtotal := round(v_taxtotal * v_factor, 3);
    update public.sales_invoice_items set tax_amount = round(tax_amount * v_factor, 3) where invoice_id = v_inv;
  end if;
  -- الحد الأدنى للسعر والتكلفة بعد كل الخصومات
  for x in select product_id, sum(qty) as q, sum(line_total) as net, sum(tax_amount) as tax, sum(qty * unit_cost) / sum(qty) as cost
             from public.sales_invoice_items where invoice_id = v_inv group by product_id loop
    v_factor := case when v_gross - v_linedisc > 0 then (v_gross - v_linedisc - v_header_disc) / (v_gross - v_linedisc) else 1 end;
    if v_incl then perform public.internal_check_floor(x.product_id, x.q, x.net * v_factor, x.net * v_factor - x.tax, x.cost);
    else perform public.internal_check_floor(x.product_id, x.q, (x.net - x.tax) * v_factor, (x.net - x.tax) * v_factor, x.cost); end if;
  end loop;

  -- القيد: الإجمالي = المجموع قبل الضريبة − الخصم + الضريبة
  v_subtotal := case when v_incl then v_gross - v_taxtotal else v_gross end;

  for pay in select * from jsonb_array_elements(coalesce(p -> 'payments', '[]'::jsonb)) loop
    v_amt  := round((pay ->> 'amount')::numeric, 3);
    v_recv := coalesce((pay ->> 'received_amount')::numeric, v_amt);
    if v_amt is null or v_amt <= 0 then raise exception 'INVALID_PAYMENT'; end if;
    select nullif(currency_code, v_base), type::text into v_mcur, v_ptype from public.payment_methods where id = (pay ->> 'payment_method_id')::uuid;
    if v_ptype in ('transfer', 'bank') then v_needs_customer := true; end if;
    v_pcur := nullif(nullif(pay ->> 'currency_code', ''), v_base);
    if v_mcur is distinct from v_pcur and v_pcur is not null then raise exception 'CURRENCY_MISMATCH'; end if;
    v_pcur := coalesce(v_pcur, v_mcur);
    v_prate := case when v_pcur is not null then coalesce(nullif(pay ->> 'exchange_rate', '')::numeric, public.fn_rate(v_pcur, current_date)) end;
    v_pfc := case when v_pcur is not null then coalesce(nullif(pay ->> 'amount_fc', '')::numeric, round(v_amt / v_prate, 3)) end;
    insert into public.sales_payments (invoice_id, payment_method_id, amount, received_amount, currency_code, amount_fc, exchange_rate)
    values (v_inv, (pay ->> 'payment_method_id')::uuid, v_amt, v_recv, v_pcur, v_pfc, v_prate);
    insert into public.cash_transactions (branch_id, shift_id, payment_method_id, tx_type, direction, amount, ref_type, ref_id)
    values (p_branch, p_shift, (pay ->> 'payment_method_id')::uuid, 'sale', 'in', v_amt, 'sales_invoices', v_inv);
    v_paid := v_paid + v_amt;
    v_received := v_received + v_recv;
  end loop;

  if v_paid > v_total + 0.0005 then raise exception 'OVERPAID'; end if;
  v_remaining := greatest(v_total - v_paid, 0);
  if v_remaining > 0 and v_customer is null then raise exception 'CUSTOMER_REQUIRED_FOR_CREDIT'; end if;
  if (v_needs_customer or v_remaining > 0) and not (v_offline is not null and v_offline < timestamptz '2026-12-01 00:00+03') then
    if v_customer is null then raise exception 'CUSTOMER_REQUIRED'; end if;
    if v_curphone is null then raise exception 'CUSTOMER_PHONE_REQUIRED'; end if;
  end if;
  v_change := greatest(v_received - v_paid, 0);

  update public.sales_invoices
     set subtotal = v_subtotal, discount = v_discount, tax_amount = v_taxtotal, total = v_total,
         paid_amount = v_paid, change_amount = v_change, remaining = v_remaining
   where id = v_inv;

  if v_order is not null then
    if o.doc_kind = 'order' and exists (select 1 from public.sales_order_items where order_id = v_order and delivered_qty < qty) then
      update public.sales_orders set status = 'partially_delivered', converted_invoice_id = v_inv where id = v_order;
    else
      perform public.internal_release_order(v_order);
      update public.sales_orders set status = 'converted', converted_invoice_id = v_inv where id = v_order;
    end if;
  end if;

  return jsonb_build_object('id', v_inv, 'invoice_no', v_inv_no, 'total', v_total,
                            'paid', v_paid, 'change', v_change, 'remaining', v_remaining);
end $function$;

-- نقطة البيع: وردية مفتوحة كما كانت
create or replace function public.fn_create_sale(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_shift public.shifts%rowtype; x record;
begin
  if not public.has_permission('pos','create') then raise exception 'FORBIDDEN'; end if;
  -- مزامنة بيع مسجَّل سابقاً تعود بنفس الرد حتى لو أُغلقت الوردية
  select id, invoice_no, total, paid_amount, change_amount, remaining into x from public.sales_invoices
   where client_ref = nullif(p ->> 'client_ref', '')::uuid;
  if found then
    return jsonb_build_object('id', x.id, 'invoice_no', x.invoice_no, 'total', x.total, 'paid', x.paid_amount,
                              'change', x.change_amount, 'remaining', x.remaining, 'duplicate', true);
  end if;
  select * into v_shift from public.shifts where user_id = auth.uid() and status = 'open';
  if not found then raise exception 'NO_OPEN_SHIFT'; end if;
  return public.internal_create_sale(p, 'retail', v_shift.branch_id, v_shift.id, (select employee_id from public.profiles where id = auth.uid()));
end $$;

-- ───────── سندات التسليم ─────────
create table if not exists public.delivery_notes (
  id             uuid primary key default gen_random_uuid(),
  note_no        text not null unique,
  invoice_id     uuid not null references public.sales_invoices(id),
  sales_order_id uuid references public.sales_orders(id),
  branch_id      uuid not null references public.branches(id),
  customer_id    uuid references public.customers(id),
  driver_id      uuid references public.employees(id),
  vehicle        text,
  address        text,
  scheduled_date date,
  status         text not null default 'pending' check (status in ('pending','out','delivered','failed','cancelled')),
  dispatched_at  timestamptz,
  delivered_at   timestamptz,
  received_by    text,
  note           text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid default auth.uid()
);
create table if not exists public.delivery_note_items (
  id               uuid primary key default gen_random_uuid(),
  note_id          uuid not null references public.delivery_notes(id) on delete cascade,
  invoice_item_id  uuid not null references public.sales_invoice_items(id),
  product_id       uuid not null references public.products(id),
  qty              numeric(14,3) not null check (qty > 0),        -- بالوحدة الأساسية
  unit_name        text,
  unit_factor      numeric(14,3) not null default 1,
  delivered_qty    numeric(14,3) check (delivered_qty >= 0 and delivered_qty <= qty),
  unique (note_id, invoice_item_id)
);
create index if not exists idx_dn_invoice on public.delivery_notes (invoice_id);
create index if not exists idx_dn_order on public.delivery_notes (sales_order_id) where sales_order_id is not null;
create index if not exists idx_dn_branch_status on public.delivery_notes (branch_id, status, scheduled_date);
create index if not exists idx_dn_customer on public.delivery_notes (customer_id);
create index if not exists idx_dn_driver on public.delivery_notes (driver_id) where driver_id is not null;
create index if not exists idx_dni_item on public.delivery_note_items (invoice_item_id);
create index if not exists idx_dni_product on public.delivery_note_items (product_id);

alter table public.delivery_notes enable row level security;
alter table public.delivery_note_items enable row level security;
revoke all on public.delivery_notes, public.delivery_note_items from anon, authenticated;
grant select on public.delivery_notes, public.delivery_note_items to authenticated;
create policy sel on public.delivery_notes for select to authenticated
  using (branch_id = any ((select public.my_branch_ids())::uuid[]) and (select public.has_permission('deliveries','view')));
create policy sel on public.delivery_note_items for select to authenticated
  using (exists (select 1 from public.delivery_notes n where n.id = note_id));
create trigger doc_no before insert on public.delivery_notes for each row execute function public.trg_set_doc_no('delivery', 'note_no');
create trigger set_updated_at before update on public.delivery_notes for each row execute function public.trg_set_updated_at();
create trigger audit after insert or update or delete on public.delivery_notes for each row execute function public.trg_audit('deliveries');

-- ما لم يوضع في سند تسليم بعد لكل بند (الملغى والمتعذّر لا يُحسبان، والمرتجع يُطرح)
create or replace function public.internal_undelivered(p_item uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select greatest(i.qty
    - coalesce((select sum(case when n.status = 'delivered' then coalesce(d.delivered_qty, d.qty) else d.qty end)
                  from public.delivery_note_items d join public.delivery_notes n on n.id = d.note_id
                 where d.invoice_item_id = i.id and n.status not in ('failed','cancelled')), 0)
    - coalesce((select sum(ri.qty) from public.sales_return_items ri join public.sales_returns r on r.id = ri.return_id
                 where ri.invoice_item_id = i.id and r.status = 'posted'), 0), 0)
    from public.sales_invoice_items i where i.id = p_item
$$;

create or replace function public.fn_invoice_undelivered(p_invoice uuid)
returns table (invoice_item_id uuid, product_id uuid, product_name text, unit_name text, unit_factor numeric, qty numeric, remaining numeric)
language plpgsql stable security definer set search_path = public as $$
declare v_branch uuid;
begin
  if not public.has_permission('deliveries','view') then raise exception 'FORBIDDEN'; end if;
  select branch_id into v_branch from public.sales_invoices where id = p_invoice and status <> 'cancelled';
  if v_branch is null or not public.can_access_branch(v_branch) then raise exception 'NOT_FOUND'; end if;
  return query select i.id, i.product_id, p.name, i.unit_name, i.unit_factor, i.qty, public.internal_undelivered(i.id)
                 from public.sales_invoice_items i join public.products p on p.id = i.product_id where i.invoice_id = p_invoice order by i.created_at, p.name;
end $$;

-- p: {invoice_id, items?: [{invoice_item_id, qty}], driver_id, vehicle, address, scheduled_date, note} — بلا بنود = كل المتبقي
create or replace function public.internal_create_delivery(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_inv public.sales_invoices%rowtype; v_id uuid; v_no text; r record; v_qty numeric; v_left numeric; v_n int := 0; v_all boolean := p -> 'items' is null or jsonb_typeof(p -> 'items') <> 'array';
begin
  select * into v_inv from public.sales_invoices where id = (p ->> 'invoice_id')::uuid for update;
  if not found or not public.can_access_branch(v_inv.branch_id) then raise exception 'NOT_FOUND'; end if;
  if v_inv.status in ('cancelled','returned') then raise exception 'INVALID_INVOICE'; end if;
  insert into public.delivery_notes (invoice_id, sales_order_id, branch_id, customer_id, driver_id, vehicle, address, scheduled_date, note)
  values (v_inv.id, v_inv.sales_order_id, v_inv.branch_id, v_inv.customer_id, nullif(p ->> 'driver_id', '')::uuid, nullif(btrim(p ->> 'vehicle'), ''),
          coalesce(nullif(btrim(p ->> 'address'), ''), (select address from public.customers where id = v_inv.customer_id)),
          coalesce(nullif(p ->> 'scheduled_date', '')::date, current_date), nullif(btrim(p ->> 'note'), ''))
  returning id, note_no into v_id, v_no;
  for r in select i.id, i.product_id, i.unit_name, i.unit_factor, x.v
             from public.sales_invoice_items i
             left join jsonb_array_elements(case when v_all then '[]'::jsonb else p -> 'items' end) x(v) on (x.v ->> 'invoice_item_id')::uuid = i.id
            where i.invoice_id = v_inv.id loop
    if not v_all and r.v is null then continue; end if;
    v_left := public.internal_undelivered(r.id);
    v_qty := case when v_all then v_left else (r.v ->> 'qty')::numeric end;
    if coalesce(v_qty, 0) <= 0 then continue; end if;
    if v_qty > v_left then raise exception 'DELIVERY_EXCEEDS_INVOICE'; end if;
    insert into public.delivery_note_items (note_id, invoice_item_id, product_id, qty, unit_name, unit_factor)
    values (v_id, r.id, r.product_id, v_qty, r.unit_name, r.unit_factor);
    v_n := v_n + 1;
  end loop;
  if v_n = 0 then raise exception 'NOTHING_TO_DELIVER'; end if;
  return jsonb_build_object('id', v_id, 'note_no', v_no);
end $$;
create or replace function public.fn_create_delivery_note(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.has_permission('deliveries','create') then raise exception 'FORBIDDEN'; end if;
  return public.internal_create_delivery(p);
end $$;

-- p: {status, received_by, note, driver_id, vehicle, items?: [{id, delivered_qty}]}
create or replace function public.fn_set_delivery_status(p_id uuid, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare n public.delivery_notes%rowtype; v_st text := p ->> 'status'; it jsonb; v_short numeric;
begin
  if not public.has_permission('deliveries', case when v_st = 'cancelled' then 'cancel' else 'update' end) then raise exception 'FORBIDDEN'; end if;
  select * into n from public.delivery_notes where id = p_id for update;
  if not found or not public.can_access_branch(n.branch_id) then raise exception 'NOT_FOUND'; end if;
  if not ((n.status = 'pending' and v_st in ('out','delivered','cancelled')) or (n.status = 'out' and v_st in ('delivered','failed'))) then
    raise exception 'INVALID_STATUS: %', n.status;
  end if;
  if v_st = 'delivered' then
    if nullif(btrim(p ->> 'received_by'), '') is null then raise exception 'RECEIVER_REQUIRED'; end if;
    update public.delivery_note_items set delivered_qty = qty where note_id = p_id;
    for it in select * from jsonb_array_elements(coalesce(p -> 'items', '[]'::jsonb)) loop
      update public.delivery_note_items set delivered_qty = (it ->> 'delivered_qty')::numeric where id = (it ->> 'id')::uuid and note_id = p_id;
      if not found then raise exception 'INVALID_ITEM'; end if;
    end loop;
  end if;
  update public.delivery_notes
     set status = v_st, received_by = coalesce(nullif(btrim(p ->> 'received_by'), ''), received_by), note = coalesce(nullif(btrim(p ->> 'note'), ''), note),
         driver_id = coalesce(nullif(p ->> 'driver_id', '')::uuid, driver_id), vehicle = coalesce(nullif(btrim(p ->> 'vehicle'), ''), vehicle),
         dispatched_at = case when v_st = 'out' then now() else dispatched_at end, delivered_at = case when v_st = 'delivered' then now() else delivered_at end
   where id = p_id;
  select coalesce(sum(qty - coalesce(delivered_qty, 0)), 0) into v_short from public.delivery_note_items where note_id = p_id;
  if v_st = 'failed' or (v_st = 'delivered' and v_short > 0) then
    perform public.internal_notify('delivery_issue', case v_st when 'failed' then 'تعذّر التسليم ' else 'تسليم ناقص ' end || n.note_no,
      coalesce(nullif(btrim(p ->> 'note'), ''), 'راجع السند: أعد الجدولة أو سجّل مرتجعاً'), 'delivery_notes', p_id, n.branch_id, array['head_office','branch_manager','warehouse_manager']);
  end if;
  return jsonb_build_object('id', p_id, 'status', v_st, 'short_qty', case when v_st = 'delivered' then v_short else 0 end);
end $$;

-- ───────── فاتورة الجملة ─────────
-- نفس حمولة نقطة البيع + branch_id, rep_id, delivery: {later: true, driver_id, vehicle, address, scheduled_date}
create or replace function public.fn_create_wholesale_sale(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_branch uuid := coalesce(nullif(p ->> 'branch_id', '')::uuid, public.auth_branch_id()); v_shift uuid; v_rep uuid := nullif(p ->> 'rep_id', '')::uuid; v_res jsonb;
begin
  if not public.has_permission('wholesale_sales','create') then raise exception 'FORBIDDEN'; end if;
  if v_branch is null or not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  if nullif(p ->> 'customer_id', '') is null then raise exception 'CUSTOMER_REQUIRED'; end if;
  if not exists (select 1 from public.customers where id = (p ->> 'customer_id')::uuid and is_active) then raise exception 'CUSTOMER_NOT_FOUND'; end if;
  if v_rep is not null and not exists (select 1 from public.employees where id = v_rep and status = 'active') then raise exception 'INVALID_INPUT'; end if;
  -- إن كانت للمستخدم وردية مفتوحة في نفس الفرع يدخل النقد في صندوقها
  select id into v_shift from public.shifts where user_id = auth.uid() and status = 'open' and branch_id = v_branch;
  v_rep := coalesce(v_rep, (select employee_id from public.profiles where id = auth.uid()));
  v_res := public.internal_create_sale(p, 'wholesale', v_branch, v_shift, v_rep);
  if coalesce((p -> 'delivery' ->> 'later')::boolean, false) and not coalesce((v_res ->> 'duplicate')::boolean, false) then
    v_res := v_res || jsonb_build_object('delivery', public.internal_create_delivery((p -> 'delivery') || jsonb_build_object('invoice_id', v_res ->> 'id')));
  end if;
  return v_res;
end $$;

-- ───────── أمر البيع: الحجز والإغلاق ─────────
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
  return jsonb_build_object('id', v_id, 'order_no', v_no, 'shortages', case when v_kind = 'order' then public.internal_reserve_order(v_id) else '[]'::jsonb end);
end $function$;
CREATE OR REPLACE FUNCTION public.fn_convert_quote_to_order(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare q public.sales_orders%rowtype; v_id uuid; v_no text;
begin
  if not public.has_permission('sales_orders','create') then raise exception 'FORBIDDEN'; end if;
  select * into q from public.sales_orders where id = p_id for update;
  if not found or not public.can_access_branch(q.branch_id) then raise exception 'NOT_FOUND'; end if;
  if q.doc_kind <> 'quote' or q.status not in ('draft','sent','accepted') then raise exception 'INVALID_STATUS: %', q.status; end if;
  if q.customer_id is null then raise exception 'PARTY_REQUIRED'; end if;
  v_no := public.internal_next_doc_no('sorder', q.branch_id);
  insert into public.sales_orders (order_no, doc_kind, branch_id, customer_id, order_date, delivery_date, status, subtotal, discount,
                                   tax_amount, total, note, terms, converted_from, prices_include_tax)
  values (v_no, 'order', q.branch_id, q.customer_id, current_date, q.delivery_date, 'accepted', q.subtotal, q.discount,
          q.tax_amount, q.total, q.note, q.terms, q.id, q.prices_include_tax)
  returning id into v_id;
  insert into public.sales_order_items (order_id, product_id, qty, unit_price, discount, tax_rate, line_total, product_unit_id, unit_name, unit_factor, unit_qty, unit_price_u)
  select v_id, product_id, qty, unit_price, discount, tax_rate, line_total, product_unit_id, unit_name, unit_factor, unit_qty, unit_price_u from public.sales_order_items where order_id = q.id;
  update public.sales_orders set status = 'converted' where id = q.id;
  return jsonb_build_object('id', v_id, 'order_no', v_no, 'shortages', public.internal_reserve_order(v_id));
end $function$;
CREATE OR REPLACE FUNCTION public.fn_set_sales_order_status(p_id uuid, p_status text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o public.sales_orders%rowtype;
begin
  if not public.has_permission('sales_orders','update') then raise exception 'FORBIDDEN'; end if;
  select * into o from public.sales_orders where id = p_id for update;
  if not found or not public.can_access_branch(o.branch_id) then raise exception 'NOT_FOUND'; end if;
  if not ((o.status = 'draft' and p_status in ('sent','accepted','cancelled'))
       or (o.status = 'sent' and p_status in ('accepted','rejected','expired','cancelled'))
       or (o.status = 'accepted' and p_status in ('cancelled'))
       or (o.status = 'partially_delivered' and p_status in ('closed'))) then
    raise exception 'INVALID_STATUS: %', o.status;
  end if;
  update public.sales_orders set status = p_status where id = p_id;
  if o.doc_kind = 'order' then
    if p_status in ('cancelled','closed') then perform public.internal_release_order(p_id);
    elsif p_status = 'accepted' then perform public.internal_reserve_order(p_id); end if;
  end if;
end $function$;
-- مرتجع فاتورة الجملة لا يحتاج وردية (لا صندوق كاشير)
CREATE OR REPLACE FUNCTION public.fn_post_sales_return(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.sales_invoices%rowtype; v_shift public.shifts%rowtype;
  v_ret uuid; v_ret_no text; it jsonb; ii public.sales_invoice_items%rowtype;
  v_qty numeric; v_prev numeric; v_amt numeric; v_total numeric := 0; v_cond public.item_condition;
  v_method uuid := nullif(p ->> 'refund_method_id', '')::uuid; v_all boolean; v_credit numeric := 0;
begin
  if not public.has_permission('returns','create') then raise exception 'FORBIDDEN'; end if;
  select * into v_inv from public.sales_invoices where id = (p ->> 'invoice_id')::uuid for update;
  if not found or v_inv.status = 'cancelled' then raise exception 'INVALID_INVOICE'; end if;
  if not public.can_access_branch(v_inv.branch_id) then raise exception 'FORBIDDEN_BRANCH'; end if;
  select * into v_shift from public.shifts where user_id = auth.uid() and status = 'open';
  if not found and v_inv.channel <> 'wholesale' then raise exception 'NO_OPEN_SHIFT'; end if;
  if jsonb_array_length(coalesce(p -> 'items', '[]'::jsonb)) = 0 then raise exception 'EMPTY_RETURN'; end if;

  insert into public.sales_returns (invoice_id, branch_id, customer_id, shift_id, refund_method_id, reason, status, approved_by)
  values (v_inv.id, v_inv.branch_id, v_inv.customer_id, v_shift.id, v_method, p ->> 'reason', 'posted', auth.uid())
  returning id, return_no into v_ret, v_ret_no;

  for it in select * from jsonb_array_elements(p -> 'items') loop
    select * into ii from public.sales_invoice_items
     where id = (it ->> 'invoice_item_id')::uuid and invoice_id = v_inv.id;
    if not found then raise exception 'ITEM_NOT_IN_INVOICE'; end if;
    v_qty := (it ->> 'qty')::numeric;
    if v_qty is null or v_qty <= 0 then raise exception 'INVALID_QTY'; end if;

    select coalesce(sum(sri.qty), 0) into v_prev
      from public.sales_return_items sri join public.sales_returns sr on sr.id = sri.return_id
     where sri.invoice_item_id = ii.id and sr.status = 'posted';
    if v_prev + v_qty > ii.qty then raise exception 'RETURN_EXCEEDS_SOLD'; end if;

    v_amt  := round(ii.line_total / ii.qty * v_qty, 3);
    v_cond := coalesce(nullif(it ->> 'condition', ''), 'resalable')::public.item_condition;

    insert into public.sales_return_items (return_id, invoice_item_id, product_id, qty, reason, condition, refund_amount)
    values (v_ret, ii.id, ii.product_id, v_qty, it ->> 'reason', v_cond, v_amt);

    if v_cond = 'resalable' then
      insert into public.stock_movements (branch_id, product_id, movement_type, qty_in, unit_cost, ref_type, ref_id)
      values (v_inv.branch_id, ii.product_id, 'sale_return', v_qty, ii.unit_cost, 'sales_returns', v_ret);
    else
      insert into public.damaged_items (branch_id, product_id, qty, unit_cost, reason, source_type, source_id)
      values (v_inv.branch_id, ii.product_id, v_qty, ii.unit_cost, coalesce(it ->> 'reason', p ->> 'reason'), 'sales_return', v_ret);
    end if;
    v_total := v_total + v_amt;
  end loop;

  -- الجزء غير المسدد من فاتورة آجلة يُخصم من ذمة العميل، والباقي يُرد نقداً
  if v_inv.customer_id is not null and v_inv.remaining > 0 then
    v_credit := least(v_total, v_inv.remaining);
    update public.sales_invoices set remaining = remaining - v_credit where id = v_inv.id;
  end if;

  update public.sales_returns set refund_amount = v_total, credit_amount = v_credit where id = v_ret;

  if v_total - v_credit > 0 then
    insert into public.cash_transactions (branch_id, shift_id, payment_method_id, tx_type, direction, amount, ref_type, ref_id)
    values (v_inv.branch_id, v_shift.id, v_method, 'refund', 'out', v_total - v_credit, 'sales_returns', v_ret);
  end if;

  select not exists (
    select 1 from public.sales_invoice_items sii
     where sii.invoice_id = v_inv.id
       and sii.qty > coalesce((select sum(sri.qty)
                                 from public.sales_return_items sri
                                 join public.sales_returns sr on sr.id = sri.return_id
                                where sri.invoice_item_id = sii.id and sr.status = 'posted'), 0))
    into v_all;
  update public.sales_invoices
     set status = (case when v_all then 'returned' else 'partially_returned' end)::public.sale_status
   where id = v_inv.id;

  return jsonb_build_object('id', v_ret, 'return_no', v_ret_no, 'refund_amount', v_total - v_credit, 'credit_amount', v_credit);
end $function$;
-- البيع يصرف الدفعات السارية أولاً، والمنتهية آخراً
CREATE OR REPLACE FUNCTION public.trg_stock_movement_batches()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_rem numeric; b record; v_take numeric; m record; v_inv uuid;
begin
  if new.qty_out > 0 then
    if not exists (select 1 from public.product_batches where branch_id = new.branch_id and product_id = new.product_id and qty_remaining > 0) then
      return null;
    end if;
    v_rem := new.qty_out;
    for b in select id, qty_remaining from public.product_batches
              where branch_id = new.branch_id and product_id = new.product_id and qty_remaining > 0
              order by (new.movement_type = 'sale' and coalesce(expiry_date < current_date, false)), expiry_date nulls last, received_at for update
    loop
      exit when v_rem <= 0;
      v_take := least(v_rem, b.qty_remaining);
      update public.product_batches set qty_remaining = qty_remaining - v_take where id = b.id;
      insert into public.batch_moves (batch_id, movement_id, qty) values (b.id, new.id, -v_take);
      v_rem := v_rem - v_take;
    end loop;

  elsif new.qty_in > 0 and new.movement_type = 'transfer_in' then
    -- الوجهة ترث دفعات المصدر لنفس التحويل
    v_rem := new.qty_in;
    for m in select pb.batch_no, pb.expiry_date, -bm.qty as q
               from public.batch_moves bm
               join public.product_batches pb on pb.id = bm.batch_id
               join public.stock_movements sm on sm.id = bm.movement_id
              where sm.ref_type = new.ref_type and sm.ref_id = new.ref_id and sm.movement_type = 'transfer_out'
                and sm.product_id = new.product_id and bm.qty < 0
              order by pb.expiry_date nulls last
    loop
      exit when v_rem <= 0;
      v_take := least(v_rem, m.q);
      insert into public.product_batches (branch_id, product_id, batch_no, expiry_date, qty_received, qty_remaining, movement_id, source_type, source_id)
      values (new.branch_id, new.product_id, m.batch_no, m.expiry_date, v_take, v_take, new.id, new.ref_type, new.ref_id);
      v_rem := v_rem - v_take;
    end loop;

  elsif new.qty_in > 0 and new.movement_type = 'sale_return' then
    -- المرتجع يعود لنفس الدفعات التي صُرف منها
    select invoice_id into v_inv from public.sales_returns where id = new.ref_id;
    v_rem := new.qty_in;
    for m in select bm.batch_id, -sum(bm.qty) as q
               from public.batch_moves bm join public.stock_movements sm on sm.id = bm.movement_id
              where sm.ref_type = 'sales_invoices' and sm.ref_id = v_inv and sm.product_id = new.product_id and sm.branch_id = new.branch_id
              group by bm.batch_id
    loop
      exit when v_rem <= 0;
      v_take := least(v_rem, m.q);
      if v_take > 0 then
        update public.product_batches set qty_remaining = qty_remaining + v_take where id = m.batch_id;
        insert into public.batch_moves (batch_id, movement_id, qty) values (m.batch_id, new.id, v_take);
        v_rem := v_rem - v_take;
      end if;
    end loop;
  end if;
  return null;
end $function$;

-- ───────── صلاحيات التنفيذ ─────────
revoke execute on function public.internal_create_sale(jsonb, text, uuid, uuid, uuid), public.internal_reserve_order(uuid), public.internal_release_order(uuid),
  public.internal_undelivered(uuid), public.internal_create_delivery(jsonb) from public, anon, authenticated;
revoke execute on function public.fn_reserve_order(uuid), public.fn_invoice_undelivered(uuid), public.fn_create_delivery_note(jsonb),
  public.fn_set_delivery_status(uuid, jsonb), public.fn_create_wholesale_sale(jsonb) from public, anon;
grant execute on function public.fn_reserve_order(uuid), public.fn_invoice_undelivered(uuid), public.fn_create_delivery_note(jsonb),
  public.fn_set_delivery_status(uuid, jsonb), public.fn_create_wholesale_sale(jsonb) to authenticated;
