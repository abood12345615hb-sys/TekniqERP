create table if not exists public.product_barcodes (
  barcode text primary key,
  product_id uuid not null references public.products(id) on delete cascade,
  qty numeric(14,3) not null default 1 check (qty > 0),
  created_at timestamptz not null default now()
);
create index if not exists idx_product_barcodes_product on public.product_barcodes(product_id);
alter table public.product_barcodes enable row level security;
revoke all on public.product_barcodes from anon;
grant select, insert, update, delete on public.product_barcodes to authenticated;
create policy pb_sel on public.product_barcodes for select to authenticated
  using (exists (select 1 from public.profiles where id = auth.uid() and is_active));
create policy pb_write on public.product_barcodes for all to authenticated
  using (public.has_permission('products','update')) with check (public.has_permission('products','update'));
create or replace function public.fn_guard_features() returns trigger language plpgsql set search_path = public as $$
begin
  if ((tg_op <> 'DELETE' and new.key = 'features') or (tg_op <> 'INSERT' and old.key = 'features'))
     and auth.uid() is not null and coalesce(public.auth_role_code(), '') <> 'super_admin' then
    raise exception 'FORBIDDEN';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
create trigger guard_features before insert or update or delete on public.settings
  for each row execute function public.fn_guard_features();
