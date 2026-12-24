-- patch_49: التصنيع وتكلفة المكونات، وصنف «خدمة»، ومستند التالف
-- المنتج العادي (stock) يمر بنفس مسار البيع والمرتجع السابق دون تغيير. الجديد يخص الأنواع kit و service وأوامر التصنيع
set local lock_timeout = '10s';

alter type public.movement_type add value if not exists 'production_out';
alter type public.movement_type add value if not exists 'production_in';

-- stock: له مخزون (ويمكن تصنيعه بأمر) · kit: يُجهز عند البيع وتُخصم مكوناته · service: بلا مخزون
alter table public.products add column if not exists kind text not null default 'stock' check (kind in ('stock','kit','service'));
-- نوع المنتج وقت البيع: المرتجع يتبع ما بيع فعلاً ولو تغيّر النوع لاحقاً
alter table public.sales_invoice_items add column if not exists item_kind text not null default 'stock';
alter table public.exchange_items add column if not exists item_kind text not null default 'stock';
grant select (kind) on public.products to authenticated;
grant select (item_kind) on public.sales_invoice_items to authenticated;

-- ── المكونات ──
create table if not exists public.product_recipes (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null unique references public.products(id) on delete cascade,
  yield_qty numeric(14,3) not null default 1 check (yield_qty > 0),
  extra_cost numeric(15,3) not null default 0 check (extra_cost >= 0),
  note text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid default auth.uid()
);
create table if not exists public.recipe_items (
  id uuid primary key default gen_random_uuid(),
  recipe_id uuid not null references public.product_recipes(id) on delete cascade,
  component_id uuid not null references public.products(id),
  qty numeric(18,6) not null check (qty > 0),          -- بالوحدة الأساسية للمكوّن، لكمية الدفعة كاملة
  waste_pct numeric(5,2) not null default 0 check (waste_pct between 0 and 100),
  product_unit_id uuid references public.product_units(id) on delete set null,
  unit_qty numeric(18,6),
  cost_at_save numeric(14,4) not null default 0,
  sort_order int not null default 0,
  created_at timestamptz not null default now(),
  unique (recipe_id, component_id)
);
create index if not exists idx_recipe_items_component on public.recipe_items (component_id);
create index if not exists idx_recipe_items_unit on public.recipe_items (product_unit_id) where product_unit_id is not null;

-- ── أوامر التصنيع ──
create table if not exists public.production_orders (
  id uuid primary key default gen_random_uuid(),
  order_no text not null unique,
  branch_id uuid not null references public.branches(id),
  product_id uuid not null references public.products(id),
  qty numeric(14,3) not null check (qty > 0),
  status text not null default 'draft' check (status in ('draft','done','cancelled')),
  extra_cost numeric(15,3) not null default 0 check (extra_cost >= 0),
  components_cost numeric(15,3) not null default 0,
  unit_cost numeric(14,4) not null default 0,
  batch_no text, expiry_date date, note text, cancel_reason text,
  movement_id bigint references public.stock_movements(id),
  client_ref uuid unique,
  done_at timestamptz, done_by uuid, cancelled_at timestamptz, cancelled_by uuid,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(), created_by uuid default auth.uid()
);
create index if not exists idx_production_branch on public.production_orders (branch_id, created_at desc);
create index if not exists idx_production_product on public.production_orders (product_id);
create index if not exists idx_production_movement on public.production_orders (movement_id) where movement_id is not null;
create table if not exists public.production_order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.production_orders(id) on delete cascade,
  product_id uuid not null references public.products(id),
  planned_qty numeric(14,3),
  qty numeric(14,3) not null check (qty > 0),
  unit_cost numeric(14,4) not null default 0,
  created_at timestamptz not null default now(),
  unique (order_id, product_id)
);
create index if not exists idx_production_items_product on public.production_order_items (product_id);

-- ── سجل مكونات ما بيع: لا يُعدَّل، والمرتجع سطر جديد ──
create table if not exists public.sale_components (
  id bigint generated always as identity primary key,
  branch_id uuid not null references public.branches(id),
  shift_id uuid,
  at timestamptz not null default now(),
  source text not null check (source in ('sale','return','exchange_out','exchange_in')),
  ref_id uuid not null, line_id uuid not null,        -- المستند، وبند الفاتورة أو الاستبدال الذي صُرفت له
  component_id uuid not null references public.products(id),
  qty_out numeric(14,3) not null default 0 check (qty_out >= 0),
  qty_in numeric(14,3) not null default 0 check (qty_in >= 0),
  unit_cost numeric(14,4) not null default 0
);
create index if not exists idx_sale_components_line on public.sale_components (line_id);
create index if not exists idx_sale_components_shift on public.sale_components (shift_id) where shift_id is not null;
create index if not exists idx_sale_components_at on public.sale_components (branch_id, at);
create index if not exists idx_sale_components_component on public.sale_components (component_id);

-- ── مستند التالف: رأس، وبنوده في damaged_items بنفس قيودها وتقاريرها ──
create table if not exists public.waste_docs (
  id uuid primary key default gen_random_uuid(),
  doc_no text not null unique,
  branch_id uuid not null references public.branches(id),
  doc_date date not null default current_date,
  loss_type text not null default 'damaged' check (loss_type in ('damaged','tester','stolen','other')),
  reason text,
  created_at timestamptz not null default now(), created_by uuid default auth.uid()
);
create index if not exists idx_waste_docs_branch on public.waste_docs (branch_id, doc_date desc);
alter table public.damaged_items add column if not exists doc_id uuid references public.waste_docs(id);
create index if not exists idx_damaged_doc on public.damaged_items (doc_id) where doc_id is not null;
grant select (doc_id) on public.damaged_items to authenticated;

-- التكلفة والوصفات أسرار تجارية: القراءة عبر الدوال فقط. أوامر التصنيع تُقرأ دون أعمدة التكلفة
do $x$
declare t text;
begin
  foreach t in array array['product_recipes','recipe_items','production_orders','production_order_items','sale_components','waste_docs'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
  foreach t in array array['product_recipes','production_orders','waste_docs'] loop
    execute format('create or replace trigger audit after insert or update or delete on public.%I for each row execute function public.trg_audit(%L)', t, case t when 'waste_docs' then 'damaged' else 'production' end);
  end loop;
  foreach t in array array['product_recipes','production_orders'] loop
    execute format('create or replace trigger set_updated_at before update on public.%I for each row execute function public.trg_set_updated_at()', t);
  end loop;
end $x$;
grant select (id,order_no,branch_id,product_id,qty,status,batch_no,expiry_date,note,cancel_reason,done_at,done_by,cancelled_at,created_at,created_by) on public.production_orders to authenticated;
grant select on public.waste_docs to authenticated;
do $x$ begin
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'production_orders' and policyname = 'sel') then
    create policy sel on public.production_orders for select to authenticated using ((select public.has_permission('production','view')) and branch_id = any ((select public.my_branch_ids())::uuid[])); end if;
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'waste_docs' and policyname = 'sel') then
    create policy sel on public.waste_docs for select to authenticated using ((select public.has_permission('damaged','view')) and branch_id = any ((select public.my_branch_ids())::uuid[])); end if;
end $x$;

-- ── الصلاحيات والحساب ──
insert into public.permissions (module, action) select 'production', a from unnest(array['view','create','update','cancel']) a
 where not exists (select 1 from public.permissions p where p.module = 'production' and p.action = a);
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id from public.roles r join public.permissions p on p.module = 'production'
 where (r.code in ('super_admin','head_office') or (r.code = 'warehouse_manager') or (r.code = 'branch_manager' and p.action in ('view','create')) or (r.code = 'accountant' and p.action = 'view'))
   and not exists (select 1 from public.role_permissions x where x.role_id = r.id and x.permission_id = p.id);

insert into public.accounts (code, name, account_type, parent_id, is_system)
select '5108', 'أجور ومصاريف محمّلة على التصنيع', 'expense', (select parent_id from public.accounts where code = '5103'), true where not exists (select 1 from public.accounts where code = '5108');
insert into public.account_mappings (key, label, account_id) select 'production_absorbed', 'أجور ومصاريف محمّلة على التصنيع', id from public.accounts where code = '5108' and not exists (select 1 from public.account_mappings where key = 'production_absorbed');

-- ── النشاط: ظاهر في العام، متوقف في الغذائية والمدارس حتى يفعّله المدير ──
create or replace function public.internal_activity_template(p_code text) returns jsonb language sql immutable set search_path = public as $$
  select case p_code
    when 'general' then jsonb_build_object('off', public.internal_school_modules(), 'rules', '{"sales.block_below_cost":false,"sales.enforce_list_price":false,"inventory.block_expired":false}'::jsonb)
    when 'food' then jsonb_build_object('off', '["gifts","kiosk_permits","online_stock","production"]'::jsonb || public.internal_school_modules(), 'rules', '{"sales.block_below_cost":true,"sales.enforce_list_price":true,"inventory.block_expired":true}'::jsonb)
    when 'school' then jsonb_build_object('off', '["returns","exchanges","gifts","kiosk_permits","online_stock","commissions","sales_orders","pricing","price_lists","wholesale_sales","deliveries","routes","collections","pos","shifts","sales","requests","vat_returns","zakat","production"]'::jsonb, 'rules', '{"sales.block_below_cost":false,"sales.enforce_list_price":false,"inventory.block_expired":false}'::jsonb)
  end
$$;
do $x$
declare v jsonb; c text;
begin
  select value into v from public.settings where key = 'activities' and branch_id is null limit 1;
  foreach c in array array['food','school'] loop
    if v ? c and not coalesce(v -> c -> 'off' ? 'production', false) then v := jsonb_set(v, array[c, 'off'], coalesce(v -> c -> 'off', '[]') || '["production"]'); end if;
  end loop;
  if v is not null then perform public.internal_set_setting('activities', v); end if;
  select value into v from public.settings where key = 'activity' and branch_id is null limit 1;
  if v ->> 'code' in ('food','school') and not coalesce(v -> 'disabled_modules' ? 'production', false) then
    perform public.internal_set_setting('activity', jsonb_set(v, '{disabled_modules}', coalesce(v -> 'disabled_modules', '[]') || '["production"]')); end if;
end $x$;

-- ── الحراسة ──
-- حارس واحد لكل المسارات (شراء، تحويل، جرد، هدية...): لا حركة مخزون لما ليس له مخزون
create or replace function public.trg_stock_kind_guard() returns trigger language plpgsql security definer set search_path = public as $$
declare v_kind text; v_name text;
begin
  select kind, name into v_kind, v_name from public.products where id = new.product_id;
  if v_kind <> 'stock' then raise exception 'NOT_STOCKED: %', v_name; end if;
  return new;
end $$;
create or replace trigger a_kind_guard before insert on public.stock_movements for each row execute function public.trg_stock_kind_guard();

create or replace function public.trg_product_kind() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.kind <> 'stock' then new.min_stock := 0; new.track_expiry := false; end if;
  if tg_op = 'UPDATE' and new.kind <> old.kind and old.kind = 'stock' then
    if exists (select 1 from public.stock_balances where product_id = new.id and (qty_on_hand <> 0 or qty_reserved <> 0))
       or exists (select 1 from public.stock_transfer_items i join public.stock_transfers t on t.id = i.transfer_id where i.product_id = new.id and t.status in ('created','issued','in_transit')) then raise exception 'KIND_HAS_STOCK'; end if;
    if exists (select 1 from public.recipe_items where component_id = new.id) then raise exception 'KIND_IS_COMPONENT'; end if;
  end if;
  return new;
end $$;
create or replace trigger kind_rules before insert or update of kind, min_stock, track_expiry on public.products for each row execute function public.trg_product_kind();

-- ── أدوات داخلية ──
-- احتياج كل مكوّن لكمية من المنتج (مع الفاقد)، بالوحدة الأساسية
create or replace function public.internal_recipe_need(p_product uuid, p_qty numeric) returns table (component_id uuid, need numeric) language sql stable security definer set search_path = public as $$
  select i.component_id, greatest(round(i.qty * (1 + i.waste_pct / 100) / r.yield_qty * p_qty, 3), 0.001)
    from public.product_recipes r join public.recipe_items i on i.recipe_id = r.id where r.product_id = p_product order by i.component_id
$$;
-- تكلفة المكوّن الآن: متوسط الشركة المرجّح، وإلا آخر تكلفة شراء
create or replace function public.internal_cost_now(p_product uuid) returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((select round(sum(qty_on_hand * avg_cost) / nullif(sum(qty_on_hand), 0), 4) from public.stock_balances where product_id = p_product and qty_on_hand > 0),
                  (select cost_price from public.products where id = p_product), 0)
$$;
-- المتاح للصرف: يقفل الرصيد، ويرفض النقص والمنتهي (إن كان المنع مفعّلاً)، ويعيد تكلفة الدفعات التي ستخرج
create or replace function public.internal_component_cost(p_branch uuid, p_component uuid, p_qty numeric, p_for text) returns numeric language plpgsql security definer set search_path = public as $$
declare b public.stock_balances%rowtype; v_name text; v_track boolean; v_bad numeric;
begin
  select name, track_expiry into v_name, v_track from public.products where id = p_component;
  select * into b from public.stock_balances where branch_id = p_branch and product_id = p_component for update;
  if not found or b.qty_on_hand - b.qty_reserved < p_qty then
    raise exception 'COMPONENT_SHORT: %', v_name || ' (مكوّن في ' || p_for || ')، المطلوب ' || trim_scale(p_qty) || ' والمتاح ' || trim_scale(greatest(coalesce(b.qty_on_hand - b.qty_reserved, 0), 0)); end if;
  if v_track and public.internal_setting_on('inventory.block_expired') then
    select coalesce(sum(qty_remaining), 0) into v_bad from public.product_batches where branch_id = p_branch and product_id = p_component and qty_remaining > 0 and expiry_date < current_date;
    if b.qty_on_hand - b.qty_reserved - v_bad < p_qty then raise exception 'EXPIRED_STOCK: %', v_name || ' (مكوّن في ' || p_for || ')'; end if;
  end if;
  return public.internal_lot_cost(p_branch, p_component, p_qty, b.avg_cost);
end $$;
-- يصرف مكونات منتج «يُجهز عند البيع» ويعيد تكلفة الوحدة
create or replace function public.internal_use_components(p_product uuid, p_name text, p_qty numeric, p_branch uuid, p_shift uuid, p_at timestamptz, p_source text, p_ref uuid, p_line uuid) returns numeric language plpgsql security definer set search_path = public as $$
declare c record; v_cost numeric; v_total numeric := 0; v_n int := 0;
begin
  for c in select * from public.internal_recipe_need(p_product, p_qty) loop
    v_cost := public.internal_component_cost(p_branch, c.component_id, c.need, p_name);
    insert into public.stock_movements (branch_id, product_id, movement_type, qty_out, unit_cost, ref_type, ref_id, note)
    values (p_branch, c.component_id, (case p_source when 'sale' then 'sale' else 'exchange_out' end)::public.movement_type, c.need, v_cost, case p_source when 'sale' then 'sales_invoices' else 'exchanges' end, p_ref, 'مكوّن في: ' || p_name);
    insert into public.sale_components (branch_id, shift_id, at, source, ref_id, line_id, component_id, qty_out, unit_cost)
    values (p_branch, p_shift, coalesce(p_at, now()), p_source, p_ref, p_line, c.component_id, c.need, v_cost);
    v_total := v_total + c.need * v_cost; v_n := v_n + 1;
  end loop;
  if v_n = 0 then raise exception 'RECIPE_MISSING: %', p_name; end if;
  return round(v_total / p_qty, 4);
end $$;
-- يعيد مكونات سليمة إلى المخزون بنسبة المرتجع. التقريب تراكمي: لا يعود أكثر مما خرج مهما تجزّأ المرتجع
create or replace function public.internal_restore_components(p_line uuid, p_sold numeric, p_qty numeric, p_branch uuid, p_shift uuid, p_source text, p_ref uuid) returns void language plpgsql security definer set search_path = public as $$
declare v_after numeric; c record; v_in numeric;
begin
  -- البند الحالي مسجَّل قبل الاستدعاء، فالمجموع يشمله
  select coalesce((select sum(i.qty) from public.sales_return_items i join public.sales_returns r on r.id = i.return_id where i.invoice_item_id = p_line and r.status = 'posted'), 0)
       + coalesce((select sum(i.qty) from public.exchange_items i join public.exchanges x on x.id = i.exchange_id where i.invoice_item_id = p_line and i.direction = 'returned' and x.status = 'posted'), 0) into v_after;
  for c in select component_id, unit_cost, qty_out from public.sale_components where line_id = p_line and qty_out > 0 order by component_id loop
    v_in := round(c.qty_out * least(v_after, p_sold) / p_sold, 3) - round(c.qty_out * greatest(v_after - p_qty, 0) / p_sold, 3);
    if v_in <= 0 then continue; end if;
    insert into public.stock_movements (branch_id, product_id, movement_type, qty_in, unit_cost, ref_type, ref_id, note)
    values (p_branch, c.component_id, (case p_source when 'return' then 'sale_return' else 'exchange_in' end)::public.movement_type, v_in, c.unit_cost, case p_source when 'return' then 'sales_returns' else 'exchanges' end, p_ref, 'مكوّن عائد');
    insert into public.sale_components (branch_id, shift_id, source, ref_id, line_id, component_id, qty_in, unit_cost)
    values (p_branch, p_shift, p_source, p_ref, p_line, c.component_id, v_in, c.unit_cost);
  end loop;
end $$;

-- ── دوال قائمة عُدّلت: كل تغيير محصور في فرع kind، ومسار المنتج العادي كما كان ──
CREATE OR REPLACE FUNCTION public.trg_stock_movement_apply()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_old_qty numeric; v_old_avg numeric; v_new_avg numeric; v_new_qty numeric;
  v_min numeric; v_name text;
begin
  insert into public.stock_balances (branch_id, product_id) values (new.branch_id, new.product_id)
  on conflict do nothing;

  select qty_on_hand, avg_cost into v_old_qty, v_old_avg
  from public.stock_balances where branch_id = new.branch_id and product_id = new.product_id for update;

  v_new_qty := v_old_qty + new.qty_in - new.qty_out;
  if v_new_qty < 0 then
    raise exception 'INSUFFICIENT_STOCK: product %, branch %', new.product_id, new.branch_id;
  end if;

  v_new_avg := v_old_avg;
  if new.qty_in > 0 and new.movement_type in ('purchase','transfer_in','opening','production_in') and new.unit_cost > 0 then
    v_new_avg := ((v_old_qty * v_old_avg) + (new.qty_in * new.unit_cost)) / (v_old_qty + new.qty_in);
  end if;

  update public.stock_balances
     set qty_on_hand = v_new_qty, avg_cost = v_new_avg, updated_at = now()
   where branch_id = new.branch_id and product_id = new.product_id;

  -- تنبيه انخفاض المخزون عند عبور الحد الأدنى
  if new.qty_out > 0 then
    select min_stock, name into v_min, v_name from public.products where id = new.product_id;
    if v_min > 0 and v_old_qty > v_min and v_new_qty <= v_min then
      perform public.internal_notify('low_stock', 'انخفاض مخزون: ' || v_name,
        'الكمية الحالية ' || v_new_qty || ' (الحد الأدنى ' || v_min || ')',
        'products', new.product_id, new.branch_id, array['warehouse_manager','head_office','branch_manager']);
    end if;
  end if;
  -- تقسيم الحركة على دفعات الأسعار (التسعيرة)
  perform public.internal_apply_layers(new);
  return new;
end $function$;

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
              order by (new.ref_type = 'production_orders' and source_type = new.ref_type and source_id = new.ref_id) is true desc,   -- إلغاء أمر تصنيع يسحب دفعته نفسها
                       (new.movement_type in ('sale','production_out') and coalesce(expiry_date < current_date, false)), expiry_date nulls last, received_at for update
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

  elsif new.qty_in > 0 and new.movement_type = 'production_in' then
    -- إلغاء أمر تصنيع: المكوّن يعود لنفس الدفعات التي صُرف منها
    v_rem := new.qty_in;
    for m in select bm.batch_id, -sum(bm.qty) as q from public.batch_moves bm join public.stock_movements sm on sm.id = bm.movement_id
              where sm.ref_type = new.ref_type and sm.ref_id = new.ref_id and sm.movement_type = 'production_out' and sm.product_id = new.product_id and sm.branch_id = new.branch_id
              group by bm.batch_id having sum(bm.qty) < 0 loop
      exit when v_rem <= 0;
      v_take := least(v_rem, m.q);
      update public.product_batches set qty_remaining = qty_remaining + v_take where id = m.batch_id;
      insert into public.batch_moves (batch_id, movement_id, qty) values (m.batch_id, new.id, v_take);
      v_rem := v_rem - v_take;
    end loop;
  end if;
  return null;
end $function$;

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
  v_item uuid;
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

    v_item := gen_random_uuid();
    if v_prod.kind = 'stock' then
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
    elsif v_prod.kind = 'kit' then   -- patch_49: يُجهز عند البيع ← تُصرف مكوناته وتكلفته تكلفتها
      v_lotcost := public.internal_use_components(v_prod.id, v_prod.name, v_qty, p_branch, p_shift, v_offline, 'sale', v_inv, v_item);
    else v_lotcost := 0;             -- خدمة: لا مخزون ولا تكلفة بضاعة
    end if;
    insert into public.sales_invoice_items (id, item_kind, invoice_id, product_id, qty, unit_price, unit_cost, discount, tax_rate, line_total, tax_amount,
                                            product_unit_id, unit_name, unit_factor, unit_qty, unit_price_u)
    values (v_item, v_prod.kind, v_inv, v_prod.id, v_qty, round(v_price / v_factor, 6), v_lotcost, v_disc, v_rate, case when v_incl then v_net else v_net + v_tax end, v_tax,
            v_unit, v_uname, v_factor, v_uqty, v_price);

    if v_prod.kind = 'stock' then
    insert into public.stock_movements (branch_id, product_id, movement_type, qty_out, unit_cost, ref_type, ref_id)
    values (p_branch, v_prod.id, 'sale', v_qty, v_lotcost, 'sales_invoices', v_inv);
    end if;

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

CREATE OR REPLACE FUNCTION public.internal_reserve_order(p_order uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare o public.sales_orders%rowtype; r record; v_need numeric; v_avail numeric; v_take numeric; v_short jsonb := '[]'::jsonb;
begin
  select * into o from public.sales_orders where id = p_order for update;
  if o.doc_kind <> 'order' or o.status not in ('accepted','partially_delivered') then return v_short; end if;
  for r in select i.*, p.name as pname from public.sales_order_items i join public.products p on p.id = i.product_id and p.kind = 'stock'   -- لا حجز لما ليس له رصيد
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
end $function$;

CREATE OR REPLACE FUNCTION public.internal_undelivered(p_item uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when i.item_kind = 'service' then 0 else greatest(i.qty
    - coalesce((select sum(case when n.status = 'delivered' then coalesce(d.delivered_qty, d.qty) else d.qty end)
                  from public.delivery_note_items d join public.delivery_notes n on n.id = d.note_id
                 where d.invoice_item_id = i.id and n.status not in ('failed','cancelled')), 0)
    - coalesce((select sum(ri.qty) from public.sales_return_items ri join public.sales_returns r on r.id = ri.return_id
                 where ri.invoice_item_id = i.id and r.status = 'posted'), 0), 0) end
    from public.sales_invoice_items i where i.id = p_item
$function$;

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
    -- المجهز عند البيع: مكوناته لا تعود إلا إن اختير أنها سليمة
    v_cond := coalesce(nullif(it ->> 'condition', ''), case when ii.item_kind = 'kit' then 'damaged' else 'resalable' end)::public.item_condition;

    insert into public.sales_return_items (return_id, invoice_item_id, product_id, qty, reason, condition, refund_amount)
    values (v_ret, ii.id, ii.product_id, v_qty, it ->> 'reason', v_cond, v_amt);

    if ii.item_kind = 'service' then null;
    elsif ii.item_kind = 'kit' and v_cond = 'resalable' then
      perform public.internal_restore_components(ii.id, ii.qty, v_qty, v_inv.branch_id, v_shift.id, 'return', v_ret);
    elsif v_cond = 'resalable' then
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

CREATE OR REPLACE FUNCTION public.fn_post_exchange(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.sales_invoices%rowtype; v_shift public.shifts%rowtype;
  v_ex uuid; v_ex_no text; it jsonb; ii public.sales_invoice_items%rowtype;
  v_prod public.products%rowtype; v_bal public.stock_balances%rowtype;
  v_qty numeric; v_price numeric; v_rate numeric; v_line numeric; v_tax numeric; v_cond item_condition;
  v_ret_total numeric := 0; v_new_total numeric := 0; v_diff numeric;
  v_method uuid := nullif(p ->> 'settlement_method_id', '')::uuid;
  v_incl boolean := public.internal_prices_include_tax();
  v_item uuid;
begin
  if not public.has_permission('exchanges','create') then raise exception 'FORBIDDEN'; end if;
  select * into v_inv from public.sales_invoices where id = (p ->> 'invoice_id')::uuid for update;
  if not found or v_inv.status = 'cancelled' then raise exception 'INVALID_INVOICE'; end if;
  if not public.can_access_branch(v_inv.branch_id) then raise exception 'FORBIDDEN_BRANCH'; end if;
  select * into v_shift from public.shifts where user_id = auth.uid() and status = 'open';
  if not found then raise exception 'NO_OPEN_SHIFT'; end if;
  if jsonb_array_length(coalesce(p -> 'returned', '[]'::jsonb)) = 0
     or jsonb_array_length(coalesce(p -> 'given', '[]'::jsonb)) = 0 then
    raise exception 'EXCHANGE_NEEDS_BOTH_SIDES';
  end if;

  insert into public.exchanges (original_invoice_id, branch_id, customer_id, shift_id, settlement_method_id, status)
  values (v_inv.id, v_inv.branch_id, v_inv.customer_id, v_shift.id, v_method, 'posted')
  returning id, exchange_no into v_ex, v_ex_no;

  -- المنتجات المُرجَعة
  for it in select * from jsonb_array_elements(p -> 'returned') loop
    select * into ii from public.sales_invoice_items
     where id = (it ->> 'invoice_item_id')::uuid and invoice_id = v_inv.id;
    if not found then raise exception 'ITEM_NOT_IN_INVOICE'; end if;
    v_qty := (it ->> 'qty')::numeric;
    if v_qty is null or v_qty <= 0 then raise exception 'INVALID_QTY'; end if;
    v_cond := coalesce(nullif(it ->> 'condition', ''), case when ii.item_kind = 'kit' then 'damaged' else 'resalable' end)::item_condition;
    v_line := round(ii.line_total / ii.qty * v_qty, 3);

    insert into public.exchange_items (exchange_id, direction, product_id, qty, unit_price, condition, invoice_item_id, item_kind)
    values (v_ex, 'returned', ii.product_id, v_qty, round(ii.line_total / ii.qty, 3), v_cond, ii.id, ii.item_kind);

    if ii.item_kind = 'service' then null;
    elsif ii.item_kind = 'kit' and v_cond = 'resalable' then
      perform public.internal_restore_components(ii.id, ii.qty, v_qty, v_inv.branch_id, v_shift.id, 'exchange_in', v_ex);
    elsif v_cond = 'resalable' then
      insert into public.stock_movements (branch_id, product_id, movement_type, qty_in, unit_cost, ref_type, ref_id)
      values (v_inv.branch_id, ii.product_id, 'exchange_in', v_qty, ii.unit_cost, 'exchanges', v_ex);
    else
      insert into public.damaged_items (branch_id, product_id, qty, unit_cost, reason, source_type, source_id)
      values (v_inv.branch_id, ii.product_id, v_qty, ii.unit_cost, 'استبدال - تالف', 'sales_return', v_ex);
    end if;
    v_ret_total := v_ret_total + v_line;
  end loop;

  -- المنتجات البديلة
  for it in select * from jsonb_array_elements(p -> 'given') loop
    select * into v_prod from public.products where id = (it ->> 'product_id')::uuid and is_active;
    if not found then raise exception 'PRODUCT_NOT_FOUND'; end if;
    v_qty := (it ->> 'qty')::numeric;
    if v_qty is null or v_qty <= 0 then raise exception 'INVALID_QTY'; end if;
    v_price := coalesce((it ->> 'unit_price')::numeric, v_prod.retail_price);
    v_rate := coalesce((select rate from public.tax_rates where id = v_prod.tax_rate_id and is_active), 0);

    v_item := gen_random_uuid();
    if v_prod.kind = 'stock' then
    select * into v_bal from public.stock_balances
     where branch_id = v_inv.branch_id and product_id = v_prod.id for update;
    if not found or (v_bal.qty_on_hand - v_bal.qty_reserved) < v_qty then
      raise exception 'INSUFFICIENT_STOCK: %', v_prod.name;
    end if;
    elsif v_prod.kind = 'kit' then
      perform public.internal_use_components(v_prod.id, v_prod.name, v_qty, v_inv.branch_id, v_shift.id, null, 'exchange_out', v_ex, v_item);
    end if;

    v_tax := case when v_incl then round(v_qty * v_price * v_rate / (100 + v_rate), 3) else round(v_qty * v_price * v_rate / 100, 3) end;
    insert into public.exchange_items (id, item_kind, exchange_id, direction, product_id, qty, unit_price, condition, tax_amount)
    values (v_item, v_prod.kind, v_ex, 'given', v_prod.id, v_qty, v_price, 'resalable', v_tax);
    if v_prod.kind = 'stock' then
    insert into public.stock_movements (branch_id, product_id, movement_type, qty_out, unit_cost, ref_type, ref_id)
    values (v_inv.branch_id, v_prod.id, 'exchange_out', v_qty, v_bal.avg_cost, 'exchanges', v_ex);
    end if;

    v_new_total := v_new_total + v_qty * v_price + case when v_incl then 0 else v_tax end;
  end loop;

  v_ret_total := round(v_ret_total, 3); v_new_total := round(v_new_total, 3);
  v_diff := v_new_total - v_ret_total;

  update public.exchanges set returned_total = v_ret_total, new_total = v_new_total, difference = v_diff where id = v_ex;

  if v_diff > 0 then
    insert into public.cash_transactions (branch_id, shift_id, payment_method_id, tx_type, direction, amount, ref_type, ref_id)
    values (v_inv.branch_id, v_shift.id, v_method, 'sale', 'in', v_diff, 'exchanges', v_ex);
  elsif v_diff < 0 then
    insert into public.cash_transactions (branch_id, shift_id, payment_method_id, tx_type, direction, amount, ref_type, ref_id)
    values (v_inv.branch_id, v_shift.id, v_method, 'refund', 'out', abs(v_diff), 'exchanges', v_ex);
  end if;

  update public.sales_invoices set status = 'partially_returned' where id = v_inv.id and status = 'completed';

  return jsonb_build_object('id', v_ex, 'exchange_no', v_ex_no, 'returned_total', v_ret_total,
                            'new_total', v_new_total, 'difference', v_diff);
end $function$;

CREATE OR REPLACE FUNCTION public.fn_start_stock_count(p_branch uuid, p_note text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id uuid;
begin
  if not public.has_permission('stock_counts','create') then raise exception 'FORBIDDEN'; end if;
  if not public.can_access_branch(p_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  insert into public.stock_counts (branch_id, status, started_at, note)
  values (p_branch, 'in_progress', now(), p_note) returning id into v_id;
  insert into public.stock_count_items (count_id, product_id, system_qty)
  select v_id, b.product_id, b.qty_on_hand from public.stock_balances b join public.products p on p.id = b.product_id and p.kind = 'stock' where b.branch_id = p_branch;
  return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.fn_reorder_suggestions(p_branch uuid DEFAULT NULL::uuid)
 RETURNS TABLE(product_id uuid, product_name text, sku text, on_hand numeric, reserved numeric, on_order numeric, min_stock numeric, max_stock numeric, sold_30 numeric, supplier_id uuid, supplier_name text, product_unit_id uuid, unit_name text, unit_factor numeric, suggest_units numeric, unit_cost numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    sold as (select x.pid, sum(x.q) as q from (
              select i.product_id as pid, i.qty as q from public.sales_invoice_items i join public.sales_invoices v on v.id = i.invoice_id
               where v.status <> 'cancelled' and v.invoice_date >= now() - interval '30 days' and v.branch_id = any (v_branches)
              union all select sc.component_id, sc.qty_out - sc.qty_in from public.sale_components sc where sc.at >= now() - interval '30 days' and sc.branch_id = any (v_branches)
              union all select pi.product_id, pi.qty from public.production_order_items pi join public.production_orders po2 on po2.id = pi.order_id
                         where po2.status = 'done' and po2.done_at >= now() - interval '30 days' and po2.branch_id = any (v_branches)) x group by 1),
    last_buy as (select distinct on (i.product_id) i.product_id as pid, v.supplier_id as sid, i.unit_cost as cost
                   from public.purchase_invoice_items i join public.purchase_invoices v on v.id = i.invoice_id
                  where v.status = 'posted' order by i.product_id, v.invoice_date desc, v.created_at desc),
    c as (select p.id, p.name, p.sku, p.min_stock as mn, p.max_stock as mx, coalesce(s.oh, 0) as oh, coalesce(s.rs, 0) as rs, coalesce(po.q, 0) as oo, coalesce(sold.q, 0) as s30,
                 coalesce(p.supplier_id, lb.sid) as sid, coalesce(lb.cost, p.cost_price) as cost, u.id as uid, coalesce(u.name, bu.name) as uname, coalesce(u.factor, 1) as f
            from public.products p
            left join s on s.pid = p.id left join po on po.pid = p.id left join sold on sold.pid = p.id left join last_buy lb on lb.pid = p.id
            left join public.product_units u on u.product_id = p.id and u.is_active and u.is_purchase_default
            left join public.units bu on bu.id = p.unit_id
           where p.is_active and p.min_stock > 0 and p.kind = 'stock')
    select c.id, c.name, c.sku, c.oh, c.rs, c.oo, c.mn, c.mx, c.s30, c.sid, sp.name, c.uid, c.uname, c.f,
           ceil(greatest(greatest(coalesce(c.mx, c.mn * 2), c.mn, c.s30 * 14 / 30) - (c.oh - c.rs + c.oo), 0) / c.f),
           case when v_cost then round(c.cost * c.f, 4) end
      from c left join public.suppliers sp on sp.id = c.sid
     where c.oh - c.rs + c.oo <= c.mn
     order by sp.name nulls last, c.name;
end $function$;

CREATE OR REPLACE FUNCTION public.internal_sod_amount(p_key text, p jsonb)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v numeric := 0; v_rate numeric := 1; v_cur text; v_branch uuid; it jsonb; v_avg numeric; v_base text := public.internal_base_currency();
begin
  if p_key = 'purchase' then
    select coalesce(sum(coalesce((e ->> 'qty')::numeric, 0) * coalesce((e ->> 'unit_cost')::numeric, 0) - coalesce((e ->> 'discount')::numeric, 0)), 0)
      into v from jsonb_array_elements(coalesce(p -> 'items', '[]'::jsonb)) e;
    v := v - coalesce((p ->> 'discount')::numeric, 0) + coalesce((p ->> 'extra_costs')::numeric, 0);
    v_cur := coalesce(nullif(p ->> 'currency_code', ''), (select currency_code from public.suppliers where id = nullif(p ->> 'supplier_id', '')::uuid), v_base);
    if v_cur <> v_base then v_rate := coalesce(nullif(p ->> 'exchange_rate', '')::numeric, public.fn_rate(v_cur, current_date), 1); end if;
    return round(v * v_rate, 3);
  elsif p_key = 'stock_adjustment' then
    v_branch := nullif(p ->> 'branch_id', '')::uuid;
    for it in select * from jsonb_array_elements(coalesce(p -> 'items', '[]'::jsonb)) loop
      select avg_cost into v_avg from public.stock_balances where branch_id = v_branch and product_id = (it ->> 'product_id')::uuid;
      v := v + abs(coalesce((it ->> 'qty')::numeric, 0)) * coalesce(nullif(it ->> 'unit_cost', '')::numeric, v_avg,
                 (select cost_price from public.products where id = (it ->> 'product_id')::uuid), 0);
    end loop;
    return round(v, 3);
  elsif p_key in ('loss_damage', 'loss_theft') and p ? 'items' then   -- مستند بعدة أصناف
    select coalesce(sum(coalesce((e ->> 'qty')::numeric, 0) * coalesce(pu.factor, 1) * coalesce(case when pr.kind = 'stock' then b.avg_cost end, pr.cost_price, 0)), 0) into v
      from jsonb_array_elements(p -> 'items') e join public.products pr on pr.id = (e ->> 'product_id')::uuid
      left join public.product_units pu on pu.id = nullif(e ->> 'product_unit_id', '')::uuid and pu.product_id = pr.id
      left join public.stock_balances b on b.branch_id = nullif(p ->> 'branch_id', '')::uuid and b.product_id = pr.id;
    return round(v, 3);
  elsif p_key in ('loss_damage', 'loss_theft') then
    select coalesce(avg_cost, 0) into v_avg from public.stock_balances
     where branch_id = nullif(p -> 'row' ->> 'branch_id', '')::uuid and product_id = nullif(p -> 'row' ->> 'product_id', '')::uuid;
    return round(coalesce((p -> 'row' ->> 'qty')::numeric, 0) * coalesce(v_avg, 0), 3);
  elsif p_key = 'expense' then
    return round(coalesce((p -> 'row' ->> 'amount')::numeric, 0), 3);
  elsif p_key = 'voucher_payment' then
    if p ->> 'voucher_type' <> 'payment' then return 0; end if;
    v_cur := nullif(nullif(p ->> 'currency_code', ''), v_base);
    if v_cur is not null then
      return round(coalesce((p ->> 'amount_fc')::numeric, 0) * coalesce(nullif(p ->> 'exchange_rate', '')::numeric, public.fn_rate(v_cur, current_date), 1), 3);
    end if;
    return round(coalesce((p ->> 'amount')::numeric, 0), 3);
  elsif p_key = 'supplier_bill' then
    select coalesce(sum(coalesce((l ->> 'amount')::numeric, 0) * (1 + coalesce(nullif(l ->> 'tax_rate', '')::numeric, 0) / 100)), 0)
      into v from jsonb_array_elements(coalesce(p -> 'lines', '[]'::jsonb)) l;
    v_cur := nullif(coalesce(nullif(p ->> 'currency_code', ''), (select currency_code from public.suppliers where id = nullif(p ->> 'supplier_id', '')::uuid)), v_base);
    if v_cur is not null then v_rate := coalesce(nullif(p ->> 'exchange_rate', '')::numeric, public.fn_rate(v_cur, current_date), 1); end if;
    return round(v * v_rate, 3);
  elsif p_key = 'fund_transfer' then
    v_cur := (select currency_code from public.payment_methods where id = nullif(p ->> 'from_method_id', '')::uuid);
    if v_cur is not null and v_cur <> v_base then v_rate := coalesce(nullif(p ->> 'rate_from', '')::numeric, public.fn_rate(v_cur, current_date), 1); end if;
    return round(coalesce((p ->> 'amount_from')::numeric, 0) * v_rate, 3);
  end if;
  return 0;
end $function$;

CREATE OR REPLACE FUNCTION public.internal_sod_summary(p_key text, p jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n int;
begin
  if p_key in ('loss_damage', 'loss_theft') and p ? 'items' then
    return (case p ->> 'loss_type' when 'tester' then 'تستر' when 'stolen' then 'مسروق/مفقود' when 'other' then 'صرف بضاعة' else 'تالف' end) || ' · ' || jsonb_array_length(p -> 'items') || ' صنف' || coalesce(' · ' || nullif(p ->> 'reason', ''), ''); end if;
  return case p_key
    when 'purchase' then 'فاتورة شراء من ' || coalesce((select name from public.suppliers where id = nullif(p ->> 'supplier_id', '')::uuid), '—')
                         || ' · ' || jsonb_array_length(coalesce(p -> 'items', '[]'::jsonb)) || ' صنف'
    when 'stock_adjustment' then 'تسوية مخزون (' || case p ->> 'kind' when 'decrease' then 'نقص' else 'زيادة' end || ') · '
                         || jsonb_array_length(coalesce(p -> 'items', '[]'::jsonb)) || ' صنف' || coalesce(' · ' || nullif(p ->> 'reason', ''), '')
    when 'loss_damage' then (case p -> 'row' ->> 'loss_type' when 'tester' then 'تستر: ' else 'تالف: ' end)
                         || coalesce((select name from public.products where id = nullif(p -> 'row' ->> 'product_id', '')::uuid), '') || ' × ' || coalesce(p -> 'row' ->> 'qty', '')
                         || coalesce(' · ' || nullif(p -> 'row' ->> 'reason', ''), '')
    when 'loss_theft' then (case p -> 'row' ->> 'loss_type' when 'stolen' then 'مسروق/مفقود: ' else 'صرف بضاعة: ' end)
                         || coalesce((select name from public.products where id = nullif(p -> 'row' ->> 'product_id', '')::uuid), '') || ' × ' || coalesce(p -> 'row' ->> 'qty', '')
                         || coalesce(' · ' || nullif(p -> 'row' ->> 'reason', ''), '')
    when 'expense' then 'مصروف: ' || coalesce((select name from public.expense_categories where id = nullif(p -> 'row' ->> 'category_id', '')::uuid), '')
                         || coalesce(' · ' || nullif(p -> 'row' ->> 'description', ''), '')
    when 'voucher_payment' then 'سند صرف' || coalesce(' · ' || nullif(p ->> 'description', ''), '')
    when 'supplier_bill' then 'فاتورة مورد: ' || coalesce((select name from public.suppliers where id = nullif(p ->> 'supplier_id', '')::uuid), '—')
    when 'fund_transfer' then 'تحويل أموال' || coalesce(' · ' || nullif(p ->> 'note', ''), '')
    else p_key end;
exception when others then
  return p_key;
end $function$;

CREATE OR REPLACE FUNCTION public.fn_costs(p_table text, p_ids text[])
 RETURNS TABLE(id text, cost numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.internal_can_view_cost() or p_ids is null then return; end if;
  if p_table = 'products' then
    return query select x.id::text, x.cost_price from public.products x where x.id::text = any(p_ids);
  elsif p_table = 'stock_movements' then
    return query select x.id::text, x.unit_cost from public.stock_movements x
                  where x.id::text = any(p_ids) and x.branch_id = any ((select public.my_branch_ids())::uuid[]);
  elsif p_table = 'sales_invoice_items' then
    return query select x.id::text, x.unit_cost from public.sales_invoice_items x join public.sales_invoices s on s.id = x.invoice_id
                  where x.id::text = any(p_ids) and s.branch_id = any ((select public.my_branch_ids())::uuid[]);
  elsif p_table = 'stock_transfer_items' then
    return query select x.id::text, x.unit_cost from public.stock_transfer_items x join public.stock_transfers t on t.id = x.transfer_id
                  where x.id::text = any(p_ids) and (t.from_branch_id = any ((select public.my_branch_ids())::uuid[]) or t.to_branch_id = any ((select public.my_branch_ids())::uuid[]));
  elsif p_table = 'damaged_items' then
    return query select x.id::text, x.unit_cost from public.damaged_items x
                  where x.id::text = any(p_ids) and x.branch_id = any ((select public.my_branch_ids())::uuid[]);
  elsif p_table = 'gift_issues' then
    return query select x.id::text, x.unit_cost from public.gift_issues x
                  where x.id::text = any(p_ids) and x.branch_id = any ((select public.my_branch_ids())::uuid[]);
  elsif p_table = 'production_orders' then
    return query select x.id::text, x.unit_cost from public.production_orders x where x.id::text = any(p_ids) and x.status <> 'draft' and x.branch_id = any ((select public.my_branch_ids())::uuid[]);
  else
    raise exception 'INVALID_ITEM';
  end if;
end $function$;

-- ── المكونات: حفظ وقراءة ──
create or replace function public.fn_save_recipe(p_product uuid, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_prod public.products%rowtype; v_id uuid; it jsonb; c public.products%rowtype; v_factor numeric; v_uqty numeric; v_qty numeric; v_waste numeric; v_yield numeric := coalesce((p ->> 'yield_qty')::numeric, 1); v_extra numeric; n int := 0; v_cost numeric;
begin
  if not public.has_permission('production','update') then raise exception 'FORBIDDEN'; end if;
  select * into v_prod from public.products where id = p_product for update;
  if not found then raise exception 'PRODUCT_NOT_FOUND'; end if;
  if v_prod.kind = 'service' then raise exception 'RECIPE_SERVICE'; end if;
  if jsonb_array_length(coalesce(p -> 'items', '[]'::jsonb)) = 0 then
    delete from public.product_recipes where product_id = p_product; return jsonb_build_object('items', 0); end if;
  if v_yield <= 0 then raise exception 'INVALID_QTY'; end if;
  -- أجور ومصاريف الدفعة: للمصنَّع بأمر فقط، ولا يغيّرها من لا يرى التكلفة
  v_extra := case when v_prod.kind = 'kit' then 0 when public.internal_can_view_cost() then coalesce((p ->> 'extra_cost')::numeric, 0)
                  else coalesce((select extra_cost from public.product_recipes where product_id = p_product), 0) end;
  if v_extra < 0 then raise exception 'INVALID_COST'; end if;
  insert into public.product_recipes (product_id, yield_qty, extra_cost, note) values (p_product, v_yield, v_extra, nullif(btrim(p ->> 'note'), ''))
  on conflict (product_id) do update set yield_qty = excluded.yield_qty, extra_cost = excluded.extra_cost, note = excluded.note returning id into v_id;
  delete from public.recipe_items where recipe_id = v_id;
  for it in select * from jsonb_array_elements(p -> 'items') loop
    select * into c from public.products where id = (it ->> 'component_id')::uuid;
    if not found then raise exception 'PRODUCT_NOT_FOUND'; end if;
    if c.kind <> 'stock' then raise exception 'COMPONENT_NOT_STOCK: %', c.name; end if;
    select u.factor into v_factor from public.internal_unit(c.id, nullif(it ->> 'product_unit_id', '')::uuid) u;
    v_uqty := (it ->> 'qty')::numeric; v_waste := coalesce((it ->> 'waste_pct')::numeric, 0);
    v_qty := round(v_uqty * v_factor, 6);
    if v_qty is null or v_qty <= 0 then raise exception 'INVALID_QTY'; end if;
    if v_waste < 0 or v_waste > 100 then raise exception 'INVALID_WASTE'; end if;
    -- أصغر كمية يسجلها المخزون 0.001: ما دونها لا يُخصم صحيحاً
    if v_qty * (1 + v_waste / 100) / (case when v_prod.kind = 'kit' then v_yield else 1 end) < 0.001 then raise exception 'RECIPE_QTY_SMALL: %', c.name; end if;
    n := n + 1;
    begin
      insert into public.recipe_items (recipe_id, component_id, qty, waste_pct, product_unit_id, unit_qty, cost_at_save, sort_order)
      values (v_id, c.id, v_qty, v_waste, nullif(it ->> 'product_unit_id', '')::uuid, v_uqty, public.internal_cost_now(c.id), n);
    exception when unique_violation then raise exception 'COMPONENT_TWICE: %', c.name; end;
  end loop;
  -- خلطة داخل خلطة مسموحة، ودوران المنتج على نفسه ممنوع
  if exists (with recursive x(id) as (select component_id from public.recipe_items where recipe_id = v_id
               union select i.component_id from x join public.product_recipes r on r.product_id = x.id join public.recipe_items i on i.recipe_id = r.id)
             select 1 from x where id = p_product) then raise exception 'RECIPE_CYCLE: %', v_prod.name; end if;
  if v_prod.kind = 'kit' then
    select round(sum(n2.need * public.internal_cost_now(n2.component_id)), 3) into v_cost from public.internal_recipe_need(p_product, 1) n2;
    update public.products set cost_price = coalesce(v_cost, 0) where id = p_product and cost_price is distinct from coalesce(v_cost, 0);
  end if;
  return jsonb_build_object('items', n);
end $$;

create or replace function public.fn_recipe(p_product uuid, p_branch uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_c boolean := public.internal_can_view_cost(); v jsonb;
begin
  if not public.has_permission('production','view') then raise exception 'FORBIDDEN'; end if;
  if p_branch is not null and not public.can_access_branch(p_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  select jsonb_build_object('product_id', r.product_id, 'yield_qty', r.yield_qty, 'note', r.note, 'extra_cost', case when v_c then r.extra_cost end,
           'items', coalesce((select jsonb_agg(jsonb_build_object('component_id', i.component_id, 'name', p.name, 'unit', u.name, 'product_unit_id', i.product_unit_id, 'unit_name', coalesce(pu.name, u.name),
               'unit_qty', coalesce(i.unit_qty, i.qty), 'qty', i.qty, 'waste_pct', i.waste_pct, 'cost', case when v_c then public.internal_cost_now(i.component_id) end, 'cost_at_save', case when v_c then i.cost_at_save end,
               'has_recipe', exists (select 1 from public.product_recipes z where z.product_id = i.component_id),
               'available', case when p_branch is not null then coalesce((select b.qty_on_hand - b.qty_reserved from public.stock_balances b where b.branch_id = p_branch and b.product_id = i.component_id), 0) end) order by i.sort_order)
             from public.recipe_items i join public.products p on p.id = i.component_id left join public.units u on u.id = p.unit_id left join public.product_units pu on pu.id = i.product_unit_id where i.recipe_id = r.id), '[]'))
    into v from public.product_recipes r where r.product_id = p_product;
  return v;
end $$;

-- ما يمكن بيعه الآن مما لا رصيد له: المجهز عند البيع بقدر مكوناته، والخدمة بلا حد
create or replace function public.fn_sellable(p_branch uuid) returns table (product_id uuid, qty numeric) language sql stable security definer set search_path = public as $$
  select p.id, case when p.kind = 'service' then 999999::numeric else (
           select trunc(min(greatest(coalesce(b.qty_on_hand - b.qty_reserved, 0), 0) / (i.qty * (1 + i.waste_pct / 100) / r.yield_qty)), 3)
             from public.product_recipes r join public.recipe_items i on i.recipe_id = r.id left join public.stock_balances b on b.branch_id = p_branch and b.product_id = i.component_id where r.product_id = p.id) end
    from public.products p where p.is_active and p.kind <> 'stock' and public.is_active_user() and public.can_access_branch(p_branch)
$$;

-- ── أمر التصنيع ──
create or replace function public.fn_post_production(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare o public.production_orders%rowtype; v_prod public.products%rowtype; v_id uuid := nullif(p ->> 'id', '')::uuid; v_ref uuid := nullif(p ->> 'client_ref', '')::uuid; v_draft boolean := coalesce((p ->> 'draft')::boolean, false);
  v_branch uuid := nullif(p ->> 'branch_id', '')::uuid; v_qty numeric; v_factor numeric; v_yield numeric; v_extra numeric; v_can boolean := public.internal_can_view_cost(); it record; v_cost numeric; v_total numeric := 0; v_mv bigint; v_exp date := nullif(p ->> 'expiry_date', '')::date; v_batch text := nullif(btrim(p ->> 'batch_no'), ''); v_unit numeric;
begin
  if not public.has_permission('production','create') then raise exception 'FORBIDDEN'; end if;
  if v_ref is not null then
    select * into o from public.production_orders where client_ref = v_ref;
    if found then return jsonb_build_object('id', o.id, 'order_no', o.order_no, 'status', o.status, 'duplicate', true); end if;
  end if;
  if v_id is not null then
    select * into o from public.production_orders where id = v_id for update;
    if not found or not public.can_access_branch(o.branch_id) then raise exception 'NOT_FOUND'; end if;
    if o.status <> 'draft' then raise exception 'ORDER_CLOSED: %', o.order_no; end if;
    v_branch := coalesce(v_branch, o.branch_id);
  end if;
  if v_branch is null or not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  select * into v_prod from public.products where id = coalesce(nullif(p ->> 'product_id', '')::uuid, o.product_id) and is_active;
  if not found then raise exception 'PRODUCT_NOT_FOUND'; end if;
  if v_prod.kind <> 'stock' then raise exception 'NOT_STOCKED: %', v_prod.name; end if;
  select u.factor into v_factor from public.internal_unit(v_prod.id, nullif(p ->> 'product_unit_id', '')::uuid) u;
  v_qty := coalesce(round((p ->> 'qty')::numeric * v_factor, 3), o.qty);
  if v_qty is null or v_qty <= 0 then raise exception 'INVALID_QTY'; end if;
  select yield_qty, extra_cost into v_yield, v_extra from public.product_recipes where product_id = v_prod.id;
  v_extra := round(coalesce(v_extra, 0) * v_qty / coalesce(v_yield, 1), 3);
  if v_can and p ? 'extra_cost' and nullif(p ->> 'extra_cost', '') is not null then v_extra := round((p ->> 'extra_cost')::numeric, 3); end if;
  if v_extra < 0 then raise exception 'INVALID_COST'; end if;

  if v_id is null then
    insert into public.production_orders (order_no, branch_id, product_id, qty, extra_cost, batch_no, expiry_date, note, client_ref)
    values (public.internal_next_doc_no('production', v_branch), v_branch, v_prod.id, v_qty, v_extra, v_batch, v_exp, nullif(btrim(p ->> 'note'), ''), v_ref) returning * into o;
  else
    update public.production_orders set branch_id = v_branch, product_id = v_prod.id, qty = v_qty, extra_cost = v_extra, batch_no = v_batch, expiry_date = v_exp, note = nullif(btrim(p ->> 'note'), '') where id = v_id returning * into o;
    delete from public.production_order_items where order_id = v_id;
  end if;

  -- الكميات الفعلية إن أُرسلت، وإلا حسب المكونات المسجلة
  if jsonb_typeof(p -> 'items') = 'array' then
    if exists (select 1 from jsonb_array_elements(p -> 'items') e where coalesce((e ->> 'qty')::numeric, -1) < 0) then raise exception 'INVALID_QTY'; end if;
    insert into public.production_order_items (order_id, product_id, planned_qty, qty)
    select o.id, x.pid, n.need, x.q from (select (e ->> 'product_id')::uuid pid, round(sum((e ->> 'qty')::numeric), 3) q from jsonb_array_elements(p -> 'items') e group by 1) x
      left join public.internal_recipe_need(v_prod.id, v_qty) n on n.component_id = x.pid where x.q > 0;
  else
    insert into public.production_order_items (order_id, product_id, planned_qty, qty) select o.id, n.component_id, n.need, n.need from public.internal_recipe_need(v_prod.id, v_qty) n;
  end if;
  if not exists (select 1 from public.production_order_items where order_id = o.id) then raise exception 'RECIPE_MISSING: %', v_prod.name; end if;
  if exists (select 1 from public.production_order_items where order_id = o.id and product_id = v_prod.id) then raise exception 'RECIPE_CYCLE: %', v_prod.name; end if;
  if v_draft then return jsonb_build_object('id', o.id, 'order_no', o.order_no, 'status', 'draft'); end if;

  perform public.internal_assert_open(current_date);
  if v_prod.track_expiry and v_exp is null then raise exception 'EXPIRY_REQUIRED'; end if;
  for it in select * from public.production_order_items where order_id = o.id order by product_id loop
    v_cost := public.internal_component_cost(v_branch, it.product_id, it.qty, v_prod.name);
    insert into public.stock_movements (branch_id, product_id, movement_type, qty_out, unit_cost, ref_type, ref_id, note)
    values (v_branch, it.product_id, 'production_out', it.qty, v_cost, 'production_orders', o.id, o.order_no || ' — ' || v_prod.name);
    update public.production_order_items set unit_cost = v_cost where id = it.id;
    v_total := v_total + round(it.qty * v_cost, 3);
  end loop;
  v_unit := round((v_total + v_extra) / v_qty, 4);
  insert into public.stock_movements (branch_id, product_id, movement_type, qty_in, unit_cost, ref_type, ref_id, note)
  values (v_branch, v_prod.id, 'production_in', v_qty, v_unit, 'production_orders', o.id, o.order_no) returning id into v_mv;
  if v_batch is not null or v_exp is not null then
    insert into public.product_batches (branch_id, product_id, batch_no, expiry_date, qty_received, qty_remaining, movement_id, source_type, source_id)
    values (v_branch, v_prod.id, coalesce(v_batch, o.order_no), v_exp, v_qty, v_qty, v_mv, 'production_orders', o.id);
  end if;
  update public.products set cost_price = round(v_unit, 3) where id = v_prod.id;
  update public.production_orders set status = 'done', components_cost = v_total, unit_cost = v_unit, movement_id = v_mv, done_at = now(), done_by = auth.uid() where id = o.id;
  perform public.internal_post_je('production_orders', o.id::text, 'post', current_date, v_branch, 'أمر تصنيع ' || o.order_no || ' — ' || v_prod.name,
    jsonb_build_array(public.internal_line(public.internal_acc('inventory'), v_total + v_extra, 0, v_branch, 'منتج جاهز'),
                      public.internal_line(public.internal_acc('inventory'), 0, v_total, v_branch, 'مكونات مصروفة'),
                      public.internal_line(public.internal_acc('production_absorbed'), 0, v_extra, v_branch, 'أجور ومصاريف محمّلة')));
  return jsonb_build_object('id', o.id, 'order_no', o.order_no, 'status', 'done', 'unit_cost', case when v_can then v_unit end);
end $$;

create or replace function public.fn_cancel_production(p_id uuid, p_reason text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare o public.production_orders%rowtype; it record; v_layer uuid; b public.stock_balances%rowtype; v_je uuid; v_have numeric;
begin
  select * into o from public.production_orders where id = p_id for update;
  if not found or not public.can_access_branch(o.branch_id) then raise exception 'NOT_FOUND'; end if;
  if o.status = 'cancelled' then raise exception 'ORDER_CLOSED: %', o.order_no; end if;
  if o.status = 'draft' then
    if not public.has_permission('production','create') then raise exception 'FORBIDDEN'; end if;
  else
    if not public.has_permission('production','cancel') then raise exception 'FORBIDDEN'; end if;
    if nullif(btrim(p_reason), '') is null then raise exception 'REASON_REQUIRED'; end if;
    perform public.internal_assert_open(current_date);
    -- الكمية نفسها يجب أن تكون موجودة: لا إلغاء بعد بيعها أو تحويلها
    select * into b from public.stock_balances where branch_id = o.branch_id and product_id = o.product_id for update;
    select m.layer_id into v_layer from public.stock_layer_moves m where m.movement_id = o.movement_id and m.qty_delta > 0 limit 1;
    select qty_on_hand - qty_reserved into v_have from public.stock_layers where id = v_layer for update;
    if b.qty_on_hand - b.qty_reserved < o.qty or coalesce(v_have, 0) < o.qty
       or exists (select 1 from public.product_batches where source_type = 'production_orders' and source_id = o.id and branch_id = o.branch_id and qty_remaining < o.qty) then raise exception 'PRODUCTION_USED: %', o.order_no; end if;
    insert into public.stock_movements (branch_id, product_id, movement_type, qty_out, unit_cost, layer_id, ref_type, ref_id, note)
    values (o.branch_id, o.product_id, 'production_out', o.qty, o.unit_cost, v_layer, 'production_orders', o.id, 'إلغاء ' || o.order_no);
    -- المتوسط يعود كما كان قبل دخول هذه الكمية
    if b.qty_on_hand > o.qty then
      update public.stock_balances set avg_cost = greatest((b.qty_on_hand * b.avg_cost - o.qty * o.unit_cost) / (b.qty_on_hand - o.qty), 0) where branch_id = o.branch_id and product_id = o.product_id; end if;
    for it in select * from public.production_order_items where order_id = o.id order by product_id loop
      insert into public.stock_movements (branch_id, product_id, movement_type, qty_in, unit_cost, ref_type, ref_id, note)
      values (o.branch_id, it.product_id, 'production_in', it.qty, it.unit_cost, 'production_orders', o.id, 'إلغاء ' || o.order_no);
    end loop;
    select id into v_je from public.journal_entries where source_type = 'production_orders' and source_id = o.id::text and reversal_of is null and status = 'posted';
    if v_je is not null then perform public.internal_reverse_je(v_je, current_date, p_reason); end if;
  end if;
  update public.production_orders set status = 'cancelled', cancel_reason = nullif(btrim(p_reason), ''), cancelled_at = now(), cancelled_by = auth.uid() where id = o.id;
  return jsonb_build_object('id', o.id, 'status', 'cancelled');
end $$;

create or replace function public.fn_production(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_c boolean := public.internal_can_view_cost(); v jsonb;
begin
  if not public.has_permission('production','view') then raise exception 'FORBIDDEN'; end if;
  select jsonb_build_object('id', o.id, 'order_no', o.order_no, 'status', o.status, 'branch_id', o.branch_id, 'branch', b.name, 'product_id', o.product_id, 'product', p.name, 'unit', u.name, 'track_expiry', p.track_expiry, 'qty', o.qty,
           'batch_no', o.batch_no, 'expiry_date', o.expiry_date, 'note', o.note, 'cancel_reason', o.cancel_reason, 'created_at', o.created_at, 'done_at', o.done_at, 'by', (select full_name from public.profiles where id = o.created_by),
           'extra_cost', case when v_c then o.extra_cost end, 'components_cost', case when v_c then o.components_cost end, 'unit_cost', case when v_c then o.unit_cost end,
           'items', coalesce((select jsonb_agg(jsonb_build_object('product_id', i.product_id, 'name', c.name, 'unit', cu.name, 'planned_qty', i.planned_qty, 'qty', i.qty, 'unit_cost', case when v_c then i.unit_cost end,
                        'available', coalesce((select sb.qty_on_hand - sb.qty_reserved from public.stock_balances sb where sb.branch_id = o.branch_id and sb.product_id = i.product_id), 0)) order by c.name)
                        from public.production_order_items i join public.products c on c.id = i.product_id left join public.units cu on cu.id = c.unit_id where i.order_id = o.id), '[]'))
    into v from public.production_orders o join public.products p on p.id = o.product_id join public.branches b on b.id = o.branch_id left join public.units u on u.id = p.unit_id
   where o.id = p_id and public.can_access_branch(o.branch_id);
  if v is null then raise exception 'NOT_FOUND'; end if;
  return v;
end $$;

-- ── مستند التالف ──
create or replace function public.fn_post_waste(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_branch uuid := nullif(p ->> 'branch_id', '')::uuid; v_type text := coalesce(nullif(p ->> 'loss_type', ''), 'damaged'); v_reason text := nullif(btrim(p ->> 'reason'), ''); v__sod jsonb; v_id uuid; v_no text; it jsonb; v_prod public.products%rowtype; v_factor numeric; v_qty numeric; c record; v_n int := 0; v_was text := coalesce(current_setting('app.sod_bypass', true), '');
begin
  if not public.has_permission('damaged','create') then raise exception 'FORBIDDEN'; end if;
  if v_branch is null or not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  if v_type not in ('damaged','tester','stolen','other') then raise exception 'INVALID_ITEM'; end if;
  if jsonb_array_length(coalesce(p -> 'items', '[]'::jsonb)) = 0 then raise exception 'NO_ITEMS'; end if;
  if v_type = 'other' and v_reason is null then raise exception 'REASON_REQUIRED'; end if;
  v__sod := public.internal_sod_gate(case when v_type in ('stolen','other') then 'loss_theft' else 'loss_damage' end, 'fn_post_waste', p, v_branch);
  if v__sod is not null then return v__sod; end if;
  perform public.internal_assert_open(current_date);
  v_no := public.internal_next_doc_no('waste', v_branch);
  insert into public.waste_docs (doc_no, branch_id, loss_type, reason) values (v_no, v_branch, v_type, v_reason) returning id into v_id;
  perform set_config('app.sod_bypass', 'on', true);
  for it in select * from jsonb_array_elements(p -> 'items') loop
    select * into v_prod from public.products where id = (it ->> 'product_id')::uuid;
    if not found then raise exception 'PRODUCT_NOT_FOUND'; end if;
    select u.factor into v_factor from public.internal_unit(v_prod.id, nullif(it ->> 'product_unit_id', '')::uuid) u;
    v_qty := round((it ->> 'qty')::numeric * v_factor, 3);
    if v_qty is null or v_qty <= 0 then raise exception 'INVALID_QTY'; end if;
    if v_prod.kind = 'service' then raise exception 'NOT_STOCKED: %', v_prod.name; end if;
    if v_prod.kind = 'kit' then      -- المجهز عند البيع: يُتلف بمكوناته
      if not exists (select 1 from public.internal_recipe_need(v_prod.id, v_qty)) then raise exception 'RECIPE_MISSING: %', v_prod.name; end if;
      for c in select * from public.internal_recipe_need(v_prod.id, v_qty) loop
        insert into public.damaged_items (branch_id, product_id, qty, unit_cost, reason, source_type, loss_type, doc_id)   -- بتكلفة الدفعة التي تخرج فعلاً
        values (v_branch, c.component_id, c.need, public.internal_lot_cost(v_branch, c.component_id, c.need, 0), concat_ws(' · ', v_prod.name || ' × ' || trim_scale(v_qty), nullif(btrim(it ->> 'reason'), ''), v_reason), 'manual', v_type, v_id);
      end loop;
    else
      insert into public.damaged_items (branch_id, product_id, qty, unit_cost, reason, source_type, loss_type, doc_id)
      values (v_branch, v_prod.id, v_qty, public.internal_lot_cost(v_branch, v_prod.id, v_qty, 0), coalesce(nullif(btrim(it ->> 'reason'), ''), v_reason), 'manual', v_type, v_id);
    end if;
    v_n := v_n + 1;
  end loop;
  perform set_config('app.sod_bypass', v_was, true);
  return jsonb_build_object('id', v_id, 'doc_no', v_no, 'items', v_n);
end $$;

-- ── التقارير ──
-- استهلاك المكونات: من المبيعات ومرتجعاتها (وردية أو فترة)، ومن التصنيع، مقابل التالف وفرق الجرد
create or replace function public.fn_consumption(p_from date default null, p_to date default null, p_branch uuid default null, p_shift uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_c boolean := public.internal_can_view_cost(); v_br uuid[] := public.my_branch_ids(); v_a timestamptz := p_from::timestamptz; v_b timestamptz := (p_to + 1)::timestamptz; v jsonb;
begin
  if not public.has_permission('production','view') then raise exception 'FORBIDDEN'; end if;
  if p_shift is not null then
    select array[branch_id] into v_br from public.shifts where id = p_shift and branch_id = any (v_br);
    if v_br is null then raise exception 'FORBIDDEN_BRANCH'; end if;
  else
    if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 731 then raise exception 'INVALID_PERIOD'; end if;
    if p_branch is not null then if not public.can_access_branch(p_branch) then raise exception 'FORBIDDEN_BRANCH'; end if; v_br := array[p_branch]; end if;
  end if;
  with s as (select component_id as pid, sum(qty_out - qty_in) as q, sum((qty_out - qty_in) * unit_cost) as val from public.sale_components
              where branch_id = any (v_br) and case when p_shift is not null then shift_id = p_shift else at >= v_a and at < v_b end group by 1),
       m as (select i.product_id as pid, sum(i.qty) as q, sum(i.qty * i.unit_cost) as val from public.production_order_items i join public.production_orders o on o.id = i.order_id
              where p_shift is null and o.status = 'done' and o.branch_id = any (v_br) and o.done_at >= v_a and o.done_at < v_b group by 1),
       w as (select product_id as pid, sum(qty) as q, sum(total_value) as val from public.damaged_items where p_shift is null and source_type = 'manual' and branch_id = any (v_br) and damaged_at between p_from and p_to group by 1),
       k as (select mv.product_id as pid, sum(mv.qty_in - mv.qty_out) as q, sum((mv.qty_in - mv.qty_out) * mv.unit_cost) as val from public.stock_movements mv
              where p_shift is null and mv.movement_type = 'count_adjustment' and mv.branch_id = any (v_br) and mv.created_at >= v_a and mv.created_at < v_b group by 1),
       ids as (select pid from s union select pid from m union select k.pid from k where exists (select 1 from public.recipe_items i where i.component_id = k.pid) union select w.pid from w where exists (select 1 from public.recipe_items i where i.component_id = w.pid))
  select jsonb_build_object('can_cost', v_c,
    'components', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'unit', u.name, 'sold', coalesce(s.q, 0), 'production', coalesce(m.q, 0), 'waste', coalesce(w.q, 0), 'count_diff', coalesce(k.q, 0),
        'value', case when v_c then round(coalesce(s.val, 0) + coalesce(m.val, 0), 3) end, 'loss_value', case when v_c then round(coalesce(w.val, 0) - coalesce(k.val, 0), 3) end) order by p.name)
      from ids join public.products p on p.id = ids.pid left join public.units u on u.id = p.unit_id left join s on s.pid = ids.pid left join m on m.pid = ids.pid left join w on w.pid = ids.pid left join k on k.pid = ids.pid), '[]'),
    'products', coalesce((select jsonb_agg(jsonb_build_object('name', p.name, 'qty', x.q, 'returned', x.r) order by p.name) from (
        select i.product_id, sum(i.qty) as q, sum(coalesce((select sum(ri.qty) from public.sales_return_items ri join public.sales_returns r on r.id = ri.return_id where ri.invoice_item_id = i.id and r.status = 'posted'), 0)) as r
          from public.sales_invoice_items i join public.sales_invoices v2 on v2.id = i.invoice_id
         where i.item_kind = 'kit' and v2.status <> 'cancelled' and v2.branch_id = any (v_br) and case when p_shift is not null then v2.shift_id = p_shift else v2.invoice_date >= v_a and v2.invoice_date < v_b end group by 1) x join public.products p on p.id = x.product_id), '[]')) into v;
  return v;
end $$;

-- تكلفة كل منتج له مكونات: الآن، ويوم حفظها، وهامش الربح، والمكونات التي غيّرتها
create or replace function public.fn_recipe_report() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_c boolean := public.internal_can_view_cost(); v jsonb;
begin
  if not public.has_permission('production','view') then raise exception 'FORBIDDEN'; end if;
  with c as (select i.recipe_id, i.component_id, i.qty * (1 + i.waste_pct / 100) as q, i.cost_at_save, public.internal_cost_now(i.component_id) as now_cost from public.recipe_items i),
       t as (select r.id, r.product_id, r.yield_qty, r.extra_cost, count(*) as n, (sum(c.q * c.now_cost) + r.extra_cost) / r.yield_qty as cost, (sum(c.q * c.cost_at_save) + r.extra_cost) / r.yield_qty as saved from public.product_recipes r join c on c.recipe_id = r.id group by r.id)
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'kind', p.kind, 'unit', u.name, 'components', t.n, 'price', p.retail_price, 'is_active', p.is_active) ||
           case when v_c then jsonb_build_object('cost', round(t.cost, 3), 'saved_cost', round(t.saved, 3), 'tax_rate', coalesce(tr.rate, 0), 'tax_included', public.internal_prices_include_tax(),
             'raised', (select coalesce(jsonb_agg(jsonb_build_object('name', cp.name, 'from', round(c.cost_at_save, 3), 'to', round(c.now_cost, 3)) order by c.q * (c.now_cost - c.cost_at_save) desc), '[]') from c join public.products cp on cp.id = c.component_id
                         where c.recipe_id = t.id and c.now_cost > c.cost_at_save * 1.005 and c.cost_at_save > 0)) else '{}' end order by p.name), '[]') into v
    from t join public.products p on p.id = t.product_id left join public.units u on u.id = p.unit_id left join public.tax_rates tr on tr.id = p.tax_rate_id and tr.is_active;
  return v;
end $$;

revoke all on function public.trg_stock_kind_guard(), public.trg_product_kind(), public.internal_activity_template(text), public.internal_recipe_need(uuid,numeric), public.internal_cost_now(uuid), public.internal_component_cost(uuid,uuid,numeric,text),
  public.internal_use_components(uuid,text,numeric,uuid,uuid,timestamptz,text,uuid,uuid), public.internal_restore_components(uuid,numeric,numeric,uuid,uuid,text,uuid) from public, anon, authenticated;
revoke all on function public.fn_save_recipe(uuid,jsonb), public.fn_recipe(uuid,uuid), public.fn_sellable(uuid), public.fn_post_production(jsonb), public.fn_cancel_production(uuid,text), public.fn_production(uuid), public.fn_post_waste(jsonb), public.fn_consumption(date,date,uuid,uuid), public.fn_recipe_report() from public, anon;
grant execute on function public.fn_save_recipe(uuid,jsonb), public.fn_recipe(uuid,uuid), public.fn_sellable(uuid), public.fn_post_production(jsonb), public.fn_cancel_production(uuid,text), public.fn_production(uuid), public.fn_post_waste(jsonb), public.fn_consumption(date,date,uuid,uuid), public.fn_recipe_report() to authenticated, service_role;
