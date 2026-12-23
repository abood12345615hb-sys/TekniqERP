-- patch_48: النشاط يُختار عند الدخول: كل نشاط بأقسامه وضوابطه، ومدير النظام بحساب واحد في كل الأنشطة
set local lock_timeout = '10s';

-- فارغ = كل الأنشطة الظاهرة. مدير النظام في الكل دائماً
alter table public.profiles add column if not exists activity text check (activity in ('general','food','school'));

-- آخر نشاط دخله المستخدم: يُستعمل حين لا يصل النشاط مع الطلب (دوال الخادم والتحديث اللحظي)
create table if not exists public.user_last_activity (user_id uuid primary key references auth.users(id) on delete cascade, activity text not null, at timestamptz not null default now());
alter table public.user_last_activity enable row level security;
revoke all on public.user_last_activity from anon, authenticated; grant all on public.user_last_activity to service_role;

create or replace function public.internal_activity_template(p_code text) returns jsonb language sql immutable set search_path = public as $$
  select case p_code
    when 'general' then jsonb_build_object('off', public.internal_school_modules(), 'rules', '{"sales.block_below_cost":false,"sales.enforce_list_price":false,"inventory.block_expired":false}'::jsonb)
    when 'food' then jsonb_build_object('off', '["gifts","kiosk_permits","online_stock"]'::jsonb || public.internal_school_modules(), 'rules', '{"sales.block_below_cost":true,"sales.enforce_list_price":true,"inventory.block_expired":true}'::jsonb)
    when 'school' then jsonb_build_object('off', '["returns","exchanges","gifts","kiosk_permits","online_stock","commissions","sales_orders","pricing","price_lists","wholesale_sales","deliveries","routes","collections","pos","shifts","sales","requests","vat_returns","zakat"]'::jsonb, 'rules', '{"sales.block_below_cost":false,"sales.enforce_list_price":false,"inventory.block_expired":false}'::jsonb)
  end
$$;
create or replace function public.internal_activity_conf(p_code text) returns jsonb language sql stable security definer set search_path = public as $$
  select s.value -> p_code from public.settings s where s.key = 'activities' and s.branch_id is null limit 1
$$;

-- الأنشطة التي يحق لهذا المستخدم دخولها
create or replace function public.my_activities() returns text[] language sql stable security definer set search_path = public as $$
  with en as (select c from unnest(array['general','food','school']) c where coalesce((public.internal_activity_conf(c) ->> 'on')::boolean, false)),
       me as (select p.activity, r.code from public.profiles p join public.roles r on r.id = p.role_id where p.id = auth.uid() and p.is_active)
  select coalesce(array_agg(en.c order by array_position(array['general','food','school'], en.c)), '{}') from en
   where exists (select 1 from me where me.code = 'super_admin' or me.activity is null or me.activity = en.c)
      or (en.c = 'school' and not exists (select 1 from me) and exists (select 1 from public.portal_accounts a where a.user_id = auth.uid() and a.is_active))
$$;

-- نشاط هذا الطلب: المختار عند الدخول إن كان مسموحاً، ثم آخر نشاط، ثم الأساسي. none = لا نشاط متاح لحسابه
create or replace function public.current_activity() returns text language plpgsql stable security definer set search_path = public as $$
declare v_def text; v_ok text[]; v text;
begin
  select value ->> 'code' into v_def from public.settings where key = 'activity' and branch_id is null limit 1;
  v_def := coalesce(v_def, 'general');
  if auth.uid() is null then return v_def; end if;
  v_ok := public.my_activities();
  v := public.internal_request_header('x-activity');
  if v = any (v_ok) then return v; end if;
  select activity into v from public.user_last_activity where user_id = auth.uid();
  if v = any (v_ok) then return v; end if;
  if v_def = any (v_ok) then return v_def; end if;
  return coalesce(v_ok[1], 'none');
end $$;

create or replace function public.internal_module_on(p_module text) returns boolean language plpgsql stable security definer set search_path = public as $$
declare v_conf jsonb;
begin
  if p_module in ('settings','users','roles','dashboard','accounting','branches','audit') then return true; end if;
  v_conf := public.internal_activity_conf(public.current_activity());
  return v_conf is not null and not coalesce(v_conf -> 'off' ? p_module, false);
end $$;
-- شعب المعلم وطلابه: تتوقف مع إيقاف قسم الطلاب كبقية المدرسة
create or replace function public.my_section_ids() returns uuid[] language sql stable security definer set search_path = public as $$
  select case when public.internal_module_on('students') then (select coalesce(array_agg(distinct x.sid), '{}') from (
     select section_id sid from public.teacher_assignments where employee_id = public.my_employee_id()
     union select id from public.sections where homeroom_teacher_id = public.my_employee_id()) x) else '{}'::uuid[] end
$$;
-- ضوابط البيع تتبع نشاط الجلسة، وما سواها إعداد عام
create or replace function public.internal_setting_on(p_key text, p_default boolean default false) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(
    case when p_key in ('sales.block_below_cost','sales.enforce_list_price','inventory.block_expired') then (public.internal_activity_conf(public.current_activity()) -> 'rules' ->> p_key)::boolean end,
    (select (value ->> 'value')::boolean from public.settings where key = p_key and branch_id is null limit 1), p_default)
$$;

-- يُستدعى بعد الدخول وعند التبديل: يتحقق ويحفظ ويعيد أقسام النشاط
create or replace function public.fn_enter_activity(p_code text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_ok text[] := public.my_activities(); v text := coalesce(p_code, public.current_activity());
begin
  if auth.uid() is null then raise exception 'FORBIDDEN'; end if;
  if coalesce(array_length(v_ok, 1), 0) = 0 then raise exception 'ACTIVITY_DISABLED'; end if;
  if not (v = any (v_ok)) then
    raise exception 'ACTIVITY_NOT_ALLOWED: %', (select string_agg(case c when 'general' then 'نظام عام' when 'food' then 'مواد غذائية' else 'مدارس' end, '، ') from unnest(v_ok) c);
  end if;
  insert into public.user_last_activity (user_id, activity) values (auth.uid(), v) on conflict (user_id) do update set activity = excluded.activity, at = now();
  return jsonb_build_object('code', v, 'disabled_modules', public.internal_activity_conf(v) -> 'off', 'allowed', to_jsonb(v_ok));
end $$;

-- ما تحتاجه الغذائية من تصنيفات ووحدات. تصنيفات العطور تُخفى فقط إن كانت الغذائية وحدها
create or replace function public.internal_seed_food(p_only boolean) returns void language plpgsql security definer set search_path = public as $$
declare v_cat text; v_ord int := 0;
begin
  perform public.internal_set_setting('features', jsonb_build_object('cartons', true, 'multi_barcode', true, 'scale', true, 'offline', true,
    'scale_prefix', coalesce((select value ->> 'scale_prefix' from public.settings where key = 'features' and branch_id is null limit 1), '21')));
  foreach v_cat in array array['أرز وحبوب','زيوت وسمن','معلبات','ألبان وأجبان','مشروبات','حلويات وبسكويت','بهارات','خضار وفواكه','لحوم ومجمدات','مخبوزات','منظفات'] loop
    v_ord := v_ord + 1;
    insert into public.categories (name, sort_order) values (v_cat, v_ord) on conflict (name) do update set is_active = true;
  end loop;
  insert into public.units (name, abbreviation) values ('حبة','حبة'), ('كيلوجرام','كجم'), ('لتر','لتر') on conflict (name) do update set is_active = true;
  if p_only then
    update public.categories c set is_active = false where c.name in ('العطور','البخور','المرشات','البكسات') and not exists (select 1 from public.products p where p.category_id = c.id);
    update public.units u set is_active = false where u.name = 'مل' and not exists (select 1 from public.products p where p.unit_id = u.id);
  end if;
end $$;

-- يكتب إعداد نشاط واحد، ويبقي النشاط الأساسي نشاطاً مفعّلاً
create or replace function public.internal_write_activity(p_code text, p_conf jsonb) returns void language plpgsql security definer set search_path = public as $$
declare v_all jsonb; v_def text;
begin
  v_all := coalesce((select value from public.settings where key = 'activities' and branch_id is null limit 1), '{}') || jsonb_build_object(p_code, p_conf);
  if not exists (select 1 from jsonb_each(v_all) e where (e.value ->> 'on')::boolean) then raise exception 'ACTIVITY_LAST'; end if;
  perform public.internal_set_setting('activities', v_all);
  v_def := coalesce((select value ->> 'code' from public.settings where key = 'activity' and branch_id is null limit 1), 'general');
  if not coalesce((v_all -> v_def ->> 'on')::boolean, false) then
    select c into v_def from unnest(array['general','food','school']) with ordinality u(c, o) where (v_all -> c ->> 'on')::boolean order by o limit 1; end if;
  perform public.internal_set_setting('activity', jsonb_build_object('code', v_def, 'disabled_modules', v_all -> v_def -> 'off'));
end $$;

-- شاشة «الأنشطة»: إظهار نشاط أو إخفاؤه وتخصيص أقسامه. p_off = null يعيده إلى قالبه
create or replace function public.fn_save_activity(p_code text, p_on boolean, p_off jsonb default null, p_rules jsonb default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_t jsonb := public.internal_activity_template(p_code); v_was boolean;
begin
  if not public.is_super_admin() then raise exception 'FORBIDDEN'; end if;
  if v_t is null then raise exception 'UNKNOWN_ACTIVITY'; end if;
  if p_off is not null and jsonb_typeof(p_off) <> 'array' then raise exception 'INVALID_INPUT'; end if;
  v_was := coalesce((public.internal_activity_conf(p_code) ->> 'on')::boolean, false);
  perform public.internal_write_activity(p_code, jsonb_build_object('on', coalesce(p_on, true), 'off', coalesce(p_off, v_t -> 'off'), 'rules', (v_t -> 'rules') || coalesce(p_rules, '{}')));
  if p_code = 'food' and p_on and not v_was then perform public.internal_seed_food(false); end if;
  return public.internal_activity_conf(p_code);
end $$;

-- الإعداد الأول: نشاط واحد للجهة، أو all لإظهار الأنشطة كلها في شاشة الدخول
create or replace function public.fn_apply_activity(p_code text) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_code text := case when p_code = 'all' then 'general' else p_code end; v_t jsonb := public.internal_activity_template(v_code); c text; v_all jsonb := '{}';
begin
  if not public.is_super_admin() then raise exception 'FORBIDDEN'; end if;
  if v_t is null then raise exception 'UNKNOWN_ACTIVITY'; end if;
  foreach c in array array['general','food','school'] loop
    v_all := v_all || jsonb_build_object(c, case when c = v_code then v_t else coalesce(public.internal_activity_conf(c), public.internal_activity_template(c)) end || jsonb_build_object('on', p_code = 'all' or c = v_code));
  end loop;
  perform public.internal_set_setting('activities', v_all);
  perform public.internal_set_setting('activity', jsonb_build_object('code', v_code, 'disabled_modules', v_t -> 'off'));
  -- نشاط واحد للجهة: حسابات الأنشطة التي أُخفيت تنتقل إليه بدل أن تُقفل
  if p_code <> 'all' then update public.profiles set activity = v_code where activity <> v_code; end if;
  if p_code in ('food','all') then perform public.internal_seed_food(p_code = 'food'); end if;
  return jsonb_build_object('code', v_code, 'disabled_modules', v_t -> 'off', 'categories', (select count(*) from public.categories where is_active));
end $$;

create or replace function public.fn_public_branding() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('name', name, 'logo_url', logo_url) from public.company_profile order by created_at limit 1), '{}'::jsonb)
      || jsonb_build_object('activity', public.current_activity(), 'pos', public.internal_module_on('pos'), 'activities',
           (select coalesce(jsonb_agg(jsonb_build_object('code', c, 'pos', not (public.internal_activity_conf(c) -> 'off' ? 'pos')) order by o), '[]') from unnest(array['general','food','school']) with ordinality u(c, o) where (public.internal_activity_conf(c) ->> 'on')::boolean))
$$;

-- حساب بلا نشاط محدد: أدوار المدارس للمدارس، والجديد يأخذ النشاط الأساسي بدل أن يُفتح له كل شيء. مدير النظام في الكل
create or replace function public.trg_profile_activity() returns trigger language plpgsql security definer set search_path = public as $$
declare v_role text := (select code from public.roles where id = new.role_id); v_def text := coalesce((select value ->> 'code' from public.settings where key = 'activity' and branch_id is null limit 1), 'general');
begin
  if v_role = 'super_admin' then new.activity := null;
  elsif new.activity is null and v_role in ('principal','academic_deputy','student_affairs','counselor','teacher','fees_accountant','transport_supervisor','storekeeper') then
    new.activity := case when (public.internal_activity_conf('school') ->> 'on')::boolean then 'school' else v_def end;
  elsif new.activity is null and tg_op = 'INSERT' then new.activity := v_def;
  end if;
  -- غير مدير النظام: لا يغيّر نشاط نفسه، ولا يعطي غيره نشاطاً ليس له
  if tg_op = 'UPDATE' and v_role <> 'super_admin' and auth.uid() is not null and new.activity is distinct from old.activity and not public.is_super_admin() then
    if new.id = auth.uid() then raise exception 'CANNOT_EDIT_SELF'; end if;
    if not coalesce(new.activity = any (public.my_activities()), exists (select 1 from public.profiles where id = auth.uid() and activity is null)) then raise exception 'FORBIDDEN'; end if;
  end if;
  return new;
end $$;
create or replace trigger profile_activity before insert or update of role_id, activity on public.profiles for each row execute function public.trg_profile_activity();

-- إعداد الأنشطة لمدير النظام وحده، كالميزات والنشاط الأساسي
create or replace function public.fn_guard_features() returns trigger language plpgsql set search_path = public as $$
begin
  if ((tg_op <> 'DELETE' and new.key in ('features','activity','activities')) or (tg_op <> 'INSERT' and old.key in ('features','activity','activities')))
     and auth.uid() is not null and coalesce(public.auth_role_code(), '') <> 'super_admin' then
    raise exception 'FORBIDDEN';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;

revoke all on function public.internal_activity_template(text), public.internal_activity_conf(text), public.internal_seed_food(boolean), public.internal_write_activity(text,jsonb), public.trg_profile_activity() from public, anon, authenticated;
revoke all on function public.my_activities(), public.current_activity(), public.fn_enter_activity(text), public.fn_save_activity(text,boolean,jsonb,jsonb), public.fn_apply_activity(text) from public, anon;
grant execute on function public.my_activities(), public.current_activity(), public.fn_enter_activity(text), public.fn_save_activity(text,boolean,jsonb,jsonb), public.fn_apply_activity(text) to authenticated, service_role;

-- الأنشطة الثلاثة ظاهرة، والنشاط الحالي يحتفظ بتخصيصه وضوابطه
do $s$
declare c text; v_all jsonb := '{}'; v_cur jsonb := (select value from public.settings where key = 'activity' and branch_id is null limit 1); v_t jsonb;
begin
  foreach c in array array['general','food','school'] loop
    v_t := public.internal_activity_template(c) || '{"on": true}';
    if v_cur ->> 'code' = c then
      v_t := v_t || jsonb_build_object('off', coalesce(v_cur -> 'disabled_modules', v_t -> 'off'), 'rules', (select jsonb_object_agg(k, coalesce((select (value ->> 'value')::boolean from public.settings where key = k and branch_id is null limit 1), false))
        from unnest(array['sales.block_below_cost','sales.enforce_list_price','inventory.block_expired']) k)); end if;
    v_all := v_all || jsonb_build_object(c, v_t);
  end loop;
  perform public.internal_set_setting('activities', v_all);
  -- المستخدمون الحاليون يبقون في نشاطهم الحالي، ولمدير النظام كل الأنشطة
  update public.profiles p set activity = coalesce(v_cur ->> 'code', 'general') from public.roles r where r.id = p.role_id and r.code <> 'super_admin' and p.activity is null;
end $s$;
