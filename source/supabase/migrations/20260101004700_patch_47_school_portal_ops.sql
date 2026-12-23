-- patch_47: رصد الدرجات دفعة واحدة، واعتمادها، واشتراك النقل وإيقافه، وملف الابن في البوابة
create or replace function public.save_marks(p_section uuid, p_term uuid, p_subject uuid, p_rows jsonb, p_submit boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare sc public.sections%rowtype; r jsonb; v_n int := 0; v_del int := 0; v_staff boolean; v_mine boolean; v_st text := case when p_submit then 'submitted' else 'draft' end; v_old text;
begin
  select * into sc from public.sections where id = p_section;
  if not found then raise exception 'NOT_FOUND'; end if;
  if not exists (select 1 from public.terms where id = p_term and academic_year_id = sc.academic_year_id) then raise exception 'TERM_NOT_FOUND'; end if;
  if exists (select 1 from public.terms where id = p_term and is_locked) then raise exception 'TERM_LOCKED'; end if;
  if not exists (select 1 from public.grade_subjects where grade_id = sc.grade_id and subject_id = p_subject) then raise exception 'SUBJECT_NOT_IN_GRADE'; end if;
  v_staff := public.has_permission('marks','create') and public.can_access_branch(sc.branch_id);
  v_mine := exists (select 1 from public.teacher_assignments where employee_id = public.my_employee_id() and section_id = p_section and subject_id = p_subject);
  if not (v_staff or v_mine) then raise exception 'FORBIDDEN'; end if;
  for r in select * from jsonb_array_elements(p_rows) loop
    if not exists (select 1 from public.assessment_types a where a.id = (r ->> 'type_id')::uuid and a.academic_year_id = sc.academic_year_id and (a.grade_id is null or a.grade_id = sc.grade_id)) then raise exception 'INVALID_INPUT'; end if;
    select status into v_old from public.marks where student_id = (r ->> 'student_id')::uuid and subject_id = p_subject and term_id = p_term and assessment_type_id = (r ->> 'type_id')::uuid for update;
    if v_old in ('approved','locked') then raise exception 'MARK_LOCKED'; end if;
    if r ->> 'score' is null then
      delete from public.marks where student_id = (r ->> 'student_id')::uuid and subject_id = p_subject and term_id = p_term and assessment_type_id = (r ->> 'type_id')::uuid and section_id = p_section;
      if found then v_del := v_del + 1; end if;
    else
      insert into public.marks (academic_year_id, term_id, student_id, section_id, subject_id, assessment_type_id, score, status)
      values (sc.academic_year_id, p_term, (r ->> 'student_id')::uuid, p_section, p_subject, (r ->> 'type_id')::uuid, (r ->> 'score')::numeric, v_st)
      on conflict (student_id, subject_id, term_id, assessment_type_id) do update set score = excluded.score, status = excluded.status, section_id = excluded.section_id;
      v_n := v_n + 1;
    end if;
  end loop;
  return jsonb_build_object('saved', v_n, 'cleared', v_del, 'status', v_st);
end $$;

-- p_approve = false يعيدها للمعلم ليصححها
create or replace function public.review_marks(p_section uuid, p_term uuid, p_subject uuid, p_approve boolean)
returns int language plpgsql security definer set search_path = public as $$
declare v_n int; v_b uuid;
begin
  select branch_id into v_b from public.sections where id = p_section;
  if not public.has_permission('marks','approve') or v_b is null or not public.can_access_branch(v_b) then raise exception 'FORBIDDEN'; end if;
  if p_approve then update public.marks set status = 'approved' where section_id = p_section and term_id = p_term and subject_id = p_subject and status = 'submitted';
  else update public.marks set status = 'draft', approved_by = null, approved_at = null where section_id = p_section and term_id = p_term and subject_id = p_subject and status in ('submitted','approved'); end if;
  get diagnostics v_n = row_count; return v_n;
end $$;

-- حالة الرصد لكل شعبة ومادة: للكنترول والمعلم
create or replace function public.marks_progress(p_term uuid)
returns table(section_id uuid, subject_id uuid, subject text, teacher text, expected bigint, draft bigint, submitted bigint, approved bigint)
language plpgsql stable security definer set search_path = public as $$
declare v_y uuid; v_staff boolean := public.has_permission('marks','view'); v_emp uuid := public.my_employee_id();
begin
  if not public.is_active_user() then raise exception 'FORBIDDEN'; end if;
  select academic_year_id into v_y from public.terms where id = p_term;
  return query
  select s.id, sb.id, sb.name, (select string_agg(e.full_name, '، ') from public.teacher_assignments t join public.employees e on e.id = t.employee_id where t.section_id = s.id and t.subject_id = sb.id),
    (select count(*) from public.student_enrollments x where x.section_id = s.id and x.status = 'enrolled') * (select count(*) from public.assessment_types a where a.academic_year_id = v_y and (a.grade_id is null or a.grade_id = s.grade_id)),
    count(m.id) filter (where m.status = 'draft'), count(m.id) filter (where m.status = 'submitted'), count(m.id) filter (where m.status in ('approved','locked'))
  from public.sections s join public.grades g on g.id = s.grade_id join public.grade_subjects gs on gs.grade_id = s.grade_id join public.subjects sb on sb.id = gs.subject_id
    left join public.marks m on m.section_id = s.id and m.subject_id = sb.id and m.term_id = p_term
  where s.academic_year_id = v_y and s.is_active and ((v_staff and public.can_access_branch(s.branch_id)) or exists (select 1 from public.teacher_assignments t where t.section_id = s.id and t.subject_id = sb.id and t.employee_id = v_emp))
  group by s.id, sb.id, sb.name, s.grade_id, g.sort_order, s.name order by g.sort_order, s.name, sb.name;
end $$;

create or replace function public.subscribe_transport(p_student uuid, p_route uuid, p_stop uuid, p_direction text, p_year uuid, p_months integer default 10, p_first date default current_date)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_sub uuid; v_old text; v_fee numeric; v_enr uuid; v_ft uuid; v_disc numeric; v_cap int; v_name text;
begin
  if auth.uid() is not null and not (public.has_permission('transport','create') and public.student_branch_ok(p_student)) then raise exception 'FORBIDDEN'; end if;
  if p_direction not in ('to','from','both') or p_months not between 1 and 12 or p_first is null then raise exception 'INVALID_INPUT'; end if;
  select r.monthly_fee * case when p_direction = 'both' then 1 else 0.6 end, b.capacity into v_fee, v_cap from public.bus_routes r left join public.buses b on b.id = r.bus_id where r.id = p_route and r.is_active for update of r;
  if v_fee is null then raise exception 'ROUTE_NOT_FOUND'; end if;
  if p_stop is not null and not exists (select 1 from public.route_stops where id = p_stop and route_id = p_route) then raise exception 'INVALID_INPUT'; end if;
  select id into v_enr from public.student_enrollments where student_id = p_student and academic_year_id = p_year and status = 'enrolled';
  if v_enr is null then raise exception 'NOT_ENROLLED'; end if;
  select id, status into v_sub, v_old from public.student_transport where student_id = p_student and academic_year_id = p_year for update;
  if v_old = 'active' then raise exception 'ALREADY_SUBSCRIBED'; end if;
  if coalesce(v_cap, 0) > 0 and (select count(*) from public.student_transport where route_id = p_route and academic_year_id = p_year and status = 'active') >= v_cap then raise exception 'BUS_FULL'; end if;
  select id into v_ft from public.fee_types where kind = 'transport' and is_active order by code limit 1;
  if v_ft is null and v_fee > 0 then raise exception 'TRANSPORT_FEE_TYPE_REQUIRED'; end if;
  if v_sub is null then insert into public.student_transport (academic_year_id, student_id, route_id, stop_id, direction, fee_amount) values (p_year, p_student, p_route, p_stop, p_direction, v_fee) returning id into v_sub;
  else update public.student_transport set route_id = p_route, stop_id = p_stop, direction = p_direction, fee_amount = v_fee, status = 'active' where id = v_sub; end if;
  if v_fee > 0 then
    v_disc := public.internal_discount_for(p_student, p_year, 'transport', v_fee * p_months);
    perform public.internal_create_charges(v_enr, v_ft, v_fee * p_months, p_months, p_first, 1, v_disc, 'اشتراك النقل المدرسي');
  end if;
  return v_sub;
end $$;

create or replace function public.stop_transport(p_sub uuid, p_date date, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare t public.student_transport%rowtype; r record; v_c int := 0; v_left int := 0; v_can boolean := public.has_permission('fees','cancel');
begin
  select * into t from public.student_transport where id = p_sub for update;
  if not found or not (public.has_permission('transport','update') and public.student_branch_ok(t.student_id)) then raise exception 'FORBIDDEN'; end if;
  if nullif(btrim(p_reason),'') is null then raise exception 'REASON_REQUIRED'; end if;
  if t.status <> 'active' then raise exception 'INVALID_STATUS: %', t.status; end if;
  update public.student_transport set status = 'stopped' where id = p_sub;
  for r in select c.id from public.student_fee_charges c join public.fee_types f on f.id = c.fee_type_id where c.student_id = t.student_id and c.academic_year_id = t.academic_year_id and f.kind = 'transport' and c.status = 'open' and c.paid_amount = 0 and c.due_date > coalesce(p_date, current_date) loop
    if v_can then perform public.cancel_fee_charge(r.id, 'إيقاف النقل: ' || btrim(p_reason)); v_c := v_c + 1; else v_left := v_left + 1; end if;
  end loop;
  return jsonb_build_object('cancelled', v_c, 'needs_accountant', v_left);
end $$;

-- كل ما يراه ولي الأمر أو الطالب عن ابن واحد، بفحص صلاحية واحد
create or replace function public.portal_child(p_student uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare e record; v_guardian boolean := public.my_guardian_id() is not null;
begin
  if not public.is_member() or not (p_student = any (public.my_child_ids())) then raise exception 'FORBIDDEN'; end if;
  select x.id, x.academic_year_id, x.section_id, y.name yname, g.name gname, s.name sname, (select full_name from public.employees where id = s.homeroom_teacher_id) homeroom into e
    from public.student_enrollments x join public.academic_years y on y.id = x.academic_year_id join public.grades g on g.id = x.grade_id left join public.sections s on s.id = x.section_id
   where x.student_id = p_student order by y.start_date desc limit 1;
  return jsonb_build_object(
    'enrollment', case when e.id is not null then jsonb_build_object('year', e.yname, 'grade', e.gname, 'section', e.sname, 'homeroom', e.homeroom) end,
    'timetable', (select coalesce(jsonb_agg(jsonb_build_object('day', t.day_of_week, 'no', p.period_no, 'from', to_char(p.start_time,'HH24:MI'), 'to', to_char(p.end_time,'HH24:MI'), 'subject', sb.name, 'teacher', em.full_name, 'room', r.name) order by t.day_of_week, p.period_no), '[]')
        from public.timetable_slots t join public.periods p on p.id = t.period_id join public.subjects sb on sb.id = t.subject_id left join public.employees em on em.id = t.teacher_id left join public.rooms r on r.id = t.room_id where t.section_id = e.section_id),
    'assignments', (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'title', q.title, 'description', q.description, 'subject', q.sname, 'due', q.due_date, 'answer', b.answer_text, 'submitted_at', b.submitted_at, 'score', b.score, 'feedback', b.feedback) order by q.due_date desc nulls last), '[]')
        from (select a.*, sb.name sname from public.assignments a join public.subjects sb on sb.id = a.subject_id where a.section_id = e.section_id order by a.due_date desc nulls last limit 60) q left join public.assignment_submissions b on b.assignment_id = q.id and b.student_id = p_student),
    'attendance', (select coalesce(jsonb_agg(jsonb_build_object('date', a.att_date, 'status', a.status, 'note', a.note) order by a.att_date desc), '[]') from public.student_attendance a where a.student_id = p_student and a.academic_year_id = e.academic_year_id and a.status <> 'present' and a.period_id is null),
    'days_present', (select count(*) from public.student_attendance a where a.student_id = p_student and a.academic_year_id = e.academic_year_id and a.status = 'present' and a.period_id is null),
    'fees', case when v_guardian then (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'fee_name', coalesce(c.description, f.name), 'installment_no', c.installment_no, 'installments_total', c.installments_total, 'due_date', c.due_date, 'net_amount', c.net_amount, 'paid_amount', c.paid_amount, 'discount_amount', c.discount_amount, 'status', c.status) order by c.due_date), '[]')
        from public.student_fee_charges c join public.fee_types f on f.id = c.fee_type_id where c.student_id = p_student and c.status <> 'cancelled' and (c.academic_year_id = e.academic_year_id or c.status in ('open','partial'))) else '[]'::jsonb end,
    'results', (select coalesce(jsonb_agg(jsonb_build_object('term_id', r.term_id, 'term', t.name, 'year', y.name, 'percentage', r.percentage, 'letter', r.grade_letter, 'status', r.result_status, 'rank', r.rank_in_section, 'total', r.total, 'max_total', r.max_total, 'subjects',
          (select coalesce(jsonb_agg(jsonb_build_object('subject', z.name, 'score', z.sc, 'max', z.mx) order by z.name), '[]') from (select sb.name, gs.max_score mx, round(sum(m.score / at.max_score * at.weight) / 100 * gs.max_score, 1) sc
              from public.marks m join public.assessment_types at on at.id = m.assessment_type_id join public.subjects sb on sb.id = m.subject_id join public.sections sx on sx.id = m.section_id join public.grade_subjects gs on gs.grade_id = sx.grade_id and gs.subject_id = m.subject_id
             where m.student_id = p_student and m.term_id = r.term_id and m.status in ('approved','locked') group by sb.name, gs.max_score) z)) order by t.start_date desc), '[]')
        from public.term_results r join public.terms t on t.id = r.term_id join public.academic_years y on y.id = t.academic_year_id where r.student_id = p_student and r.published_at is not null),
    'permits', (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'date', q.permit_date, 'time', to_char(q.leave_time,'HH24:MI'), 'reason', q.reason, 'status', q.status) order by q.created_at desc), '[]') from (select * from public.exit_permits where student_id = p_student order by created_at desc limit 20) q),
    'behavior', (select coalesce(jsonb_agg(jsonb_build_object('date', b.incident_date, 'category', b.category, 'severity', b.severity, 'action', b.action_taken) order by b.incident_date desc), '[]') from public.behavior_incidents b where b.student_id = p_student and b.academic_year_id = e.academic_year_id and b.guardian_notified),
    'transport', (select jsonb_build_object('route', r.name, 'stop', st.name, 'pickup', to_char(st.pickup_time,'HH24:MI'), 'dropoff', to_char(st.dropoff_time,'HH24:MI'), 'plate', b.plate_no, 'direction', t.direction)
        from public.student_transport t join public.bus_routes r on r.id = t.route_id left join public.route_stops st on st.id = t.stop_id left join public.buses b on b.id = r.bus_id where t.student_id = p_student and t.academic_year_id = e.academic_year_id and t.status = 'active'));
end $$;

-- طلب استئذان من البوابة: لليوم أو لاحقاً
create or replace function public.request_exit(p_student uuid, p_date date, p_time time, p_reason text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v uuid; v_y uuid;
begin
  if public.my_guardian_id() is null or not public.is_member() or not (p_student = any (public.my_child_ids())) then raise exception 'FORBIDDEN'; end if;
  if p_date is null or p_date < current_date or p_date > current_date + 30 then raise exception 'INVALID_DATES'; end if;
  if nullif(btrim(p_reason),'') is null then raise exception 'REASON_REQUIRED'; end if;
  if (select count(*) from public.exit_permits where student_id = p_student and status = 'pending') >= 3 then raise exception 'TOO_MANY_PENDING'; end if;
  select academic_year_id into v_y from public.student_enrollments e join public.academic_years y on y.id = e.academic_year_id where e.student_id = p_student and e.status = 'enrolled' order by y.start_date desc limit 1;
  if v_y is null then raise exception 'NOT_ENROLLED'; end if;
  insert into public.exit_permits (academic_year_id, student_id, permit_date, leave_time, reason, requested_by_guardian, status) values (v_y, p_student, p_date, p_time, left(btrim(p_reason), 300), true, 'pending') returning id into v;
  return v;
end $$;

create or replace function public.submit_assignment(p_assignment uuid, p_student uuid, p_answer text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_member() or not (p_student = any (public.my_child_ids())) then raise exception 'FORBIDDEN'; end if;
  if nullif(btrim(p_answer),'') is null then raise exception 'INVALID_INPUT'; end if;
  if not exists (select 1 from public.assignments a join public.student_enrollments e on e.section_id = a.section_id where a.id = p_assignment and e.student_id = p_student and e.status = 'enrolled') then raise exception 'NOT_ENROLLED'; end if;
  insert into public.assignment_submissions (assignment_id, student_id, answer_text) values (p_assignment, p_student, left(p_answer, 10000))
  on conflict (assignment_id, student_id) do update set answer_text = excluded.answer_text, submitted_at = now() where public.assignment_submissions.score is null;
  if not found then raise exception 'ALREADY_GRADED'; end if;
end $$;

-- شعب فيها طلاب ولم تُحضَّر في يوم معيّن
create or replace function public.sections_unmarked(p_date date)
returns table(section_id uuid) language sql stable security definer set search_path = public as $$
  select s.id from public.sections s join public.academic_years y on y.id = s.academic_year_id and y.is_current
   where public.has_permission('attendance_students','view') and s.branch_id = any (public.my_branch_ids()) and s.is_active
     and exists (select 1 from public.student_enrollments e where e.section_id = s.id and e.status = 'enrolled')
     and not exists (select 1 from public.student_attendance a where a.section_id = s.id and a.att_date = p_date)
$$;

do $$ declare f text; begin
  foreach f in array array['save_marks(uuid,uuid,uuid,jsonb,boolean)','sections_unmarked(date)','review_marks(uuid,uuid,uuid,boolean)','marks_progress(uuid)','subscribe_transport(uuid,uuid,uuid,text,uuid,integer,date)','stop_transport(uuid,date,text)','portal_child(uuid)','request_exit(uuid,date,time,text)','submit_assignment(uuid,uuid,text)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon'; execute 'grant execute on function public.' || f || ' to authenticated, service_role';
  end loop; end $$;

-- كل من يرى الطلاب يرى أسماء شعب مبناه (شؤون الطلاب والمحاسب والمرشد ومشرف النقل)، والمعلم شعبه فقط
alter policy sel on public.sections using (
  (((select public.has_permission('academic','view')) or (select public.has_permission('students','view'))) and branch_id = any ((select public.my_branch_ids())::uuid[]))
  or id = any ((select public.my_section_ids())::uuid[]));

-- اسم ولي الأمر وجواله مخزّنان في customers: يراهما من يملك أولياء الأمور دون بقية العملاء
create policy sel_guardians on public.customers for select to authenticated using (
  (select public.has_permission('guardians','view')) and exists (select 1 from public.guardians g where g.customer_id = customers.id));
