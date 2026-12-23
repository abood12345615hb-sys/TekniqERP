-- patch_45: الرسوم: ضريبة اختيارية، إيراد مؤجل حتى الاستحقاق، إصدار جماعي، توزيع الرصيد، عكس الإيصال
set local lock_timeout = '10s';
alter table public.fee_types add column if not exists tax_rate_id uuid references public.tax_rates(id);   -- فارغ = معفى
alter table public.student_fee_charges
  add column if not exists tax_rate numeric not null default 0, add column if not exists recognized_at date;
create index if not exists fee_charges_unrecognized on public.student_fee_charges (due_date) where recognized_at is null and status <> 'cancelled';
create index if not exists fee_charges_enrollment on public.student_fee_charges (enrollment_id);
create index if not exists fee_payments_charge on public.fee_payments (charge_id);
create index if not exists fee_payments_voucher on public.fee_payments (voucher_id);

create table if not exists public.fee_receipt_reversals (
  voucher_id uuid primary key references public.vouchers(id), reversal_voucher_id uuid not null references public.vouchers(id),
  reason text not null, created_at timestamptz not null default now(), created_by uuid default auth.uid());
alter table public.fee_receipt_reversals enable row level security;
create policy sel on public.fee_receipt_reversals for select to authenticated using ((select public.has_permission('fees','view')));
revoke all on public.fee_receipt_reversals from anon, authenticated; grant select on public.fee_receipt_reversals to authenticated; grant all on public.fee_receipt_reversals to service_role;

-- خصم بمبلغ ثابت يجب أن يحدد نوع الرسوم، وإلا تكرر على كل نوع
create or replace function public.trg_discount_guard() returns trigger language plpgsql set search_path = public as $$
begin
  if new.fixed_amount > 0 and new.applies_to_fee_kind is null then raise exception 'DISCOUNT_KIND_REQUIRED'; end if;
  if coalesce(new.pct,0) = 0 and coalesce(new.fixed_amount,0) = 0 then raise exception 'INVALID_AMOUNT'; end if;
  if new.status = 'approved' and (tg_op = 'INSERT' or old.status is distinct from 'approved') and auth.uid() is not null
     and not public.has_permission('fees','approve') then raise exception 'FORBIDDEN_APPROVE'; end if;
  if tg_op = 'UPDATE' and old.status = 'approved' and auth.uid() is not null and not public.has_permission('fees','approve') then raise exception 'FORBIDDEN_APPROVE'; end if;
  if new.status = 'approved' and (tg_op = 'INSERT' or old.status is distinct from 'approved') then new.approved_by := coalesce(auth.uid(), new.approved_by); new.approved_at := now(); end if;
  return new;
end $$;
revoke execute on function public.trg_discount_guard() from public, anon, authenticated;

-- أسطر الإيراد لقسط: المبالغ شاملة الضريبة إن كانت الرسوم خاضعة لها
create or replace function public.internal_fee_revenue_lines(c public.student_fee_charges, p_student text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_tax numeric := round(c.net_amount * c.tax_rate / (100 + c.tax_rate), 3); v_gross numeric := round(c.gross_amount * 100 / (100 + c.tax_rate), 3); v_rev uuid;
begin
  select coalesce(ft.revenue_account_id, public.internal_acc('school_fee_revenue')) into v_rev from public.fee_types ft where ft.id = c.fee_type_id;
  return jsonb_build_array(
    public.internal_line(public.internal_acc('school_fee_discount'), v_gross - (c.net_amount - v_tax), 0, c.branch_id, 'خصم رسوم — ' || p_student),
    public.internal_line(v_rev, 0, v_gross, c.branch_id, 'إيراد رسوم — ' || p_student) || jsonb_strip_nulls(jsonb_build_object('cost_center_id', c.cost_center_id)))
    || case when v_tax > 0 then jsonb_build_array(public.internal_line(public.internal_acc('vat_output'), 0, v_tax, c.branch_id, 'ضريبة رسوم — ' || p_student)) else '[]'::jsonb end;
end $$;

create or replace function public.post_fee_charge(p_charge uuid) returns uuid language plpgsql security definer set search_path = public as $$
declare c public.student_fee_charges%rowtype; v_cust uuid; v_lines jsonb; v_je uuid; v_stu text; v_defer boolean;
begin
  select * into c from public.student_fee_charges where id = p_charge;
  if not found or c.status = 'cancelled' then return null; end if;
  select customer_id into v_cust from public.guardians where id = c.guardian_id;
  select full_name into v_stu from public.students where id = c.student_id;
  -- قسط لم يحن موعده يُسجَّل إيراداً مقبوضاً مقدماً، ويتحول إلى إيراد يوم استحقاقه
  v_defer := c.due_date > current_date and public.internal_setting_on('fees.defer_revenue', true);
  v_lines := jsonb_build_array(public.internal_line(public.internal_acc('receivables'), c.net_amount, 0, c.branch_id, 'استحقاق رسوم — ' || v_stu, 'customer', v_cust))
    || case when v_defer then jsonb_build_array(public.internal_line(public.internal_acc('deferred_revenue'), 0, c.net_amount, c.branch_id, 'رسوم مؤجلة — ' || v_stu))
            else public.internal_fee_revenue_lines(c, v_stu) end;
  v_je := public.internal_post_je('student_fee_charges', p_charge::text, 'charge', current_date, c.branch_id,
            'استحقاق رسوم ' || coalesce(c.description, '') || ' — ' || v_stu || ' (' || c.installment_no || '/' || c.installments_total || ')', v_lines);
  update public.student_fee_charges set journal_entry_id = v_je, recognized_at = case when v_defer then null else current_date end where id = p_charge;
  return v_je;
end $$;

-- تحويل الأقساط التي حان موعدها إلى إيراد
create or replace function public.recognize_fee_revenue(p_upto date default current_date) returns int language plpgsql security definer set search_path = public as $$
declare c public.student_fee_charges%rowtype; v_stu text; v_date date; v_n int := 0; v_branches uuid[] := public.my_branch_ids();
begin
  if auth.uid() is not null and not (public.has_permission('fees','create') or public.has_permission('accounting','create')) then raise exception 'FORBIDDEN'; end if;
  if p_upto > current_date then raise exception 'INVALID_DATES'; end if;
  for c in select * from public.student_fee_charges where recognized_at is null and status <> 'cancelled' and due_date <= p_upto
              and (auth.uid() is null or branch_id = any (v_branches)) order by due_date for update skip locked loop
    select full_name into v_stu from public.students where id = c.student_id;
    v_date := c.due_date;
    begin perform public.internal_assert_open(v_date); exception when others then v_date := current_date; end;
    perform public.internal_post_je('student_fee_charges', c.id::text, 'recognize', v_date, c.branch_id, 'إيراد قسط مستحق — ' || v_stu || ' (' || c.installment_no || '/' || c.installments_total || ')',
      jsonb_build_array(public.internal_line(public.internal_acc('deferred_revenue'), c.net_amount, 0, c.branch_id, 'رسوم مؤجلة — ' || v_stu)) || public.internal_fee_revenue_lines(c, v_stu));
    update public.student_fee_charges set recognized_at = v_date where id = c.id;
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;

create or replace function public.internal_create_charges(p_enrollment uuid, p_fee_type uuid, p_amount numeric, p_n int, p_first date, p_interval int, p_discount numeric, p_desc text default null) returns int
language plpgsql security definer set search_path = public as $$
declare e public.student_enrollments%rowtype; s public.students%rowtype; v_cc uuid; v_branch uuid; v_tax numeric;
        i int; v_g numeric; v_d numeric; v_gsum numeric := 0; v_dsum numeric := 0; v_id uuid; v_n int := 0;
begin
  select * into e from public.student_enrollments where id = p_enrollment;
  select * into s from public.students where id = e.student_id;
  v_branch := coalesce((select branch_id from public.sections where id = e.section_id), s.branch_id);
  if auth.uid() is not null and not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  select st.cost_center_id into v_cc from public.grades gr join public.stages st on st.id = gr.stage_id where gr.id = e.grade_id;
  select coalesce(t.rate, 0) into v_tax from public.fee_types ft left join public.tax_rates t on t.id = ft.tax_rate_id where ft.id = p_fee_type;
  for i in 1..p_n loop
    if i < p_n then v_g := round(p_amount / p_n, 3); v_d := round(p_discount / p_n, 3);
    else v_g := p_amount - v_gsum; v_d := p_discount - v_dsum; end if;
    v_gsum := v_gsum + v_g; v_dsum := v_dsum + v_d;
    continue when v_g = 0;
    insert into public.student_fee_charges (academic_year_id, enrollment_id, student_id, guardian_id, fee_type_id, branch_id, cost_center_id,
        installment_no, installments_total, due_date, gross_amount, discount_amount, description, tax_rate, status)
    values (e.academic_year_id, e.id, s.id, s.guardian_id, p_fee_type, v_branch, v_cc, i, p_n,
        (p_first + make_interval(months => (i - 1) * p_interval))::date, v_g, least(v_d, v_g),
        coalesce(p_desc, (select name from public.fee_types where id = p_fee_type)), v_tax, case when least(v_d, v_g) >= v_g then 'paid' else 'open' end)
    returning id into v_id;
    perform public.post_fee_charge(v_id);
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;

-- رسم منفرد لطالب خارج الخطة (بدل فاقد، رحلة...)
create or replace function public.add_fee_charge(p_enrollment uuid, p_fee_type uuid, p_amount numeric, p_due date, p_desc text default null) returns int
language plpgsql security definer set search_path = public as $$
begin
  if not public.has_permission('fees','create') then raise exception 'FORBIDDEN'; end if;
  if coalesce(p_amount,0) <= 0 then raise exception 'INVALID_AMOUNT'; end if;
  if not exists (select 1 from public.student_enrollments where id = p_enrollment) then raise exception 'ENROLLMENT_NOT_FOUND'; end if;
  return public.internal_create_charges(p_enrollment, p_fee_type, round(p_amount,3), 1, coalesce(p_due, current_date), 1, 0, nullif(btrim(p_desc),''));
end $$;

-- إصدار جماعي لصف أو شعبة: من صدرت رسومه يُتخطى، فالتكرار آمن. p_dry = معاينة
create or replace function public.generate_charges_bulk(p_year uuid, p_grade uuid, p_section uuid default null, p_track text default 'general', p_dry boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_plan uuid; r record; it record; v_issued int := 0; v_skip int := 0; v_total numeric := 0; v_disc numeric := 0; v_d numeric; v_branches uuid[] := public.my_branch_ids();
begin
  if not public.has_permission('fees','create') then raise exception 'FORBIDDEN'; end if;
  select id into v_plan from public.fee_plans where academic_year_id = p_year and grade_id = p_grade and track = p_track and is_active;
  if v_plan is null or not exists (select 1 from public.fee_plan_items where plan_id = v_plan) then raise exception 'FEE_PLAN_NOT_FOUND'; end if;
  for r in select e.id, e.student_id from public.student_enrollments e join public.students s on s.id = e.student_id left join public.sections sc on sc.id = e.section_id
            where e.academic_year_id = p_year and e.grade_id = p_grade and e.status = 'enrolled' and (p_section is null or e.section_id = p_section)
              and coalesce(sc.branch_id, s.branch_id) = any (v_branches) order by s.student_no loop
    if exists (select 1 from public.student_fee_charges c join public.fee_plan_items i on i.fee_type_id = c.fee_type_id and i.plan_id = v_plan where c.enrollment_id = r.id and c.status <> 'cancelled') then
      v_skip := v_skip + 1; continue; end if;
    for it in select i.amount, ft.kind from public.fee_plan_items i join public.fee_types ft on ft.id = i.fee_type_id where i.plan_id = v_plan loop
      v_d := public.internal_discount_for(r.student_id, p_year, it.kind, it.amount); v_total := v_total + it.amount; v_disc := v_disc + v_d;
    end loop;
    if not p_dry then perform public.generate_student_charges(r.id, p_track); end if;
    v_issued := v_issued + 1;
  end loop;
  return jsonb_build_object('issued', v_issued, 'skipped', v_skip, 'gross', v_total, 'discount', v_disc, 'net', v_total - v_disc, 'dry', p_dry);
end $$;

create or replace function public.cancel_fee_charge(p_charge uuid, p_reason text default null) returns void
language plpgsql security definer set search_path = public as $$
declare c public.student_fee_charges%rowtype; r record;
begin
  if auth.uid() is not null and not public.has_permission('fees','cancel') then raise exception 'FORBIDDEN'; end if;
  select * into c from public.student_fee_charges where id = p_charge for update;
  if not found then raise exception 'CHARGE_NOT_FOUND'; end if;
  if auth.uid() is not null and not public.can_access_branch(c.branch_id) then raise exception 'FORBIDDEN_BRANCH'; end if;
  if c.status = 'cancelled' then raise exception 'INVALID_STATUS: %', c.status; end if;
  if c.paid_amount > 0 then raise exception 'CHARGE_HAS_PAYMENTS'; end if;
  for r in select id from public.journal_entries where source_type = 'student_fee_charges' and source_id = p_charge::text and reversal_of is null and status = 'posted' order by created_at desc loop
    perform public.internal_reverse_je(r.id, current_date, coalesce(nullif(btrim(p_reason),''), 'إلغاء استحقاق رسوم'));
  end loop;
  update public.student_fee_charges set status = 'cancelled' where id = p_charge;
end $$;

create or replace function public.internal_allocate_voucher(p_voucher uuid, p_guardian uuid, p_amount numeric, p_date date, p_charge_ids uuid[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_left numeric := p_amount; c record; v_a numeric; v_rows jsonb := '[]'::jsonb;
begin
  for c in select ch.*, s.full_name from public.student_fee_charges ch join public.students s on s.id = ch.student_id
            where ch.guardian_id = p_guardian and ch.status in ('open','partial') and (p_charge_ids is null or ch.id = any (p_charge_ids))
            order by ch.due_date, s.student_no, ch.installment_no for update of ch loop
    exit when v_left <= 0;
    v_a := least(v_left, c.net_amount - c.paid_amount);
    continue when v_a <= 0;
    insert into public.fee_payments (charge_id, voucher_id, amount, paid_at, created_by) values (c.id, p_voucher, v_a, p_date, auth.uid());
    update public.student_fee_charges set paid_amount = paid_amount + v_a, status = case when paid_amount + v_a >= net_amount then 'paid' else 'partial' end where id = c.id;
    v_left := v_left - v_a;
    v_rows := v_rows || jsonb_build_object('student', c.full_name, 'fee', c.description, 'no', c.installment_no, 'of', c.installments_total, 'due', c.due_date, 'amount', v_a, 'remaining', c.net_amount - c.paid_amount - v_a);
  end loop;
  return jsonb_build_object('allocated', p_amount - v_left, 'unallocated', v_left, 'allocations', v_rows);
end $$;

create or replace function public.record_fee_payment(p_guardian uuid, p_amount numeric, p_payment_method uuid, p_branch uuid,
                                          p_date date default current_date, p_ref text default null, p_charge_ids uuid[] default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare g public.guardians%rowtype; v jsonb;
begin
  if auth.uid() is not null and not public.has_permission('fees','create') then raise exception 'FORBIDDEN'; end if;
  if coalesce(p_amount,0) <= 0 then raise exception 'INVALID_AMOUNT'; end if;
  select * into g from public.guardians where id = p_guardian for update;
  if not found then raise exception 'GUARDIAN_NOT_FOUND'; end if;
  v := public.fn_create_voucher(jsonb_build_object('voucher_type','receipt','party_type','customer','customer_id', g.customer_id,
        'branch_id', p_branch, 'payment_method_id', p_payment_method, 'amount', p_amount, 'voucher_date', p_date,
        'ref_no', p_ref, 'description', 'تحصيل رسوم دراسية'));
  if not (v ? 'id') then return v; end if;   -- مؤجلة للاعتماد: بعد اعتمادها يوزَّع الرصيد من شاشة التحصيل
  return v || public.internal_allocate_voucher((v ->> 'id')::uuid, p_guardian, p_amount, p_date, p_charge_ids);
end $$;

-- مبالغ قبضناها ولم توزَّع على أقساط
create or replace function public.guardian_credit(p_guardian uuid) returns numeric language sql stable security definer set search_path = public as $$
  select case when public.has_permission('fees','view') or p_guardian = public.my_guardian_id() then coalesce((
    select sum(v.amount - coalesce((select sum(fp.amount) from public.fee_payments fp where fp.voucher_id = v.id), 0))
      from public.vouchers v join public.guardians g on g.customer_id = v.customer_id
     where g.id = p_guardian and v.voucher_type = 'receipt' and v.status = 'posted' and v.sales_invoice_id is null
       and not exists (select 1 from public.fee_receipt_reversals r where r.voucher_id = v.id)), 0) end
$$;
create or replace function public.allocate_guardian_credit(p_guardian uuid) returns jsonb language plpgsql security definer set search_path = public as $$
declare r record; v numeric := 0; x jsonb;
begin
  if not public.has_permission('fees','create') then raise exception 'FORBIDDEN'; end if;
  perform 1 from public.guardians where id = p_guardian for update;
  for r in select vo.id, vo.voucher_date, vo.amount - coalesce((select sum(fp.amount) from public.fee_payments fp where fp.voucher_id = vo.id), 0) as left_
             from public.vouchers vo join public.guardians g on g.customer_id = vo.customer_id
            where g.id = p_guardian and vo.voucher_type = 'receipt' and vo.status = 'posted' and vo.sales_invoice_id is null
              and not exists (select 1 from public.fee_receipt_reversals rr where rr.voucher_id = vo.id) order by vo.voucher_date, vo.created_at loop
    continue when r.left_ <= 0;
    x := public.internal_allocate_voucher(r.id, p_guardian, r.left_, r.voucher_date, null);
    v := v + (x ->> 'allocated')::numeric;
  end loop;
  return jsonb_build_object('allocated', v, 'unallocated', public.guardian_credit(p_guardian));
end $$;

-- إيصال خاطئ: سند صرف معاكس، وتعود الأقساط غير مسددة
create or replace function public.reverse_fee_receipt(p_voucher uuid, p_reason text) returns jsonb language plpgsql security definer set search_path = public as $$
declare v public.vouchers%rowtype; r record; x jsonb;
begin
  if not public.has_permission('fees','cancel') then raise exception 'FORBIDDEN'; end if;
  if nullif(btrim(p_reason),'') is null then raise exception 'REASON_REQUIRED'; end if;
  select * into v from public.vouchers where id = p_voucher for update;
  if not found or v.voucher_type <> 'receipt' or v.party_type <> 'customer' or v.sales_invoice_id is not null then raise exception 'NOT_FOUND'; end if;
  if v.status <> 'posted' or exists (select 1 from public.fee_receipt_reversals where voucher_id = p_voucher) then raise exception 'ALREADY_REVERSED'; end if;
  x := public.fn_create_voucher(jsonb_build_object('voucher_type','payment','party_type','customer','customer_id', v.customer_id, 'branch_id', v.branch_id,
        'payment_method_id', v.payment_method_id, 'amount', v.amount, 'voucher_date', current_date, 'ref_no', v.voucher_no, 'description', 'عكس إيصال ' || v.voucher_no || ' — ' || btrim(p_reason)));
  if not (x ? 'id') then raise exception 'NEEDS_APPROVAL'; end if;
  for r in select id, charge_id, amount from public.fee_payments where voucher_id = p_voucher loop
    update public.student_fee_charges set paid_amount = paid_amount - r.amount, status = case when paid_amount - r.amount <= 0 then 'open' else 'partial' end where id = r.charge_id;
  end loop;
  delete from public.fee_payments where voucher_id = p_voucher;
  insert into public.fee_receipt_reversals (voucher_id, reversal_voucher_id, reason) values (p_voucher, (x ->> 'id')::uuid, btrim(p_reason));
  return x;
end $$;

create or replace view public.v_fee_receipts with (security_invoker = true) as
select v.id, v.voucher_no, v.voucher_date, v.branch_id, v.amount, v.ref_no, g.id guardian_id, cu.name guardian_name, pm.name method_name, v.created_at,
       coalesce((select sum(fp.amount) from public.fee_payments fp where fp.voucher_id = v.id), 0) allocated,
       exists (select 1 from public.fee_receipt_reversals r where r.voucher_id = v.id) reversed
  from public.vouchers v join public.guardians g on g.customer_id = v.customer_id join public.customers cu on cu.id = v.customer_id left join public.payment_methods pm on pm.id = v.payment_method_id
 where v.voucher_type = 'receipt' and v.status = 'posted' and v.sales_invoice_id is null;
grant select on public.v_fee_receipts to authenticated, service_role;

revoke all on function public.internal_fee_revenue_lines(public.student_fee_charges,text), public.internal_allocate_voucher(uuid,uuid,numeric,date,uuid[]) from public, anon, authenticated;
revoke all on function public.recognize_fee_revenue(date), public.add_fee_charge(uuid,uuid,numeric,date,text), public.generate_charges_bulk(uuid,uuid,uuid,text,boolean),
  public.guardian_credit(uuid), public.allocate_guardian_credit(uuid), public.reverse_fee_receipt(uuid,text) from public, anon;
grant execute on function public.recognize_fee_revenue(date), public.add_fee_charge(uuid,uuid,numeric,date,text), public.generate_charges_bulk(uuid,uuid,uuid,text,boolean),
  public.guardian_credit(uuid), public.allocate_guardian_credit(uuid), public.reverse_fee_receipt(uuid,text) to authenticated, service_role;
