-- ============================================================================
-- patch 38: إصلاح الميزات التي تعتمد على عناصر غائبة + سد ثغرات الصلاحيات
--  • بيانات الشركة: 9 أعمدة تستخدمها شاشة الإعدادات والفاتورة
--  • ورقة الملاحظات، ألوان المخزون، تخصيص الإجراءات السريعة
--  • القراءة المرجعية لمستخدم نشط فقط (كانت لأي حساب مسجَّل)
--  • منع ترقية الأدوار، وربط المرفقات بصلاحية قسمها
-- إضافي بالكامل: لا يحذف بيانات
-- ============================================================================

-- ───────── بيانات الشركة ─────────
alter table public.company_profile
  add column if not exists name_en             text,
  add column if not exists mobile              text,
  add column if not exists commercial_register text,
  add column if not exists po_box              text,
  add column if not exists postal_code         text,
  add column if not exists social_handle       text,
  add column if not exists qr_store_url        text,
  add column if not exists qr_social_url       text,
  add column if not exists return_policy_text  text;

-- ───────── الإجراءات السريعة لكل مستخدم ─────────
alter table public.profiles add column if not exists dashboard_actions jsonb;

create or replace function public.fn_set_my_dashboard_actions(p_actions jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'FORBIDDEN'; end if;
  if jsonb_typeof(p_actions) <> 'array' or jsonb_array_length(p_actions) > 60 then raise exception 'INVALID_INPUT'; end if;
  update public.profiles set dashboard_actions = p_actions where id = auth.uid() and is_active;
  if not found then raise exception 'FORBIDDEN'; end if;
end $$;

-- ───────── ورقة الملاحظات ─────────
create table if not exists public.manager_notes (
  id         uuid primary key default gen_random_uuid(),
  title      text not null default 'ملاحظة',
  body       text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid default auth.uid()
);
create index if not exists idx_manager_notes_updated on public.manager_notes (updated_at desc);
alter table public.manager_notes enable row level security;
revoke all on public.manager_notes from anon;
grant select, insert, update, delete on public.manager_notes to authenticated;
create policy sel on public.manager_notes for select to authenticated using ((select public.has_permission('notes','view')));
create policy ins on public.manager_notes for insert to authenticated with check ((select public.has_permission('notes','create')));
create policy upd on public.manager_notes for update to authenticated
  using ((select public.has_permission('notes','update'))) with check ((select public.has_permission('notes','update')));
create policy del on public.manager_notes for delete to authenticated using ((select public.has_permission('notes','delete')));
create trigger set_updated_at before update on public.manager_notes for each row execute function public.trg_set_updated_at();
create trigger force_actor before insert or update on public.manager_notes for each row execute function public.trg_force_actor();
create trigger audit after insert or update or delete on public.manager_notes for each row execute function public.trg_audit('notes');

insert into public.permissions (module, action)
select 'notes', a from unnest(array['view','create','update','delete','print','export','approve','cancel']) a
on conflict (module, action) do nothing;
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id from public.roles r join public.permissions p on p.module = 'notes'
 where r.code in ('super_admin','head_office')
    or (r.code in ('accountant','branch_manager') and p.action in ('view','create','update','print'))
on conflict do nothing;

-- ───────── ألوان حالة المخزون ─────────
create table if not exists public.inventory_color_rules (
  id         uuid primary key default gen_random_uuid(),
  branch_id  uuid references public.branches(id) on delete cascade,   -- فارغ = القاعدة الافتراضية
  red_max    numeric(14,3) not null check (red_max >= 0),
  yellow_max numeric(14,3) not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  created_by uuid default auth.uid(),
  check (yellow_max >= red_max),
  unique nulls not distinct (branch_id)
);
alter table public.inventory_color_rules enable row level security;
revoke all on public.inventory_color_rules from anon, authenticated;
grant select on public.inventory_color_rules to authenticated;
create trigger set_updated_at before update on public.inventory_color_rules for each row execute function public.trg_set_updated_at();
create trigger audit after insert or update or delete on public.inventory_color_rules for each row execute function public.trg_audit('settings');

create or replace function public.fn_inventory_color_rule_set(p_branch uuid, p_red_max numeric, p_yellow_max numeric) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.has_permission('settings','update') then raise exception 'FORBIDDEN'; end if;
  if p_red_max is null or p_red_max < 0 or p_yellow_max is null or p_yellow_max < p_red_max then raise exception 'INVALID_INPUT'; end if;
  insert into public.inventory_color_rules (branch_id, red_max, yellow_max) values (p_branch, p_red_max, p_yellow_max)
  on conflict (branch_id) do update set red_max = excluded.red_max, yellow_max = excluded.yellow_max;
end $$;
create or replace function public.fn_inventory_color_rule_delete(p_branch uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.has_permission('settings','update') then raise exception 'FORBIDDEN'; end if;
  if p_branch is null then raise exception 'INVALID_INPUT'; end if;
  delete from public.inventory_color_rules where branch_id = p_branch;
end $$;

-- ───────── القراءة المرجعية لمستخدم نشط فقط ─────────
create or replace function public.is_active_user() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and is_active)
$$;
create policy sel on public.inventory_color_rules for select to authenticated using ((select public.is_active_user()));

do $$
declare r record;
begin
  for r in select tablename, policyname from pg_policies
            where schemaname = 'public' and cmd = 'SELECT' and qual = 'true' loop
    execute format('alter policy %I on public.%I using ((select public.is_active_user()))', r.policyname, r.tablename);
  end loop;
end $$;
alter policy sel on public.sod_policies using ((select public.is_active_user()));

-- ───────── منع ترقية الأدوار ─────────
create or replace function public.trg_profile_role_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_new text; v_old text;
begin
  if auth.uid() is null or public.is_super_admin() then return new; end if;
  select code into v_new from public.roles where id = new.role_id;
  if tg_op = 'UPDATE' then
    select code into v_old from public.roles where id = old.role_id;
    if v_old = 'super_admin' and to_jsonb(new) - 'updated_at' - 'dashboard_actions' is distinct from to_jsonb(old) - 'updated_at' - 'dashboard_actions' then
      raise exception 'SUPER_ADMIN_LOCKED';
    end if;
    if new.id = auth.uid() and (new.role_id is distinct from old.role_id or new.branch_id is distinct from old.branch_id) then
      raise exception 'CANNOT_EDIT_SELF';
    end if;
  end if;
  if v_new = 'super_admin' and v_new is distinct from v_old then raise exception 'SUPER_ADMIN_LOCKED'; end if;
  return new;
end $$;
drop trigger if exists role_guard on public.profiles;
create trigger role_guard before insert or update on public.profiles for each row execute function public.trg_profile_role_guard();

create or replace function public.trg_role_code_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return coalesce(new, old); end if;
  if tg_op = 'DELETE' then
    if old.code = 'super_admin' then raise exception 'SUPER_ADMIN_LOCKED'; end if;
    return old;
  end if;
  if tg_op = 'UPDATE' and new.code is distinct from old.code then raise exception 'ROLE_CODE_LOCKED'; end if;
  if not public.is_super_admin() and (new.code = 'super_admin' or (tg_op = 'INSERT' and new.all_branches)) then raise exception 'SUPER_ADMIN_LOCKED'; end if;
  return new;
end $$;
drop trigger if exists code_guard on public.roles;
create trigger code_guard before insert or update or delete on public.roles for each row execute function public.trg_role_code_guard();

-- ───────── المرفقات: حسب صلاحية القسم ─────────
create or replace function public.internal_attachment_ok(p_name text, p_action text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_active_user() and public.has_permission(
    case split_part(p_name, '/', 1)
      when 'income' then 'income' when 'other_incomes' then 'income' when 'other-incomes' then 'income'
      when 'settlements' then 'branch_accounts' when 'branch_settlements' then 'branch_accounts'
      else public.internal_entity_module(split_part(p_name, '/', 1)) end, p_action)
$$;
drop policy if exists attachments_all on storage.objects;
create policy attachments_read on storage.objects for select to authenticated
  using (bucket_id = 'attachments' and (owner_id = (select auth.uid())::text or public.internal_attachment_ok(name, 'view')));
create policy attachments_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'attachments' and public.internal_attachment_ok(name, 'view'));
create policy attachments_delete on storage.objects for delete to authenticated
  using (bucket_id = 'attachments' and ((owner_id = (select auth.uid())::text and (select public.is_active_user())) or public.internal_attachment_ok(name, 'delete')));

-- ───────── دوال كانت متاحة قبل تسجيل الدخول بلا حاجة ─────────
revoke execute on function public.fn_submit_complaint(jsonb), public.fn_decide_complaint(uuid, text, text), public.fn_guard_features() from public, anon;
grant execute on function public.fn_submit_complaint(jsonb), public.fn_decide_complaint(uuid, text, text) to authenticated;
revoke execute on function public.trg_profile_role_guard(), public.trg_role_code_guard() from public, anon, authenticated;
revoke execute on function public.fn_set_my_dashboard_actions(jsonb), public.fn_inventory_color_rule_set(uuid, numeric, numeric),
  public.fn_inventory_color_rule_delete(uuid), public.is_active_user(), public.internal_attachment_ok(text, text) from public, anon;
grant execute on function public.fn_set_my_dashboard_actions(jsonb), public.fn_inventory_color_rule_set(uuid, numeric, numeric),
  public.fn_inventory_color_rule_delete(uuid), public.is_active_user(), public.internal_attachment_ok(text, text) to authenticated;
