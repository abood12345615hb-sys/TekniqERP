-- patch_46: القيد والقبول والاستيراد والحضور والدرجات والبوابة ولوحة المدرسة
set local lock_timeout = '10s';

-- ───────── القيد: الشعبة من نفس الصف والعام وبها مكان، والنقل يُسجَّل ─────────
create or replace function public.trg_enrollment_guard() returns trigger language plpgsql security definer set search_path = public as $$
declare sc public.sections%rowtype; v_n int;
begin
  if new.section_id is not null and (tg_op = 'INSERT' or new.section_id is distinct from old.section_id) then
    select * into sc from public.sections where id = new.section_id for update;
    if sc.grade_id <> new.grade_id or sc.academic_year_id <> new.academic_year_id then raise exception 'SECTION_MISMATCH'; end if;
    if auth.uid() is not null and not public.can_access_branch(sc.branch_id) then raise exception 'FORBIDDEN_BRANCH'; end if;
    select count(*) into v_n from public.student_enrollments where section_id = new.section_id and status = 'enrolled' and id <> new.id;
    if v_n >= sc.capacity then raise exception 'SECTION_FULL: %', sc.name; end if;
  end if;
  if tg_op = 'UPDATE' and new.section_id is distinct from old.section_id and old.section_id is not null then
    insert into public.enrollment_moves (enrollment_id, from_section_id, to_section_id, reason, created_by) values (new.id, old.section_id, new.section_id, new.note, auth.uid());
  end if;
  return new;
end $$;
create trigger enrollment_guard before insert or update on public.student_enrollments for each row execute function public.trg_enrollment_guard();
-- الطالب يتبع فرع شعبته
create or replace function public.trg_enrollment_branch() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.section_id is not null and new.status = 'enrolled' then
    update public.students s set branch_id = sc.branch_id from public.sections sc where sc.id = new.section_id and s.id = new.student_id and s.branch_id <> sc.branch_id;
  end if;
  return null;
end $$;
create trigger enrollment_branch after insert or update of section_id on public.student_enrollments for each row execute function public.trg_enrollment_branch();

create or replace function public.trg_mark_student_guard() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.student_enrollments e where e.student_id = new.student_id and e.section_id = new.section_id) then raise exception 'NOT_ENROLLED'; end if;
  select academic_year_id into new.academic_year_id from public.sections where id = new.section_id;
  return new;
end $$;
create trigger a_student_guard before insert or update of student_id, section_id on public.marks for each row execute function public.trg_mark_student_guard();
create trigger a_student_guard before insert or update of student_id, section_id on public.student_attendance for each row execute function public.trg_mark_student_guard();
revoke all on function public.trg_enrollment_guard(), public.trg_enrollment_branch(), public.trg_mark_student_guard() from public, anon, authenticated;

-- ───────── ولي الأمر: الموجود برقم الجوال أو الهوية لا يُكرَّر ─────────
create or replace function public.internal_guardian(p jsonb) returns uuid language plpgsql security definer set search_path = public as $$
declare v_g uuid; v_cu uuid; v_phone text := nullif(regexp_replace(coalesce(p ->> 'phone',''), '[^0-9+]', '', 'g'), ''); v_nid text := nullif(btrim(p ->> 'national_id'),'');
begin
  if coalesce(btrim(p ->> 'name'),'') = '' then raise exception 'NAME_REQUIRED'; end if;
  select g.id into v_g from public.guardians g join public.customers c on c.id = g.customer_id
   where (v_phone is not null and c.phone = v_phone) or (v_nid is not null and g.national_id = v_nid) order by (c.phone = v_phone) desc nulls last limit 1;
  if v_g is not null then return v_g; end if;
  select id into v_cu from public.customers where v_phone is not null and phone = v_phone;
  if v_cu is null then
    insert into public.customers (name, phone, address, opening_balance, notes)
    values (btrim(p ->> 'name'), v_phone, nullif(btrim(p ->> 'address'),''), coalesce(nullif(p ->> 'opening_balance','')::numeric, 0), nullif(btrim(p ->> 'notes'),'')) returning id into v_cu;
  end if;
  insert into public.guardians (customer_id, national_id, relation, job, phone2, email)
  values (v_cu, v_nid, coalesce(nullif(p ->> 'relation',''), 'father'), nullif(p ->> 'job',''), nullif(p ->> 'phone2',''), nullif(p ->> 'email','')) returning id into v_g;
  return v_g;
end $$;
create or replace function public.create_guardian(p jsonb) returns uuid language plpgsql security definer set search_path = public as $$
begin
  if not public.has_permission('guardians','create') then raise exception 'FORBIDDEN'; end if;
  return public.internal_guardian(p);
end $$;
create or replace function public.update_guardian(p_id uuid, p jsonb) returns void language plpgsql security definer set search_path = public as $$
declare v_cu uuid;
begin
  if not public.has_permission('guardians','update') then raise exception 'FORBIDDEN'; end if;
  if coalesce(btrim(p ->> 'name'),'') = '' then raise exception 'NAME_REQUIRED'; end if;
  update public.guardians set national_id = nullif(btrim(p ->> 'national_id'),''), relation = coalesce(nullif(p ->> 'relation',''), relation), job = nullif(p ->> 'job',''),
         phone2 = nullif(p ->> 'phone2',''), email = nullif(p ->> 'email','') where id = p_id returning customer_id into v_cu;
  if v_cu is null then raise exception 'NOT_FOUND'; end if;
  update public.customers set name = btrim(p ->> 'name'), phone = nullif(regexp_replace(coalesce(p ->> 'phone',''), '[^0-9+]', '', 'g'), ''), address = nullif(btrim(p ->> 'address'),'') where id = v_cu;
end $$;

-- p: {student:{...}, guardian_id | guardian:{...}, year_id, grade_id, section_id}
create or replace function public.register_student(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s jsonb := p -> 'student'; v_g uuid := nullif(p ->> 'guardian_id','')::uuid; v_s uuid; v_e uuid; v_branch uuid; v_sec uuid := nullif(p ->> 'section_id','')::uuid;
begin
  if not public.has_permission('students','create') then raise exception 'FORBIDDEN'; end if;
  if coalesce(btrim(s ->> 'full_name'),'') = '' then raise exception 'NAME_REQUIRED'; end if;
  v_branch := coalesce((select branch_id from public.sections where id = v_sec), nullif(s ->> 'branch_id','')::uuid, public.auth_branch_id());
  if v_branch is null or not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  if nullif(btrim(s ->> 'national_id'),'') is not null and exists (select 1 from public.students where national_id = btrim(s ->> 'national_id')) then raise exception 'STUDENT_EXISTS'; end if;
  if v_g is null then v_g := public.internal_guardian(p -> 'guardian'); end if;
  insert into public.students (full_name, gender, birth_date, national_id, nationality, branch_id, guardian_id, notes)
  values (btrim(s ->> 'full_name'), coalesce(nullif(s ->> 'gender',''),'male'), nullif(s ->> 'birth_date','')::date, nullif(btrim(s ->> 'national_id'),''), nullif(btrim(s ->> 'nationality'),''), v_branch, v_g, nullif(btrim(s ->> 'notes'),''))
  returning id into v_s;
  if nullif(p ->> 'grade_id','') is not null then
    insert into public.student_enrollments (student_id, academic_year_id, grade_id, section_id) values (v_s, (p ->> 'year_id')::uuid, (p ->> 'grade_id')::uuid, v_sec) returning id into v_e;
  end if;
  return jsonb_build_object('student_id', v_s, 'enrollment_id', v_e, 'guardian_id', v_g);
end $$;

create or replace function public.accept_admission(p_app uuid, p_section uuid default null) returns uuid language plpgsql security definer set search_path = public as $$
declare a public.admission_applications%rowtype; v_g uuid; v_s uuid; v_e uuid;
begin
  if not public.has_permission('admissions','update') then raise exception 'FORBIDDEN'; end if;
  select * into a from public.admission_applications where id = p_app for update;
  if not found then raise exception 'APPLICATION_NOT_FOUND'; end if;
  if a.status = 'enrolled' then raise exception 'ALREADY_ENROLLED'; end if;
  if a.status = 'rejected' then raise exception 'INVALID_STATUS: %', a.status; end if;
  if not public.can_access_branch(a.branch_id) then raise exception 'FORBIDDEN_BRANCH'; end if;
  v_g := public.internal_guardian(jsonb_build_object('name', a.guardian_name, 'phone', a.guardian_phone, 'national_id', a.guardian_national_id));
  insert into public.students (full_name, gender, birth_date, branch_id, guardian_id)
  values (a.applicant_name, coalesce(a.gender,'male'), a.birth_date, a.branch_id, v_g) returning id into v_s;
  insert into public.student_enrollments (student_id, academic_year_id, grade_id, section_id) values (v_s, a.academic_year_id, a.grade_id, p_section) returning id into v_e;
  update public.admission_applications set status = 'enrolled', student_id = v_s where id = p_app;
  return v_e;
end $$;

-- انسحاب منتصف العام: تتوقف الأقساط القادمة غير المدفوعة وحدها
create or replace function public.withdraw_student(p_enrollment uuid, p_date date, p_reason text, p_status text default 'withdrawn') returns jsonb
language plpgsql security definer set search_path = public as $$
declare e public.student_enrollments%rowtype; r record; v_c int := 0; v_left int := 0; v_can boolean := public.has_permission('fees','cancel');
begin
  if not public.has_permission('students','update') then raise exception 'FORBIDDEN'; end if;
  if p_status not in ('withdrawn','transferred') then raise exception 'INVALID_INPUT'; end if;
  if nullif(btrim(p_reason),'') is null then raise exception 'REASON_REQUIRED'; end if;
  select * into e from public.student_enrollments where id = p_enrollment for update;
  if not found or not public.student_branch_ok(e.student_id) then raise exception 'NOT_FOUND'; end if;
  if e.status <> 'enrolled' then raise exception 'INVALID_STATUS: %', e.status; end if;
  update public.student_enrollments set status = p_status, ended_at = coalesce(p_date, current_date), note = btrim(p_reason) where id = p_enrollment;
  update public.students set status = p_status where id = e.student_id;
  update public.student_transport set status = 'stopped' where student_id = e.student_id and academic_year_id = e.academic_year_id;
  for r in select id from public.student_fee_charges where enrollment_id = p_enrollment and status = 'open' and paid_amount = 0 and due_date > coalesce(p_date, current_date) loop
    if v_can then perform public.cancel_fee_charge(r.id, 'انسحاب: ' || btrim(p_reason)); v_c := v_c + 1; else v_left := v_left + 1; end if;
  end loop;
  return jsonb_build_object('cancelled', v_c, 'needs_accountant', v_left,
    'balance', (select coalesce(sum(net_amount - paid_amount),0) from public.student_fee_charges where enrollment_id = p_enrollment and status in ('open','partial')));
end $$;

-- الترفيع: الراسب يبقى في صفه إن وُجدت نتيجة منشورة تثبت ذلك
create or replace function public.promote_students(p_from_year uuid, p_to_year uuid) returns int language plpgsql security definer set search_path = public as $$
declare r record; v_n int := 0; v_new uuid; v_fail boolean;
begin
  if not (public.has_permission('students','update') and public.has_permission('academic','update')) then raise exception 'FORBIDDEN'; end if;
  if p_from_year = p_to_year or (select start_date from public.academic_years where id = p_to_year) <= (select start_date from public.academic_years where id = p_from_year) then raise exception 'INVALID_DATES'; end if;
  for r in select e.*, g.next_grade_id from public.student_enrollments e join public.grades g on g.id = e.grade_id
            where e.academic_year_id = p_from_year and e.status = 'enrolled'
              and not exists (select 1 from public.student_enrollments x where x.student_id = e.student_id and x.academic_year_id = p_to_year) loop
    select result_status = 'fail' into v_fail from public.term_results tr join public.terms t on t.id = tr.term_id
     where tr.student_id = r.student_id and tr.academic_year_id = p_from_year and tr.published_at is not null order by t.start_date desc limit 1;
    if coalesce(v_fail, false) then
      insert into public.student_enrollments (student_id, academic_year_id, grade_id) values (r.student_id, p_to_year, r.grade_id) returning id into v_new;
      update public.student_enrollments set status = 'repeated', ended_at = current_date, promoted_to_enrollment_id = v_new where id = r.id;
    elsif r.next_grade_id is null then
      update public.student_enrollments set status = 'graduated', ended_at = current_date where id = r.id;
      update public.students set status = 'graduated' where id = r.student_id;
    else
      insert into public.student_enrollments (student_id, academic_year_id, grade_id) values (r.student_id, p_to_year, r.next_grade_id) returning id into v_new;
      update public.student_enrollments set status = 'promoted', ended_at = current_date, promoted_to_enrollment_id = v_new where id = r.id;
    end if;
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;

-- ───────── الإعداد السريع: من الروضة إلى الثاني عشر ─────────
-- p: {year_name, start, end, branch_id, sections: 1..6}. آمن للتكرار
create or replace function public.seed_school_defaults(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_y uuid; v_s uuid; v_prev uuid; v_g uuid; x record; v_start date := (p ->> 'start')::date; v_end date := (p ->> 'end')::date; v_mid date; v_i int; v_letters text[] := array['أ','ب','ج','د','هـ','و'];
  v_branch uuid := nullif(p ->> 'branch_id','')::uuid; v_n int := least(coalesce(nullif(p ->> 'sections','')::int, 1), 6);
begin
  if not public.has_permission('academic','create') then raise exception 'FORBIDDEN'; end if;
  if coalesce(btrim(p ->> 'year_name'),'') = '' or v_start is null or v_end is null or v_end <= v_start then raise exception 'INVALID_DATES'; end if;
  select id into v_y from public.academic_years where name = btrim(p ->> 'year_name');
  if v_y is null then
    insert into public.academic_years (name, start_date, end_date, status, is_current)
    values (btrim(p ->> 'year_name'), v_start, v_end, 'active', not exists (select 1 from public.academic_years where is_current)) returning id into v_y;
  end if;
  v_mid := v_start + (v_end - v_start) / 2;
  insert into public.terms (academic_year_id, name, term_type, start_date, end_date) values
    (v_y, 'الفصل الأول', 'first', v_start, v_mid), (v_y, 'الفصل الثاني', 'second', v_mid + 1, v_end) on conflict (academic_year_id, term_type) do nothing;
  insert into public.stages (code, name, sort_order) values ('KG','رياض الأطفال',1), ('PRI','المرحلة الابتدائية',2), ('MID','المرحلة المتوسطة',3), ('SEC','المرحلة الثانوية',4) on conflict (code) do nothing;
  for x in select * from (values (14,'SEC','الثاني عشر'),(13,'SEC','الحادي عشر'),(12,'SEC','العاشر'),(11,'MID','التاسع'),(10,'MID','الثامن'),(9,'MID','السابع'),(8,'PRI','السادس'),(7,'PRI','الخامس'),
      (6,'PRI','الرابع'),(5,'PRI','الثالث'),(4,'PRI','الثاني'),(3,'PRI','الأول'),(2,'KG','روضة ثانية'),(1,'KG','روضة أولى')) v(ord, st, nm) loop
    select id into v_s from public.stages where code = x.st;
    insert into public.grades (stage_id, name, sort_order, next_grade_id) values (v_s, x.nm, x.ord, v_prev) on conflict (stage_id, name) do nothing;
    select id into v_prev from public.grades where stage_id = v_s and name = x.nm;
  end loop;
  insert into public.subjects (code, name) values ('ISL','التربية الإسلامية'),('ARB','اللغة العربية'),('ENG','اللغة الإنجليزية'),('MAT','الرياضيات'),('SCI','العلوم'),('SOC','الدراسات الاجتماعية'),
    ('ICT','الحاسوب'),('ART','التربية الفنية'),('PE','التربية البدنية') on conflict (code) do nothing;
  insert into public.grade_subjects (grade_id, subject_id, weekly_periods, is_core)
  select g.id, s.id, case s.code when 'ARB' then 6 when 'MAT' then 5 when 'ENG' then 5 when 'ISL' then 4 when 'SCI' then 4 when 'SOC' then 3 else 1 end, s.code not in ('ART','PE','ICT')
    from public.grades g join public.stages st on st.id = g.stage_id and st.code <> 'KG' cross join public.subjects s where s.code in ('ISL','ARB','ENG','MAT','SCI','SOC','ICT','ART','PE') on conflict (grade_id, subject_id) do nothing;
  if not exists (select 1 from public.periods) then
    for v_i in 1..7 loop
      insert into public.periods (period_no, name, start_time, end_time) values (v_i, 'الحصة ' || v_i, time '07:30' + (v_i - 1) * interval '45 min' + case when v_i > 3 then interval '25 min' else interval '0' end,
        time '07:30' + v_i * interval '45 min' + case when v_i > 3 then interval '25 min' else interval '0' end);
    end loop;
  end if;
  if not exists (select 1 from public.assessment_types where academic_year_id = v_y) then
    insert into public.assessment_types (academic_year_id, name, kind, weight, max_score) values (v_y,'أعمال الفصل','coursework',40,40), (v_y,'الاختبار النهائي','final',60,60);
  end if;
  if not exists (select 1 from public.grade_scales) then
    insert into public.grade_scales (min_pct, max_pct, letter, remark) values (90,100,'أ','ممتاز'),(80,89.99,'ب','جيد جداً'),(65,79.99,'ج','جيد'),(50,64.99,'د','مقبول'),(0,49.99,'هـ','ضعيف');
  end if;
  if v_branch is not null then
    if not public.can_access_branch(v_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
    insert into public.sections (academic_year_id, grade_id, branch_id, name) select v_y, g.id, v_branch, v_letters[n] from public.grades g cross join generate_series(1, v_n) n on conflict (academic_year_id, branch_id, grade_id, name) do nothing;
  end if;
  return jsonb_build_object('year_id', v_y, 'grades', (select count(*) from public.grades), 'sections', (select count(*) from public.sections where academic_year_id = v_y));
end $$;

-- ───────── استيراد الطلاب: كل الصفوف أو لا شيء ─────────
create or replace function public.fn_import_students(p_rows jsonb, p_year uuid, p_branch uuid, p_dry boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r jsonb; i int := 0; v_err jsonb := '[]'::jsonb; v_new int := 0; v_fam int; v_g uuid; v_s uuid; v_grade uuid; v_sec uuid; v_t text; v_gender text;
begin
  if not (public.has_permission('students','create') and public.has_permission('guardians','create')) then raise exception 'FORBIDDEN'; end if;
  if p_branch is null or not public.can_access_branch(p_branch) then raise exception 'FORBIDDEN_BRANCH'; end if;
  if not exists (select 1 from public.academic_years where id = p_year) then raise exception 'YEAR_REQUIRED'; end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then raise exception 'NO_ITEMS'; end if;
  if jsonb_array_length(p_rows) > 1000 then raise exception 'IMPORT_TOO_LARGE'; end if;
  select count(*) into v_fam from public.guardians;
  begin
    for r in select * from jsonb_array_elements(p_rows) loop
      i := i + 1;
      begin
        if nullif(btrim(r ->> 'full_name'),'') is null then raise exception 'NAME_REQUIRED'; end if;
        if nullif(btrim(r ->> 'guardian_name'),'') is null or nullif(btrim(r ->> 'guardian_phone'),'') is null then raise exception 'GUARDIAN_REQUIRED'; end if;
        v_t := btrim(coalesce(r ->> 'gender','')); v_gender := case when v_t in ('ذكر','male','م') then 'male' when v_t in ('أنثى','انثى','female','ف') then 'female' end;
        if v_gender is null then raise exception 'GENDER_REQUIRED'; end if;
        v_t := btrim(coalesce(r ->> 'grade','')); v_grade := null; v_sec := null;
        select id into v_grade from public.grades where name = v_t or name = regexp_replace(v_t, '^الصف\s+', '') limit 1;
        if v_grade is null then raise exception 'GRADE_NOT_FOUND: %', v_t; end if;
        v_t := nullif(btrim(r ->> 'section'),'');
        if v_t is not null then
          select id into v_sec from public.sections where academic_year_id = p_year and branch_id = p_branch and grade_id = v_grade and name = v_t;
          if v_sec is null then raise exception 'SECTION_NOT_FOUND: %', v_t; end if;
        end if;
        if nullif(btrim(r ->> 'national_id'),'') is not null and exists (select 1 from public.students where national_id = btrim(r ->> 'national_id')) then raise exception 'STUDENT_EXISTS'; end if;
        v_g := public.internal_guardian(jsonb_build_object('name', r ->> 'guardian_name', 'phone', r ->> 'guardian_phone', 'national_id', r ->> 'guardian_national_id', 'address', r ->> 'address'));
        if exists (select 1 from public.students where guardian_id = v_g and full_name = btrim(r ->> 'full_name')) then raise exception 'STUDENT_EXISTS'; end if;
        insert into public.students (full_name, gender, birth_date, national_id, nationality, branch_id, guardian_id)
        values (btrim(r ->> 'full_name'), v_gender, nullif(r ->> 'birth_date','')::date, nullif(btrim(r ->> 'national_id'),''), nullif(btrim(r ->> 'nationality'),''), p_branch, v_g) returning id into v_s;
        insert into public.student_enrollments (student_id, academic_year_id, grade_id, section_id) values (v_s, p_year, v_grade, v_sec);
        v_new := v_new + 1;
      exception when others then v_err := v_err || jsonb_build_object('row', i, 'name', r ->> 'full_name', 'error', sqlerrm);
      end;
    end loop;
    select count(*) - v_fam into v_fam from public.guardians;
    if p_dry or jsonb_array_length(v_err) > 0 then raise exception using errcode = 'P0IMP', message = 'ROLLBACK_IMPORT'; end if;
  exception when sqlstate 'P0IMP' then null;
  end;
  return jsonb_build_object('ok', jsonb_array_length(v_err) = 0, 'dry', p_dry, 'created', v_new, 'families', v_fam, 'errors', v_err);
end $$;

-- ───────── الحضور ─────────
create or replace function public.save_attendance(p_section uuid, p_date date, p_rows jsonb) returns int language plpgsql security definer set search_path = public as $$
declare sc public.sections%rowtype; r jsonb; v_n int := 0; v_staff boolean := public.has_permission('attendance_students','create'); v_mine boolean := p_section = any (public.my_section_ids());
begin
  select * into sc from public.sections where id = p_section;
  if not found then raise exception 'NOT_FOUND'; end if;
  if not ((v_staff and public.can_access_branch(sc.branch_id)) or v_mine) then raise exception 'FORBIDDEN'; end if;
  if p_date > current_date or (not v_staff and p_date < current_date - 3) then raise exception 'INVALID_DATES'; end if;
  for r in select * from jsonb_array_elements(p_rows) loop
    if not exists (select 1 from public.student_enrollments where student_id = (r ->> 'student_id')::uuid and section_id = p_section and status = 'enrolled') then raise exception 'NOT_ENROLLED'; end if;
    insert into public.student_attendance (academic_year_id, student_id, section_id, att_date, status, note)
    values (sc.academic_year_id, (r ->> 'student_id')::uuid, p_section, p_date, r ->> 'status', nullif(btrim(r ->> 'note'),''))
    on conflict (student_id, att_date, coalesce(period_id, '00000000-0000-0000-0000-000000000000'::uuid)) do update set status = excluded.status, note = excluded.note, section_id = excluded.section_id
      where (public.student_attendance.status, public.student_attendance.note) is distinct from (excluded.status, excluded.note);
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;

-- الاستئذان: من اعتمد ومتى، ورسالة لولي الأمر
create or replace function public.trg_exit_permit() returns trigger language plpgsql security definer set search_path = public as $$
declare s public.students%rowtype;
begin
  if tg_op = 'INSERT' and new.academic_year_id is null then new.academic_year_id := (select id from public.academic_years where is_current); end if;
  if new.status in ('approved','rejected') and (tg_op = 'INSERT' or old.status is distinct from new.status) then
    new.approved_by := auth.uid(); new.approved_at := now();
    if new.status = 'approved' then
      select * into s from public.students where id = new.student_id; new.guardian_notified_at := now();
      perform public.internal_queue_message('exit_permit', s.guardian_id, s.id, 'exit_permits', new.id, jsonb_build_object('student', s.full_name));
    end if;
  end if;
  return new;
end $$;
create trigger exit_permit before insert or update on public.exit_permits for each row execute function public.trg_exit_permit();
revoke all on function public.trg_exit_permit() from public, anon, authenticated;

-- ───────── الدرجات: فتح نتائج منشورة لا يتم إلا بسبب مسجَّل ─────────
create or replace function public.trg_marks_guard() returns trigger language plpgsql set search_path = public as $$
declare v_max numeric; v_unlock boolean := coalesce(current_setting('public.unlock', true), '') = 'on';
begin
  if exists (select 1 from public.terms where id = new.term_id and is_locked) and auth.uid() is not null then raise exception 'TERM_LOCKED'; end if;
  if tg_op = 'UPDATE' and old.status = 'locked' and auth.uid() is not null and not v_unlock then raise exception 'MARK_LOCKED'; end if;
  if new.status in ('approved','locked') and auth.uid() is not null and not public.has_permission('marks','approve') then raise exception 'FORBIDDEN_APPROVE'; end if;
  select max_score into v_max from public.assessment_types where id = new.assessment_type_id;
  if new.score > v_max then raise exception 'SCORE_EXCEEDS_MAX'; end if;
  if tg_op = 'INSERT' then new.entered_by := coalesce(auth.uid(), new.entered_by); end if;
  if new.status = 'approved' and (tg_op = 'INSERT' or old.status is distinct from 'approved') then new.approved_by := auth.uid(); new.approved_at := now(); end if;
  return new;
end $$;
create or replace function public.unpublish_term_results(p_term uuid, p_reason text) returns int language plpgsql security definer set search_path = public as $$
declare v_n int;
begin
  if not public.has_permission('marks','approve') then raise exception 'FORBIDDEN'; end if;
  if nullif(btrim(p_reason),'') is null then raise exception 'REASON_REQUIRED'; end if;
  update public.term_results set published_at = null where term_id = p_term and published_at is not null; get diagnostics v_n = row_count;
  perform set_config('public.unlock','on', true);
  update public.marks set status = 'approved' where term_id = p_term and status = 'locked';
  perform set_config('public.unlock','off', true);
  insert into public.audit_logs (user_id, action, module, table_name, record_id, new_data) values (auth.uid(), 'update', 'marks', 'term_results', p_term, jsonb_build_object('unpublished', v_n, 'reason', btrim(p_reason)));
  return v_n;
end $$;
-- النتيجة لا تُحسب إن لم تكتمل أوزان التقييم
create or replace function public.term_readiness(p_term uuid) returns table (grade_id uuid, grade_name text, weights numeric, students bigint, expected bigint, approved bigint, pending bigint)
language plpgsql stable security definer set search_path = public as $$
declare v_year uuid;
begin
  if not public.has_permission('marks','view') then raise exception 'FORBIDDEN'; end if;
  select academic_year_id into v_year from public.terms where id = p_term;
  return query select g.id, g.name,
      coalesce((select sum(a.weight) from public.assessment_types a where a.academic_year_id = v_year and (a.grade_id is null or a.grade_id = g.id)), 0),
      e.n, e.n * (select count(*) from public.grade_subjects gs where gs.grade_id = g.id) * (select count(*) from public.assessment_types a where a.academic_year_id = v_year and (a.grade_id is null or a.grade_id = g.id)),
      (select count(*) from public.marks m join public.sections s on s.id = m.section_id where m.term_id = p_term and s.grade_id = g.id and m.status in ('approved','locked')),
      (select count(*) from public.marks m join public.sections s on s.id = m.section_id where m.term_id = p_term and s.grade_id = g.id and m.status in ('draft','submitted'))
    from public.grades g join (select x.grade_id, count(*) n from public.student_enrollments x where x.academic_year_id = v_year and x.status = 'enrolled' and x.section_id is not null group by 1) e on e.grade_id = g.id
   where exists (select 1 from public.grade_subjects gs where gs.grade_id = g.id) order by g.sort_order;
end $$;

-- ───────── لوحة المدرسة ─────────
create or replace function public.school_dashboard(p_branch uuid default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_b uuid[] := public.my_branch_ids(); v_y uuid; j jsonb := '{}'::jsonb;
begin
  if not public.is_active_user() then raise exception 'FORBIDDEN'; end if;
  if p_branch is not null then if not public.can_access_branch(p_branch) then raise exception 'FORBIDDEN_BRANCH'; end if; v_b := array[p_branch]; end if;
  select id into v_y from public.academic_years where is_current;
  j := jsonb_build_object('year', (select name from public.academic_years where id = v_y), 'ready', v_y is not null);
  if public.has_permission('students','view') then
    j := j || jsonb_build_object('students', (select count(*) from public.student_enrollments e join public.students s on s.id = e.student_id where e.academic_year_id = v_y and e.status = 'enrolled' and s.branch_id = any (v_b)),
      'no_section', (select count(*) from public.student_enrollments e join public.students s on s.id = e.student_id where e.academic_year_id = v_y and e.status = 'enrolled' and e.section_id is null and s.branch_id = any (v_b)),
      'by_stage', (select coalesce(jsonb_agg(jsonb_build_object('name', x.name, 'n', x.n) order by x.o), '[]') from (select st.name, st.sort_order o, count(*) n from public.student_enrollments e join public.students s on s.id = e.student_id
          join public.grades g on g.id = e.grade_id join public.stages st on st.id = g.stage_id where e.academic_year_id = v_y and e.status = 'enrolled' and s.branch_id = any (v_b) group by 1,2) x));
  end if;
  if public.has_permission('attendance_students','view') then
    j := j || (select jsonb_build_object('absent_today', count(*) filter (where a.status = 'absent'), 'late_today', count(*) filter (where a.status = 'late'), 'marked_today', count(*)) from public.student_attendance a join public.students s on s.id = a.student_id where a.att_date = current_date and s.branch_id = any (v_b))
      || jsonb_build_object('exit_pending', (select count(*) from public.exit_permits p join public.students s on s.id = p.student_id where p.status = 'pending' and s.branch_id = any (v_b)));
  end if;
  if public.has_permission('admissions','view') then j := j || jsonb_build_object('admissions_new', (select count(*) from public.admission_applications where status in ('new','under_review') and branch_id = any (v_b))); end if;
  if public.has_permission('fees','view') then
    j := j || (select jsonb_build_object('fees_net', coalesce(sum(net_amount),0), 'fees_paid', coalesce(sum(paid_amount),0), 'fees_overdue', coalesce(sum(net_amount - paid_amount) filter (where due_date < current_date and status in ('open','partial')),0),
        'due_30', coalesce(sum(net_amount - paid_amount) filter (where due_date between current_date and current_date + 30 and status in ('open','partial')),0),
        'to_recognize', count(*) filter (where recognized_at is null and due_date <= current_date))
        from public.student_fee_charges where academic_year_id = v_y and status <> 'cancelled' and branch_id = any (v_b))
      || jsonb_build_object('discounts_pending', (select count(*) from public.student_discounts d join public.students s on s.id = d.student_id where d.status = 'pending' and s.branch_id = any (v_b)),
      'months', (select coalesce(jsonb_agg(jsonb_build_object('m', to_char(m, 'YYYY-MM'), 'paid', (select coalesce(sum(fp.amount),0) from public.fee_payments fp join public.student_fee_charges c on c.id = fp.charge_id where c.branch_id = any (v_b) and fp.paid_at >= m and fp.paid_at < m + interval '1 month')) order by m), '[]')
          from generate_series(date_trunc('month', current_date) - interval '5 months', date_trunc('month', current_date), interval '1 month') m));
  end if;
  return j;
end $$;

-- ───────── البوابة ─────────
create or replace function public.my_portal() returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('kind', p.kind, 'guardian_id', p.guardian_id, 'student_id', p.student_id,
           'name', coalesce((select c.name from public.guardians g join public.customers c on c.id = g.customer_id where g.id = p.guardian_id), (select full_name from public.students where id = p.student_id)),
           'school', (select jsonb_build_object('name', name, 'logo_url', logo_url, 'phone', phone) from public.company_profile order by created_at limit 1),
           'year_id', (select id from public.academic_years where is_current))
    from public.portal_accounts p where p.user_id = auth.uid() and p.is_active and p.kind in ('guardian','student') and public.internal_module_on('students')
$$;

revoke all on function public.internal_guardian(jsonb) from public, anon, authenticated;
revoke all on function public.update_guardian(uuid,jsonb), public.register_student(jsonb), public.withdraw_student(uuid,date,text,text), public.seed_school_defaults(jsonb), public.fn_import_students(jsonb,uuid,uuid,boolean),
  public.save_attendance(uuid,date,jsonb), public.unpublish_term_results(uuid,text), public.term_readiness(uuid), public.school_dashboard(uuid), public.my_portal() from public, anon;
grant execute on function public.update_guardian(uuid,jsonb), public.register_student(jsonb), public.withdraw_student(uuid,date,text,text), public.seed_school_defaults(jsonb), public.fn_import_students(jsonb,uuid,uuid,boolean),
  public.save_attendance(uuid,date,jsonb), public.unpublish_term_results(uuid,text), public.term_readiness(uuid), public.school_dashboard(uuid), public.my_portal() to authenticated, service_role;
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id from public.roles r join public.permissions p on (r.code, p.module, p.action) in (('student_affairs','certificates','create'),('academic_deputy','attendance_students','create'),('academic_deputy','students','update'),
  ('fees_accountant','students','view'),('transport_supervisor','guardians','view')) on conflict do nothing;

-- أسماء الموظفين فقط (بلا رواتب ولا هواتف) لشاشات الجدول والشعب
create or replace function public.staff_names() returns table (id uuid, name text, is_teacher boolean, weekly_load int) language sql stable security definer set search_path = public as $$
  select e.id, e.full_name, exists (select 1 from public.profiles p join public.roles r on r.id = p.role_id where p.employee_id = e.id and r.code = 'teacher') or tp.employee_id is not null, tp.weekly_load
    from public.employees e left join public.teacher_profiles tp on tp.employee_id = e.id
   where public.is_active_user() and e.status = 'active' order by e.full_name
$$;
revoke all on function public.staff_names() from public, anon; grant execute on function public.staff_names() to authenticated, service_role;
