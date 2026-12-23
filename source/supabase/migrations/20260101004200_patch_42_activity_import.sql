-- ============================================================================
-- patch 42: قالب النشاط (المواد الغذائية) والاستيراد من Excel
--  • القالب يضبط الميزات والوحدات الظاهرة والتصنيفات بضغطة، ويبقى كل بند قابلاً للتعديل
--  • القسم الموقوف يُمنع من الخادم أيضاً، وليس من القائمة فقط
-- ============================================================================

-- ───────── الأقسام الموقوفة ─────────
-- الأقسام الأساسية لا تُوقف حتى لا يُقفل النظام على مديره
create or replace function public.internal_module_on(p_module text) returns boolean
language sql stable security definer set search_path = public as $$
  select p_module in ('settings','users','roles','dashboard','products','categories','inventory','pos','sales','customers','suppliers','purchases','accounting','branches','cashbox','audit')
      or not coalesce((select s.value -> 'disabled_modules' ? p_module from public.settings s where s.key = 'activity' and s.branch_id is null limit 1), false)
$$;

create or replace function public.has_permission(p_module text, p_action text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.internal_device_ok() and public.internal_module_on(p_module) and (public.is_super_admin() or (
    exists (select 1 from public.profiles p where p.id = auth.uid() and p.is_active)
    and not exists (
      select 1 from public.user_permissions up join public.permissions pm on pm.id = up.permission_id
       where up.user_id = auth.uid() and up.effect = 'deny' and pm.module = p_module and pm.action = p_action)
    and (exists (
      select 1 from public.profiles p
        join public.role_permissions rp on rp.role_id = p.role_id
        join public.permissions pm on pm.id = rp.permission_id
       where p.id = auth.uid() and pm.module = p_module and pm.action = p_action)
      or exists (
      select 1 from public.user_permissions up join public.permissions pm on pm.id = up.permission_id
       where up.user_id = auth.uid() and up.effect = 'grant' and pm.module = p_module and pm.action = p_action))))
$$;

create or replace function public.fn_guard_features() returns trigger language plpgsql set search_path = public as $$
begin
  if ((tg_op <> 'DELETE' and new.key in ('features','activity')) or (tg_op <> 'INSERT' and old.key in ('features','activity')))
     and auth.uid() is not null and coalesce(public.auth_role_code(), '') <> 'super_admin' then
    raise exception 'FORBIDDEN';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;

create or replace function public.internal_set_setting(p_key text, p_value jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.settings set value = p_value where key = p_key and branch_id is null;
  if not found then insert into public.settings (key, value) values (p_key, p_value); end if;
end $$;

-- ───────── تطبيق قالب النشاط ─────────
-- آمن للتكرار: لا يحذف منتجات ولا تصنيفات مستخدمة، ويوقف فقط التصنيفات الافتراضية غير المستعملة
create or replace function public.fn_apply_activity(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_cat text; v_ord int := 0; v_cats text[]; v_n int;
begin
  if not public.is_super_admin() then raise exception 'FORBIDDEN'; end if;
  if p_code <> 'food' then raise exception 'UNKNOWN_ACTIVITY'; end if;
  perform public.internal_set_setting('activity', jsonb_build_object('code', 'food', 'disabled_modules', jsonb_build_array('gifts','kiosk_permits','online_stock')));
  perform public.internal_set_setting('features', jsonb_build_object('cartons', true, 'multi_barcode', true, 'scale', true, 'offline', true,
    'scale_prefix', coalesce((select value ->> 'scale_prefix' from public.settings where key = 'features' and branch_id is null limit 1), '21')));
  perform public.internal_set_setting('sales.block_below_cost', '{"value": true}');
  perform public.internal_set_setting('sales.enforce_list_price', '{"value": true}');
  perform public.internal_set_setting('inventory.block_expired', '{"value": true}');

  v_cats := array['أرز وحبوب','زيوت وسمن','معلبات','ألبان وأجبان','مشروبات','حلويات وبسكويت','بهارات','خضار وفواكه','لحوم ومجمدات','مخبوزات','منظفات'];
  foreach v_cat in array v_cats loop
    v_ord := v_ord + 1;
    insert into public.categories (name, sort_order) values (v_cat, v_ord) on conflict (name) do update set is_active = true;
  end loop;
  update public.categories c set is_active = false
   where c.name in ('العطور','البخور','المرشات','البكسات') and not exists (select 1 from public.products p where p.category_id = c.id);
  insert into public.units (name, abbreviation) values ('حبة','حبة'), ('كيلوجرام','كجم'), ('لتر','لتر') on conflict (name) do update set is_active = true;
  update public.units u set is_active = false where u.name = 'مل' and not exists (select 1 from public.products p where p.unit_id = u.id);
  select count(*) into v_n from public.categories where is_active;
  return jsonb_build_object('code', 'food', 'categories', v_n);
end $$;

-- ───────── شروط العميل: لا يحددها من لا يعدّل العملاء ─────────
create or replace function public.trg_customer_terms_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.has_permission('customers','update') then return new; end if;
  if tg_op = 'INSERT' then
    if new.customer_type <> 'retail' or new.price_list_id is not null then raise exception 'CUSTOMER_TERMS_FORBIDDEN'; end if;
  elsif (new.customer_type, new.price_list_id) is distinct from (old.customer_type, old.price_list_id) then
    raise exception 'CUSTOMER_TERMS_FORBIDDEN';
  end if;
  return new;
end $$;
create trigger terms_guard before insert or update on public.customers for each row execute function public.trg_customer_terms_guard();

-- ───────── استيراد المنتجات ─────────
-- كل الصفوف أو لا شيء: أي خطأ يلغي الدفعة كلها ويعيد رقم الصف وسببه. p_dry = فحص فقط.
create or replace function public.fn_import_products(p_rows jsonb, p_dry boolean default true, p_branch uuid default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  r jsonb; i int := 0; v_err jsonb := '[]'::jsonb; v_new int := 0; v_upd int := 0; v_open jsonb := '[]'::jsonb; v_batches jsonb := '[]'::jsonb;
  v_branch uuid := coalesce(p_branch, public.internal_main_branch()); v_id uuid; v_cat uuid; v_unit uuid; v_sup uuid; v_tax uuid; v_name text; v_sku text; v_code text; v_t text;
  v_cost boolean; v_wh boolean; v_qty numeric; v_adj jsonb; b jsonb;
begin
  if not (public.has_permission('products','create') and public.has_permission('products','update')) then raise exception 'FORBIDDEN'; end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then raise exception 'NO_ITEMS'; end if;
  if jsonb_array_length(p_rows) > 1000 then raise exception 'IMPORT_TOO_LARGE'; end if;
  v_cost := public.has_permission('costs','view'); v_wh := public.has_permission('wholesale','view');
  begin
    for r in select * from jsonb_array_elements(p_rows) loop
      i := i + 1;
      begin
        v_name := nullif(btrim(r ->> 'name'), ''); v_sku := nullif(btrim(r ->> 'sku'), ''); v_code := nullif(btrim(r ->> 'barcode'), '');
        if v_name is null then raise exception 'NAME_REQUIRED'; end if;
        v_id := null; v_cat := null; v_unit := null; v_sup := null; v_tax := null;
        select id into v_id from public.products where (v_sku is not null and sku = v_sku) or (v_code is not null and barcode = v_code)
            or (v_sku is null and v_code is null and name = v_name) order by (sku = v_sku) desc nulls last limit 1;
        if v_id is null and nullif(r ->> 'retail_price', '') is null then raise exception 'PRICE_REQUIRED'; end if;
        v_t := nullif(btrim(r ->> 'category'), '');
        if v_t is not null then
          select id into v_cat from public.categories where name = v_t;
          if v_cat is null then insert into public.categories (name, sort_order) values (v_t, 99) returning id into v_cat; end if;
        end if;
        v_t := coalesce(nullif(btrim(r ->> 'unit'), ''), case when v_id is null then 'حبة' end);
        if v_t is not null then
          select id into v_unit from public.units where name = v_t or abbreviation = v_t limit 1;
          if v_unit is null then insert into public.units (name, abbreviation) values (v_t, v_t) returning id into v_unit; end if;
        end if;
        v_t := nullif(btrim(r ->> 'supplier'), '');
        if v_t is not null then
          select id into v_sup from public.suppliers where name = v_t limit 1;
          if v_sup is null then raise exception 'SUPPLIER_NOT_FOUND: %', v_t; end if;
        end if;
        if nullif(r ->> 'tax_rate', '') is not null then
          select id into v_tax from public.tax_rates where rate = (r ->> 'tax_rate')::numeric and is_active limit 1;
          if v_tax is null then raise exception 'TAX_NOT_FOUND: %', r ->> 'tax_rate'; end if;
        end if;
        if v_id is null then
          insert into public.products (name, sku, barcode, category_id, unit_id, supplier_id, tax_rate_id, retail_price, cost_price, wholesale_price, min_price, min_stock, max_stock, track_expiry)
          values (v_name, v_sku, v_code, v_cat, v_unit, v_sup, v_tax, (r ->> 'retail_price')::numeric,
                  case when v_cost then coalesce(nullif(r ->> 'cost_price', '')::numeric, 0) else 0 end,
                  case when v_wh then coalesce(nullif(r ->> 'wholesale_price', '')::numeric, 0) else 0 end,
                  nullif(r ->> 'min_price', '')::numeric, coalesce(nullif(r ->> 'min_stock', '')::numeric, 0), nullif(r ->> 'max_stock', '')::numeric,
                  coalesce((r ->> 'track_expiry')::boolean, false))
          returning id into v_id;
          v_new := v_new + 1;
        else
          -- الخلية الفارغة لا تمسح القيمة الموجودة
          update public.products set name = v_name, barcode = coalesce(v_code, barcode), category_id = coalesce(v_cat, category_id), unit_id = coalesce(v_unit, unit_id),
                 supplier_id = coalesce(v_sup, supplier_id), tax_rate_id = coalesce(v_tax, tax_rate_id),
                 retail_price = coalesce(nullif(r ->> 'retail_price', '')::numeric, retail_price),
                 cost_price = case when v_cost then coalesce(nullif(r ->> 'cost_price', '')::numeric, cost_price) else cost_price end,
                 wholesale_price = case when v_wh then coalesce(nullif(r ->> 'wholesale_price', '')::numeric, wholesale_price) else wholesale_price end,
                 min_price = coalesce(nullif(r ->> 'min_price', '')::numeric, min_price), min_stock = coalesce(nullif(r ->> 'min_stock', '')::numeric, min_stock),
                 max_stock = coalesce(nullif(r ->> 'max_stock', '')::numeric, max_stock), track_expiry = coalesce((r ->> 'track_expiry')::boolean, track_expiry)
           where id = v_id;
          v_upd := v_upd + 1;
        end if;
        if nullif(btrim(r ->> 'unit2_name'), '') is not null then
          perform public.internal_save_product_units(v_id,
            coalesce((select jsonb_agg(to_jsonb(u)) from public.product_units u where u.product_id = v_id and u.is_active and u.name <> btrim(r ->> 'unit2_name')), '[]'::jsonb)
            || jsonb_build_object('name', r ->> 'unit2_name', 'factor', r ->> 'unit2_factor', 'barcode', r ->> 'unit2_barcode', 'retail_price', r ->> 'unit2_retail',
                                  'wholesale_price', r ->> 'unit2_wholesale', 'is_purchase_default', not exists (select 1 from public.product_units u where u.product_id = v_id and u.is_active and u.is_purchase_default and u.name <> btrim(r ->> 'unit2_name')),
                                  'is_wholesale_default', not exists (select 1 from public.product_units u where u.product_id = v_id and u.is_active and u.is_wholesale_default and u.name <> btrim(r ->> 'unit2_name'))), v_wh);
        end if;
        v_qty := nullif(r ->> 'opening_qty', '')::numeric;
        if coalesce(v_qty, 0) > 0 then
          if exists (select 1 from public.stock_movements where product_id = v_id and branch_id = v_branch) then raise exception 'OPENING_EXISTS'; end if;
          if coalesce((r ->> 'track_expiry')::boolean, false) and nullif(r ->> 'expiry_date', '') is null then raise exception 'EXPIRY_REQUIRED'; end if;
          v_open := v_open || jsonb_build_object('product_id', v_id, 'qty', v_qty, 'unit_cost', case when v_cost then nullif(r ->> 'cost_price', '') end);
          if nullif(r ->> 'expiry_date', '') is not null or nullif(btrim(r ->> 'batch_no'), '') is not null then
            v_batches := v_batches || jsonb_build_object('product_id', v_id, 'qty', v_qty, 'expiry_date', r ->> 'expiry_date', 'batch_no', r ->> 'batch_no');
          end if;
        end if;
      exception when others then
        v_err := v_err || jsonb_build_object('row', i, 'name', r ->> 'name', 'error', sqlerrm);
      end;
    end loop;

    if jsonb_array_length(v_err) = 0 and jsonb_array_length(v_open) > 0 then
      v_adj := public.fn_post_stock_adjustment(jsonb_build_object('branch_id', v_branch, 'kind', 'opening', 'reason', 'استيراد رصيد افتتاحي', 'items', v_open));
      if v_adj ? 'pending_approval' then raise exception 'OPENING_NEEDS_ADMIN'; end if;
      for b in select * from jsonb_array_elements(v_batches) loop
        insert into public.product_batches (branch_id, product_id, batch_no, expiry_date, qty_received, qty_remaining, movement_id, source_type, source_id)
        select v_branch, m.product_id, nullif(btrim(b ->> 'batch_no'), ''), nullif(b ->> 'expiry_date', '')::date, m.qty_in, m.qty_in, m.id, 'stock_adjustments', (v_adj ->> 'id')::uuid
          from public.stock_movements m where m.ref_type = 'stock_adjustments' and m.ref_id = (v_adj ->> 'id')::uuid and m.product_id = (b ->> 'product_id')::uuid;
      end loop;
    end if;
    if p_dry or jsonb_array_length(v_err) > 0 then raise exception using errcode = 'P0IMP', message = 'ROLLBACK_IMPORT'; end if;
  exception when sqlstate 'P0IMP' then null;   -- تراجع عن كل ما سبق مع الاحتفاظ بالنتيجة
  end;
  return jsonb_build_object('ok', jsonb_array_length(v_err) = 0, 'dry', p_dry, 'created', v_new, 'updated', v_upd, 'opening', jsonb_array_length(v_open), 'errors', v_err);
end $$;

-- ───────── استيراد العملاء ─────────
create or replace function public.fn_import_customers(p_rows jsonb, p_dry boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r jsonb; i int := 0; v_err jsonb := '[]'::jsonb; v_new int := 0; v_upd int := 0; v_id uuid; v_list uuid; v_route uuid; v_phone text; v_t text;
begin
  if not (public.has_permission('customers','create') and public.has_permission('customers','update')) then raise exception 'FORBIDDEN'; end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then raise exception 'NO_ITEMS'; end if;
  if jsonb_array_length(p_rows) > 1000 then raise exception 'IMPORT_TOO_LARGE'; end if;
  begin
    for r in select * from jsonb_array_elements(p_rows) loop
      i := i + 1;
      begin
        if nullif(btrim(r ->> 'name'), '') is null then raise exception 'NAME_REQUIRED'; end if;
        v_phone := nullif(regexp_replace(coalesce(r ->> 'phone', ''), '[^0-9+]', '', 'g'), ''); v_id := null; v_list := null; v_route := null;
        if coalesce(nullif(r ->> 'customer_type', ''), 'retail') not in ('retail','wholesale') then raise exception 'INVALID_KIND'; end if;
        v_t := nullif(btrim(r ->> 'price_list'), '');
        if v_t is not null then select id into v_list from public.price_lists where name = v_t; if v_list is null then raise exception 'PRICE_LIST_NOT_FOUND: %', v_t; end if; end if;
        v_t := nullif(btrim(r ->> 'route'), '');
        if v_t is not null then select id into v_route from public.sales_routes where name = v_t; if v_route is null then raise exception 'ROUTE_NOT_FOUND: %', v_t; end if; end if;
        select id into v_id from public.customers where (v_phone is not null and phone = v_phone) or (v_phone is null and name = btrim(r ->> 'name')) limit 1;
        if v_id is null then
          insert into public.customers (name, phone, address, tax_number, customer_type, price_list_id, route_id, credit_limit, payment_terms_days, opening_balance)
          values (btrim(r ->> 'name'), v_phone, nullif(btrim(r ->> 'address'), ''), nullif(btrim(r ->> 'tax_number'), ''), coalesce(nullif(r ->> 'customer_type', ''), 'retail'),
                  v_list, v_route, nullif(r ->> 'credit_limit', '')::numeric, coalesce(nullif(r ->> 'payment_terms_days', '')::int, 0), coalesce(nullif(r ->> 'opening_balance', '')::numeric, 0));
          v_new := v_new + 1;
        else
          -- الرصيد الافتتاحي لا يُعدَّل بالاستيراد لعميل موجود
          update public.customers set name = btrim(r ->> 'name'), address = coalesce(nullif(btrim(r ->> 'address'), ''), address), tax_number = coalesce(nullif(btrim(r ->> 'tax_number'), ''), tax_number),
                 customer_type = coalesce(nullif(r ->> 'customer_type', ''), customer_type), price_list_id = coalesce(v_list, price_list_id), route_id = coalesce(v_route, route_id),
                 credit_limit = coalesce(nullif(r ->> 'credit_limit', '')::numeric, credit_limit), payment_terms_days = coalesce(nullif(r ->> 'payment_terms_days', '')::int, payment_terms_days)
           where id = v_id;
          v_upd := v_upd + 1;
        end if;
      exception when others then
        v_err := v_err || jsonb_build_object('row', i, 'name', r ->> 'name', 'error', sqlerrm);
      end;
    end loop;
    if p_dry or jsonb_array_length(v_err) > 0 then raise exception using errcode = 'P0IMP', message = 'ROLLBACK_IMPORT'; end if;
  exception when sqlstate 'P0IMP' then null;
  end;
  return jsonb_build_object('ok', jsonb_array_length(v_err) = 0, 'dry', p_dry, 'created', v_new, 'updated', v_upd, 'errors', v_err);
end $$;

-- ───────── صلاحيات التنفيذ ─────────
revoke execute on function public.internal_module_on(text), public.internal_set_setting(text, jsonb), public.trg_customer_terms_guard(), public.fn_guard_features() from public, anon, authenticated;
revoke execute on function public.fn_apply_activity(text), public.fn_import_products(jsonb, boolean, uuid), public.fn_import_customers(jsonb, boolean) from public, anon;
grant execute on function public.fn_apply_activity(text), public.fn_import_products(jsonb, boolean, uuid), public.fn_import_customers(jsonb, boolean) to authenticated;
