-- patch_44: نشاط الجهة: عام أو مواد غذائية أو مدارس، من نفس النظام. ومن يرى ماذا بعد دخول أولياء الأمور
set local lock_timeout = '10s';

-- عضو = موظف نشط أو صاحب حساب بوابة نشط
create or replace function public.is_member() returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and is_active)
      or exists (select 1 from public.portal_accounts where user_id = auth.uid() and is_active)
$$;
-- طلاب فروع المستخدم فقط، حتى في الجداول التي لا تحمل عمود الفرع
create or replace function public.student_branch_ok(p_student uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.students s where s.id = p_student and s.branch_id = any (public.my_branch_ids()))
$$;
revoke all on function public.is_member(), public.student_branch_ok(uuid) from public, anon;
grant execute on function public.is_member(), public.student_branch_ok(uuid) to authenticated, service_role;

-- كان أي حساب مسجَّل يقرأ الجداول المرجعية (الحسابات، الفروع، الإعدادات...). الآن الموظف النشط فقط
do $m$
declare r record; q text; w text;
begin
  for r in select * from pg_policies where schemaname = 'public' and cmd = 'SELECT' and qual = 'true' loop
    execute format('alter policy %I on public.%I using ((select public.%s()))', r.policyname, r.tablename, case when r.tablename = 'company_profile' then 'is_member' else 'is_active_user' end);
  end loop;
  execute 'alter policy sel on public.sod_policies using ((select public.is_active_user()))';
  for r in select * from pg_policies where schemaname = 'public' and qual ~ '\(auth\.uid\(\) IS NOT NULL\)' loop
    execute format('alter policy %I on public.%I using (%s)', r.policyname, r.tablename, replace(r.qual, '(auth.uid() IS NOT NULL)', '(select public.is_member())'));
  end loop;
  for r in select * from pg_policies where schemaname = 'public' and policyname in ('sel','ins','upd','del') and tablename in
      ('student_documents','student_enrollments','student_attendance','exit_permits','marks','term_results','certificates','student_discounts','student_transport',
       'behavior_incidents','guardian_pledges','achievements','clinic_health_records','clinic_visits') loop
    q := regexp_replace(r.qual, '\( SELECT has_permission\([^)]*\) AS has_permission\)', '(\& and public.student_branch_ok(' || r.tablename || '.student_id))');
    w := regexp_replace(r.with_check, '\( SELECT has_permission\([^)]*\) AS has_permission\)', '(\& and public.student_branch_ok(' || r.tablename || '.student_id))');
    if coalesce(q, '') || coalesce(w, '') !~ 'student_branch_ok' then raise exception 'POLICY %.%', r.tablename, r.policyname; end if;
    execute format('alter policy %I on public.%I %s %s', r.policyname, r.tablename, 'using (' || q || ')', coalesce('with check (' || w || ')', ''));
  end loop;
end $m$;
alter policy sel on public.fee_payments using (exists (select 1 from public.student_fee_charges c where c.id = fee_payments.charge_id));

-- ───────── الأنشطة ─────────
-- الأساس لا يُطفأ؛ وما عداه يختاره مدير النظام
create or replace function public.internal_module_on(p_module text) returns boolean language sql stable security definer set search_path = public as $$
  select p_module in ('settings','users','roles','dashboard','accounting','branches','audit')
      or not coalesce((select s.value -> 'disabled_modules' ? p_module from public.settings s where s.key = 'activity' and s.branch_id is null limit 1), false)
$$;
-- إيقاف المدارس يوقف البوابة معها
create or replace function public.my_guardian_id() returns uuid language sql stable security definer set search_path = public as $$
  select guardian_id from public.portal_accounts where user_id = auth.uid() and kind = 'guardian' and is_active and public.internal_module_on('students') $$;
create or replace function public.my_student_id() returns uuid language sql stable security definer set search_path = public as $$
  select student_id from public.portal_accounts where user_id = auth.uid() and kind = 'student' and is_active and public.internal_module_on('students') $$;
create or replace function public.internal_school_modules() returns jsonb language sql immutable set search_path = public as $$
  select '["academic","students","guardians","admissions","attendance_students","marks","certificates","timetable","assignments","teachers","fees","transport","behavior","clinic","library","activities","messaging"]'::jsonb
$$;
revoke all on function public.internal_school_modules() from public, anon, authenticated;

-- p_code: general | food | school. لا يحذف بيانات: القسم الموقوف تبقى سجلاته ويعود بها عند تفعيله
create or replace function public.fn_apply_activity(p_code text) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_cat text; v_ord int := 0; v_cats text[]; v_off jsonb;
begin
  if not public.is_super_admin() then raise exception 'FORBIDDEN'; end if;
  if p_code not in ('general','food','school') then raise exception 'UNKNOWN_ACTIVITY'; end if;
  v_off := case p_code
    when 'general' then public.internal_school_modules()
    when 'food' then '["gifts","kiosk_permits","online_stock"]'::jsonb || public.internal_school_modules()
    else '["returns","exchanges","gifts","kiosk_permits","online_stock","commissions","sales_orders","pricing","price_lists","wholesale_sales","deliveries","routes","collections","pos","shifts","sales","requests","vat_returns","zakat"]'::jsonb end;
  perform public.internal_set_setting('activity', jsonb_build_object('code', p_code, 'disabled_modules', v_off));
  perform public.internal_set_setting('sales.block_below_cost', jsonb_build_object('value', p_code = 'food'));
  perform public.internal_set_setting('sales.enforce_list_price', jsonb_build_object('value', p_code = 'food'));
  perform public.internal_set_setting('inventory.block_expired', jsonb_build_object('value', p_code = 'food'));
  if p_code = 'food' then
    perform public.internal_set_setting('features', jsonb_build_object('cartons', true, 'multi_barcode', true, 'scale', true, 'offline', true,
      'scale_prefix', coalesce((select value ->> 'scale_prefix' from public.settings where key = 'features' and branch_id is null limit 1), '21')));
    v_cats := array['أرز وحبوب','زيوت وسمن','معلبات','ألبان وأجبان','مشروبات','حلويات وبسكويت','بهارات','خضار وفواكه','لحوم ومجمدات','مخبوزات','منظفات'];
    foreach v_cat in array v_cats loop
      v_ord := v_ord + 1;
      insert into public.categories (name, sort_order) values (v_cat, v_ord) on conflict (name) do update set is_active = true;
    end loop;
    update public.categories c set is_active = false
     where c.name in ('العطور','البخور','المرشات','البكسات') and not exists (select 1 from public.products p where p.category_id = c.id);
    insert into public.units (name, abbreviation) values ('حبة','حبة'), ('كيلوجرام','كجم'), ('لتر','لتر') on conflict (name) do update set is_active = true;
    update public.units u set is_active = false where u.name = 'مل' and not exists (select 1 from public.products p where p.unit_id = u.id);
  end if;
  return jsonb_build_object('code', p_code, 'disabled_modules', v_off, 'categories', (select count(*) from public.categories where is_active));
end $$;
revoke all on function public.fn_apply_activity(text) from public, anon; grant execute on function public.fn_apply_activity(text) to authenticated;

-- شاشة الدخول تعرض أدوار النشاط قبل أن يدخل أحد
create or replace function public.fn_public_branding() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('name', name, 'logo_url', logo_url) from public.company_profile order by created_at limit 1), '{}'::jsonb)
      || jsonb_build_object('activity', coalesce((select value ->> 'code' from public.settings where key = 'activity' and branch_id is null limit 1), 'general'), 'pos', public.internal_module_on('pos'))
$$;

-- الجهات الحالية تبقى على نشاطها، وأقسام المدارس موقوفة عندها حتى يختارها المدير
do $s$
begin
  if exists (select 1 from public.settings where key = 'activity' and branch_id is null) then
    update public.settings set value = value || jsonb_build_object('code', coalesce(value ->> 'code', 'general'), 'disabled_modules',
      (select jsonb_agg(distinct x) from jsonb_array_elements(coalesce(value -> 'disabled_modules', '[]') || public.internal_school_modules()) x)) where key = 'activity' and branch_id is null;
  else
    insert into public.settings (key, value) values ('activity', jsonb_build_object('code', 'general', 'disabled_modules', public.internal_school_modules()));
  end if;
  insert into public.settings (key, value) select 'fees.defer_revenue', '{"value": true}'::jsonb where not exists (select 1 from public.settings where key = 'fees.defer_revenue' and branch_id is null);
end $s$;
