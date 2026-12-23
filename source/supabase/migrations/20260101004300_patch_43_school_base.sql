-- patch_43: أقسام المدارس: الجداول والدوال والسياسات والأدوار (تبقى موقوفة حتى يُختار نشاط «مدارس» في patch_44)
set local lock_timeout = '10s';
set check_function_bodies = off;   -- الدوال تشير إلى بعضها، فتُفحص عند التشغيل

create sequence public.certificate_no_seq;
create sequence public.student_no_seq;
create table public.academic_years (
  id uuid default gen_random_uuid() not null,
  name text not null,
  start_date date not null,
  end_date date not null,
  fiscal_year_id uuid,
  status text default 'planned'::text not null,
  is_current boolean default false not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.academic_years enable row level security;
create table public.achievements (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  student_id uuid not null,
  kind text default 'excellence'::text not null,
  title text not null,
  awarded_at date default CURRENT_DATE not null,
  note text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.achievements enable row level security;
create table public.activities (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  branch_id uuid not null,
  name text not null,
  kind text default 'club'::text not null,
  event_date date,
  fee_amount numeric default 0 not null,
  supervisor_employee_id uuid,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.activities enable row level security;
create table public.activity_participants (
  id uuid default gen_random_uuid() not null,
  activity_id uuid not null,
  student_id uuid not null,
  status text default 'registered'::text not null,
  consent_signed boolean default false not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.activity_participants enable row level security;
create table public.admission_applications (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  branch_id uuid not null,
  grade_id uuid not null,
  applicant_name text not null,
  gender text,
  birth_date date,
  guardian_name text not null,
  guardian_phone text not null,
  guardian_national_id text,
  status text default 'new'::text not null,
  test_score numeric,
  decision_note text,
  documents jsonb default '[]'::jsonb not null,
  student_id uuid,
  submitted_at timestamp with time zone default now() not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.admission_applications enable row level security;
create table public.assessment_types (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  grade_id uuid,
  name text not null,
  kind text default 'coursework'::text not null,
  weight numeric not null,
  max_score numeric default 100 not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.assessment_types enable row level security;
create table public.assignment_submissions (
  id uuid default gen_random_uuid() not null,
  assignment_id uuid not null,
  student_id uuid not null,
  submitted_at timestamp with time zone default now() not null,
  file_url text,
  answer_text text,
  score numeric,
  feedback text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.assignment_submissions enable row level security;
create table public.assignments (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  section_id uuid not null,
  subject_id uuid not null,
  teacher_id uuid not null,
  title text not null,
  description text,
  due_date date,
  attachment_url text,
  published_at timestamp with time zone,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.assignments enable row level security;
create table public.behavior_incidents (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  student_id uuid not null,
  incident_date date default CURRENT_DATE not null,
  category text not null,
  severity text default 'minor'::text not null,
  description text,
  action_taken text,
  warning_level integer default 0 not null,
  guardian_notified boolean default false not null,
  reported_by uuid,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.behavior_incidents enable row level security;
create table public.bus_maintenance (
  id uuid default gen_random_uuid() not null,
  bus_id uuid not null,
  maint_date date default CURRENT_DATE not null,
  kind text default 'routine'::text not null,
  cost numeric default 0 not null,
  description text,
  expense_id uuid,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.bus_maintenance enable row level security;
create table public.bus_routes (
  id uuid default gen_random_uuid() not null,
  branch_id uuid not null,
  name text not null,
  bus_id uuid,
  depart_time time without time zone,
  return_time time without time zone,
  monthly_fee numeric default 0 not null,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.bus_routes enable row level security;
create table public.bus_staff (
  id uuid default gen_random_uuid() not null,
  bus_id uuid not null,
  employee_id uuid not null,
  role text not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.bus_staff enable row level security;
create table public.buses (
  id uuid default gen_random_uuid() not null,
  branch_id uuid not null,
  plate_no text not null,
  model text,
  capacity integer default 30 not null,
  insurance_expiry date,
  license_expiry date,
  status text default 'active'::text not null,
  cost_center_id uuid,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.buses enable row level security;
create table public.certificates (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  term_id uuid,
  student_id uuid not null,
  kind text default 'term'::text not null,
  serial_no text default (('C'::text || to_char(now(), 'YY'::text)) || lpad((nextval('public.certificate_no_seq'::regclass))::text, 6, '0'::text)) not null,
  qr_token text default encode(extensions.gen_random_bytes(16), 'hex'::text) not null,
  issued_at timestamp with time zone default now() not null,
  issued_by uuid,
  signed_by text,
  pdf_url text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.certificates enable row level security;
create table public.clinic_health_records (
  student_id uuid not null,
  blood_type text,
  chronic_conditions text,
  allergies text,
  emergency_contact text,
  notes text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.clinic_health_records enable row level security;
create table public.clinic_visits (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  student_id uuid not null,
  visit_at timestamp with time zone default now() not null,
  complaint text,
  treatment text,
  medication_given text,
  sent_home boolean default false not null,
  nurse_employee_id uuid,
  guardian_notified boolean default false not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.clinic_visits enable row level security;
create table public.discount_policies (
  id uuid default gen_random_uuid() not null,
  name text not null,
  kind text not null,
  pct numeric default 0 not null,
  fixed_amount numeric default 0 not null,
  applies_to_fee_kind text,
  sibling_order integer,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.discount_policies enable row level security;
create table public.enrollment_moves (
  id uuid default gen_random_uuid() not null,
  enrollment_id uuid not null,
  from_section_id uuid,
  to_section_id uuid,
  moved_at date default CURRENT_DATE not null,
  reason text,
  created_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.enrollment_moves enable row level security;
create table public.exit_permits (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  student_id uuid not null,
  permit_date date default CURRENT_DATE not null,
  leave_time time without time zone,
  reason text,
  requested_by_guardian boolean default false not null,
  status text default 'pending'::text not null,
  approved_by uuid,
  approved_at timestamp with time zone,
  guardian_notified_at timestamp with time zone,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.exit_permits enable row level security;
create table public.fee_payments (
  id uuid default gen_random_uuid() not null,
  charge_id uuid not null,
  voucher_id uuid not null,
  amount numeric not null,
  paid_at date default CURRENT_DATE not null,
  created_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.fee_payments enable row level security;
create table public.fee_plan_items (
  id uuid default gen_random_uuid() not null,
  plan_id uuid not null,
  fee_type_id uuid not null,
  amount numeric not null,
  installments_count integer default 1 not null,
  first_due_date date not null,
  interval_months integer default 1 not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.fee_plan_items enable row level security;
create table public.fee_plans (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  grade_id uuid not null,
  track text default 'general'::text not null,
  name text not null,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.fee_plans enable row level security;
create table public.fee_types (
  id uuid default gen_random_uuid() not null,
  code text not null,
  name text not null,
  kind text not null,
  revenue_account_id uuid,
  product_id uuid,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.fee_types enable row level security;
create table public.grade_scales (
  id uuid default gen_random_uuid() not null,
  name text default 'default'::text not null,
  min_pct numeric not null,
  max_pct numeric not null,
  letter text not null,
  points numeric,
  remark text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.grade_scales enable row level security;
create table public.grade_subjects (
  id uuid default gen_random_uuid() not null,
  grade_id uuid not null,
  subject_id uuid not null,
  weekly_periods integer default 4 not null,
  max_score numeric default 100 not null,
  min_score numeric default 50 not null,
  is_core boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.grade_subjects enable row level security;
create table public.grades (
  id uuid default gen_random_uuid() not null,
  stage_id uuid not null,
  name text not null,
  sort_order integer default 0 not null,
  next_grade_id uuid,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.grades enable row level security;
create table public.guardian_pledges (
  id uuid default gen_random_uuid() not null,
  incident_id uuid,
  student_id uuid not null,
  pledge_text text not null,
  signed_at date,
  signed_by_name text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.guardian_pledges enable row level security;
create table public.guardians (
  id uuid default gen_random_uuid() not null,
  customer_id uuid not null,
  national_id text,
  relation text default 'father'::text not null,
  job text,
  phone2 text,
  email text,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.guardians enable row level security;
create table public.library_books (
  id uuid default gen_random_uuid() not null,
  branch_id uuid not null,
  isbn text,
  title text not null,
  author text,
  category text,
  copies_total integer default 1 not null,
  copies_available integer default 1 not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.library_books enable row level security;
create table public.library_loans (
  id uuid default gen_random_uuid() not null,
  book_id uuid not null,
  student_id uuid,
  employee_id uuid,
  loaned_at date default CURRENT_DATE not null,
  due_date date not null,
  returned_at date,
  status text default 'out'::text not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.library_loans enable row level security;
create table public.marks (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  term_id uuid not null,
  student_id uuid not null,
  section_id uuid not null,
  subject_id uuid not null,
  assessment_type_id uuid not null,
  score numeric not null,
  status text default 'draft'::text not null,
  entered_by uuid,
  approved_by uuid,
  approved_at timestamp with time zone,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.marks enable row level security;
create table public.message_outbox (
  id uuid default gen_random_uuid() not null,
  channel text not null,
  to_phone text,
  guardian_id uuid,
  student_id uuid,
  template_code text,
  body text not null,
  status text default 'queued'::text not null,
  provider_ref text,
  event_type text,
  event_id uuid,
  dedupe_day date default CURRENT_DATE not null,
  queued_at timestamp with time zone default now() not null,
  sent_at timestamp with time zone,
  error text,
  created_by uuid);
alter table public.message_outbox enable row level security;
create table public.message_templates (
  id uuid default gen_random_uuid() not null,
  code text not null,
  channel text default 'sms'::text not null,
  body text not null,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.message_templates enable row level security;
create table public.periods (
  id uuid default gen_random_uuid() not null,
  period_no integer not null,
  name text not null,
  start_time time without time zone not null,
  end_time time without time zone not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.periods enable row level security;
create table public.portal_accounts (
  id uuid default gen_random_uuid() not null,
  user_id uuid not null,
  kind text not null,
  guardian_id uuid,
  student_id uuid,
  employee_id uuid,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.portal_accounts enable row level security;
create table public.rooms (
  id uuid default gen_random_uuid() not null,
  branch_id uuid not null,
  name text not null,
  kind text default 'classroom'::text not null,
  capacity integer,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.rooms enable row level security;
create table public.route_stops (
  id uuid default gen_random_uuid() not null,
  route_id uuid not null,
  stop_no integer not null,
  name text not null,
  area text,
  pickup_time time without time zone,
  dropoff_time time without time zone,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.route_stops enable row level security;
create table public.sections (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  grade_id uuid not null,
  branch_id uuid not null,
  name text not null,
  capacity integer default 30 not null,
  homeroom_teacher_id uuid,
  room_id uuid,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.sections enable row level security;
create table public.stages (
  id uuid default gen_random_uuid() not null,
  code text not null,
  name text not null,
  sort_order integer default 0 not null,
  cost_center_id uuid,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.stages enable row level security;
create table public.student_attendance (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  student_id uuid not null,
  section_id uuid not null,
  att_date date default CURRENT_DATE not null,
  period_id uuid,
  status text not null,
  note text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.student_attendance enable row level security;
create table public.student_discounts (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  student_id uuid not null,
  policy_id uuid,
  pct numeric default 0 not null,
  fixed_amount numeric default 0 not null,
  applies_to_fee_kind text,
  note text,
  status text default 'pending'::text not null,
  approved_by uuid,
  approved_at timestamp with time zone,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.student_discounts enable row level security;
create table public.student_documents (
  id uuid default gen_random_uuid() not null,
  student_id uuid not null,
  doc_type text not null,
  file_url text not null,
  note text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.student_documents enable row level security;
create table public.student_enrollments (
  id uuid default gen_random_uuid() not null,
  student_id uuid not null,
  academic_year_id uuid not null,
  grade_id uuid not null,
  section_id uuid,
  status text default 'enrolled'::text not null,
  enrolled_at date default CURRENT_DATE not null,
  ended_at date,
  note text,
  promoted_to_enrollment_id uuid,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.student_enrollments enable row level security;
create table public.student_fee_charges (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  enrollment_id uuid not null,
  student_id uuid not null,
  guardian_id uuid not null,
  fee_type_id uuid not null,
  branch_id uuid not null,
  cost_center_id uuid,
  installment_no integer default 1 not null,
  installments_total integer default 1 not null,
  due_date date not null,
  gross_amount numeric not null,
  discount_amount numeric default 0 not null,
  net_amount numeric generated always as ((gross_amount - discount_amount)) stored,
  paid_amount numeric default 0 not null,
  status text default 'open'::text not null,
  journal_entry_id uuid,
  description text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.student_fee_charges enable row level security;
create table public.student_transport (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  student_id uuid not null,
  route_id uuid not null,
  stop_id uuid,
  direction text default 'both'::text not null,
  fee_amount numeric default 0 not null,
  status text default 'active'::text not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.student_transport enable row level security;
create table public.students (
  id uuid default gen_random_uuid() not null,
  student_no text default ('S'::text || lpad((nextval('public.student_no_seq'::regclass))::text, 6, '0'::text)) not null,
  full_name text not null,
  gender text not null,
  birth_date date,
  national_id text,
  nationality text,
  photo_url text,
  barcode text,
  branch_id uuid not null,
  guardian_id uuid not null,
  status text default 'active'::text not null,
  joined_date date default CURRENT_DATE not null,
  notes text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.students enable row level security;
create table public.subjects (
  id uuid default gen_random_uuid() not null,
  code text not null,
  name text not null,
  is_active boolean default true not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.subjects enable row level security;
create table public.substitutions (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  slot_id uuid not null,
  sub_date date not null,
  absent_teacher_id uuid not null,
  substitute_teacher_id uuid,
  reason text,
  status text default 'open'::text not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.substitutions enable row level security;
create table public.teacher_assignments (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  employee_id uuid not null,
  subject_id uuid not null,
  section_id uuid not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.teacher_assignments enable row level security;
create table public.teacher_period_adjustments (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  employee_id uuid not null,
  adj_date date default CURRENT_DATE not null,
  kind text not null,
  periods integer not null,
  rate numeric default 0 not null,
  amount numeric default 0 not null,
  status text default 'pending'::text not null,
  employee_adjustment_id uuid,
  note text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.teacher_period_adjustments enable row level security;
create table public.teacher_profiles (
  employee_id uuid not null,
  qualification text,
  specialization text,
  weekly_load integer default 24 not null,
  extra_period_rate numeric default 0 not null,
  substitute_period_rate numeric default 0 not null,
  absence_period_deduction numeric default 0 not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.teacher_profiles enable row level security;
create table public.term_results (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  term_id uuid not null,
  student_id uuid not null,
  section_id uuid not null,
  total numeric,
  max_total numeric,
  percentage numeric,
  grade_letter text,
  rank_in_section integer,
  rank_in_grade integer,
  result_status text default 'incomplete'::text not null,
  published_at timestamp with time zone,
  approved_by uuid,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.term_results enable row level security;
create table public.terms (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  name text not null,
  term_type text default 'first'::text not null,
  start_date date not null,
  end_date date not null,
  is_locked boolean default false not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.terms enable row level security;
create table public.timetable_slots (
  id uuid default gen_random_uuid() not null,
  academic_year_id uuid not null,
  section_id uuid not null,
  day_of_week integer not null,
  period_id uuid not null,
  subject_id uuid not null,
  teacher_id uuid,
  room_id uuid,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  created_by uuid);
alter table public.timetable_slots enable row level security;
alter table public.academic_years add constraint academic_years_pkey PRIMARY KEY (id);
alter table public.achievements add constraint achievements_pkey PRIMARY KEY (id);
alter table public.activities add constraint activities_pkey PRIMARY KEY (id);
alter table public.activity_participants add constraint activity_participants_pkey PRIMARY KEY (id);
alter table public.admission_applications add constraint admission_applications_pkey PRIMARY KEY (id);
alter table public.assessment_types add constraint assessment_types_pkey PRIMARY KEY (id);
alter table public.assignment_submissions add constraint assignment_submissions_pkey PRIMARY KEY (id);
alter table public.assignments add constraint assignments_pkey PRIMARY KEY (id);
alter table public.behavior_incidents add constraint behavior_incidents_pkey PRIMARY KEY (id);
alter table public.bus_maintenance add constraint bus_maintenance_pkey PRIMARY KEY (id);
alter table public.bus_routes add constraint bus_routes_pkey PRIMARY KEY (id);
alter table public.bus_staff add constraint bus_staff_pkey PRIMARY KEY (id);
alter table public.buses add constraint buses_pkey PRIMARY KEY (id);
alter table public.certificates add constraint certificates_pkey PRIMARY KEY (id);
alter table public.clinic_health_records add constraint clinic_health_records_pkey PRIMARY KEY (student_id);
alter table public.clinic_visits add constraint clinic_visits_pkey PRIMARY KEY (id);
alter table public.discount_policies add constraint discount_policies_pkey PRIMARY KEY (id);
alter table public.enrollment_moves add constraint enrollment_moves_pkey PRIMARY KEY (id);
alter table public.exit_permits add constraint exit_permits_pkey PRIMARY KEY (id);
alter table public.fee_payments add constraint fee_payments_pkey PRIMARY KEY (id);
alter table public.fee_plan_items add constraint fee_plan_items_pkey PRIMARY KEY (id);
alter table public.fee_plans add constraint fee_plans_pkey PRIMARY KEY (id);
alter table public.fee_types add constraint fee_types_pkey PRIMARY KEY (id);
alter table public.grade_scales add constraint grade_scales_pkey PRIMARY KEY (id);
alter table public.grade_subjects add constraint grade_subjects_pkey PRIMARY KEY (id);
alter table public.grades add constraint grades_pkey PRIMARY KEY (id);
alter table public.guardian_pledges add constraint guardian_pledges_pkey PRIMARY KEY (id);
alter table public.guardians add constraint guardians_pkey PRIMARY KEY (id);
alter table public.library_books add constraint library_books_pkey PRIMARY KEY (id);
alter table public.library_loans add constraint library_loans_pkey PRIMARY KEY (id);
alter table public.marks add constraint marks_pkey PRIMARY KEY (id);
alter table public.message_outbox add constraint message_outbox_pkey PRIMARY KEY (id);
alter table public.message_templates add constraint message_templates_pkey PRIMARY KEY (id);
alter table public.periods add constraint periods_pkey PRIMARY KEY (id);
alter table public.portal_accounts add constraint portal_accounts_pkey PRIMARY KEY (id);
alter table public.rooms add constraint rooms_pkey PRIMARY KEY (id);
alter table public.route_stops add constraint route_stops_pkey PRIMARY KEY (id);
alter table public.sections add constraint sections_pkey PRIMARY KEY (id);
alter table public.stages add constraint stages_pkey PRIMARY KEY (id);
alter table public.student_attendance add constraint student_attendance_pkey PRIMARY KEY (id);
alter table public.student_discounts add constraint student_discounts_pkey PRIMARY KEY (id);
alter table public.student_documents add constraint student_documents_pkey PRIMARY KEY (id);
alter table public.student_enrollments add constraint student_enrollments_pkey PRIMARY KEY (id);
alter table public.student_fee_charges add constraint student_fee_charges_pkey PRIMARY KEY (id);
alter table public.student_transport add constraint student_transport_pkey PRIMARY KEY (id);
alter table public.students add constraint students_pkey PRIMARY KEY (id);
alter table public.subjects add constraint subjects_pkey PRIMARY KEY (id);
alter table public.substitutions add constraint substitutions_pkey PRIMARY KEY (id);
alter table public.teacher_assignments add constraint teacher_assignments_pkey PRIMARY KEY (id);
alter table public.teacher_period_adjustments add constraint teacher_period_adjustments_pkey PRIMARY KEY (id);
alter table public.teacher_profiles add constraint teacher_profiles_pkey PRIMARY KEY (employee_id);
alter table public.term_results add constraint term_results_pkey PRIMARY KEY (id);
alter table public.terms add constraint terms_pkey PRIMARY KEY (id);
alter table public.timetable_slots add constraint timetable_slots_pkey PRIMARY KEY (id);
alter table public.academic_years add constraint academic_years_name_key UNIQUE (name);
alter table public.activity_participants add constraint activity_participants_activity_id_student_id_key UNIQUE (activity_id, student_id);
alter table public.assignment_submissions add constraint assignment_submissions_assignment_id_student_id_key UNIQUE (assignment_id, student_id);
alter table public.bus_staff add constraint bus_staff_bus_id_employee_id_role_key UNIQUE (bus_id, employee_id, role);
alter table public.buses add constraint buses_plate_no_key UNIQUE (plate_no);
alter table public.certificates add constraint certificates_qr_token_key UNIQUE (qr_token);
alter table public.certificates add constraint certificates_serial_no_key UNIQUE (serial_no);
alter table public.fee_plan_items add constraint fee_plan_items_plan_id_fee_type_id_key UNIQUE (plan_id, fee_type_id);
alter table public.fee_plans add constraint fee_plans_academic_year_id_grade_id_track_key UNIQUE (academic_year_id, grade_id, track);
alter table public.fee_types add constraint fee_types_code_key UNIQUE (code);
alter table public.grade_subjects add constraint grade_subjects_grade_id_subject_id_key UNIQUE (grade_id, subject_id);
alter table public.grades add constraint grades_stage_id_name_key UNIQUE (stage_id, name);
alter table public.guardians add constraint guardians_customer_id_key UNIQUE (customer_id);
alter table public.marks add constraint marks_student_id_subject_id_term_id_assessment_type_id_key UNIQUE (student_id, subject_id, term_id, assessment_type_id);
alter table public.message_templates add constraint message_templates_code_key UNIQUE (code);
alter table public.periods add constraint periods_period_no_key UNIQUE (period_no);
alter table public.portal_accounts add constraint portal_accounts_user_id_key UNIQUE (user_id);
alter table public.rooms add constraint rooms_branch_id_name_key UNIQUE (branch_id, name);
alter table public.route_stops add constraint route_stops_route_id_stop_no_key UNIQUE (route_id, stop_no);
alter table public.sections add constraint sections_academic_year_id_branch_id_grade_id_name_key UNIQUE (academic_year_id, branch_id, grade_id, name);
alter table public.stages add constraint stages_code_key UNIQUE (code);
alter table public.student_enrollments add constraint student_enrollments_student_id_academic_year_id_key UNIQUE (student_id, academic_year_id);
alter table public.student_transport add constraint student_transport_academic_year_id_student_id_key UNIQUE (academic_year_id, student_id);
alter table public.students add constraint students_barcode_key UNIQUE (barcode);
alter table public.students add constraint students_student_no_key UNIQUE (student_no);
alter table public.subjects add constraint subjects_code_key UNIQUE (code);
alter table public.substitutions add constraint substitutions_slot_id_sub_date_key UNIQUE (slot_id, sub_date);
alter table public.teacher_assignments add constraint teacher_assignments_academic_year_id_section_id_subject_id_key UNIQUE (academic_year_id, section_id, subject_id);
alter table public.term_results add constraint term_results_term_id_student_id_key UNIQUE (term_id, student_id);
alter table public.terms add constraint terms_academic_year_id_term_type_key UNIQUE (academic_year_id, term_type);
alter table public.timetable_slots add constraint timetable_slots_academic_year_id_section_id_day_of_week_per_key UNIQUE (academic_year_id, section_id, day_of_week, period_id);
alter table public.academic_years add constraint academic_years_check CHECK ((end_date > start_date));
alter table public.academic_years add constraint academic_years_status_check CHECK ((status = ANY (ARRAY['planned'::text, 'active'::text, 'closed'::text])));
alter table public.achievements add constraint achievements_kind_check CHECK ((kind = ANY (ARRAY['excellence'::text, 'reward'::text, 'award'::text])));
alter table public.activities add constraint activities_kind_check CHECK ((kind = ANY (ARRAY['club'::text, 'trip'::text, 'event'::text])));
alter table public.activity_participants add constraint activity_participants_status_check CHECK ((status = ANY (ARRAY['registered'::text, 'attended'::text, 'cancelled'::text])));
alter table public.admission_applications add constraint admission_applications_gender_check CHECK ((gender = ANY (ARRAY['male'::text, 'female'::text])));
alter table public.admission_applications add constraint admission_applications_status_check CHECK ((status = ANY (ARRAY['new'::text, 'under_review'::text, 'accepted'::text, 'rejected'::text, 'enrolled'::text])));
alter table public.assessment_types add constraint assessment_types_kind_check CHECK ((kind = ANY (ARRAY['coursework'::text, 'monthly'::text, 'final'::text, 'other'::text])));
alter table public.assessment_types add constraint assessment_types_max_score_check CHECK ((max_score > (0)::numeric));
alter table public.assessment_types add constraint assessment_types_weight_check CHECK (((weight > (0)::numeric) AND (weight <= (100)::numeric)));
alter table public.behavior_incidents add constraint behavior_incidents_severity_check CHECK ((severity = ANY (ARRAY['minor'::text, 'moderate'::text, 'serious'::text])));
alter table public.bus_routes add constraint bus_routes_monthly_fee_check CHECK ((monthly_fee >= (0)::numeric));
alter table public.bus_staff add constraint bus_staff_role_check CHECK ((role = ANY (ARRAY['driver'::text, 'supervisor'::text])));
alter table public.buses add constraint buses_status_check CHECK ((status = ANY (ARRAY['active'::text, 'maintenance'::text, 'retired'::text])));
alter table public.certificates add constraint certificates_kind_check CHECK ((kind = ANY (ARRAY['term'::text, 'annual'::text, 'transfer'::text])));
alter table public.discount_policies add constraint discount_policies_fixed_amount_check CHECK ((fixed_amount >= (0)::numeric));
alter table public.discount_policies add constraint discount_policies_kind_check CHECK ((kind = ANY (ARRAY['sibling'::text, 'scholarship'::text, 'excellence'::text, 'staff_child'::text, 'other'::text])));
alter table public.discount_policies add constraint discount_policies_pct_check CHECK (((pct >= (0)::numeric) AND (pct <= (100)::numeric)));
alter table public.exit_permits add constraint exit_permits_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text, 'used'::text])));
alter table public.fee_payments add constraint fee_payments_amount_check CHECK ((amount > (0)::numeric));
alter table public.fee_plan_items add constraint fee_plan_items_amount_check CHECK ((amount >= (0)::numeric));
alter table public.fee_plan_items add constraint fee_plan_items_installments_count_check CHECK (((installments_count >= 1) AND (installments_count <= 24)));
alter table public.fee_plan_items add constraint fee_plan_items_interval_months_check CHECK ((interval_months >= 1));
alter table public.fee_types add constraint fee_types_kind_check CHECK ((kind = ANY (ARRAY['tuition'::text, 'books'::text, 'uniform'::text, 'activities'::text, 'registration'::text, 'transport'::text, 'other'::text])));
alter table public.grade_scales add constraint grade_scales_check CHECK ((min_pct <= max_pct));
alter table public.grade_subjects add constraint grade_subjects_check CHECK ((min_score <= max_score));
alter table public.library_books add constraint library_books_check CHECK ((copies_available <= copies_total));
alter table public.library_books add constraint library_books_copies_available_check CHECK ((copies_available >= 0));
alter table public.library_books add constraint library_books_copies_total_check CHECK ((copies_total >= 0));
alter table public.library_loans add constraint library_loans_check CHECK (((student_id IS NOT NULL) <> (employee_id IS NOT NULL)));
alter table public.library_loans add constraint library_loans_status_check CHECK ((status = ANY (ARRAY['out'::text, 'returned'::text, 'lost'::text])));
alter table public.marks add constraint marks_score_check CHECK ((score >= (0)::numeric));
alter table public.marks add constraint marks_status_check CHECK ((status = ANY (ARRAY['draft'::text, 'submitted'::text, 'approved'::text, 'locked'::text])));
alter table public.message_outbox add constraint message_outbox_channel_check CHECK ((channel = ANY (ARRAY['sms'::text, 'whatsapp'::text, 'push'::text])));
alter table public.message_outbox add constraint message_outbox_status_check CHECK ((status = ANY (ARRAY['queued'::text, 'sent'::text, 'failed'::text, 'skipped'::text])));
alter table public.message_templates add constraint message_templates_channel_check CHECK ((channel = ANY (ARRAY['sms'::text, 'whatsapp'::text, 'push'::text])));
alter table public.periods add constraint periods_check CHECK ((end_time > start_time));
alter table public.portal_accounts add constraint portal_accounts_check CHECK ((((kind = 'guardian'::text) AND (guardian_id IS NOT NULL)) OR ((kind = 'student'::text) AND (student_id IS NOT NULL)) OR ((kind = 'teacher'::text) AND (employee_id IS NOT NULL))));
alter table public.portal_accounts add constraint portal_accounts_kind_check CHECK ((kind = ANY (ARRAY['guardian'::text, 'student'::text, 'teacher'::text])));
alter table public.rooms add constraint rooms_kind_check CHECK ((kind = ANY (ARRAY['classroom'::text, 'lab'::text, 'library'::text, 'hall'::text, 'other'::text])));
alter table public.student_attendance add constraint student_attendance_status_check CHECK ((status = ANY (ARRAY['present'::text, 'absent'::text, 'late'::text, 'excused'::text])));
alter table public.student_discounts add constraint student_discounts_fixed_amount_check CHECK ((fixed_amount >= (0)::numeric));
alter table public.student_discounts add constraint student_discounts_pct_check CHECK (((pct >= (0)::numeric) AND (pct <= (100)::numeric)));
alter table public.student_discounts add constraint student_discounts_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])));
alter table public.student_enrollments add constraint student_enrollments_status_check CHECK ((status = ANY (ARRAY['enrolled'::text, 'promoted'::text, 'repeated'::text, 'transferred'::text, 'withdrawn'::text, 'graduated'::text])));
alter table public.student_fee_charges add constraint student_fee_charges_check CHECK ((paid_amount <= (gross_amount - discount_amount)));
alter table public.student_fee_charges add constraint student_fee_charges_discount_amount_check CHECK ((discount_amount >= (0)::numeric));
alter table public.student_fee_charges add constraint student_fee_charges_gross_amount_check CHECK ((gross_amount >= (0)::numeric));
alter table public.student_fee_charges add constraint student_fee_charges_paid_amount_check CHECK ((paid_amount >= (0)::numeric));
alter table public.student_fee_charges add constraint student_fee_charges_status_check CHECK ((status = ANY (ARRAY['open'::text, 'partial'::text, 'paid'::text, 'cancelled'::text])));
alter table public.student_transport add constraint student_transport_direction_check CHECK ((direction = ANY (ARRAY['to'::text, 'from'::text, 'both'::text])));
alter table public.student_transport add constraint student_transport_status_check CHECK ((status = ANY (ARRAY['active'::text, 'stopped'::text])));
alter table public.students add constraint students_gender_check CHECK ((gender = ANY (ARRAY['male'::text, 'female'::text])));
alter table public.students add constraint students_status_check CHECK ((status = ANY (ARRAY['applicant'::text, 'active'::text, 'suspended'::text, 'withdrawn'::text, 'transferred'::text, 'graduated'::text])));
alter table public.substitutions add constraint substitutions_status_check CHECK ((status = ANY (ARRAY['open'::text, 'assigned'::text, 'done'::text, 'cancelled'::text])));
alter table public.teacher_period_adjustments add constraint teacher_period_adjustments_kind_check CHECK ((kind = ANY (ARRAY['extra'::text, 'substitute'::text, 'absent'::text])));
alter table public.teacher_period_adjustments add constraint teacher_period_adjustments_periods_check CHECK ((periods > 0));
alter table public.teacher_period_adjustments add constraint teacher_period_adjustments_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'applied'::text, 'cancelled'::text])));
alter table public.term_results add constraint term_results_result_status_check CHECK ((result_status = ANY (ARRAY['pass'::text, 'fail'::text, 'incomplete'::text, 'second_round'::text])));
alter table public.terms add constraint terms_check CHECK ((end_date > start_date));
alter table public.terms add constraint terms_term_type_check CHECK ((term_type = ANY (ARRAY['first'::text, 'second'::text, 'summer'::text])));
alter table public.timetable_slots add constraint timetable_slots_day_of_week_check CHECK (((day_of_week >= 0) AND (day_of_week <= 6)));
alter table public.academic_years add constraint academic_years_fiscal_year_id_fkey FOREIGN KEY (fiscal_year_id) REFERENCES public.fiscal_years(id);
alter table public.achievements add constraint achievements_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.achievements add constraint achievements_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.activities add constraint activities_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.activities add constraint activities_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);
alter table public.activities add constraint activities_supervisor_employee_id_fkey FOREIGN KEY (supervisor_employee_id) REFERENCES public.employees(id);
alter table public.activity_participants add constraint activity_participants_activity_id_fkey FOREIGN KEY (activity_id) REFERENCES public.activities(id) ON DELETE CASCADE;
alter table public.activity_participants add constraint activity_participants_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.admission_applications add constraint admission_applications_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.admission_applications add constraint admission_applications_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);
alter table public.admission_applications add constraint admission_applications_grade_id_fkey FOREIGN KEY (grade_id) REFERENCES public.grades(id);
alter table public.admission_applications add constraint admission_applications_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.assessment_types add constraint assessment_types_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.assessment_types add constraint assessment_types_grade_id_fkey FOREIGN KEY (grade_id) REFERENCES public.grades(id);
alter table public.assignment_submissions add constraint assignment_submissions_assignment_id_fkey FOREIGN KEY (assignment_id) REFERENCES public.assignments(id) ON DELETE CASCADE;
alter table public.assignment_submissions add constraint assignment_submissions_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.assignments add constraint assignments_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.assignments add constraint assignments_section_id_fkey FOREIGN KEY (section_id) REFERENCES public.sections(id) ON DELETE CASCADE;
alter table public.assignments add constraint assignments_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES public.subjects(id);
alter table public.assignments add constraint assignments_teacher_id_fkey FOREIGN KEY (teacher_id) REFERENCES public.employees(id);
alter table public.behavior_incidents add constraint behavior_incidents_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.behavior_incidents add constraint behavior_incidents_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.bus_maintenance add constraint bus_maintenance_bus_id_fkey FOREIGN KEY (bus_id) REFERENCES public.buses(id) ON DELETE CASCADE;
alter table public.bus_maintenance add constraint bus_maintenance_expense_id_fkey FOREIGN KEY (expense_id) REFERENCES public.expenses(id);
alter table public.bus_routes add constraint bus_routes_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);
alter table public.bus_routes add constraint bus_routes_bus_id_fkey FOREIGN KEY (bus_id) REFERENCES public.buses(id);
alter table public.bus_staff add constraint bus_staff_bus_id_fkey FOREIGN KEY (bus_id) REFERENCES public.buses(id) ON DELETE CASCADE;
alter table public.bus_staff add constraint bus_staff_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employees(id);
alter table public.buses add constraint buses_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);
alter table public.buses add constraint buses_cost_center_id_fkey FOREIGN KEY (cost_center_id) REFERENCES public.cost_centers(id);
alter table public.certificates add constraint certificates_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.certificates add constraint certificates_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.certificates add constraint certificates_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.terms(id);
alter table public.clinic_health_records add constraint clinic_health_records_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id) ON DELETE CASCADE;
alter table public.clinic_visits add constraint clinic_visits_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.clinic_visits add constraint clinic_visits_nurse_employee_id_fkey FOREIGN KEY (nurse_employee_id) REFERENCES public.employees(id);
alter table public.clinic_visits add constraint clinic_visits_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.enrollment_moves add constraint enrollment_moves_enrollment_id_fkey FOREIGN KEY (enrollment_id) REFERENCES public.student_enrollments(id) ON DELETE CASCADE;
alter table public.enrollment_moves add constraint enrollment_moves_from_section_id_fkey FOREIGN KEY (from_section_id) REFERENCES public.sections(id);
alter table public.enrollment_moves add constraint enrollment_moves_to_section_id_fkey FOREIGN KEY (to_section_id) REFERENCES public.sections(id);
alter table public.exit_permits add constraint exit_permits_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.exit_permits add constraint exit_permits_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.fee_payments add constraint fee_payments_charge_id_fkey FOREIGN KEY (charge_id) REFERENCES public.student_fee_charges(id);
alter table public.fee_payments add constraint fee_payments_voucher_id_fkey FOREIGN KEY (voucher_id) REFERENCES public.vouchers(id);
alter table public.fee_plan_items add constraint fee_plan_items_fee_type_id_fkey FOREIGN KEY (fee_type_id) REFERENCES public.fee_types(id);
alter table public.fee_plan_items add constraint fee_plan_items_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.fee_plans(id) ON DELETE CASCADE;
alter table public.fee_plans add constraint fee_plans_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.fee_plans add constraint fee_plans_grade_id_fkey FOREIGN KEY (grade_id) REFERENCES public.grades(id);
alter table public.fee_types add constraint fee_types_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.products(id);
alter table public.fee_types add constraint fee_types_revenue_account_id_fkey FOREIGN KEY (revenue_account_id) REFERENCES public.accounts(id);
alter table public.grade_subjects add constraint grade_subjects_grade_id_fkey FOREIGN KEY (grade_id) REFERENCES public.grades(id) ON DELETE CASCADE;
alter table public.grade_subjects add constraint grade_subjects_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES public.subjects(id);
alter table public.grades add constraint grades_next_grade_id_fkey FOREIGN KEY (next_grade_id) REFERENCES public.grades(id);
alter table public.grades add constraint grades_stage_id_fkey FOREIGN KEY (stage_id) REFERENCES public.stages(id);
alter table public.guardian_pledges add constraint guardian_pledges_incident_id_fkey FOREIGN KEY (incident_id) REFERENCES public.behavior_incidents(id) ON DELETE SET NULL;
alter table public.guardian_pledges add constraint guardian_pledges_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.guardians add constraint guardians_customer_id_fkey FOREIGN KEY (customer_id) REFERENCES public.customers(id);
alter table public.library_books add constraint library_books_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);
alter table public.library_loans add constraint library_loans_book_id_fkey FOREIGN KEY (book_id) REFERENCES public.library_books(id);
alter table public.library_loans add constraint library_loans_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employees(id);
alter table public.library_loans add constraint library_loans_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.marks add constraint marks_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.marks add constraint marks_assessment_type_id_fkey FOREIGN KEY (assessment_type_id) REFERENCES public.assessment_types(id);
alter table public.marks add constraint marks_section_id_fkey FOREIGN KEY (section_id) REFERENCES public.sections(id);
alter table public.marks add constraint marks_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.marks add constraint marks_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES public.subjects(id);
alter table public.marks add constraint marks_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.terms(id);
alter table public.message_outbox add constraint message_outbox_guardian_id_fkey FOREIGN KEY (guardian_id) REFERENCES public.guardians(id);
alter table public.message_outbox add constraint message_outbox_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.portal_accounts add constraint portal_accounts_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.rooms add constraint rooms_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);
alter table public.route_stops add constraint route_stops_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.bus_routes(id) ON DELETE CASCADE;
alter table public.sections add constraint sections_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.sections add constraint sections_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);
alter table public.sections add constraint sections_grade_id_fkey FOREIGN KEY (grade_id) REFERENCES public.grades(id);
alter table public.sections add constraint sections_homeroom_teacher_id_fkey FOREIGN KEY (homeroom_teacher_id) REFERENCES public.employees(id);
alter table public.sections add constraint sections_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.rooms(id);
alter table public.stages add constraint stages_cost_center_id_fkey FOREIGN KEY (cost_center_id) REFERENCES public.cost_centers(id);
alter table public.student_attendance add constraint student_attendance_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.student_attendance add constraint student_attendance_period_id_fkey FOREIGN KEY (period_id) REFERENCES public.periods(id);
alter table public.student_attendance add constraint student_attendance_section_id_fkey FOREIGN KEY (section_id) REFERENCES public.sections(id);
alter table public.student_attendance add constraint student_attendance_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.student_discounts add constraint student_discounts_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.student_discounts add constraint student_discounts_policy_id_fkey FOREIGN KEY (policy_id) REFERENCES public.discount_policies(id);
alter table public.student_discounts add constraint student_discounts_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.student_documents add constraint student_documents_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id) ON DELETE CASCADE;
alter table public.student_enrollments add constraint student_enrollments_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.student_enrollments add constraint student_enrollments_grade_id_fkey FOREIGN KEY (grade_id) REFERENCES public.grades(id);
alter table public.student_enrollments add constraint student_enrollments_promoted_to_enrollment_id_fkey FOREIGN KEY (promoted_to_enrollment_id) REFERENCES public.student_enrollments(id);
alter table public.student_enrollments add constraint student_enrollments_section_id_fkey FOREIGN KEY (section_id) REFERENCES public.sections(id);
alter table public.student_enrollments add constraint student_enrollments_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.student_fee_charges add constraint student_fee_charges_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.student_fee_charges add constraint student_fee_charges_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);
alter table public.student_fee_charges add constraint student_fee_charges_cost_center_id_fkey FOREIGN KEY (cost_center_id) REFERENCES public.cost_centers(id);
alter table public.student_fee_charges add constraint student_fee_charges_enrollment_id_fkey FOREIGN KEY (enrollment_id) REFERENCES public.student_enrollments(id);
alter table public.student_fee_charges add constraint student_fee_charges_fee_type_id_fkey FOREIGN KEY (fee_type_id) REFERENCES public.fee_types(id);
alter table public.student_fee_charges add constraint student_fee_charges_guardian_id_fkey FOREIGN KEY (guardian_id) REFERENCES public.guardians(id);
alter table public.student_fee_charges add constraint student_fee_charges_journal_entry_id_fkey FOREIGN KEY (journal_entry_id) REFERENCES public.journal_entries(id);
alter table public.student_fee_charges add constraint student_fee_charges_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.student_transport add constraint student_transport_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.student_transport add constraint student_transport_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.bus_routes(id);
alter table public.student_transport add constraint student_transport_stop_id_fkey FOREIGN KEY (stop_id) REFERENCES public.route_stops(id);
alter table public.student_transport add constraint student_transport_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.students add constraint students_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);
alter table public.students add constraint students_guardian_id_fkey FOREIGN KEY (guardian_id) REFERENCES public.guardians(id);
alter table public.substitutions add constraint substitutions_absent_teacher_id_fkey FOREIGN KEY (absent_teacher_id) REFERENCES public.employees(id);
alter table public.substitutions add constraint substitutions_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.substitutions add constraint substitutions_slot_id_fkey FOREIGN KEY (slot_id) REFERENCES public.timetable_slots(id) ON DELETE CASCADE;
alter table public.substitutions add constraint substitutions_substitute_teacher_id_fkey FOREIGN KEY (substitute_teacher_id) REFERENCES public.employees(id);
alter table public.teacher_assignments add constraint teacher_assignments_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.teacher_assignments add constraint teacher_assignments_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employees(id);
alter table public.teacher_assignments add constraint teacher_assignments_section_id_fkey FOREIGN KEY (section_id) REFERENCES public.sections(id) ON DELETE CASCADE;
alter table public.teacher_assignments add constraint teacher_assignments_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES public.subjects(id);
alter table public.teacher_period_adjustments add constraint teacher_period_adjustments_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.teacher_period_adjustments add constraint teacher_period_adjustments_employee_adjustment_id_fkey FOREIGN KEY (employee_adjustment_id) REFERENCES public.employee_adjustments(id);
alter table public.teacher_period_adjustments add constraint teacher_period_adjustments_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employees(id);
alter table public.teacher_profiles add constraint teacher_profiles_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employees(id) ON DELETE CASCADE;
alter table public.term_results add constraint term_results_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.term_results add constraint term_results_section_id_fkey FOREIGN KEY (section_id) REFERENCES public.sections(id);
alter table public.term_results add constraint term_results_student_id_fkey FOREIGN KEY (student_id) REFERENCES public.students(id);
alter table public.term_results add constraint term_results_term_id_fkey FOREIGN KEY (term_id) REFERENCES public.terms(id);
alter table public.terms add constraint terms_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id) ON DELETE CASCADE;
alter table public.timetable_slots add constraint timetable_slots_academic_year_id_fkey FOREIGN KEY (academic_year_id) REFERENCES public.academic_years(id);
alter table public.timetable_slots add constraint timetable_slots_period_id_fkey FOREIGN KEY (period_id) REFERENCES public.periods(id);
alter table public.timetable_slots add constraint timetable_slots_room_id_fkey FOREIGN KEY (room_id) REFERENCES public.rooms(id);
alter table public.timetable_slots add constraint timetable_slots_section_id_fkey FOREIGN KEY (section_id) REFERENCES public.sections(id) ON DELETE CASCADE;
alter table public.timetable_slots add constraint timetable_slots_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES public.subjects(id);
alter table public.timetable_slots add constraint timetable_slots_teacher_id_fkey FOREIGN KEY (teacher_id) REFERENCES public.employees(id);
CREATE UNIQUE INDEX academic_years_one_current ON public.academic_years USING btree (is_current) WHERE is_current;
CREATE INDEX enrollments_section_idx ON public.student_enrollments USING btree (section_id);
CREATE INDEX fee_charges_guardian_due ON public.student_fee_charges USING btree (guardian_id, due_date);
CREATE INDEX fee_charges_student ON public.student_fee_charges USING btree (student_id, academic_year_id);
CREATE INDEX marks_section_subject ON public.marks USING btree (section_id, subject_id, term_id);
CREATE UNIQUE INDEX message_outbox_dedupe ON public.message_outbox USING btree (event_type, event_id, template_code, dedupe_day) WHERE (event_id IS NOT NULL);
CREATE INDEX message_outbox_status ON public.message_outbox USING btree (status, queued_at);
CREATE INDEX student_attendance_section_date ON public.student_attendance USING btree (section_id, att_date);
CREATE UNIQUE INDEX student_attendance_unique ON public.student_attendance USING btree (student_id, att_date, COALESCE(period_id, '00000000-0000-0000-0000-000000000000'::uuid));
CREATE INDEX students_branch_idx ON public.students USING btree (branch_id);
CREATE INDEX students_guardian_idx ON public.students USING btree (guardian_id);
CREATE UNIQUE INDEX timetable_room_conflict ON public.timetable_slots USING btree (academic_year_id, room_id, day_of_week, period_id) WHERE (room_id IS NOT NULL);
CREATE UNIQUE INDEX timetable_teacher_conflict ON public.timetable_slots USING btree (academic_year_id, teacher_id, day_of_week, period_id) WHERE (teacher_id IS NOT NULL);
CREATE OR REPLACE FUNCTION public.accept_admission(p_app uuid, p_section uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare a public.admission_applications%rowtype; v_g uuid; v_s uuid; v_e uuid;
begin
  if not public.has_permission('admissions','update') then raise exception 'FORBIDDEN'; end if;
  select * into a from public.admission_applications where id = p_app for update;
  if not found then raise exception 'APPLICATION_NOT_FOUND'; end if;
  if a.status = 'enrolled' then raise exception 'ALREADY_ENROLLED'; end if;
  if not public.can_access_branch(a.branch_id) then raise exception 'FORBIDDEN_BRANCH'; end if;
  select g.id into v_g from public.guardians g where a.guardian_national_id is not null and g.national_id = a.guardian_national_id limit 1;
  if v_g is null then
    v_g := public.create_guardian(jsonb_build_object('name', a.guardian_name, 'phone', a.guardian_phone, 'national_id', a.guardian_national_id));
  end if;
  insert into public.students (full_name, gender, birth_date, branch_id, guardian_id)
  values (a.applicant_name, coalesce(a.gender,'male'), a.birth_date, a.branch_id, v_g) returning id into v_s;
  insert into public.student_enrollments (student_id, academic_year_id, grade_id, section_id) values (v_s, a.academic_year_id, a.grade_id, p_section) returning id into v_e;
  update public.admission_applications set status = 'enrolled', student_id = v_s where id = p_app;
  return v_e;
end $function$;
CREATE OR REPLACE FUNCTION public.apply_teacher_adjustments(p_from date, p_to date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; v_adj uuid; v_n int := 0;
begin
  if auth.uid() is not null and not public.has_permission('payroll','create') then raise exception 'FORBIDDEN'; end if;
  for r in select * from public.teacher_period_adjustments where status = 'approved' and adj_date between p_from and p_to and amount > 0 loop
    insert into public.employee_adjustments (employee_id, adj_type, amount, adj_date, reason, source_ref)
    values (r.employee_id, case when r.kind = 'absent' then 'deduction' else 'bonus' end::public.adjustment_type, r.amount, r.adj_date,
            case r.kind when 'extra' then 'حصص إضافية' when 'substitute' then 'حصص بديلة' else 'غياب عن الحصص' end || ' (' || r.periods || ')', 'tpa:' || r.id)
    returning id into v_adj;
    update public.teacher_period_adjustments set status = 'applied', employee_adjustment_id = v_adj where id = r.id;
    v_n := v_n + 1;
  end loop;
  return v_n;
end $function$;
CREATE OR REPLACE FUNCTION public.cancel_fee_charge(p_charge uuid, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.student_fee_charges%rowtype;
begin
  if auth.uid() is not null and not public.has_permission('fees','cancel') then raise exception 'FORBIDDEN'; end if;
  select * into c from public.student_fee_charges where id = p_charge for update;
  if not found then raise exception 'CHARGE_NOT_FOUND'; end if;
  if c.paid_amount > 0 then raise exception 'CHARGE_HAS_PAYMENTS'; end if;
  if c.journal_entry_id is not null then perform public.internal_reverse_je(c.journal_entry_id, current_date, coalesce(p_reason, 'إلغاء استحقاق رسوم')); end if;
  update public.student_fee_charges set status = 'cancelled' where id = p_charge;
end $function$;
CREATE OR REPLACE FUNCTION public.compute_term_results(p_term uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_year uuid; v_n int;
begin
  if auth.uid() is not null and not public.has_permission('marks','approve') then raise exception 'FORBIDDEN'; end if;
  select academic_year_id into v_year from public.terms where id = p_term;
  if v_year is null then raise exception 'TERM_NOT_FOUND'; end if;
  with base as (
    select e.student_id, e.section_id, e.grade_id, gs.subject_id, gs.max_score, gs.min_score,
      (select count(*) from public.assessment_types at where at.academic_year_id = v_year and (at.grade_id is null or at.grade_id = e.grade_id)) n_expected,
      (select count(*) from public.marks m where m.student_id = e.student_id and m.subject_id = gs.subject_id and m.term_id = p_term and m.status in ('approved','locked')) n_have,
      (select coalesce(sum(m.score / at.max_score * at.weight), 0) from public.marks m join public.assessment_types at on at.id = m.assessment_type_id
        where m.student_id = e.student_id and m.subject_id = gs.subject_id and m.term_id = p_term and m.status in ('approved','locked')) pct_sub
    from public.student_enrollments e join public.grade_subjects gs on gs.grade_id = e.grade_id
    where e.academic_year_id = v_year and e.section_id is not null and e.status = 'enrolled'
  ), subj as (select *, round(pct_sub / 100 * max_score, 2) final_score from base),
  agg as (
    select student_id, section_id, grade_id, sum(final_score) total, sum(max_score) max_total,
           bool_or(n_have < n_expected or n_expected = 0) incomplete,
           count(*) filter (where final_score < min_score) fails
      from subj group by 1,2,3
  ), scored as (select *, case when max_total > 0 then round(total / max_total * 100, 2) end pct from agg)
  insert into public.term_results (academic_year_id, term_id, student_id, section_id, total, max_total, percentage, grade_letter,
                                   rank_in_section, rank_in_grade, result_status)
  select v_year, p_term, student_id, section_id, total, max_total, pct,
         (select gsc.letter from public.grade_scales gsc where scored.pct between gsc.min_pct and gsc.max_pct order by gsc.min_pct desc limit 1),
         rank() over (partition by section_id order by total desc), rank() over (partition by grade_id order by total desc),
         case when incomplete then 'incomplete' when fails = 0 then 'pass' when fails <= 2 then 'second_round' else 'fail' end
    from scored
  on conflict (term_id, student_id) do update set
    section_id = excluded.section_id, total = excluded.total, max_total = excluded.max_total, percentage = excluded.percentage,
    grade_letter = excluded.grade_letter, rank_in_section = excluded.rank_in_section, rank_in_grade = excluded.rank_in_grade,
    result_status = excluded.result_status, updated_at = now()
    where public.term_results.published_at is null;
  get diagnostics v_n = row_count;
  return v_n;
end $function$;
CREATE OR REPLACE FUNCTION public.create_guardian(p jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_cu uuid; v_g uuid;
begin
  if not public.has_permission('guardians','create') then raise exception 'FORBIDDEN'; end if;
  if coalesce(trim(p ->> 'name'),'') = '' then raise exception 'NAME_REQUIRED'; end if;
  insert into public.customers (name, phone, address, opening_balance, notes)
  values (trim(p ->> 'name'), nullif(p ->> 'phone',''), nullif(p ->> 'address',''), coalesce(nullif(p ->> 'opening_balance','')::numeric, 0), nullif(p ->> 'notes',''))
  returning id into v_cu;
  insert into public.guardians (customer_id, national_id, relation, job, phone2, email)
  values (v_cu, nullif(p ->> 'national_id',''), coalesce(nullif(p ->> 'relation',''), 'father'), nullif(p ->> 'job',''), nullif(p ->> 'phone2',''), nullif(p ->> 'email',''))
  returning id into v_g;
  return v_g;
end $function$;
CREATE OR REPLACE FUNCTION public.generate_student_charges(p_enrollment uuid, p_track text DEFAULT 'general'::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare e public.student_enrollments%rowtype; v_plan uuid; it record; v_disc numeric; v_n int := 0;
begin
  if auth.uid() is not null and not public.has_permission('fees','create') then raise exception 'FORBIDDEN'; end if;
  select * into e from public.student_enrollments where id = p_enrollment;
  if not found then raise exception 'ENROLLMENT_NOT_FOUND'; end if;
  if exists (select 1 from public.student_fee_charges where enrollment_id = p_enrollment and status <> 'cancelled' and fee_type_id in
       (select fee_type_id from public.fee_plan_items i join public.fee_plans p on p.id = i.plan_id where p.academic_year_id = e.academic_year_id and p.grade_id = e.grade_id and p.track = p_track)) then
    raise exception 'CHARGES_EXIST';
  end if;
  select id into v_plan from public.fee_plans where academic_year_id = e.academic_year_id and grade_id = e.grade_id and track = p_track and is_active;
  if v_plan is null then raise exception 'FEE_PLAN_NOT_FOUND'; end if;
  for it in select i.*, ft.kind from public.fee_plan_items i join public.fee_types ft on ft.id = i.fee_type_id where i.plan_id = v_plan loop
    v_disc := public.internal_discount_for(e.student_id, e.academic_year_id, it.kind, it.amount);
    v_n := v_n + public.internal_create_charges(p_enrollment, it.fee_type_id, it.amount, it.installments_count, it.first_due_date, it.interval_months, v_disc);
  end loop;
  return v_n;
end $function$;
CREATE OR REPLACE FUNCTION public.internal_create_charges(p_enrollment uuid, p_fee_type uuid, p_amount numeric, p_n integer, p_first date, p_interval integer, p_discount numeric, p_desc text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare e public.student_enrollments%rowtype; s public.students%rowtype; sec public.sections%rowtype; v_cc uuid; v_branch uuid;
        i int; v_g numeric; v_d numeric; v_gsum numeric := 0; v_dsum numeric := 0; v_id uuid;
begin
  select * into e from public.student_enrollments where id = p_enrollment;
  select * into s from public.students where id = e.student_id;
  select * into sec from public.sections where id = e.section_id;
  v_branch := coalesce(sec.branch_id, s.branch_id);
  select st.cost_center_id into v_cc from public.grades gr join public.stages st on st.id = gr.stage_id where gr.id = e.grade_id;
  for i in 1..p_n loop
    if i < p_n then v_g := round(p_amount / p_n, 3); v_d := round(p_discount / p_n, 3);
    else v_g := p_amount - v_gsum; v_d := p_discount - v_dsum; end if;
    v_gsum := v_gsum + v_g; v_dsum := v_dsum + v_d;
    continue when v_g = 0;
    insert into public.student_fee_charges (academic_year_id, enrollment_id, student_id, guardian_id, fee_type_id, branch_id, cost_center_id,
        installment_no, installments_total, due_date, gross_amount, discount_amount, description)
    values (e.academic_year_id, e.id, s.id, s.guardian_id, p_fee_type, v_branch, v_cc, i, p_n,
        (p_first + make_interval(months => (i - 1) * p_interval))::date, v_g, least(v_d, v_g),
        coalesce(p_desc, (select name from public.fee_types where id = p_fee_type)))
    returning id into v_id;
    perform public.post_fee_charge(v_id);
  end loop;
  return p_n;
end $function$;
CREATE OR REPLACE FUNCTION public.internal_discount_for(p_student uuid, p_year uuid, p_kind text, p_amount numeric)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_pct numeric := 0; v_fix numeric := 0; v_rank int; v_sib numeric := 0; v_guardian uuid;
begin
  select coalesce(sum(pct),0), coalesce(sum(fixed_amount),0) into v_pct, v_fix from public.student_discounts d
   where d.student_id = p_student and d.academic_year_id = p_year and d.status = 'approved'
     and (d.applies_to_fee_kind is null or d.applies_to_fee_kind = p_kind);
  select guardian_id into v_guardian from public.students where id = p_student;
  select count(*) + 1 into v_rank from public.students s2 join public.student_enrollments e2 on e2.student_id = s2.id and e2.academic_year_id = p_year and e2.status = 'enrolled'
   where s2.guardian_id = v_guardian and s2.student_no < (select student_no from public.students where id = p_student);
  select coalesce(max(pct),0) into v_sib from public.discount_policies
   where kind = 'sibling' and is_active and coalesce(sibling_order,2) <= v_rank and (applies_to_fee_kind is null or applies_to_fee_kind = p_kind);
  return least(p_amount, round(p_amount * least(100, v_pct + v_sib) / 100 + v_fix, 3));
end $function$;
CREATE OR REPLACE FUNCTION public.internal_queue_message(p_code text, p_guardian uuid, p_student uuid, p_event_type text, p_event uuid, p_vars jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare t public.message_templates%rowtype; v_phone text; v_body text; k text;
begin
  select * into t from public.message_templates where code = p_code and is_active;
  if not found then return; end if;
  select cu.phone into v_phone from public.guardians g join public.customers cu on cu.id = g.customer_id where g.id = p_guardian;
  v_body := t.body;
  for k in select jsonb_object_keys(p_vars) loop v_body := replace(v_body, '{' || k || '}', coalesce(p_vars ->> k, '')); end loop;
  insert into public.message_outbox (channel, to_phone, guardian_id, student_id, template_code, body, status, event_type, event_id)
  values (t.channel, v_phone, p_guardian, p_student, p_code, v_body, case when v_phone is null then 'skipped' else 'queued' end, p_event_type, p_event)
  on conflict do nothing;
end $function$;
CREATE OR REPLACE FUNCTION public.issue_certificate(p_student uuid, p_term uuid, p_kind text DEFAULT 'term'::text, p_signed_by text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_year uuid; v_id uuid; v_serial text; v_token text;
begin
  if auth.uid() is not null and not public.has_permission('certificates','create') then raise exception 'FORBIDDEN'; end if;
  select academic_year_id into v_year from public.terms where id = p_term;
  if v_year is null then raise exception 'TERM_NOT_FOUND'; end if;
  if not exists (select 1 from public.term_results where term_id = p_term and student_id = p_student and published_at is not null) then
    raise exception 'RESULTS_NOT_PUBLISHED';
  end if;
  insert into public.certificates (academic_year_id, term_id, student_id, kind, issued_by, signed_by)
  values (v_year, p_term, p_student, p_kind, auth.uid(), p_signed_by) returning id, serial_no, qr_token into v_id, v_serial, v_token;
  return jsonb_build_object('id', v_id, 'serial_no', v_serial, 'qr_token', v_token);
end $function$;
CREATE OR REPLACE FUNCTION public.my_child_ids()
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select coalesce(array_agg(s.id), '{}') from public.students s
    where s.guardian_id = public.my_guardian_id() or s.id = public.my_student_id() $function$;
CREATE OR REPLACE FUNCTION public.my_employee_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select coalesce((select employee_id from public.profiles where id = auth.uid() and is_active),
                   (select employee_id from public.portal_accounts where user_id = auth.uid() and kind='teacher' and is_active)) $function$;
CREATE OR REPLACE FUNCTION public.my_guardian_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select guardian_id from public.portal_accounts where user_id = auth.uid() and kind='guardian' and is_active $function$;
CREATE OR REPLACE FUNCTION public.my_section_ids()
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select coalesce(array_agg(distinct x.sid), '{}') from (
     select section_id sid from public.teacher_assignments where employee_id = public.my_employee_id()
     union select id from public.sections where homeroom_teacher_id = public.my_employee_id()) x $function$;
CREATE OR REPLACE FUNCTION public.my_student_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select student_id from public.portal_accounts where user_id = auth.uid() and kind='student' and is_active $function$;
CREATE OR REPLACE FUNCTION public.my_taught_student_ids()
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ select coalesce(array_agg(distinct e.student_id), '{}') from public.student_enrollments e
    where e.section_id = any (public.my_section_ids()) $function$;
CREATE OR REPLACE FUNCTION public.portal_overview()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
    'student_id', s.id, 'name', s.full_name, 'student_no', s.student_no,
    'grade', (select gr.name from public.student_enrollments e join public.grades gr on gr.id = e.grade_id join public.academic_years ay on ay.id = e.academic_year_id where e.student_id = s.id order by ay.start_date desc limit 1),
    'absent', (select count(*) from public.student_attendance a where a.student_id = s.id and a.status = 'absent'),
    'late', (select count(*) from public.student_attendance a where a.student_id = s.id and a.status = 'late'),
    'fees_balance', (select coalesce(sum(c.net_amount - c.paid_amount), 0) from public.student_fee_charges c where c.student_id = s.id and c.status in ('open','partial')),
    'fees_overdue', (select coalesce(sum(c.net_amount - c.paid_amount), 0) from public.student_fee_charges c where c.student_id = s.id and c.status in ('open','partial') and c.due_date < current_date),
    'last_result', (select jsonb_build_object('percentage', r.percentage, 'letter', r.grade_letter, 'status', r.result_status, 'rank', r.rank_in_section)
                      from public.term_results r where r.student_id = s.id and r.published_at is not null order by r.published_at desc limit 1)
  ) order by s.full_name), '[]'::jsonb)
  from public.students s where s.id = any (public.my_child_ids())
$function$;
CREATE OR REPLACE FUNCTION public.post_fee_charge(p_charge uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.student_fee_charges%rowtype; g public.guardians%rowtype; v_rev uuid; v_lines jsonb; v_je uuid; v_stu text;
begin
  select * into c from public.student_fee_charges where id = p_charge;
  if not found or c.status = 'cancelled' then return null; end if;
  select * into g from public.guardians where id = c.guardian_id;
  select full_name into v_stu from public.students where id = c.student_id;
  select coalesce(ft.revenue_account_id, public.internal_acc('school_fee_revenue')) into v_rev from public.fee_types ft where ft.id = c.fee_type_id;
  v_lines := jsonb_build_array(
    public.internal_line(public.internal_acc('receivables'), c.net_amount, 0, c.branch_id, 'استحقاق رسوم — ' || v_stu, 'customer', g.customer_id),
    public.internal_line(public.internal_acc('school_fee_discount'), c.discount_amount, 0, c.branch_id, 'خصم رسوم — ' || v_stu),
    public.internal_line(v_rev, 0, c.gross_amount, c.branch_id, 'إيراد رسوم — ' || v_stu) || jsonb_strip_nulls(jsonb_build_object('cost_center_id', c.cost_center_id)));
  v_je := public.internal_post_je('student_fee_charges', p_charge::text, 'charge', current_date, c.branch_id,
            'استحقاق رسوم ' || coalesce(c.description, '') || ' — ' || v_stu || ' (' || c.installment_no || '/' || c.installments_total || ')', v_lines);
  update public.student_fee_charges set journal_entry_id = v_je where id = p_charge;
  return v_je;
end $function$;
CREATE OR REPLACE FUNCTION public.promote_students(p_from_year uuid, p_to_year uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; v_n int := 0; v_new uuid;
begin
  if not public.has_permission('students','update') then raise exception 'FORBIDDEN'; end if;
  for r in select e.*, g.next_grade_id from public.student_enrollments e join public.grades g on g.id = e.grade_id
            where e.academic_year_id = p_from_year and e.status = 'enrolled'
              and not exists (select 1 from public.student_enrollments x where x.student_id = e.student_id and x.academic_year_id = p_to_year) loop
    if r.next_grade_id is null then
      update public.student_enrollments set status = 'graduated', ended_at = current_date where id = r.id;
      update public.students set status = 'graduated' where id = r.student_id;
    else
      insert into public.student_enrollments (student_id, academic_year_id, grade_id) values (r.student_id, p_to_year, r.next_grade_id) returning id into v_new;
      update public.student_enrollments set status = 'promoted', ended_at = current_date, promoted_to_enrollment_id = v_new where id = r.id;
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end $function$;
CREATE OR REPLACE FUNCTION public.publish_term_results(p_term uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_n int;
begin
  if auth.uid() is not null and not public.has_permission('marks','approve') then raise exception 'FORBIDDEN'; end if;
  update public.term_results set published_at = now(), approved_by = auth.uid() where term_id = p_term and published_at is null and result_status <> 'incomplete';
  get diagnostics v_n = row_count;
  update public.marks set status = 'locked' where term_id = p_term and status = 'approved';
  return v_n;
end $function$;
CREATE OR REPLACE FUNCTION public.queue_fee_reminders(p_days_before integer DEFAULT 3)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r record; v_n int := 0;
begin
  if auth.uid() is not null and not public.has_permission('messaging','create') then raise exception 'FORBIDDEN'; end if;
  for r in select c.id, c.guardian_id, c.student_id, c.due_date, (c.net_amount - c.paid_amount) bal, s.full_name
             from public.student_fee_charges c join public.students s on s.id = c.student_id
            where c.status in ('open','partial') and c.due_date <= current_date + p_days_before loop
    perform public.internal_queue_message(case when r.due_date < current_date then 'fee_overdue' else 'fee_due' end, r.guardian_id, r.student_id,
      'student_fee_charges', r.id, jsonb_build_object('student', r.full_name, 'amount', r.bal::text, 'due', to_char(r.due_date,'YYYY-MM-DD')));
    v_n := v_n + 1;
  end loop;
  return v_n;
end $function$;
CREATE OR REPLACE FUNCTION public.record_fee_payment(p_guardian uuid, p_amount numeric, p_payment_method uuid, p_branch uuid, p_date date DEFAULT CURRENT_DATE, p_ref text DEFAULT NULL::text, p_charge_ids uuid[] DEFAULT NULL::uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare g public.guardians%rowtype; v jsonb; v_vid uuid; v_left numeric := p_amount; c record; v_alloc numeric; v_total numeric := 0;
begin
  if auth.uid() is not null and not public.has_permission('fees','create') then raise exception 'FORBIDDEN'; end if;
  select * into g from public.guardians where id = p_guardian;
  if not found then raise exception 'GUARDIAN_NOT_FOUND'; end if;
  v := public.fn_create_voucher(jsonb_build_object('voucher_type','receipt','party_type','customer','customer_id', g.customer_id,
        'branch_id', p_branch, 'payment_method_id', p_payment_method, 'amount', p_amount, 'voucher_date', p_date,
        'ref_no', p_ref, 'description', 'تحصيل رسوم دراسية'));
  if v ? 'id' = false then return v; end if;   -- عملية مؤجلة للاعتماد (فصل المهام)
  v_vid := (v ->> 'id')::uuid;
  for c in select * from public.student_fee_charges
            where guardian_id = p_guardian and status in ('open','partial') and (p_charge_ids is null or id = any (p_charge_ids))
            order by due_date, installment_no for update loop
    exit when v_left <= 0;
    v_alloc := least(v_left, c.net_amount - c.paid_amount);
    continue when v_alloc <= 0;
    insert into public.fee_payments (charge_id, voucher_id, amount, paid_at) values (c.id, v_vid, v_alloc, p_date);
    update public.student_fee_charges set paid_amount = paid_amount + v_alloc,
      status = case when paid_amount + v_alloc >= net_amount then 'paid' else 'partial' end where id = c.id;
    v_left := v_left - v_alloc; v_total := v_total + v_alloc;
  end loop;
  return v || jsonb_build_object('allocated', v_total, 'unallocated', v_left);
end $function$;
CREATE OR REPLACE FUNCTION public.set_current_academic_year(p_year uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.has_permission('academic','update') then raise exception 'FORBIDDEN'; end if;
  update public.academic_years set is_current = false where is_current and id <> p_year;
  update public.academic_years set is_current = true, status = 'active' where id = p_year;
end $function$;
CREATE OR REPLACE FUNCTION public.subscribe_transport(p_student uuid, p_route uuid, p_stop uuid, p_direction text, p_year uuid, p_months integer DEFAULT 10, p_first date DEFAULT CURRENT_DATE)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_sub uuid; v_fee numeric; v_enr uuid; v_ft uuid; v_disc numeric;
begin
  if auth.uid() is not null and not public.has_permission('transport','create') then raise exception 'FORBIDDEN'; end if;
  select monthly_fee * case when p_direction = 'both' then 1 else 0.6 end into v_fee from public.bus_routes where id = p_route;
  if v_fee is null then raise exception 'ROUTE_NOT_FOUND'; end if;
  select id into v_enr from public.student_enrollments where student_id = p_student and academic_year_id = p_year and status = 'enrolled';
  if v_enr is null then raise exception 'NOT_ENROLLED'; end if;
  select id into v_ft from public.fee_types where kind = 'transport' and is_active order by code limit 1;
  insert into public.student_transport (academic_year_id, student_id, route_id, stop_id, direction, fee_amount) values (p_year, p_student, p_route, p_stop, p_direction, v_fee) returning id into v_sub;
  v_disc := public.internal_discount_for(p_student, p_year, 'transport', v_fee * p_months);
  perform public.internal_create_charges(v_enr, v_ft, v_fee * p_months, p_months, p_first, 1, v_disc, 'اشتراك النقل المدرسي');
  return v_sub;
end $function$;
CREATE OR REPLACE FUNCTION public.trg_attendance_notify()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare s public.students%rowtype;
begin
  if new.status in ('absent','late') and (tg_op = 'INSERT' or old.status is distinct from new.status) then
    select * into s from public.students where id = new.student_id;
    perform public.internal_queue_message(case new.status when 'absent' then 'absence' else 'late' end, s.guardian_id, s.id,
      'student_attendance', new.id, jsonb_build_object('student', s.full_name, 'date', to_char(new.att_date, 'YYYY-MM-DD')));
  end if;
  return new;
end $function$;
CREATE OR REPLACE FUNCTION public.trg_discount_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.status = 'approved' and (tg_op = 'INSERT' or old.status is distinct from 'approved') and auth.uid() is not null
     and not public.has_permission('fees','approve') then raise exception 'FORBIDDEN_APPROVE'; end if;
  if new.status = 'approved' and new.approved_by is null then new.approved_by := auth.uid(); new.approved_at := now(); end if;
  return new;
end $function$;
CREATE OR REPLACE FUNCTION public.trg_library_stock()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'INSERT' and new.status = 'out' then
    update public.library_books set copies_available = copies_available - 1 where id = new.book_id;
  elsif tg_op = 'UPDATE' and old.status = 'out' and new.status = 'returned' then
    update public.library_books set copies_available = copies_available + 1 where id = new.book_id;
  elsif tg_op = 'UPDATE' and old.status = 'out' and new.status = 'lost' then
    update public.library_books set copies_total = copies_total - 1 where id = new.book_id;
  end if;
  return new;
end $function$;
CREATE OR REPLACE FUNCTION public.trg_marks_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare v_max numeric;
begin
  if exists (select 1 from public.terms where id = new.term_id and is_locked) and auth.uid() is not null then raise exception 'TERM_LOCKED'; end if;
  if tg_op = 'UPDATE' and old.status = 'locked' and auth.uid() is not null then raise exception 'MARK_LOCKED'; end if;
  if new.status in ('approved','locked') and auth.uid() is not null and not public.has_permission('marks','approve') then raise exception 'FORBIDDEN_APPROVE'; end if;
  select max_score into v_max from public.assessment_types where id = new.assessment_type_id;
  if new.score > v_max then raise exception 'SCORE_EXCEEDS_MAX'; end if;
  if tg_op = 'INSERT' then new.entered_by := coalesce(auth.uid(), new.entered_by); end if;
  return new;
end $function$;
CREATE OR REPLACE FUNCTION public.trg_tpa_rate()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare tp public.teacher_profiles%rowtype;
begin
  select * into tp from public.teacher_profiles where employee_id = new.employee_id;
  if new.rate = 0 then
    new.rate := case new.kind when 'extra' then coalesce(tp.extra_period_rate,0)
                               when 'substitute' then coalesce(tp.substitute_period_rate,0)
                               else coalesce(tp.absence_period_deduction,0) end;
  end if;
  new.amount := round(new.rate * new.periods, 3);
  return new;
end $function$;
CREATE OR REPLACE FUNCTION public.verify_certificate(p_token text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select jsonb_build_object('valid', true, 'serial_no', c.serial_no, 'student', s.full_name, 'kind', c.kind, 'issued_at', c.issued_at)
    from public.certificates c join public.students s on s.id = c.student_id where c.qr_token = p_token), jsonb_build_object('valid', false))
$function$;
create view public.v_employees_basic with (security_invoker = true) as  SELECT id,
    full_name AS name,
    status
   FROM public.employees;
grant select on public.v_employees_basic to authenticated, service_role;
create view public.v_enrollments with (security_invoker = true) as  SELECT e.id,
    e.academic_year_id,
    e.student_id,
    st.full_name,
    st.student_no,
    st.guardian_id,
    e.grade_id,
    gr.name AS grade_name,
    e.section_id,
    sc.name AS section_name,
    e.status,
    e.enrolled_at,
    ( SELECT count(*) AS count
           FROM public.student_fee_charges c
          WHERE ((c.enrollment_id = e.id) AND (c.status <> 'cancelled'::text))) AS charges_count
   FROM (((public.student_enrollments e
     JOIN public.students st ON ((st.id = e.student_id)))
     JOIN public.grades gr ON ((gr.id = e.grade_id)))
     LEFT JOIN public.sections sc ON ((sc.id = e.section_id)));
grant select on public.v_enrollments to authenticated, service_role;
create view public.v_fee_arrears with (security_invoker = true) as  SELECT c.id AS charge_id,
    c.academic_year_id,
    c.branch_id,
    c.guardian_id,
    cu.name AS guardian_name,
    cu.phone AS guardian_phone,
    c.student_id,
    s.full_name AS student_name,
    ft.name AS fee_name,
    c.installment_no,
    c.due_date,
    c.net_amount,
    c.paid_amount,
    (c.net_amount - c.paid_amount) AS balance,
    GREATEST((CURRENT_DATE - c.due_date), 0) AS days_overdue,
        CASE
            WHEN ((CURRENT_DATE - c.due_date) <= 30) THEN '0-30'::text
            WHEN ((CURRENT_DATE - c.due_date) <= 60) THEN '31-60'::text
            WHEN ((CURRENT_DATE - c.due_date) <= 90) THEN '61-90'::text
            ELSE '90+'::text
        END AS bucket
   FROM ((((public.student_fee_charges c
     JOIN public.students s ON ((s.id = c.student_id)))
     JOIN public.guardians g ON ((g.id = c.guardian_id)))
     JOIN public.customers cu ON ((cu.id = g.customer_id)))
     JOIN public.fee_types ft ON ((ft.id = c.fee_type_id)))
  WHERE ((c.status = ANY (ARRAY['open'::text, 'partial'::text])) AND (c.due_date < CURRENT_DATE));
grant select on public.v_fee_arrears to authenticated, service_role;
create view public.v_guardian_aging with (security_invoker = true) as  SELECT guardian_id,
    guardian_name,
    guardian_phone,
    sum(balance) AS total_due,
    sum(balance) FILTER (WHERE (bucket = '0-30'::text)) AS b_0_30,
    sum(balance) FILTER (WHERE (bucket = '31-60'::text)) AS b_31_60,
    sum(balance) FILTER (WHERE (bucket = '61-90'::text)) AS b_61_90,
    sum(balance) FILTER (WHERE (bucket = '90+'::text)) AS b_90_plus
   FROM public.v_fee_arrears
  GROUP BY guardian_id, guardian_name, guardian_phone;
grant select on public.v_guardian_aging to authenticated, service_role;
create view public.v_guardians with (security_invoker = true) as  SELECT g.id,
    cu.name,
    cu.phone,
    g.customer_id,
    g.national_id,
    g.relation,
    g.job,
    g.email,
    g.is_active,
    g.created_at
   FROM (public.guardians g
     JOIN public.customers cu ON ((cu.id = g.customer_id)));
grant select on public.v_guardians to authenticated, service_role;
create view public.v_sections with (security_invoker = true) as  SELECT s.id,
    s.academic_year_id,
    s.grade_id,
    s.branch_id,
    s.is_active,
    ((((ay.name || ' — '::text) || gr.name) || ' / '::text) || s.name) AS name
   FROM ((public.sections s
     JOIN public.academic_years ay ON ((ay.id = s.academic_year_id)))
     JOIN public.grades gr ON ((gr.id = s.grade_id)));
grant select on public.v_sections to authenticated, service_role;
create view public.v_slots with (security_invoker = true) as  SELECT t.id,
    (((((((((ARRAY['الأحد'::text, 'الاثنين'::text, 'الثلاثاء'::text, 'الأربعاء'::text, 'الخميس'::text, 'الجمعة'::text, 'السبت'::text])[(t.day_of_week + 1)] || ' — '::text) || p.name) || ' — '::text) || gr.name) || ' / '::text) || sc.name) || ' — '::text) || sb.name) AS name
   FROM ((((public.timetable_slots t
     JOIN public.periods p ON ((p.id = t.period_id)))
     JOIN public.sections sc ON ((sc.id = t.section_id)))
     JOIN public.grades gr ON ((gr.id = sc.grade_id)))
     JOIN public.subjects sb ON ((sb.id = t.subject_id)));
grant select on public.v_slots to authenticated, service_role;
create view public.v_student_fee_summary with (security_invoker = true) as  SELECT c.academic_year_id,
    c.student_id,
    s.full_name,
    c.guardian_id,
    sum(c.gross_amount) AS gross,
    sum(c.discount_amount) AS discount,
    sum(c.net_amount) AS net,
    sum(c.paid_amount) AS paid,
    sum((c.net_amount - c.paid_amount)) AS balance
   FROM (public.student_fee_charges c
     JOIN public.students s ON ((s.id = c.student_id)))
  WHERE (c.status <> 'cancelled'::text)
  GROUP BY c.academic_year_id, c.student_id, s.full_name, c.guardian_id;
grant select on public.v_student_fee_summary to authenticated, service_role;
create view public.v_students with (security_invoker = true) as  SELECT id,
    (((full_name || ' ('::text) || student_no) || ')'::text) AS name,
    full_name,
    student_no,
    status,
    branch_id,
    guardian_id
   FROM public.students st;
grant select on public.v_students to authenticated, service_role;
create view public.v_fee_charges with (security_invoker = true) as  SELECT c.id,
    c.academic_year_id,
    c.branch_id,
    c.student_id,
    st.full_name AS student_name,
    c.guardian_id,
    gu.name AS guardian_name,
    ft.name AS fee_name,
    c.installment_no,
    c.installments_total,
    c.due_date,
    c.gross_amount,
    c.discount_amount,
    c.net_amount,
    c.paid_amount,
    (c.net_amount - c.paid_amount) AS balance,
    c.status
   FROM (((public.student_fee_charges c
     JOIN public.students st ON ((st.id = c.student_id)))
     JOIN public.v_guardians gu ON ((gu.id = c.guardian_id)))
     JOIN public.fee_types ft ON ((ft.id = c.fee_type_id)));
grant select on public.v_fee_charges to authenticated, service_role;
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.academic_years FOR EACH ROW EXECUTE FUNCTION public.trg_audit('academic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.academic_years FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.academic_years FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.achievements FOR EACH ROW EXECUTE FUNCTION public.trg_audit('behavior');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.achievements FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.achievements FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.activities FOR EACH ROW EXECUTE FUNCTION public.trg_audit('activities');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.activities FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.activities FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.activity_participants FOR EACH ROW EXECUTE FUNCTION public.trg_audit('activities');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.activity_participants FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.activity_participants FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.admission_applications FOR EACH ROW EXECUTE FUNCTION public.trg_audit('admissions');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.admission_applications FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.admission_applications FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.assessment_types FOR EACH ROW EXECUTE FUNCTION public.trg_audit('marks');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.assessment_types FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.assessment_types FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.assignment_submissions FOR EACH ROW EXECUTE FUNCTION public.trg_audit('assignments');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.assignment_submissions FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.assignment_submissions FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.assignments FOR EACH ROW EXECUTE FUNCTION public.trg_audit('assignments');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.assignments FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.assignments FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.behavior_incidents FOR EACH ROW EXECUTE FUNCTION public.trg_audit('behavior');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.behavior_incidents FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.behavior_incidents FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.bus_maintenance FOR EACH ROW EXECUTE FUNCTION public.trg_audit('transport');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.bus_maintenance FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.bus_maintenance FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.bus_routes FOR EACH ROW EXECUTE FUNCTION public.trg_audit('transport');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.bus_routes FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.bus_routes FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.bus_staff FOR EACH ROW EXECUTE FUNCTION public.trg_audit('transport');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.bus_staff FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.bus_staff FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.buses FOR EACH ROW EXECUTE FUNCTION public.trg_audit('transport');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.buses FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.buses FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.certificates FOR EACH ROW EXECUTE FUNCTION public.trg_audit('certificates');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.certificates FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.certificates FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.clinic_health_records FOR EACH ROW EXECUTE FUNCTION public.trg_audit('clinic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.clinic_health_records FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.clinic_health_records FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.clinic_visits FOR EACH ROW EXECUTE FUNCTION public.trg_audit('clinic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.clinic_visits FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.clinic_visits FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.discount_policies FOR EACH ROW EXECUTE FUNCTION public.trg_audit('fees');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.discount_policies FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.discount_policies FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.enrollment_moves FOR EACH ROW EXECUTE FUNCTION public.trg_audit('students');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.enrollment_moves FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.exit_permits FOR EACH ROW EXECUTE FUNCTION public.trg_audit('attendance_students');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.exit_permits FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.exit_permits FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.fee_payments FOR EACH ROW EXECUTE FUNCTION public.trg_audit('fees');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.fee_payments FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.fee_plan_items FOR EACH ROW EXECUTE FUNCTION public.trg_audit('fees');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.fee_plan_items FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.fee_plan_items FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.fee_plans FOR EACH ROW EXECUTE FUNCTION public.trg_audit('fees');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.fee_plans FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.fee_plans FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.fee_types FOR EACH ROW EXECUTE FUNCTION public.trg_audit('fees');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.fee_types FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.fee_types FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.grade_scales FOR EACH ROW EXECUTE FUNCTION public.trg_audit('marks');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.grade_scales FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.grade_scales FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.grade_subjects FOR EACH ROW EXECUTE FUNCTION public.trg_audit('academic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.grade_subjects FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.grade_subjects FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.grades FOR EACH ROW EXECUTE FUNCTION public.trg_audit('academic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.grades FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.grades FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.guardian_pledges FOR EACH ROW EXECUTE FUNCTION public.trg_audit('behavior');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.guardian_pledges FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.guardian_pledges FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.guardians FOR EACH ROW EXECUTE FUNCTION public.trg_audit('guardians');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.guardians FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.guardians FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.library_books FOR EACH ROW EXECUTE FUNCTION public.trg_audit('library');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.library_books FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.library_books FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.library_loans FOR EACH ROW EXECUTE FUNCTION public.trg_audit('library');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.library_loans FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER library_stock AFTER INSERT OR UPDATE OF status ON public.library_loans FOR EACH ROW EXECUTE FUNCTION public.trg_library_stock();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.library_loans FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.marks FOR EACH ROW EXECUTE FUNCTION public.trg_audit('marks');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.marks FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER marks_guard BEFORE INSERT OR UPDATE ON public.marks FOR EACH ROW EXECUTE FUNCTION public.trg_marks_guard();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.marks FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.message_outbox FOR EACH ROW EXECUTE FUNCTION public.trg_audit('messaging');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.message_outbox FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.message_templates FOR EACH ROW EXECUTE FUNCTION public.trg_audit('messaging');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.message_templates FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.message_templates FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.periods FOR EACH ROW EXECUTE FUNCTION public.trg_audit('timetable');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.periods FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.periods FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.portal_accounts FOR EACH ROW EXECUTE FUNCTION public.trg_audit('users');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.portal_accounts FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.portal_accounts FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.rooms FOR EACH ROW EXECUTE FUNCTION public.trg_audit('academic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.rooms FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.rooms FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.route_stops FOR EACH ROW EXECUTE FUNCTION public.trg_audit('transport');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.route_stops FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.route_stops FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.sections FOR EACH ROW EXECUTE FUNCTION public.trg_audit('academic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.sections FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.sections FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.stages FOR EACH ROW EXECUTE FUNCTION public.trg_audit('academic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.stages FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.stages FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER attendance_notify AFTER INSERT OR UPDATE OF status ON public.student_attendance FOR EACH ROW EXECUTE FUNCTION public.trg_attendance_notify();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.student_attendance FOR EACH ROW EXECUTE FUNCTION public.trg_audit('attendance_students');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.student_attendance FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.student_attendance FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.student_discounts FOR EACH ROW EXECUTE FUNCTION public.trg_audit('fees');
CREATE TRIGGER discount_guard BEFORE INSERT OR UPDATE ON public.student_discounts FOR EACH ROW EXECUTE FUNCTION public.trg_discount_guard();
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.student_discounts FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.student_discounts FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.student_documents FOR EACH ROW EXECUTE FUNCTION public.trg_audit('students');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.student_documents FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.student_documents FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.student_enrollments FOR EACH ROW EXECUTE FUNCTION public.trg_audit('students');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.student_enrollments FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.student_enrollments FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.student_fee_charges FOR EACH ROW EXECUTE FUNCTION public.trg_audit('fees');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.student_fee_charges FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.student_fee_charges FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.student_transport FOR EACH ROW EXECUTE FUNCTION public.trg_audit('transport');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.student_transport FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.student_transport FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.students FOR EACH ROW EXECUTE FUNCTION public.trg_audit('students');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.students FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.students FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.subjects FOR EACH ROW EXECUTE FUNCTION public.trg_audit('academic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.subjects FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.subjects FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.substitutions FOR EACH ROW EXECUTE FUNCTION public.trg_audit('timetable');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.substitutions FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.substitutions FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.teacher_assignments FOR EACH ROW EXECUTE FUNCTION public.trg_audit('academic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.teacher_assignments FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.teacher_assignments FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.teacher_period_adjustments FOR EACH ROW EXECUTE FUNCTION public.trg_audit('teachers');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.teacher_period_adjustments FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.teacher_period_adjustments FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER tpa_rate BEFORE INSERT OR UPDATE OF rate, periods, kind ON public.teacher_period_adjustments FOR EACH ROW EXECUTE FUNCTION public.trg_tpa_rate();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.teacher_profiles FOR EACH ROW EXECUTE FUNCTION public.trg_audit('teachers');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.teacher_profiles FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.teacher_profiles FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.term_results FOR EACH ROW EXECUTE FUNCTION public.trg_audit('marks');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.term_results FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.term_results FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.terms FOR EACH ROW EXECUTE FUNCTION public.trg_audit('academic');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.terms FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.terms FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.timetable_slots FOR EACH ROW EXECUTE FUNCTION public.trg_audit('timetable');
CREATE TRIGGER force_actor BEFORE INSERT OR UPDATE ON public.timetable_slots FOR EACH ROW EXECUTE FUNCTION public.trg_force_actor();
CREATE TRIGGER set_updated_at BEFORE UPDATE ON public.timetable_slots FOR EACH ROW EXECUTE FUNCTION public.trg_set_updated_at();
create policy del on public.academic_years for DELETE to authenticated using (( SELECT public.has_permission('academic'::text, 'delete'::text) AS has_permission));
create policy ins on public.academic_years for INSERT to authenticated with check (( SELECT public.has_permission('academic'::text, 'create'::text) AS has_permission));
create policy sel on public.academic_years for SELECT to authenticated using ((( SELECT public.has_permission('academic'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.academic_years for UPDATE to authenticated using (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission));
create policy del on public.achievements for DELETE to authenticated using (( SELECT public.has_permission('behavior'::text, 'delete'::text) AS has_permission));
create policy ins on public.achievements for INSERT to authenticated with check (( SELECT public.has_permission('behavior'::text, 'create'::text) AS has_permission));
create policy sel on public.achievements for SELECT to authenticated using ((( SELECT public.has_permission('behavior'::text, 'view'::text) AS has_permission) OR (student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))));
create policy upd on public.achievements for UPDATE to authenticated using (( SELECT public.has_permission('behavior'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('behavior'::text, 'update'::text) AS has_permission));
create policy del on public.activities for DELETE to authenticated using ((( SELECT public.has_permission('activities'::text, 'delete'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy ins on public.activities for INSERT to authenticated with check ((( SELECT public.has_permission('activities'::text, 'create'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy sel on public.activities for SELECT to authenticated using (((( SELECT public.has_permission('activities'::text, 'view'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))) OR (auth.uid() IS NOT NULL)));
create policy upd on public.activities for UPDATE to authenticated using ((( SELECT public.has_permission('activities'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[])))) with check ((( SELECT public.has_permission('activities'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy del on public.activity_participants for DELETE to authenticated using (( SELECT public.has_permission('activities'::text, 'delete'::text) AS has_permission));
create policy ins on public.activity_participants for INSERT to authenticated with check (( SELECT public.has_permission('activities'::text, 'create'::text) AS has_permission));
create policy sel on public.activity_participants for SELECT to authenticated using ((( SELECT public.has_permission('activities'::text, 'view'::text) AS has_permission) OR (student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))));
create policy upd on public.activity_participants for UPDATE to authenticated using (( SELECT public.has_permission('activities'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('activities'::text, 'update'::text) AS has_permission));
create policy del on public.admission_applications for DELETE to authenticated using ((( SELECT public.has_permission('admissions'::text, 'delete'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy ins on public.admission_applications for INSERT to authenticated with check ((( SELECT public.has_permission('admissions'::text, 'create'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy sel on public.admission_applications for SELECT to authenticated using ((( SELECT public.has_permission('admissions'::text, 'view'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy upd on public.admission_applications for UPDATE to authenticated using ((( SELECT public.has_permission('admissions'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[])))) with check ((( SELECT public.has_permission('admissions'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy del on public.assessment_types for DELETE to authenticated using (( SELECT public.has_permission('marks'::text, 'delete'::text) AS has_permission));
create policy ins on public.assessment_types for INSERT to authenticated with check (( SELECT public.has_permission('marks'::text, 'create'::text) AS has_permission));
create policy sel on public.assessment_types for SELECT to authenticated using ((( SELECT public.has_permission('marks'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.assessment_types for UPDATE to authenticated using (( SELECT public.has_permission('marks'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('marks'::text, 'update'::text) AS has_permission));
create policy del on public.assignment_submissions for DELETE to authenticated using (( SELECT public.has_permission('assignments'::text, 'delete'::text) AS has_permission));
create policy ins on public.assignment_submissions for INSERT to authenticated with check ((( SELECT public.has_permission('assignments'::text, 'create'::text) AS has_permission) OR (EXISTS ( SELECT 1
   FROM public.assignments a
  WHERE ((a.id = assignment_submissions.assignment_id) AND (a.teacher_id = ( SELECT public.my_employee_id() AS my_employee_id)))))));
create policy ins_student on public.assignment_submissions for INSERT to authenticated with check (((student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) AND (score IS NULL) AND (feedback IS NULL)));
create policy sel on public.assignment_submissions for SELECT to authenticated using ((( SELECT public.has_permission('assignments'::text, 'view'::text) AS has_permission) OR ((student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) OR (EXISTS ( SELECT 1
   FROM public.assignments a
  WHERE ((a.id = assignment_submissions.assignment_id) AND (a.teacher_id = ( SELECT public.my_employee_id() AS my_employee_id))))))));
create policy upd on public.assignment_submissions for UPDATE to authenticated using ((( SELECT public.has_permission('assignments'::text, 'update'::text) AS has_permission) OR (EXISTS ( SELECT 1
   FROM public.assignments a
  WHERE ((a.id = assignment_submissions.assignment_id) AND (a.teacher_id = ( SELECT public.my_employee_id() AS my_employee_id))))))) with check ((( SELECT public.has_permission('assignments'::text, 'update'::text) AS has_permission) OR (EXISTS ( SELECT 1
   FROM public.assignments a
  WHERE ((a.id = assignment_submissions.assignment_id) AND (a.teacher_id = ( SELECT public.my_employee_id() AS my_employee_id)))))));
create policy del on public.assignments for DELETE to authenticated using (( SELECT public.has_permission('assignments'::text, 'delete'::text) AS has_permission));
create policy ins on public.assignments for INSERT to authenticated with check ((( SELECT public.has_permission('assignments'::text, 'create'::text) AS has_permission) OR (teacher_id = ( SELECT public.my_employee_id() AS my_employee_id))));
create policy sel on public.assignments for SELECT to authenticated using ((( SELECT public.has_permission('assignments'::text, 'view'::text) AS has_permission) OR ((teacher_id = ( SELECT public.my_employee_id() AS my_employee_id)) OR (section_id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[])) OR ((published_at IS NOT NULL) AND (section_id IN ( SELECT e.section_id
   FROM public.student_enrollments e
  WHERE (e.student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))))))));
create policy upd on public.assignments for UPDATE to authenticated using ((( SELECT public.has_permission('assignments'::text, 'update'::text) AS has_permission) OR (teacher_id = ( SELECT public.my_employee_id() AS my_employee_id)))) with check ((( SELECT public.has_permission('assignments'::text, 'update'::text) AS has_permission) OR (teacher_id = ( SELECT public.my_employee_id() AS my_employee_id))));
create policy del on public.behavior_incidents for DELETE to authenticated using (( SELECT public.has_permission('behavior'::text, 'delete'::text) AS has_permission));
create policy ins on public.behavior_incidents for INSERT to authenticated with check (( SELECT public.has_permission('behavior'::text, 'create'::text) AS has_permission));
create policy ins_teacher on public.behavior_incidents for INSERT to authenticated with check (((student_id = ANY (( SELECT public.my_taught_student_ids() AS my_taught_student_ids)::uuid[])) AND (warning_level = 0)));
create policy sel on public.behavior_incidents for SELECT to authenticated using ((( SELECT public.has_permission('behavior'::text, 'view'::text) AS has_permission) OR ((student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) OR (student_id = ANY (( SELECT public.my_taught_student_ids() AS my_taught_student_ids)::uuid[])))));
create policy upd on public.behavior_incidents for UPDATE to authenticated using (( SELECT public.has_permission('behavior'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('behavior'::text, 'update'::text) AS has_permission));
create policy del on public.bus_maintenance for DELETE to authenticated using (( SELECT public.has_permission('transport'::text, 'delete'::text) AS has_permission));
create policy ins on public.bus_maintenance for INSERT to authenticated with check (( SELECT public.has_permission('transport'::text, 'create'::text) AS has_permission));
create policy sel on public.bus_maintenance for SELECT to authenticated using (( SELECT public.has_permission('transport'::text, 'view'::text) AS has_permission));
create policy upd on public.bus_maintenance for UPDATE to authenticated using (( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission));
create policy del on public.bus_routes for DELETE to authenticated using ((( SELECT public.has_permission('transport'::text, 'delete'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy ins on public.bus_routes for INSERT to authenticated with check ((( SELECT public.has_permission('transport'::text, 'create'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy sel on public.bus_routes for SELECT to authenticated using (((( SELECT public.has_permission('transport'::text, 'view'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))) OR (auth.uid() IS NOT NULL)));
create policy upd on public.bus_routes for UPDATE to authenticated using ((( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[])))) with check ((( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy del on public.bus_staff for DELETE to authenticated using (( SELECT public.has_permission('transport'::text, 'delete'::text) AS has_permission));
create policy ins on public.bus_staff for INSERT to authenticated with check (( SELECT public.has_permission('transport'::text, 'create'::text) AS has_permission));
create policy sel on public.bus_staff for SELECT to authenticated using (( SELECT public.has_permission('transport'::text, 'view'::text) AS has_permission));
create policy upd on public.bus_staff for UPDATE to authenticated using (( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission));
create policy del on public.buses for DELETE to authenticated using ((( SELECT public.has_permission('transport'::text, 'delete'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy ins on public.buses for INSERT to authenticated with check ((( SELECT public.has_permission('transport'::text, 'create'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy sel on public.buses for SELECT to authenticated using ((( SELECT public.has_permission('transport'::text, 'view'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy upd on public.buses for UPDATE to authenticated using ((( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[])))) with check ((( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy sel on public.certificates for SELECT to authenticated using ((( SELECT public.has_permission('certificates'::text, 'view'::text) AS has_permission) OR (student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))));
create policy del on public.clinic_health_records for DELETE to authenticated using (( SELECT public.has_permission('clinic'::text, 'delete'::text) AS has_permission));
create policy ins on public.clinic_health_records for INSERT to authenticated with check (( SELECT public.has_permission('clinic'::text, 'create'::text) AS has_permission));
create policy sel on public.clinic_health_records for SELECT to authenticated using ((( SELECT public.has_permission('clinic'::text, 'view'::text) AS has_permission) OR (student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))));
create policy upd on public.clinic_health_records for UPDATE to authenticated using (( SELECT public.has_permission('clinic'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('clinic'::text, 'update'::text) AS has_permission));
create policy del on public.clinic_visits for DELETE to authenticated using (( SELECT public.has_permission('clinic'::text, 'delete'::text) AS has_permission));
create policy ins on public.clinic_visits for INSERT to authenticated with check (( SELECT public.has_permission('clinic'::text, 'create'::text) AS has_permission));
create policy sel on public.clinic_visits for SELECT to authenticated using ((( SELECT public.has_permission('clinic'::text, 'view'::text) AS has_permission) OR (student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))));
create policy upd on public.clinic_visits for UPDATE to authenticated using (( SELECT public.has_permission('clinic'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('clinic'::text, 'update'::text) AS has_permission));
create policy del on public.discount_policies for DELETE to authenticated using (( SELECT public.has_permission('fees'::text, 'delete'::text) AS has_permission));
create policy ins on public.discount_policies for INSERT to authenticated with check (( SELECT public.has_permission('fees'::text, 'create'::text) AS has_permission));
create policy sel on public.discount_policies for SELECT to authenticated using (( SELECT public.has_permission('fees'::text, 'view'::text) AS has_permission));
create policy upd on public.discount_policies for UPDATE to authenticated using (( SELECT public.has_permission('fees'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('fees'::text, 'update'::text) AS has_permission));
create policy del on public.enrollment_moves for DELETE to authenticated using (( SELECT public.has_permission('students'::text, 'delete'::text) AS has_permission));
create policy ins on public.enrollment_moves for INSERT to authenticated with check (( SELECT public.has_permission('students'::text, 'create'::text) AS has_permission));
create policy sel on public.enrollment_moves for SELECT to authenticated using (( SELECT public.has_permission('students'::text, 'view'::text) AS has_permission));
create policy upd on public.enrollment_moves for UPDATE to authenticated using (( SELECT public.has_permission('students'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('students'::text, 'update'::text) AS has_permission));
create policy del on public.exit_permits for DELETE to authenticated using (( SELECT public.has_permission('attendance_students'::text, 'delete'::text) AS has_permission));
create policy ins on public.exit_permits for INSERT to authenticated with check (( SELECT public.has_permission('attendance_students'::text, 'create'::text) AS has_permission));
create policy ins_guardian on public.exit_permits for INSERT to authenticated with check (((student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) AND requested_by_guardian AND (status = 'pending'::text)));
create policy sel on public.exit_permits for SELECT to authenticated using ((( SELECT public.has_permission('attendance_students'::text, 'view'::text) AS has_permission) OR ((student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) OR (student_id = ANY (( SELECT public.my_taught_student_ids() AS my_taught_student_ids)::uuid[])))));
create policy upd on public.exit_permits for UPDATE to authenticated using (( SELECT public.has_permission('attendance_students'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('attendance_students'::text, 'update'::text) AS has_permission));
create policy sel on public.fee_payments for SELECT to authenticated using ((( SELECT public.has_permission('fees'::text, 'view'::text) AS has_permission) OR (EXISTS ( SELECT 1
   FROM public.student_fee_charges c
  WHERE ((c.id = fee_payments.charge_id) AND (c.student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])))))));
create policy del on public.fee_plan_items for DELETE to authenticated using (( SELECT public.has_permission('fees'::text, 'delete'::text) AS has_permission));
create policy ins on public.fee_plan_items for INSERT to authenticated with check (( SELECT public.has_permission('fees'::text, 'create'::text) AS has_permission));
create policy sel on public.fee_plan_items for SELECT to authenticated using ((( SELECT public.has_permission('fees'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.fee_plan_items for UPDATE to authenticated using (( SELECT public.has_permission('fees'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('fees'::text, 'update'::text) AS has_permission));
create policy del on public.fee_plans for DELETE to authenticated using (( SELECT public.has_permission('fees'::text, 'delete'::text) AS has_permission));
create policy ins on public.fee_plans for INSERT to authenticated with check (( SELECT public.has_permission('fees'::text, 'create'::text) AS has_permission));
create policy sel on public.fee_plans for SELECT to authenticated using ((( SELECT public.has_permission('fees'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.fee_plans for UPDATE to authenticated using (( SELECT public.has_permission('fees'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('fees'::text, 'update'::text) AS has_permission));
create policy del on public.fee_types for DELETE to authenticated using (( SELECT public.has_permission('fees'::text, 'delete'::text) AS has_permission));
create policy ins on public.fee_types for INSERT to authenticated with check (( SELECT public.has_permission('fees'::text, 'create'::text) AS has_permission));
create policy sel on public.fee_types for SELECT to authenticated using ((( SELECT public.has_permission('fees'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.fee_types for UPDATE to authenticated using (( SELECT public.has_permission('fees'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('fees'::text, 'update'::text) AS has_permission));
create policy del on public.grade_scales for DELETE to authenticated using (( SELECT public.has_permission('marks'::text, 'delete'::text) AS has_permission));
create policy ins on public.grade_scales for INSERT to authenticated with check (( SELECT public.has_permission('marks'::text, 'create'::text) AS has_permission));
create policy sel on public.grade_scales for SELECT to authenticated using ((( SELECT public.has_permission('marks'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.grade_scales for UPDATE to authenticated using (( SELECT public.has_permission('marks'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('marks'::text, 'update'::text) AS has_permission));
create policy del on public.grade_subjects for DELETE to authenticated using (( SELECT public.has_permission('academic'::text, 'delete'::text) AS has_permission));
create policy ins on public.grade_subjects for INSERT to authenticated with check (( SELECT public.has_permission('academic'::text, 'create'::text) AS has_permission));
create policy sel on public.grade_subjects for SELECT to authenticated using ((( SELECT public.has_permission('academic'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.grade_subjects for UPDATE to authenticated using (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission));
create policy del on public.grades for DELETE to authenticated using (( SELECT public.has_permission('academic'::text, 'delete'::text) AS has_permission));
create policy ins on public.grades for INSERT to authenticated with check (( SELECT public.has_permission('academic'::text, 'create'::text) AS has_permission));
create policy sel on public.grades for SELECT to authenticated using ((( SELECT public.has_permission('academic'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.grades for UPDATE to authenticated using (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission));
create policy del on public.guardian_pledges for DELETE to authenticated using (( SELECT public.has_permission('behavior'::text, 'delete'::text) AS has_permission));
create policy ins on public.guardian_pledges for INSERT to authenticated with check (( SELECT public.has_permission('behavior'::text, 'create'::text) AS has_permission));
create policy sel on public.guardian_pledges for SELECT to authenticated using ((( SELECT public.has_permission('behavior'::text, 'view'::text) AS has_permission) OR (student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))));
create policy upd on public.guardian_pledges for UPDATE to authenticated using (( SELECT public.has_permission('behavior'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('behavior'::text, 'update'::text) AS has_permission));
create policy del on public.guardians for DELETE to authenticated using (( SELECT public.has_permission('guardians'::text, 'delete'::text) AS has_permission));
create policy ins on public.guardians for INSERT to authenticated with check (( SELECT public.has_permission('guardians'::text, 'create'::text) AS has_permission));
create policy sel on public.guardians for SELECT to authenticated using ((( SELECT public.has_permission('guardians'::text, 'view'::text) AS has_permission) OR (id = ( SELECT public.my_guardian_id() AS my_guardian_id))));
create policy upd on public.guardians for UPDATE to authenticated using (( SELECT public.has_permission('guardians'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('guardians'::text, 'update'::text) AS has_permission));
create policy del on public.library_books for DELETE to authenticated using ((( SELECT public.has_permission('library'::text, 'delete'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy ins on public.library_books for INSERT to authenticated with check ((( SELECT public.has_permission('library'::text, 'create'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy sel on public.library_books for SELECT to authenticated using (((( SELECT public.has_permission('library'::text, 'view'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))) OR (auth.uid() IS NOT NULL)));
create policy upd on public.library_books for UPDATE to authenticated using ((( SELECT public.has_permission('library'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[])))) with check ((( SELECT public.has_permission('library'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy del on public.library_loans for DELETE to authenticated using (( SELECT public.has_permission('library'::text, 'delete'::text) AS has_permission));
create policy ins on public.library_loans for INSERT to authenticated with check (( SELECT public.has_permission('library'::text, 'create'::text) AS has_permission));
create policy sel on public.library_loans for SELECT to authenticated using ((( SELECT public.has_permission('library'::text, 'view'::text) AS has_permission) OR ((student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) OR (employee_id = ( SELECT public.my_employee_id() AS my_employee_id)))));
create policy upd on public.library_loans for UPDATE to authenticated using (( SELECT public.has_permission('library'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('library'::text, 'update'::text) AS has_permission));
create policy del on public.marks for DELETE to authenticated using (( SELECT public.has_permission('marks'::text, 'delete'::text) AS has_permission));
create policy ins on public.marks for INSERT to authenticated with check ((( SELECT public.has_permission('marks'::text, 'create'::text) AS has_permission) OR ((status = ANY (ARRAY['draft'::text, 'submitted'::text])) AND (EXISTS ( SELECT 1
   FROM public.teacher_assignments ta
  WHERE ((ta.employee_id = ( SELECT public.my_employee_id() AS my_employee_id)) AND (ta.section_id = marks.section_id) AND (ta.subject_id = marks.subject_id)))))));
create policy sel on public.marks for SELECT to authenticated using ((( SELECT public.has_permission('marks'::text, 'view'::text) AS has_permission) OR (((student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) AND (status = ANY (ARRAY['approved'::text, 'locked'::text]))) OR (section_id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[])))));
create policy upd on public.marks for UPDATE to authenticated using ((( SELECT public.has_permission('marks'::text, 'update'::text) AS has_permission) OR ((status = ANY (ARRAY['draft'::text, 'submitted'::text])) AND (EXISTS ( SELECT 1
   FROM public.teacher_assignments ta
  WHERE ((ta.employee_id = ( SELECT public.my_employee_id() AS my_employee_id)) AND (ta.section_id = marks.section_id) AND (ta.subject_id = marks.subject_id))))))) with check ((( SELECT public.has_permission('marks'::text, 'update'::text) AS has_permission) OR ((status = ANY (ARRAY['draft'::text, 'submitted'::text])) AND (EXISTS ( SELECT 1
   FROM public.teacher_assignments ta
  WHERE ((ta.employee_id = ( SELECT public.my_employee_id() AS my_employee_id)) AND (ta.section_id = marks.section_id) AND (ta.subject_id = marks.subject_id)))))));
create policy del on public.message_outbox for DELETE to authenticated using (( SELECT public.has_permission('messaging'::text, 'delete'::text) AS has_permission));
create policy ins on public.message_outbox for INSERT to authenticated with check (( SELECT public.has_permission('messaging'::text, 'create'::text) AS has_permission));
create policy sel on public.message_outbox for SELECT to authenticated using ((( SELECT public.has_permission('messaging'::text, 'view'::text) AS has_permission) OR (guardian_id = ( SELECT public.my_guardian_id() AS my_guardian_id))));
create policy upd on public.message_outbox for UPDATE to authenticated using (( SELECT public.has_permission('messaging'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('messaging'::text, 'update'::text) AS has_permission));
create policy del on public.message_templates for DELETE to authenticated using (( SELECT public.has_permission('messaging'::text, 'delete'::text) AS has_permission));
create policy ins on public.message_templates for INSERT to authenticated with check (( SELECT public.has_permission('messaging'::text, 'create'::text) AS has_permission));
create policy sel on public.message_templates for SELECT to authenticated using (( SELECT public.has_permission('messaging'::text, 'view'::text) AS has_permission));
create policy upd on public.message_templates for UPDATE to authenticated using (( SELECT public.has_permission('messaging'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('messaging'::text, 'update'::text) AS has_permission));
create policy del on public.periods for DELETE to authenticated using (( SELECT public.has_permission('timetable'::text, 'delete'::text) AS has_permission));
create policy ins on public.periods for INSERT to authenticated with check (( SELECT public.has_permission('timetable'::text, 'create'::text) AS has_permission));
create policy sel on public.periods for SELECT to authenticated using ((( SELECT public.has_permission('timetable'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.periods for UPDATE to authenticated using (( SELECT public.has_permission('timetable'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('timetable'::text, 'update'::text) AS has_permission));
create policy del on public.portal_accounts for DELETE to authenticated using (( SELECT public.has_permission('users'::text, 'delete'::text) AS has_permission));
create policy sel on public.portal_accounts for SELECT to authenticated using ((( SELECT public.has_permission('users'::text, 'view'::text) AS has_permission) OR (user_id = auth.uid())));
create policy upd on public.portal_accounts for UPDATE to authenticated using (( SELECT public.has_permission('users'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('users'::text, 'update'::text) AS has_permission));
create policy del on public.rooms for DELETE to authenticated using ((( SELECT public.has_permission('academic'::text, 'delete'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy ins on public.rooms for INSERT to authenticated with check ((( SELECT public.has_permission('academic'::text, 'create'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy sel on public.rooms for SELECT to authenticated using (((( SELECT public.has_permission('academic'::text, 'view'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))) OR (auth.uid() IS NOT NULL)));
create policy upd on public.rooms for UPDATE to authenticated using ((( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[])))) with check ((( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy del on public.route_stops for DELETE to authenticated using (( SELECT public.has_permission('transport'::text, 'delete'::text) AS has_permission));
create policy ins on public.route_stops for INSERT to authenticated with check (( SELECT public.has_permission('transport'::text, 'create'::text) AS has_permission));
create policy sel on public.route_stops for SELECT to authenticated using ((( SELECT public.has_permission('transport'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.route_stops for UPDATE to authenticated using (( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission));
create policy del on public.sections for DELETE to authenticated using ((( SELECT public.has_permission('academic'::text, 'delete'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy ins on public.sections for INSERT to authenticated with check ((( SELECT public.has_permission('academic'::text, 'create'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy sel on public.sections for SELECT to authenticated using (((( SELECT public.has_permission('academic'::text, 'view'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))) OR (id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[]))));
create policy upd on public.sections for UPDATE to authenticated using ((( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[])))) with check ((( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy del on public.stages for DELETE to authenticated using (( SELECT public.has_permission('academic'::text, 'delete'::text) AS has_permission));
create policy ins on public.stages for INSERT to authenticated with check (( SELECT public.has_permission('academic'::text, 'create'::text) AS has_permission));
create policy sel on public.stages for SELECT to authenticated using ((( SELECT public.has_permission('academic'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.stages for UPDATE to authenticated using (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission));
create policy del on public.student_attendance for DELETE to authenticated using (( SELECT public.has_permission('attendance_students'::text, 'delete'::text) AS has_permission));
create policy ins on public.student_attendance for INSERT to authenticated with check ((( SELECT public.has_permission('attendance_students'::text, 'create'::text) AS has_permission) OR (section_id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[]))));
create policy sel on public.student_attendance for SELECT to authenticated using ((( SELECT public.has_permission('attendance_students'::text, 'view'::text) AS has_permission) OR ((student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) OR (section_id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[])))));
create policy upd on public.student_attendance for UPDATE to authenticated using ((( SELECT public.has_permission('attendance_students'::text, 'update'::text) AS has_permission) OR (section_id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[])))) with check ((( SELECT public.has_permission('attendance_students'::text, 'update'::text) AS has_permission) OR (section_id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[]))));
create policy del on public.student_discounts for DELETE to authenticated using (( SELECT public.has_permission('fees'::text, 'delete'::text) AS has_permission));
create policy ins on public.student_discounts for INSERT to authenticated with check (( SELECT public.has_permission('fees'::text, 'create'::text) AS has_permission));
create policy sel on public.student_discounts for SELECT to authenticated using ((( SELECT public.has_permission('fees'::text, 'view'::text) AS has_permission) OR (student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))));
create policy upd on public.student_discounts for UPDATE to authenticated using (( SELECT public.has_permission('fees'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('fees'::text, 'update'::text) AS has_permission));
create policy del on public.student_documents for DELETE to authenticated using (( SELECT public.has_permission('students'::text, 'delete'::text) AS has_permission));
create policy ins on public.student_documents for INSERT to authenticated with check (( SELECT public.has_permission('students'::text, 'create'::text) AS has_permission));
create policy sel on public.student_documents for SELECT to authenticated using ((( SELECT public.has_permission('students'::text, 'view'::text) AS has_permission) OR (student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))));
create policy upd on public.student_documents for UPDATE to authenticated using (( SELECT public.has_permission('students'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('students'::text, 'update'::text) AS has_permission));
create policy del on public.student_enrollments for DELETE to authenticated using (( SELECT public.has_permission('students'::text, 'delete'::text) AS has_permission));
create policy ins on public.student_enrollments for INSERT to authenticated with check (( SELECT public.has_permission('students'::text, 'create'::text) AS has_permission));
create policy sel on public.student_enrollments for SELECT to authenticated using ((( SELECT public.has_permission('students'::text, 'view'::text) AS has_permission) OR ((student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) OR (section_id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[])))));
create policy upd on public.student_enrollments for UPDATE to authenticated using (( SELECT public.has_permission('students'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('students'::text, 'update'::text) AS has_permission));
create policy sel on public.student_fee_charges for SELECT to authenticated using (((( SELECT public.has_permission('fees'::text, 'view'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))) OR (student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))));
create policy del on public.student_transport for DELETE to authenticated using (( SELECT public.has_permission('transport'::text, 'delete'::text) AS has_permission));
create policy ins on public.student_transport for INSERT to authenticated with check (( SELECT public.has_permission('transport'::text, 'create'::text) AS has_permission));
create policy sel on public.student_transport for SELECT to authenticated using ((( SELECT public.has_permission('transport'::text, 'view'::text) AS has_permission) OR (student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[]))));
create policy upd on public.student_transport for UPDATE to authenticated using (( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('transport'::text, 'update'::text) AS has_permission));
create policy del on public.students for DELETE to authenticated using ((( SELECT public.has_permission('students'::text, 'delete'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy ins on public.students for INSERT to authenticated with check ((( SELECT public.has_permission('students'::text, 'create'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy sel on public.students for SELECT to authenticated using (((( SELECT public.has_permission('students'::text, 'view'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))) OR ((id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) OR (id = ANY (( SELECT public.my_taught_student_ids() AS my_taught_student_ids)::uuid[])))));
create policy upd on public.students for UPDATE to authenticated using ((( SELECT public.has_permission('students'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[])))) with check ((( SELECT public.has_permission('students'::text, 'update'::text) AS has_permission) AND (branch_id = ANY (( SELECT public.my_branch_ids() AS my_branch_ids)::uuid[]))));
create policy del on public.subjects for DELETE to authenticated using (( SELECT public.has_permission('academic'::text, 'delete'::text) AS has_permission));
create policy ins on public.subjects for INSERT to authenticated with check (( SELECT public.has_permission('academic'::text, 'create'::text) AS has_permission));
create policy sel on public.subjects for SELECT to authenticated using ((( SELECT public.has_permission('academic'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.subjects for UPDATE to authenticated using (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission));
create policy del on public.substitutions for DELETE to authenticated using (( SELECT public.has_permission('timetable'::text, 'delete'::text) AS has_permission));
create policy ins on public.substitutions for INSERT to authenticated with check (( SELECT public.has_permission('timetable'::text, 'create'::text) AS has_permission));
create policy sel on public.substitutions for SELECT to authenticated using ((( SELECT public.has_permission('timetable'::text, 'view'::text) AS has_permission) OR ((absent_teacher_id = ( SELECT public.my_employee_id() AS my_employee_id)) OR (substitute_teacher_id = ( SELECT public.my_employee_id() AS my_employee_id)))));
create policy upd on public.substitutions for UPDATE to authenticated using (( SELECT public.has_permission('timetable'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('timetable'::text, 'update'::text) AS has_permission));
create policy del on public.teacher_assignments for DELETE to authenticated using (( SELECT public.has_permission('academic'::text, 'delete'::text) AS has_permission));
create policy ins on public.teacher_assignments for INSERT to authenticated with check (( SELECT public.has_permission('academic'::text, 'create'::text) AS has_permission));
create policy sel on public.teacher_assignments for SELECT to authenticated using ((( SELECT public.has_permission('academic'::text, 'view'::text) AS has_permission) OR ((employee_id = ( SELECT public.my_employee_id() AS my_employee_id)) OR (section_id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[])))));
create policy upd on public.teacher_assignments for UPDATE to authenticated using (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission));
create policy del on public.teacher_period_adjustments for DELETE to authenticated using (( SELECT public.has_permission('teachers'::text, 'delete'::text) AS has_permission));
create policy ins on public.teacher_period_adjustments for INSERT to authenticated with check (( SELECT public.has_permission('teachers'::text, 'create'::text) AS has_permission));
create policy sel on public.teacher_period_adjustments for SELECT to authenticated using ((( SELECT public.has_permission('teachers'::text, 'view'::text) AS has_permission) OR (employee_id = ( SELECT public.my_employee_id() AS my_employee_id))));
create policy upd on public.teacher_period_adjustments for UPDATE to authenticated using (( SELECT public.has_permission('teachers'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('teachers'::text, 'update'::text) AS has_permission));
create policy del on public.teacher_profiles for DELETE to authenticated using (( SELECT public.has_permission('teachers'::text, 'delete'::text) AS has_permission));
create policy ins on public.teacher_profiles for INSERT to authenticated with check (( SELECT public.has_permission('teachers'::text, 'create'::text) AS has_permission));
create policy sel on public.teacher_profiles for SELECT to authenticated using ((( SELECT public.has_permission('teachers'::text, 'view'::text) AS has_permission) OR (employee_id = ( SELECT public.my_employee_id() AS my_employee_id))));
create policy upd on public.teacher_profiles for UPDATE to authenticated using (( SELECT public.has_permission('teachers'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('teachers'::text, 'update'::text) AS has_permission));
create policy sel on public.term_results for SELECT to authenticated using ((( SELECT public.has_permission('marks'::text, 'view'::text) AS has_permission) OR (((student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])) AND (published_at IS NOT NULL)) OR (section_id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[])))));
create policy del on public.terms for DELETE to authenticated using (( SELECT public.has_permission('academic'::text, 'delete'::text) AS has_permission));
create policy ins on public.terms for INSERT to authenticated with check (( SELECT public.has_permission('academic'::text, 'create'::text) AS has_permission));
create policy sel on public.terms for SELECT to authenticated using ((( SELECT public.has_permission('academic'::text, 'view'::text) AS has_permission) OR (auth.uid() IS NOT NULL)));
create policy upd on public.terms for UPDATE to authenticated using (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('academic'::text, 'update'::text) AS has_permission));
create policy del on public.timetable_slots for DELETE to authenticated using (( SELECT public.has_permission('timetable'::text, 'delete'::text) AS has_permission));
create policy ins on public.timetable_slots for INSERT to authenticated with check (( SELECT public.has_permission('timetable'::text, 'create'::text) AS has_permission));
create policy sel on public.timetable_slots for SELECT to authenticated using ((( SELECT public.has_permission('timetable'::text, 'view'::text) AS has_permission) OR ((section_id = ANY (( SELECT public.my_section_ids() AS my_section_ids)::uuid[])) OR (teacher_id = ( SELECT public.my_employee_id() AS my_employee_id)) OR (section_id IN ( SELECT e.section_id
   FROM public.student_enrollments e
  WHERE (e.student_id = ANY (( SELECT public.my_child_ids() AS my_child_ids)::uuid[])))))));
create policy upd on public.timetable_slots for UPDATE to authenticated using (( SELECT public.has_permission('timetable'::text, 'update'::text) AS has_permission)) with check (( SELECT public.has_permission('timetable'::text, 'update'::text) AS has_permission));
revoke all on public.academic_years from anon, authenticated;
revoke all on public.achievements from anon, authenticated;
revoke all on public.activities from anon, authenticated;
revoke all on public.activity_participants from anon, authenticated;
revoke all on public.admission_applications from anon, authenticated;
revoke all on public.assessment_types from anon, authenticated;
revoke all on public.assignment_submissions from anon, authenticated;
revoke all on public.assignments from anon, authenticated;
revoke all on public.behavior_incidents from anon, authenticated;
revoke all on public.bus_maintenance from anon, authenticated;
revoke all on public.bus_routes from anon, authenticated;
revoke all on public.bus_staff from anon, authenticated;
revoke all on public.buses from anon, authenticated;
revoke all on public.certificates from anon, authenticated;
revoke all on public.clinic_health_records from anon, authenticated;
revoke all on public.clinic_visits from anon, authenticated;
revoke all on public.discount_policies from anon, authenticated;
revoke all on public.enrollment_moves from anon, authenticated;
revoke all on public.exit_permits from anon, authenticated;
revoke all on public.fee_payments from anon, authenticated;
revoke all on public.fee_plan_items from anon, authenticated;
revoke all on public.fee_plans from anon, authenticated;
revoke all on public.fee_types from anon, authenticated;
revoke all on public.grade_scales from anon, authenticated;
revoke all on public.grade_subjects from anon, authenticated;
revoke all on public.grades from anon, authenticated;
revoke all on public.guardian_pledges from anon, authenticated;
revoke all on public.guardians from anon, authenticated;
revoke all on public.library_books from anon, authenticated;
revoke all on public.library_loans from anon, authenticated;
revoke all on public.marks from anon, authenticated;
revoke all on public.message_outbox from anon, authenticated;
revoke all on public.message_templates from anon, authenticated;
revoke all on public.periods from anon, authenticated;
revoke all on public.portal_accounts from anon, authenticated;
revoke all on public.rooms from anon, authenticated;
revoke all on public.route_stops from anon, authenticated;
revoke all on public.sections from anon, authenticated;
revoke all on public.stages from anon, authenticated;
revoke all on public.student_attendance from anon, authenticated;
revoke all on public.student_discounts from anon, authenticated;
revoke all on public.student_documents from anon, authenticated;
revoke all on public.student_enrollments from anon, authenticated;
revoke all on public.student_fee_charges from anon, authenticated;
revoke all on public.student_transport from anon, authenticated;
revoke all on public.students from anon, authenticated;
revoke all on public.subjects from anon, authenticated;
revoke all on public.substitutions from anon, authenticated;
revoke all on public.teacher_assignments from anon, authenticated;
revoke all on public.teacher_period_adjustments from anon, authenticated;
revoke all on public.teacher_profiles from anon, authenticated;
revoke all on public.term_results from anon, authenticated;
revoke all on public.terms from anon, authenticated;
revoke all on public.timetable_slots from anon, authenticated;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.academic_years to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.achievements to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.activities to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.activity_participants to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.admission_applications to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.assessment_types to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.assignment_submissions to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.assignments to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.behavior_incidents to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.bus_maintenance to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.bus_routes to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.bus_staff to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.buses to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.certificates to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.clinic_health_records to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.clinic_visits to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.discount_policies to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.enrollment_moves to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.exit_permits to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.fee_payments to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.fee_plan_items to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.fee_plans to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.fee_types to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.grade_scales to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.grade_subjects to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.grades to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.guardian_pledges to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.guardians to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.library_books to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.library_loans to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.marks to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.message_outbox to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.message_templates to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.periods to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.portal_accounts to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.rooms to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.route_stops to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.sections to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.stages to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.student_attendance to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.student_discounts to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.student_documents to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.student_enrollments to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.student_fee_charges to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.student_transport to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.students to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.subjects to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.substitutions to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.teacher_assignments to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.teacher_period_adjustments to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.teacher_profiles to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.term_results to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.terms to service_role;
grant DELETE, INSERT, REFERENCES, SELECT, TRIGGER, TRUNCATE, UPDATE on public.timetable_slots to service_role;
grant DELETE, INSERT, SELECT, UPDATE on public.academic_years to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.achievements to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.activities to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.activity_participants to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.admission_applications to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.assessment_types to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.assignment_submissions to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.assignments to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.behavior_incidents to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.bus_maintenance to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.bus_routes to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.bus_staff to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.buses to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.clinic_health_records to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.clinic_visits to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.discount_policies to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.enrollment_moves to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.exit_permits to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.fee_plan_items to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.fee_plans to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.fee_types to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.grade_scales to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.grade_subjects to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.grades to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.guardian_pledges to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.guardians to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.library_books to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.library_loans to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.marks to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.message_outbox to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.message_templates to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.periods to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.rooms to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.route_stops to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.sections to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.stages to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.student_attendance to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.student_discounts to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.student_documents to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.student_enrollments to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.student_transport to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.students to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.subjects to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.substitutions to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.teacher_assignments to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.teacher_period_adjustments to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.teacher_profiles to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.terms to authenticated;
grant DELETE, INSERT, SELECT, UPDATE on public.timetable_slots to authenticated;
grant DELETE, SELECT, UPDATE on public.portal_accounts to authenticated;
grant SELECT on public.certificates to authenticated;
grant SELECT on public.fee_payments to authenticated;
grant SELECT on public.student_fee_charges to authenticated;
grant SELECT on public.term_results to authenticated;
grant usage on sequence public.student_no_seq, public.certificate_no_seq to authenticated, service_role;
revoke all on function public.accept_admission(uuid,uuid) from public, anon, authenticated;
grant execute on function public.accept_admission(uuid,uuid) to authenticated, service_role;
revoke all on function public.apply_teacher_adjustments(date,date) from public, anon, authenticated;
grant execute on function public.apply_teacher_adjustments(date,date) to authenticated, service_role;
revoke all on function public.cancel_fee_charge(uuid,text) from public, anon, authenticated;
grant execute on function public.cancel_fee_charge(uuid,text) to authenticated, service_role;
revoke all on function public.compute_term_results(uuid) from public, anon, authenticated;
grant execute on function public.compute_term_results(uuid) to authenticated, service_role;
revoke all on function public.create_guardian(jsonb) from public, anon, authenticated;
grant execute on function public.create_guardian(jsonb) to authenticated, service_role;
revoke all on function public.generate_student_charges(uuid,text) from public, anon, authenticated;
grant execute on function public.generate_student_charges(uuid,text) to authenticated, service_role;
revoke all on function public.internal_create_charges(uuid,uuid,numeric,integer,date,integer,numeric,text) from public, anon, authenticated;
revoke all on function public.internal_discount_for(uuid,uuid,text,numeric) from public, anon, authenticated;
revoke all on function public.internal_queue_message(text,uuid,uuid,text,uuid,jsonb) from public, anon, authenticated;
revoke all on function public.issue_certificate(uuid,uuid,text,text) from public, anon, authenticated;
grant execute on function public.issue_certificate(uuid,uuid,text,text) to authenticated, service_role;
revoke all on function public.my_child_ids() from public, anon, authenticated;
grant execute on function public.my_child_ids() to authenticated, service_role;
revoke all on function public.my_employee_id() from public, anon, authenticated;
grant execute on function public.my_employee_id() to authenticated, service_role;
revoke all on function public.my_guardian_id() from public, anon, authenticated;
grant execute on function public.my_guardian_id() to authenticated, service_role;
revoke all on function public.my_section_ids() from public, anon, authenticated;
grant execute on function public.my_section_ids() to authenticated, service_role;
revoke all on function public.my_student_id() from public, anon, authenticated;
grant execute on function public.my_student_id() to authenticated, service_role;
revoke all on function public.my_taught_student_ids() from public, anon, authenticated;
grant execute on function public.my_taught_student_ids() to authenticated, service_role;
revoke all on function public.portal_overview() from public, anon, authenticated;
grant execute on function public.portal_overview() to authenticated, service_role;
revoke all on function public.post_fee_charge(uuid) from public, anon, authenticated;
revoke all on function public.promote_students(uuid,uuid) from public, anon, authenticated;
grant execute on function public.promote_students(uuid,uuid) to authenticated, service_role;
revoke all on function public.publish_term_results(uuid) from public, anon, authenticated;
grant execute on function public.publish_term_results(uuid) to authenticated, service_role;
revoke all on function public.queue_fee_reminders(integer) from public, anon, authenticated;
grant execute on function public.queue_fee_reminders(integer) to authenticated, service_role;
revoke all on function public.record_fee_payment(uuid,numeric,uuid,uuid,date,text,uuid[]) from public, anon, authenticated;
grant execute on function public.record_fee_payment(uuid,numeric,uuid,uuid,date,text,uuid[]) to authenticated, service_role;
revoke all on function public.set_current_academic_year(uuid) from public, anon, authenticated;
grant execute on function public.set_current_academic_year(uuid) to authenticated, service_role;
revoke all on function public.subscribe_transport(uuid,uuid,uuid,text,uuid,integer,date) from public, anon, authenticated;
grant execute on function public.subscribe_transport(uuid,uuid,uuid,text,uuid,integer,date) to authenticated, service_role;
revoke all on function public.trg_attendance_notify() from public, anon, authenticated;
revoke all on function public.trg_discount_guard() from public, anon, authenticated;
revoke all on function public.trg_library_stock() from public, anon, authenticated;
revoke all on function public.trg_marks_guard() from public, anon, authenticated;
revoke all on function public.trg_tpa_rate() from public, anon, authenticated;
revoke all on function public.verify_certificate(text) from public, anon, authenticated;
grant execute on function public.verify_certificate(text) to anon, authenticated, service_role;
insert into public.permissions (module, action) values ('academic','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('academic','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('academic','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('academic','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('academic','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('academic','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('academic','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('academic','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('activities','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('activities','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('activities','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('activities','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('activities','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('activities','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('activities','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('activities','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('admissions','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('admissions','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('admissions','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('admissions','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('admissions','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('admissions','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('admissions','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('admissions','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('assignments','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('assignments','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('assignments','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('assignments','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('assignments','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('assignments','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('assignments','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('assignments','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('attendance_students','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('attendance_students','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('attendance_students','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('attendance_students','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('attendance_students','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('attendance_students','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('attendance_students','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('attendance_students','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('behavior','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('behavior','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('behavior','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('behavior','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('behavior','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('behavior','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('behavior','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('behavior','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('certificates','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('certificates','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('certificates','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('certificates','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('certificates','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('certificates','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('certificates','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('certificates','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('clinic','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('clinic','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('clinic','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('clinic','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('clinic','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('clinic','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('clinic','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('clinic','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('fees','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('fees','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('fees','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('fees','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('fees','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('fees','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('fees','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('fees','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('guardians','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('guardians','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('guardians','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('guardians','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('guardians','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('guardians','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('guardians','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('guardians','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('library','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('library','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('library','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('library','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('library','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('library','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('library','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('library','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('marks','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('marks','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('marks','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('marks','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('marks','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('marks','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('marks','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('marks','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('messaging','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('messaging','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('messaging','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('messaging','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('messaging','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('messaging','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('messaging','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('messaging','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('students','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('students','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('students','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('students','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('students','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('students','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('students','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('students','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('teachers','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('teachers','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('teachers','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('teachers','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('teachers','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('teachers','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('teachers','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('teachers','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('timetable','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('timetable','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('timetable','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('timetable','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('timetable','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('timetable','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('timetable','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('timetable','view') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('transport','approve') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('transport','cancel') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('transport','create') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('transport','delete') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('transport','export') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('transport','print') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('transport','update') on conflict (module, action) do nothing;
insert into public.permissions (module, action) values ('transport','view') on conflict (module, action) do nothing;
insert into public.roles (code, name, description, is_system, all_branches) values ('academic_deputy','الوكيل الأكاديمي / مسؤول الكنترول','الجداول وتوزيع المعلمين واعتماد الدرجات والشهادات','t','t') on conflict (code) do nothing;
insert into public.roles (code, name, description, is_system, all_branches) values ('counselor','المرشد الطلابي','السجل السلوكي والإنذارات ومتابعة الغياب المتكرر','t','f') on conflict (code) do nothing;
insert into public.roles (code, name, description, is_system, all_branches) values ('fees_accountant','محاسب الرسوم / أمين الصندوق','جدولة الأقساط وسندات القبض ومتابعة المتأخرين','t','f') on conflict (code) do nothing;
insert into public.roles (code, name, description, is_system, all_branches) values ('guardian','ولي الأمر','وصول عبر البوابة لبيانات أبنائه فقط','t','f') on conflict (code) do nothing;
insert into public.roles (code, name, description, is_system, all_branches) values ('principal','مدير المدرسة / المالك','لوحة المؤشرات الشاملة والاعتمادات والتقارير المالية والأكاديمية','t','t') on conflict (code) do nothing;
insert into public.roles (code, name, description, is_system, all_branches) values ('storekeeper','أمين المستودع والمقصف','صرف الكتب والزي والمستلزمات','t','f') on conflict (code) do nothing;
insert into public.roles (code, name, description, is_system, all_branches) values ('student','الطالب','وصول عبر البوابة لبياناته فقط','t','f') on conflict (code) do nothing;
insert into public.roles (code, name, description, is_system, all_branches) values ('student_affairs','مسؤول شؤون الطلاب والقبول','ملفات الطلاب وأولياء الأمور والترفيع والتحضير اليومي','t','f') on conflict (code) do nothing;
insert into public.roles (code, name, description, is_system, all_branches) values ('teacher','المعلم','جدوله وطلاب شعبه فقط: التحضير والواجبات ورصد الدرجات قبل الإقفال','t','f') on conflict (code) do nothing;
insert into public.roles (code, name, description, is_system, all_branches) values ('transport_supervisor','مشرف النقل','الحافلات والخطوط واشتراكات الطلاب','t','f') on conflict (code) do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='academic_deputy' and p.module='academic' and p.action in ('approve','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='academic_deputy' and p.module='assignments' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='academic_deputy' and p.module='attendance_students' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='academic_deputy' and p.module='behavior' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='academic_deputy' and p.module='certificates' and p.action in ('approve','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='academic_deputy' and p.module='guardians' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='academic_deputy' and p.module='marks' and p.action in ('approve','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='academic_deputy' and p.module='students' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='academic_deputy' and p.module='teachers' and p.action in ('approve','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='academic_deputy' and p.module='timetable' and p.action in ('approve','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='accountant' and p.module='fees' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='accountant' and p.module='guardians' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='accountant' and p.module='students' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='branch_manager' and p.module='activities' and p.action in ('print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='branch_manager' and p.module='attendance_students' and p.action in ('print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='branch_manager' and p.module='behavior' and p.action in ('print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='branch_manager' and p.module='guardians' and p.action in ('print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='branch_manager' and p.module='students' and p.action in ('print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='branch_manager' and p.module='timetable' and p.action in ('print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='branch_manager' and p.module='transport' and p.action in ('print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='counselor' and p.module='attendance_students' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='counselor' and p.module='behavior' and p.action in ('create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='counselor' and p.module='clinic' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='counselor' and p.module='guardians' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='counselor' and p.module='students' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='accounting' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='amortization' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='analytics' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='attendance' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='bad_debts' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='branch_accounts' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='branches' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='budgets' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='cashbox' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='cheques' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='costs' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='currencies' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='custody' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='customers' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='damaged' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='dashboard' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='employees' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='expenses' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='fees' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='fixed_assets' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='fund_transfers' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='guardians' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='income' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='inventory' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='leaves' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='loans' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='messaging' and p.action in ('create','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='notes' and p.action in ('create','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='party_notes' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='payroll' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='products' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='profit_loss' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='purchase_orders' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='purchases' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='reports' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='requests' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='sales' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='shifts' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='sod' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='stock_adjustments' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='stock_counts' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='students' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='supplier_bills' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='suppliers' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='taxes' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='transfers' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='vat_returns' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='vouchers' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='wholesale' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='fees_accountant' and p.module='zakat' and p.action in ('approve','cancel','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='academic' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='activities' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='admissions' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='assignments' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='attendance_students' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='behavior' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='certificates' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='clinic' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='fees' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='guardians' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='library' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='marks' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='messaging' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='students' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='teachers' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='timetable' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='head_office' and p.module='transport' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='academic' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='accounting' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='activities' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='admissions' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='amortization' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='analytics' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='assignments' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='attendance' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='attendance_students' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='audit' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='bad_debts' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='behavior' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='branch_accounts' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='branches' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='budgets' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='cashbox' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='categories' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='certificates' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='cheques' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='clinic' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='complaints' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='costs' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='currencies' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='custody' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='customers' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='damaged' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='dashboard' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='employees' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='expenses' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='fees' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='fixed_assets' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='fund_transfers' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='guardians' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='income' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='inventory' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='leaves' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='library' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='loans' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='marks' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='messaging' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='notes' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='party_notes' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='payroll' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='pos' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='products' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='purchase_orders' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='purchases' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='reports' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='requests' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='roles' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='sales' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='settings' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='shifts' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='sod' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='stock_adjustments' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='stock_counts' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='students' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='supplier_bills' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='suppliers' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='taxes' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='teachers' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='timetable' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='transfers' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='transport' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='users' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='vat_returns' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='vouchers' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='wholesale' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='principal' and p.module='zakat' and p.action in ('approve','cancel','create','delete','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='branch_accounts' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='branches' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='categories' and p.action in ('approve','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='costs' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='currencies' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='damaged' and p.action in ('approve','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='dashboard' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='inventory' and p.action in ('approve','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='products' and p.action in ('approve','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='purchase_orders' and p.action in ('create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='purchases' and p.action in ('approve','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='reports' and p.action in ('export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='requests' and p.action in ('approve','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='stock_adjustments' and p.action in ('create','export','print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='stock_counts' and p.action in ('approve','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='suppliers' and p.action in ('approve','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='transfers' and p.action in ('approve','create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='storekeeper' and p.module='wholesale' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='student_affairs' and p.module='activities' and p.action in ('create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='student_affairs' and p.module='admissions' and p.action in ('create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='student_affairs' and p.module='attendance_students' and p.action in ('create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='student_affairs' and p.module='behavior' and p.action in ('print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='student_affairs' and p.module='certificates' and p.action in ('print','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='student_affairs' and p.module='guardians' and p.action in ('create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='student_affairs' and p.module='notes' and p.action in ('create','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='student_affairs' and p.module='students' and p.action in ('create','export','print','update','view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='teacher' and p.module='assignments' and p.action in ('create') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='transport_supervisor' and p.module='students' and p.action in ('view') on conflict do nothing;
insert into public.role_permissions (role_id, permission_id) select r.id, p.id from public.roles r, public.permissions p where r.code='transport_supervisor' and p.module='transport' and p.action in ('create','delete','export','print','update','view') on conflict do nothing;
insert into public.fee_types (code, name, kind) values ('ACTIVITIES','الأنشطة','activities') on conflict do nothing;
insert into public.fee_types (code, name, kind) values ('BOOKS','الكتب','books') on conflict do nothing;
insert into public.fee_types (code, name, kind) values ('REGISTRATION','رسوم التسجيل','registration') on conflict do nothing;
insert into public.fee_types (code, name, kind) values ('TRANSPORT','النقل المدرسي','transport') on conflict do nothing;
insert into public.fee_types (code, name, kind) values ('TUITION','الرسوم الدراسية','tuition') on conflict do nothing;
insert into public.fee_types (code, name, kind) values ('UNIFORM','الزي المدرسي','uniform') on conflict do nothing;
insert into public.message_templates (code, channel, body) values ('absence','sms','نفيدكم بغياب الطالب {student} اليوم {date}.') on conflict do nothing;
insert into public.message_templates (code, channel, body) values ('exit_permit','sms','تمت الموافقة على استئذان الطالب {student}.') on conflict do nothing;
insert into public.message_templates (code, channel, body) values ('fee_due','sms','تذكير: قسط الطالب {student} بمبلغ {amount} يستحق بتاريخ {due}.') on conflict do nothing;
insert into public.message_templates (code, channel, body) values ('fee_overdue','sms','تنبيه: قسط الطالب {student} بمبلغ {amount} متأخر منذ {due}. يرجى السداد.') on conflict do nothing;
insert into public.message_templates (code, channel, body) values ('late','sms','نفيدكم بتأخر الطالب {student} اليوم {date}.') on conflict do nothing;
insert into public.accounts (code, name, account_type, parent_id, is_group, is_system) select '43', 'إيرادات الرسوم الدراسية', account_type, parent_id, true, true from public.accounts where code = '42' on conflict (code) do nothing;
insert into public.accounts (code, name, account_type, parent_id, is_group, is_system) select v.c, v.n, p.account_type, p.id, false, true from public.accounts p, (values ('4301','الرسوم الدراسية'),('4302','خصومات ومنح الرسوم')) v(c,n) where p.code = '43' on conflict (code) do nothing;
insert into public.account_mappings (key, label, account_id) select v.k, v.l, a.id from (values ('school_fee_revenue','إيراد الرسوم الدراسية','4301'),('school_fee_discount','خصومات الرسوم الدراسية','4302')) v(k,l,c) join public.accounts a on a.code = v.c on conflict (key) do nothing;
reset check_function_bodies;
