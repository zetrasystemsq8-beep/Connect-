-- =====================================================================
-- CONNECT Batch 7 (Stage A): Campus Star database foundation.
-- Append-only. Does not touch election tables or any Batch 8 object.
-- Run AFTER Batch 6. All schedules use Africa/Lagos.
-- =====================================================================

-- ---------- platform switch + spotlight preference ----------
insert into public.connect_platform_settings (key, bool_value, description)
values ('campus_star_enabled', true, 'Campus Star weekly competition is available')
on conflict (key) do nothing;
alter table public.connect_user_settings add column if not exists show_spotlight boolean not null default true;

-- ---------- student verification flags (not writable by students) ----------
alter table public.connect_profiles add column if not exists student_verified_at timestamptz;
alter table public.connect_profiles add column if not exists adult_verified_at timestamptz;

create table public.connect_student_verifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  id_photo_path text not null,
  date_of_birth date,                       -- wiped as soon as the decision is made
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  adult_result boolean,
  review_note text,
  reviewed_by uuid references auth.users (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index connect_student_verifications_one_pending
  on public.connect_student_verifications (user_id) where status = 'pending';

-- ---------- scheduled file deletion (consumed by the cleanup Edge Function) ----------
create table public.connect_star_file_retention (
  id bigserial primary key,
  bucket text not null,
  path text not null,
  reason text not null,
  delete_after timestamptz not null,
  deleted_at timestamptz,
  created_at timestamptz not null default now(),
  unique (bucket, path)
);
create index connect_star_retention_due on public.connect_star_file_retention (delete_after) where deleted_at is null;

-- ---------- weekly contests ----------
create table public.connect_star_cycles (
  id uuid primary key default gen_random_uuid(),
  week_label text not null unique check (char_length(trim(week_label)) between 3 and 40),
  status text not null default 'draft' check (status in
    ('draft','scheduled','applications','review','voting','closed','verified','published','void')),
  criteria text not null check (char_length(trim(criteria)) >= 20),
  apps_open_at timestamptz not null,
  apps_close_at timestamptz not null,
  voting_opens_at timestamptz not null,
  voting_closes_at timestamptz not null,
  tie boolean not null default false,
  extension_used boolean not null default false,
  winner_application_id uuid,
  valid_votes int,
  result_hash text,
  verified_by uuid references auth.users (id),
  verified_at timestamptz,
  published_at timestamptz,
  void_reason text,
  created_by uuid references auth.users (id),
  created_at timestamptz not null default now(),
  check (apps_open_at < apps_close_at and apps_close_at <= voting_opens_at and voting_opens_at < voting_closes_at)
);

create table public.connect_star_applications (
  id uuid primary key default gen_random_uuid(),
  cycle_id uuid not null references public.connect_star_cycles (id),
  user_id uuid not null references auth.users (id),
  full_name text not null,
  department text,
  faculty text,
  photo_path text not null,
  reason text not null check (char_length(trim(reason)) between 20 and 500),
  consent_version text not null,
  consented_at timestamptz not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected','withdrawn')),
  review_note text,
  reviewed_by uuid references auth.users (id),
  reviewed_at timestamptz,
  photo_hidden boolean not null default false,
  created_at timestamptz not null default now(),
  unique (cycle_id, user_id)
);
create index connect_star_applications_cycle_idx on public.connect_star_applications (cycle_id, status);
alter table public.connect_star_cycles
  add constraint connect_star_cycles_winner_fk foreign key (winner_application_id)
  references public.connect_star_applications (id);

-- never more than three approved contestants per week (race-safe)
create or replace function public.connect_star_limit_contestants()
returns trigger language plpgsql as $$
begin
  if new.status = 'approved' and (tg_op = 'INSERT' or old.status is distinct from 'approved') then
    perform pg_advisory_xact_lock(hashtext(new.cycle_id::text));
    if (select count(*) from public.connect_star_applications
        where cycle_id = new.cycle_id and status = 'approved' and id <> new.id) >= 3 then
      raise exception 'A maximum of three contestants can be approved each week';
    end if;
  end if;
  return new;
end $$;
create trigger connect_star_limit_contestants_trg
  before insert or update on public.connect_star_applications
  for each row execute function public.connect_star_limit_contestants();

-- ---------- secret ballot: who voted / what was chosen are kept apart ----------
create table public.connect_star_receipts (
  cycle_id uuid not null references public.connect_star_cycles (id),
  user_id uuid not null,
  primary key (cycle_id, user_id)
);
create table public.connect_star_ballots (
  id uuid primary key default gen_random_uuid(),
  cycle_id uuid not null references public.connect_star_cycles (id),
  application_id uuid not null references public.connect_star_applications (id)
);
create index connect_star_ballots_idx on public.connect_star_ballots (cycle_id, application_id);
create table public.connect_star_turnout (
  cycle_id uuid not null references public.connect_star_cycles (id),
  hour_start timestamptz not null,
  votes int not null default 0,
  new_account_votes int not null default 0,
  primary key (cycle_id, hour_start)
);

create table public.connect_star_consents (
  id bigserial primary key,
  user_id uuid not null,
  cycle_id uuid,
  application_id uuid,
  action text not null check (action in ('granted','withdrawn')),
  version text not null,
  created_at timestamptz not null default now()
);

create table public.connect_star_audit (
  id bigserial primary key,
  cycle_id uuid,
  actor_id uuid,
  action text not null,
  details jsonb,
  created_at timestamptz not null,
  prev_hash text,
  hash text not null
);
create index connect_star_audit_idx on public.connect_star_audit (cycle_id, id);

-- permanence (reuses the existing guard function from the elections work)
create trigger connect_star_ballots_immutable before update or delete on public.connect_star_ballots
  for each row execute function public.connect_block_mutation();
create trigger connect_star_ballots_no_truncate before truncate on public.connect_star_ballots
  for each statement execute function public.connect_block_mutation();
create trigger connect_star_receipts_immutable before update or delete on public.connect_star_receipts
  for each row execute function public.connect_block_mutation();
create trigger connect_star_receipts_no_truncate before truncate on public.connect_star_receipts
  for each statement execute function public.connect_block_mutation();
create trigger connect_star_audit_immutable before update or delete on public.connect_star_audit
  for each row execute function public.connect_block_mutation();
create trigger connect_star_audit_no_truncate before truncate on public.connect_star_audit
  for each statement execute function public.connect_block_mutation();
create trigger connect_star_consents_immutable before update or delete on public.connect_star_consents
  for each row execute function public.connect_block_mutation();

-- ---------- prize ledger: funded -> announced -> approved -> paid ----------
create table public.connect_star_prizes (
  cycle_id uuid primary key references public.connect_star_cycles (id),
  amount numeric(12,2) not null check (amount > 0),
  currency text not null default 'NGN',
  source text not null check (source in ('zetra','sponsor')),
  sponsor_name text,
  sponsor_public boolean not null default false,
  funding_reference text not null check (char_length(trim(funding_reference)) >= 3),
  funded_at timestamptz not null default now(),
  funded_by uuid references auth.users (id),
  announced_at timestamptz,
  announced_by uuid references auth.users (id),
  approved_at timestamptz,
  approved_by uuid references auth.users (id),
  paid_at timestamptz,
  paid_by uuid references auth.users (id),
  payment_reference text,
  paid_to uuid,
  updated_at timestamptz not null default now(),
  check (announced_at is null or announced_at >= funded_at),
  check (approved_at is null or approved_at >= funded_at),
  check (paid_at is null or (approved_at is not null and char_length(trim(coalesce(payment_reference, ''))) >= 4))
);
-- the announced amount cannot change once voting has opened
create or replace function public.connect_star_prize_lock()
returns trigger language plpgsql as $$
declare st text;
begin
  select status into st from public.connect_star_cycles where id = new.cycle_id;
  if st in ('voting','closed','verified','published') and
     (new.amount is distinct from old.amount or new.source is distinct from old.source or new.currency is distinct from old.currency) then
    raise exception 'The prize cannot be changed after voting has opened';
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger connect_star_prize_lock_trg before update on public.connect_star_prizes
  for each row execute function public.connect_star_prize_lock();

-- ---------- winners and Hall of Fame ----------
create table public.connect_star_winners (
  id uuid primary key default gen_random_uuid(),
  cycle_id uuid not null unique references public.connect_star_cycles (id),
  application_id uuid not null references public.connect_star_applications (id),
  user_id uuid not null,
  week_label text not null,
  full_name text,
  department text,
  faculty text,
  bio text check (bio is null or char_length(bio) <= 600),
  photo_path text,
  consent_confirmed boolean not null default false,
  consent_confirmed_by uuid references auth.users (id),
  consent_confirmed_at timestamptz,
  valid_votes int,
  status text not null default 'draft' check (status in ('draft','published','withdrawn','deleted')),
  published_at timestamptz,
  launch_starts_at timestamptz,
  launch_ends_at timestamptz,
  edited_by uuid references auth.users (id),
  edited_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.connect_privacy_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id),
  kind text not null check (kind in ('withdraw_consent','delete_data')),
  subject text not null check (subject in ('hall_entry','star_application','verification')),
  subject_id uuid,
  note text,
  status text not null default 'open' check (status in ('open','done','rejected')),
  due_at timestamptz not null default now() + interval '30 days',
  handled_by uuid references auth.users (id),
  handled_at timestamptz,
  handler_note text,
  created_at timestamptz not null default now()
);

create table public.connect_star_popup_seen (
  user_id uuid not null references auth.users (id) on delete cascade,
  cycle_id uuid not null references public.connect_star_cycles (id),
  seen_at timestamptz not null default now(),
  primary key (user_id, cycle_id)
);
create table public.connect_star_launch_seen (
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null,
  item_id uuid not null,
  seen_on date not null,
  primary key (user_id, kind, item_id)
);

-- ---------- lock every table: RPC functions only ----------
alter table public.connect_student_verifications enable row level security;
alter table public.connect_star_file_retention   enable row level security;
alter table public.connect_star_cycles           enable row level security;
alter table public.connect_star_applications     enable row level security;
alter table public.connect_star_receipts         enable row level security;
alter table public.connect_star_ballots          enable row level security;
alter table public.connect_star_turnout          enable row level security;
alter table public.connect_star_consents         enable row level security;
alter table public.connect_star_audit            enable row level security;
alter table public.connect_star_prizes           enable row level security;
alter table public.connect_star_winners          enable row level security;
alter table public.connect_privacy_requests      enable row level security;
alter table public.connect_star_popup_seen       enable row level security;
alter table public.connect_star_launch_seen      enable row level security;
revoke all on public.connect_student_verifications, public.connect_star_file_retention,
  public.connect_star_cycles, public.connect_star_applications, public.connect_star_receipts,
  public.connect_star_ballots, public.connect_star_turnout, public.connect_star_consents,
  public.connect_star_audit, public.connect_star_prizes, public.connect_star_winners,
  public.connect_privacy_requests, public.connect_star_popup_seen, public.connect_star_launch_seen
  from anon, authenticated;

-- =====================================================================
-- INTERNAL HELPERS (not callable from the app)
-- =====================================================================
create or replace function public.connect_star_log(p_cycle uuid, p_action text, p_details jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare prev text; ts timestamptz := clock_timestamp(); h text;
begin
  perform pg_advisory_xact_lock(hashtext(coalesce(p_cycle::text, 'global')));
  select a.hash into prev from public.connect_star_audit a
   where a.cycle_id is not distinct from p_cycle order by a.id desc limit 1;
  h := encode(sha256(convert_to(
         coalesce(prev, '') || '|' || coalesce(p_cycle::text, '') || '|' || coalesce(auth.uid()::text, '') || '|' ||
         p_action || '|' || coalesce(p_details::text, '') || '|' ||
         to_char(ts at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US'), 'UTF8')), 'hex');
  insert into public.connect_star_audit (cycle_id, actor_id, action, details, created_at, prev_hash, hash)
  values (p_cycle, auth.uid(), p_action, p_details, ts, prev, h);
end $$;

create or replace function public.connect_star_retain(p_bucket text, p_path text, p_days int, p_reason text)
returns void language sql security definer set search_path = public as $$
  insert into public.connect_star_file_retention (bucket, path, reason, delete_after)
  select p_bucket, p_path, p_reason, now() + make_interval(days => p_days)
  where p_path is not null and p_path <> ''
  on conflict (bucket, path) do update
    set delete_after = least(public.connect_star_file_retention.delete_after, excluded.delete_after)
$$;

create or replace function public.connect_star_notify_supers(p_title text, p_body text, p_link text)
returns void language sql security definer set search_path = public as $$
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select distinct r.user_id, 'system', p_title, p_body, p_link
  from public.connect_user_roles r where r.role = 'super_admin'
$$;

create or replace function public.connect_star_eligibility(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p public.connect_profiles%rowtype; missing text[] := '{}';
begin
  select * into p from public.connect_profiles where id = p_user;
  if not found then
    return jsonb_build_object('eligible', false, 'missing', jsonb_build_array('profile'));
  end if;
  if p.account_status <> 'active' then missing := array_append(missing, 'account_active'); end if;
  if p.student_verified_at is null then missing := array_append(missing, 'student_verified'); end if;
  if p.adult_verified_at is null then missing := array_append(missing, 'adult_verified'); end if;
  if p.created_at > now() - interval '3 days' then missing := array_append(missing, 'account_age'); end if;
  if coalesce(trim(p.full_name), '') = '' or coalesce(trim(p.matric_no), '') = ''
     or (p.department_id is null and coalesce(trim(p.department_other), '') = '')
     or (p.faculty_id is null and coalesce(trim(p.faculty_other), '') = '') then
    missing := array_append(missing, 'profile_complete');
  end if;
  return jsonb_build_object('eligible', cardinality(missing) = 0, 'missing', to_jsonb(missing));
end $$;

create or replace function public.connect_star_is_eligible(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((public.connect_star_eligibility(p_user) ->> 'eligible')::boolean, false)
$$;

create or replace function public.connect_star_my_eligibility()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return public.connect_star_eligibility(auth.uid());
end $$;

create or replace function public.connect_star_lagos_today()
returns date language sql stable as $$ select (now() at time zone 'Africa/Lagos')::date $$;

-- =====================================================================
-- STUDENT VERIFICATION (OAUSTECH student + 18 or older)
-- =====================================================================
create or replace function public.connect_verification_submit(p_id_photo_path text, p_dob date)
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); new_id uuid; today date := public.connect_star_lagos_today();
begin
  if me is null then raise exception 'Not signed in'; end if;
  if exists (select 1 from public.connect_profiles where id = me
             and student_verified_at is not null and adult_verified_at is not null) then
    raise exception 'You are already verified';
  end if;
  if p_id_photo_path is null or p_id_photo_path not like (me::text || '/%') then
    raise exception 'Upload a photo of your student ID card first';
  end if;
  if p_dob is null or p_dob > today - interval '14 years' or p_dob < today - interval '90 years' then
    raise exception 'Enter a valid date of birth';
  end if;
  if exists (select 1 from public.connect_student_verifications where user_id = me and status = 'pending') then
    raise exception 'Your request is already waiting for review';
  end if;
  insert into public.connect_student_verifications (user_id, id_photo_path, date_of_birth)
  values (me, p_id_photo_path, p_dob) returning id into new_id;
  perform public.connect_star_log(null, 'verification_submitted', jsonb_build_object('verification', new_id));
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select distinct r.user_id, 'system', 'New student verification request', 'A student is waiting for review.', '/profile/admin/verifications'
  from public.connect_user_roles r where r.role in ('admin','super_admin') and r.user_id <> me;
  return new_id;
end $$;

create or replace function public.connect_my_verification()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); p public.connect_profiles%rowtype; v record;
begin
  if me is null then raise exception 'Not signed in'; end if;
  select * into p from public.connect_profiles where id = me;
  select status, review_note into v from public.connect_student_verifications
   where user_id = me order by created_at desc limit 1;
  return jsonb_build_object(
    'student_verified', p.student_verified_at is not null,
    'adult_verified', p.adult_verified_at is not null,
    'pending', coalesce(v.status = 'pending', false),
    'last_status', v.status,
    'last_note', v.review_note);
end $$;

create or replace function public.connect_admin_verifications(p_status text default 'pending')
returns table (id uuid, user_id uuid, full_name text, matric_no text, level int, id_photo_path text,
               date_of_birth date, status text, review_note text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  return query
  select v.id, v.user_id, pr.full_name, pr.matric_no, pr.current_level, v.id_photo_path,
         v.date_of_birth, v.status, v.review_note, v.created_at
  from public.connect_student_verifications v join public.connect_profiles pr on pr.id = v.user_id
  where v.status = coalesce(p_status, 'pending')
  order by v.created_at asc limit 100;
end $$;

create or replace function public.connect_admin_review_verification(p_id uuid, p_approve boolean, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v public.connect_student_verifications%rowtype; adult boolean := false; today date := public.connect_star_lagos_today();
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  select * into v from public.connect_student_verifications where id = p_id for update;
  if not found or v.status <> 'pending' then raise exception 'This request is not waiting for review'; end if;
  if v.user_id = auth.uid() then raise exception 'You cannot review your own verification'; end if;
  if not coalesce(p_approve, false) and char_length(trim(coalesce(p_note, ''))) < 5 then
    raise exception 'Give a short reason so the student can fix the problem';
  end if;
  if coalesce(p_approve, false) then
    adult := v.date_of_birth is not null and extract(year from age(today, v.date_of_birth))::int >= 18;
    update public.connect_profiles
       set student_verified_at = coalesce(student_verified_at, now()),
           adult_verified_at = case when adult then coalesce(adult_verified_at, now()) else adult_verified_at end
     where id = v.user_id;
  end if;
  update public.connect_student_verifications
     set status = case when coalesce(p_approve, false) then 'approved' else 'rejected' end,
         adult_result = case when coalesce(p_approve, false) then adult end,
         review_note = nullif(trim(coalesce(p_note, '')), ''), reviewed_by = auth.uid(),
         reviewed_at = now(), date_of_birth = null
   where id = p_id;
  perform public.connect_star_retain('connect-verification', v.id_photo_path, 30, 'verification evidence');
  perform public.connect_star_log(null, 'verification_reviewed',
          jsonb_build_object('verification', p_id, 'approved', coalesce(p_approve, false), 'adult', adult));
  insert into public.connect_notifications (user_id, kind, title, body, link)
  values (v.user_id, 'system',
          case when coalesce(p_approve, false) then 'You are verified' else 'Verification not approved' end,
          case when coalesce(p_approve, false) and adult then 'You can now join Campus Star.'
               when coalesce(p_approve, false) then 'Verified as a student. The Campus Star cash contest is for students aged 18 or older.'
               else coalesce(nullif(trim(p_note), ''), 'Please try again with a clearer photo.') end,
          '/profile/verification');
end $$;

-- =====================================================================
-- WEEKLY CONTEST MANAGEMENT
-- =====================================================================
create or replace function public.connect_star_default_dates()
returns table (week_label text, apps_open_at timestamptz, apps_close_at timestamptz,
               voting_opens_at timestamptz, voting_closes_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare today date := public.connect_star_lagos_today(); f date;
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  f := today + ((5 - extract(isodow from today)::int + 7) % 7);
  return query select
    to_char(f, 'IYYY-"W"IW'),
    (f::timestamp) at time zone 'Africa/Lagos',
    ((f + 3)::timestamp) at time zone 'Africa/Lagos',
    ((f + 5)::timestamp) at time zone 'Africa/Lagos',
    ((f + 7)::timestamp + interval '12 hours') at time zone 'Africa/Lagos';
end $$;

create or replace function public.connect_star_cycle_save(
  p_id uuid, p_week_label text, p_apps_open timestamptz, p_apps_close timestamptz,
  p_voting_open timestamptz, p_voting_close timestamptz, p_criteria text)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid; st text;
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  if not (p_apps_open < p_apps_close and p_apps_close <= p_voting_open and p_voting_open < p_voting_close) then
    raise exception 'Dates must run in order: applications open, applications close, voting opens, voting closes';
  end if;
  if char_length(trim(coalesce(p_criteria, ''))) < 20 then raise exception 'Write the eligibility criteria (at least 20 characters)'; end if;
  begin
    if p_id is null then
      insert into public.connect_star_cycles (week_label, criteria, apps_open_at, apps_close_at, voting_opens_at, voting_closes_at, created_by)
      values (trim(p_week_label), trim(p_criteria), p_apps_open, p_apps_close, p_voting_open, p_voting_close, auth.uid())
      returning id into new_id;
    else
      select status into st from public.connect_star_cycles where id = p_id for update;
      if st is null then raise exception 'Contest not found'; end if;
      if st not in ('draft','scheduled') then raise exception 'Dates can only be edited before applications open'; end if;
      update public.connect_star_cycles set week_label = trim(p_week_label), criteria = trim(p_criteria),
             apps_open_at = p_apps_open, apps_close_at = p_apps_close,
             voting_opens_at = p_voting_open, voting_closes_at = p_voting_close
       where id = p_id returning id into new_id;
    end if;
  exception when unique_violation then
    raise exception 'A contest with that week label already exists';
  end;
  perform public.connect_star_log(new_id, 'cycle_saved', jsonb_build_object('week', trim(p_week_label)));
  return new_id;
end $$;

create or replace function public.connect_star_tick()
returns void language plpgsql security definer set search_path = public as $$
declare c public.connect_star_cycles%rowtype; contestants int; funded boolean; top_votes int; top_n int; total int;
begin
  for c in select * from public.connect_star_cycles where status = 'scheduled' and now() >= apps_open_at for update loop
    update public.connect_star_cycles set status = 'applications' where id = c.id;
    perform public.connect_star_log(c.id, 'applications_opened', '{}'::jsonb);
    insert into public.connect_notifications (user_id, kind, title, body, link)
    select pr.id, 'announcement', 'Campus Star applications are open',
           'Nominate yourself for ' || c.week_label || '. Applications close soon.', '/explore/campus-star'
    from public.connect_profiles pr
    where pr.account_status = 'active' and pr.student_verified_at is not null and pr.adult_verified_at is not null
      and public.connect_wants_notification(pr.id, 'announcement');
  end loop;

  for c in select * from public.connect_star_cycles where status = 'applications' and now() >= apps_close_at for update loop
    update public.connect_star_cycles set status = 'review' where id = c.id;
    perform public.connect_star_log(c.id, 'review_started', '{}'::jsonb);
  end loop;

  for c in select * from public.connect_star_cycles where status = 'review' and now() >= voting_opens_at for update loop
    select count(*) into contestants from public.connect_star_applications where cycle_id = c.id and status = 'approved';
    select exists (select 1 from public.connect_star_prizes where cycle_id = c.id) into funded;
    if contestants >= 2 and funded then
      update public.connect_star_cycles set status = 'voting' where id = c.id;
      perform public.connect_star_log(c.id, 'voting_opened', jsonb_build_object('contestants', contestants, 'auto', true));
      insert into public.connect_notifications (user_id, kind, title, body, link)
      select pr.id, 'announcement', 'Voting is open: Campus Star',
             'Pick your favourite contestant for ' || c.week_label || '. One vote each, and votes are secret.', '/explore/campus-star'
      from public.connect_profiles pr
      where pr.account_status = 'active' and pr.student_verified_at is not null and pr.adult_verified_at is not null
        and public.connect_wants_notification(pr.id, 'announcement');
    end if;
  end loop;

  for c in select * from public.connect_star_cycles where status = 'voting' and now() >= voting_closes_at for update loop
    select count(*) into total from public.connect_star_ballots where cycle_id = c.id;
    if total = 0 then
      update public.connect_star_cycles set status = 'void', void_reason = 'No votes were cast' where id = c.id;
      perform public.connect_star_log(c.id, 'voided', jsonb_build_object('reason', 'no votes'));
    else
      select max(n) into top_votes from (select count(b.id) n from public.connect_star_applications a
         left join public.connect_star_ballots b on b.application_id = a.id
         where a.cycle_id = c.id and a.status = 'approved' group by a.id) t;
      select count(*) into top_n from (select count(b.id) n from public.connect_star_applications a
         left join public.connect_star_ballots b on b.application_id = a.id
         where a.cycle_id = c.id and a.status = 'approved' group by a.id having count(b.id) = top_votes) t;
      update public.connect_star_cycles set status = 'closed', tie = (top_n > 1) where id = c.id;
      perform public.connect_star_log(c.id, 'voting_closed', jsonb_build_object('tie', top_n > 1));
      perform public.connect_star_notify_supers('Campus Star voting has closed',
              'Verify the result for ' || c.week_label || '.', '/profile/admin/campus-star');
    end if;
  end loop;
end $$;

create or replace function public.connect_star_cycle_action(
  p_cycle uuid, p_action text, p_note text default null, p_new_close timestamptz default null)
returns void language plpgsql security definer set search_path = public as $$
declare c public.connect_star_cycles%rowtype; contestants int; funded boolean; sup boolean := public.connect_is_super();
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  select * into c from public.connect_star_cycles where id = p_cycle for update;
  if not found then raise exception 'Contest not found'; end if;

  if p_action = 'schedule' then
    if c.status <> 'draft' then raise exception 'Only a draft can be scheduled'; end if;
    if c.apps_close_at <= now() then raise exception 'The application dates are already in the past'; end if;
    update public.connect_star_cycles set status = 'scheduled' where id = p_cycle;
  elsif p_action = 'unschedule' then
    if c.status <> 'scheduled' then raise exception 'Only a scheduled contest can go back to draft'; end if;
    update public.connect_star_cycles set status = 'draft' where id = p_cycle;
  elsif p_action = 'open_voting' then
    if c.status <> 'review' then raise exception 'Voting can only open after the review stage'; end if;
    select count(*) into contestants from public.connect_star_applications where cycle_id = p_cycle and status = 'approved';
    select exists (select 1 from public.connect_star_prizes where cycle_id = p_cycle) into funded;
    if contestants < 2 then raise exception 'At least two approved contestants are needed to hold a vote'; end if;
    if not funded then raise exception 'The prize must be funded before voting can open'; end if;
    if now() >= c.voting_closes_at then raise exception 'The voting window has already passed. Change the dates first'; end if;
    update public.connect_star_cycles set status = 'voting', voting_opens_at = least(voting_opens_at, now()) where id = p_cycle;
    insert into public.connect_notifications (user_id, kind, title, body, link)
    select pr.id, 'announcement', 'Voting is open: Campus Star',
           'Pick your favourite contestant for ' || c.week_label || '. One vote each, and votes are secret.', '/explore/campus-star'
    from public.connect_profiles pr
    where pr.account_status = 'active' and pr.student_verified_at is not null and pr.adult_verified_at is not null
      and public.connect_wants_notification(pr.id, 'announcement');
  elsif p_action = 'close_voting' then
    if not sup then raise exception 'Only the Super Admin can close voting early'; end if;
    if c.status <> 'voting' then raise exception 'Voting is not open'; end if;
    update public.connect_star_cycles set voting_closes_at = now() where id = p_cycle;
    perform public.connect_star_tick();
  elsif p_action = 'extend_voting' then
    if not sup then raise exception 'Only the Super Admin can extend voting'; end if;
    if c.status <> 'closed' or not c.tie or c.extension_used then
      raise exception 'Voting can be extended once, and only after a tie';
    end if;
    if p_new_close is null or p_new_close <= now() or p_new_close > now() + interval '24 hours' then
      raise exception 'Choose a new closing time within the next 24 hours';
    end if;
    update public.connect_star_cycles set status = 'voting', tie = false, extension_used = true,
           voting_closes_at = p_new_close where id = p_cycle;
  elsif p_action = 'void' then
    if c.status in ('published','void') then raise exception 'This contest can no longer be voided'; end if;
    if c.status in ('voting','closed','verified') and not sup then raise exception 'Only the Super Admin can void a contest once voting has opened'; end if;
    if char_length(trim(coalesce(p_note, ''))) < 5 then raise exception 'Give a reason for voiding'; end if;
    update public.connect_star_cycles set status = 'void', void_reason = trim(p_note) where id = p_cycle;
    perform public.connect_star_retain('connect-star-photos', a.photo_path, 14, 'contest voided')
      from public.connect_star_applications a where a.cycle_id = p_cycle;
  else
    raise exception 'Unknown action';
  end if;
  perform public.connect_star_log(p_cycle, 'cycle_' || p_action, jsonb_build_object('note', p_note));
end $$;

create or replace function public.connect_star_admin_cycles()
returns table (id uuid, week_label text, status text, criteria text, apps_open_at timestamptz,
               apps_close_at timestamptz, voting_opens_at timestamptz, voting_closes_at timestamptz,
               pending_count bigint, approved_count bigint, prize_funded boolean, prize_announced boolean,
               ready_for_voting boolean, tie boolean, extension_used boolean, valid_votes int, void_reason text)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare sup boolean := public.connect_is_super();
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  perform public.connect_star_tick();
  return query
  select c.id, c.week_label, c.status, c.criteria, c.apps_open_at, c.apps_close_at, c.voting_opens_at, c.voting_closes_at,
         (select count(*) from public.connect_star_applications a where a.cycle_id = c.id and a.status = 'pending'),
         (select count(*) from public.connect_star_applications a where a.cycle_id = c.id and a.status = 'approved'),
         exists (select 1 from public.connect_star_prizes p where p.cycle_id = c.id),
         exists (select 1 from public.connect_star_prizes p where p.cycle_id = c.id and p.announced_at is not null),
         ((select count(*) from public.connect_star_applications a where a.cycle_id = c.id and a.status = 'approved') >= 2
          and exists (select 1 from public.connect_star_prizes p where p.cycle_id = c.id)),
         case when sup then c.tie else null end,
         c.extension_used,
         case when sup or c.status = 'published' then c.valid_votes else null end,
         c.void_reason
  from public.connect_star_cycles c order by c.apps_open_at desc limit 30;
end $$;

-- =====================================================================
-- NOMINATIONS (applications)
-- =====================================================================
create or replace function public.connect_star_apply(p_cycle uuid, p_photo_path text, p_reason text, p_consent boolean)
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); c public.connect_star_cycles%rowtype; p public.connect_profiles%rowtype;
        ex public.connect_star_applications%rowtype; new_id uuid; dept text; fac text;
begin
  if me is null then raise exception 'Not signed in'; end if;
  if not public.connect_flag('campus_star_enabled') then raise exception 'Campus Star is paused right now'; end if;
  select * into c from public.connect_star_cycles where id = p_cycle;
  if not found or c.status <> 'applications' or now() < c.apps_open_at or now() >= c.apps_close_at then
    raise exception 'Applications are not open';
  end if;
  if not public.connect_star_is_eligible(me) then
    raise exception 'You must be a verified OAUSTECH student aged 18 or older with a complete profile and an account at least 3 days old';
  end if;
  if not coalesce(p_consent, false) then raise exception 'You must agree to the display of your name and photo'; end if;
  if p_photo_path is null or p_photo_path not like (me::text || '/%') then raise exception 'Add your photo'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 20 or char_length(trim(p_reason)) > 500 then
    raise exception 'Explain in 20 to 500 characters why you deserve recognition';
  end if;
  select * into p from public.connect_profiles where id = me;
  select name into dept from public.connect_departments where id = p.department_id;
  select name into fac from public.connect_faculties where id = p.faculty_id;
  dept := coalesce(dept, p.department_other);
  fac := coalesce(fac, p.faculty_other);

  select * into ex from public.connect_star_applications where cycle_id = p_cycle and user_id = me;
  if found then
    if ex.status in ('pending','approved') then raise exception 'You have already applied this week'; end if;
    if ex.status = 'rejected' then raise exception 'Your application this week was not approved'; end if;
    update public.connect_star_applications
       set status = 'pending', full_name = p.full_name, department = dept, faculty = fac, photo_path = p_photo_path,
           reason = trim(p_reason), consent_version = 'star-consent-v1', consented_at = now(),
           review_note = null, reviewed_by = null, reviewed_at = null, photo_hidden = false
     where id = ex.id returning id into new_id;
  else
    insert into public.connect_star_applications
      (cycle_id, user_id, full_name, department, faculty, photo_path, reason, consent_version, consented_at)
    values (p_cycle, me, p.full_name, dept, fac, p_photo_path, trim(p_reason), 'star-consent-v1', now())
    returning id into new_id;
  end if;
  insert into public.connect_star_consents (user_id, cycle_id, application_id, action, version)
  values (me, p_cycle, new_id, 'granted', 'star-consent-v1');
  perform public.connect_star_log(p_cycle, 'application_submitted', jsonb_build_object('application', new_id));
  return new_id;
end $$;

create or replace function public.connect_star_withdraw_application(p_application uuid)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); a public.connect_star_applications%rowtype; c public.connect_star_cycles%rowtype;
begin
  if me is null then raise exception 'Not signed in'; end if;
  select * into a from public.connect_star_applications where id = p_application and user_id = me for update;
  if not found then raise exception 'Application not found'; end if;
  select * into c from public.connect_star_cycles where id = a.cycle_id;
  if a.status in ('rejected','withdrawn') then raise exception 'Already closed'; end if;
  if a.status = 'pending' or (a.status = 'approved' and c.status in ('applications','review')) then
    update public.connect_star_applications set status = 'withdrawn', photo_hidden = true where id = a.id;
    perform public.connect_star_retain('connect-star-photos', a.photo_path, 14, 'application withdrawn');
    insert into public.connect_star_consents (user_id, cycle_id, application_id, action, version)
    values (me, a.cycle_id, a.id, 'withdrawn', 'star-consent-v1');
    perform public.connect_star_log(a.cycle_id, 'application_withdrawn', jsonb_build_object('application', a.id));
  elsif a.status = 'approved' and c.status = 'voting' then
    -- votes already exist: hide the photo at once and let a Super Admin decide the rest
    update public.connect_star_applications set photo_hidden = true where id = a.id;
    insert into public.connect_star_consents (user_id, cycle_id, application_id, action, version)
    values (me, a.cycle_id, a.id, 'withdrawn', 'star-consent-v1');
    insert into public.connect_privacy_requests (user_id, kind, subject, subject_id, note)
    values (me, 'withdraw_consent', 'star_application', a.id, 'Contestant withdrew consent during voting');
    perform public.connect_star_notify_supers('Contestant withdrew consent',
            'A contestant asked to be removed during voting. Review the privacy queue.', '/profile/admin/privacy');
    perform public.connect_star_log(a.cycle_id, 'consent_withdrawn_during_voting', jsonb_build_object('application', a.id));
  else
    raise exception 'This application can no longer be withdrawn here. Use a privacy request';
  end if;
end $$;

create or replace function public.connect_star_admin_applications(p_cycle uuid)
returns table (id uuid, user_id uuid, full_name text, department text, faculty text, photo_path text,
               reason text, status text, review_note text, consented_at timestamptz, eligible boolean, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  return query
  select a.id, a.user_id, a.full_name, a.department, a.faculty, a.photo_path, a.reason, a.status, a.review_note,
         a.consented_at, public.connect_star_is_eligible(a.user_id), a.created_at
  from public.connect_star_applications a where a.cycle_id = p_cycle order by a.created_at asc;
end $$;

create or replace function public.connect_star_review_application(p_id uuid, p_approve boolean, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare a public.connect_star_applications%rowtype; c public.connect_star_cycles%rowtype;
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  select * into a from public.connect_star_applications where id = p_id for update;
  if not found or a.status <> 'pending' then raise exception 'This application is not waiting for review'; end if;
  if a.user_id = auth.uid() then raise exception 'You cannot review your own application'; end if;
  select * into c from public.connect_star_cycles where id = a.cycle_id;
  if c.status not in ('applications','review') then raise exception 'Applications can only be reviewed before voting opens'; end if;
  if coalesce(p_approve, false) then
    if not public.connect_star_is_eligible(a.user_id) then raise exception 'The applicant no longer meets the eligibility rules'; end if;
    update public.connect_star_applications set status = 'approved', review_note = nullif(trim(coalesce(p_note, '')), ''),
           reviewed_by = auth.uid(), reviewed_at = now() where id = p_id;
  else
    if char_length(trim(coalesce(p_note, ''))) < 5 then raise exception 'Give a short reason for the decision'; end if;
    update public.connect_star_applications set status = 'rejected', review_note = trim(p_note),
           reviewed_by = auth.uid(), reviewed_at = now(), photo_hidden = true where id = p_id;
    perform public.connect_star_retain('connect-star-photos', a.photo_path, 14, 'application rejected');
  end if;
  perform public.connect_star_log(a.cycle_id, 'application_reviewed',
          jsonb_build_object('application', p_id, 'approved', coalesce(p_approve, false)));
  insert into public.connect_notifications (user_id, kind, title, body, link)
  values (a.user_id, 'system',
          case when coalesce(p_approve, false) then 'You are a Campus Star contestant' else 'Campus Star application not approved' end,
          case when coalesce(p_approve, false) then 'Good luck! Voting opens soon.' else trim(p_note) end,
          '/explore/campus-star');
end $$;

-- =====================================================================
-- STUDENT VIEW: current contest (no live counts, ever)
-- =====================================================================
create or replace function public.connect_star_current()
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); v_c public.connect_star_cycles%rowtype; v_elig jsonb; v_app record;
        v_contestants jsonb := '[]'::jsonb; v_prize jsonb := null; v_voted boolean := false;
        v_popup boolean := false; v_stage text;
begin
  if me is null then raise exception 'Not signed in'; end if;
  perform public.connect_star_tick();
  v_elig := public.connect_star_eligibility(me);
  select * into v_c from public.connect_star_cycles
   where status in ('applications','review','voting','closed','verified')
      or (status = 'published' and published_at > now() - interval '7 days')
   order by apps_open_at desc limit 1;
  if v_c.id is null then
    return jsonb_build_object('enabled', public.connect_flag('campus_star_enabled'), 'cycle', null, 'eligibility', v_elig);
  end if;
  v_stage := case when v_c.status in ('closed','verified') then 'counting' else v_c.status end;
  select a.id, a.status, a.review_note, a.photo_hidden into v_app
    from public.connect_star_applications a where a.cycle_id = v_c.id and a.user_id = me;
  select exists (select 1 from public.connect_star_receipts r where r.cycle_id = v_c.id and r.user_id = me) into v_voted;
  if v_c.status = 'voting' then
    select coalesce(jsonb_agg(jsonb_build_object(
             'application_id', a.id, 'full_name', a.full_name, 'department', a.department, 'faculty', a.faculty,
             'photo_path', case when a.photo_hidden then null else a.photo_path end,
             'reason', a.reason, 'is_me', a.user_id = me)
           order by md5(me::text || a.id::text)), '[]'::jsonb)
      into v_contestants
      from public.connect_star_applications a where a.cycle_id = v_c.id and a.status = 'approved';
  end if;
  select jsonb_build_object('amount', p.amount, 'currency', p.currency,
         'sponsor', case when p.sponsor_public then p.sponsor_name end)
    into v_prize from public.connect_star_prizes p where p.cycle_id = v_c.id and p.announced_at is not null;
  v_popup := v_c.status = 'applications' and now() >= v_c.apps_open_at and now() < v_c.apps_close_at
             and extract(isodow from (now() at time zone 'Africa/Lagos'))::int = 5
             and v_app.id is null
             and not exists (select 1 from public.connect_star_popup_seen s where s.user_id = me and s.cycle_id = v_c.id);
  return jsonb_build_object(
    'enabled', public.connect_flag('campus_star_enabled'),
    'cycle', jsonb_build_object('id', v_c.id, 'week_label', v_c.week_label, 'stage', v_stage, 'criteria', v_c.criteria,
             'apps_open_at', v_c.apps_open_at, 'apps_close_at', v_c.apps_close_at,
             'voting_opens_at', v_c.voting_opens_at, 'voting_closes_at', v_c.voting_closes_at,
             'valid_votes', case when v_c.status = 'published' then v_c.valid_votes end),
    'eligibility', v_elig,
    'my_application', case when v_app.id is null then null else
        jsonb_build_object('id', v_app.id, 'status', v_app.status, 'note', v_app.review_note, 'photo_hidden', v_app.photo_hidden) end,
    'contestants', v_contestants,
    'has_voted', v_voted,
    'prize', v_prize,
    'show_friday_popup', v_popup);
end $$;

create or replace function public.connect_star_popup_seen(p_cycle uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  insert into public.connect_star_popup_seen (user_id, cycle_id) values (auth.uid(), p_cycle) on conflict do nothing;
end $$;

-- =====================================================================
-- SECRET VOTING
-- =====================================================================
create or replace function public.connect_star_cast_vote(p_application uuid)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); a public.connect_star_applications%rowtype; c public.connect_star_cycles%rowtype;
        hb timestamptz := date_trunc('hour', now()); fresh boolean;
begin
  if me is null then raise exception 'Not signed in'; end if;
  if not public.connect_flag('campus_star_enabled') then raise exception 'Campus Star is paused right now'; end if;
  select * into a from public.connect_star_applications where id = p_application;
  if not found or a.status <> 'approved' then raise exception 'That contestant is not on the ballot'; end if;
  select * into c from public.connect_star_cycles where id = a.cycle_id;
  if c.status <> 'voting' or now() < c.voting_opens_at or now() >= c.voting_closes_at then
    raise exception 'Voting is not open';
  end if;
  if a.user_id = me then raise exception 'You cannot vote for yourself'; end if;
  if not public.connect_star_is_eligible(me) then
    raise exception 'Only verified OAUSTECH students aged 18 or older can vote';
  end if;
  begin
    insert into public.connect_star_receipts (cycle_id, user_id) values (c.id, me);
  exception when unique_violation then
    raise exception 'You have already voted this week';
  end;
  insert into public.connect_star_ballots (cycle_id, application_id) values (c.id, a.id);
  fresh := exists (select 1 from public.connect_profiles where id = me and created_at > now() - interval '7 days');
  insert into public.connect_star_turnout (cycle_id, hour_start, votes, new_account_votes)
  values (c.id, hb, 1, case when fresh then 1 else 0 end)
  on conflict (cycle_id, hour_start) do update
    set votes = public.connect_star_turnout.votes + 1,
        new_account_votes = public.connect_star_turnout.new_account_votes + case when fresh then 1 else 0 end;
end $$;

-- =====================================================================
-- RESULTS (Super Admin only, only after voting closes)
-- =====================================================================
create or replace function public.connect_star_tally(p_cycle uuid)
returns table (application_id uuid, full_name text, votes bigint)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare st text;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can see results'; end if;
  select status into st from public.connect_star_cycles where id = p_cycle;
  if st is null or st not in ('closed','verified','published') then
    raise exception 'Results stay hidden until voting has closed';
  end if;
  return query
  select a.id, a.full_name, count(b.id)
  from public.connect_star_applications a
  left join public.connect_star_ballots b on b.application_id = a.id
  where a.cycle_id = p_cycle and a.status = 'approved'
  group by a.id, a.full_name order by count(b.id) desc, a.full_name;
end $$;

create or replace function public.connect_star_fraud_overview(p_cycle uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare eligible_n int; total int; fresh int;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can see this'; end if;
  select count(*) into eligible_n from public.connect_profiles
   where account_status = 'active' and student_verified_at is not null and adult_verified_at is not null
     and created_at <= now() - interval '3 days';
  select coalesce(sum(votes), 0), coalesce(sum(new_account_votes), 0) into total, fresh
    from public.connect_star_turnout where cycle_id = p_cycle;
  return jsonb_build_object(
    'votes', total, 'receipts', (select count(*) from public.connect_star_receipts where cycle_id = p_cycle),
    'ballots', (select count(*) from public.connect_star_ballots where cycle_id = p_cycle),
    'eligible_students', eligible_n,
    'turnout_percent', case when eligible_n = 0 then 0 else round(100.0 * total / eligible_n, 1) end,
    'votes_from_new_accounts', fresh,
    'hourly', (select coalesce(jsonb_agg(jsonb_build_object('hour', hour_start, 'votes', votes, 'new_accounts', new_account_votes)
                                         order by hour_start), '[]'::jsonb)
               from public.connect_star_turnout where cycle_id = p_cycle));
end $$;

create or replace function public.connect_star_verify(p_cycle uuid, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.connect_star_cycles%rowtype; r_n int; b_n int; top_id uuid; top_votes bigint; second_votes bigint; h text;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can verify results'; end if;
  select * into c from public.connect_star_cycles where id = p_cycle for update;
  if not found or c.status <> 'closed' then raise exception 'Only a closed contest can be verified'; end if;
  select count(*) into r_n from public.connect_star_receipts where cycle_id = p_cycle;
  select count(*) into b_n from public.connect_star_ballots where cycle_id = p_cycle;
  if r_n <> b_n then
    perform public.connect_star_log(p_cycle, 'integrity_failure', jsonb_build_object('receipts', r_n, 'ballots', b_n));
    raise exception 'Integrity check failed: receipts and ballots do not match. Do not publish. Void this contest';
  end if;
  select t.id, t.n into top_id, top_votes from (
    select a.id, count(b.id) n from public.connect_star_applications a
    left join public.connect_star_ballots b on b.application_id = a.id
    where a.cycle_id = p_cycle and a.status = 'approved' group by a.id order by count(b.id) desc limit 1) t;
  select coalesce(max(n), 0) into second_votes from (
    select count(b.id) n from public.connect_star_applications a
    left join public.connect_star_ballots b on b.application_id = a.id
    where a.cycle_id = p_cycle and a.status = 'approved' and a.id <> top_id group by a.id) s;
  if top_id is null or top_votes = 0 then raise exception 'No valid votes. Void this contest'; end if;
  if top_votes = second_votes then
    raise exception 'The top places are tied. Extend voting once or void the contest';
  end if;
  select encode(sha256(convert_to(string_agg(x.id::text || ':' || x.n::text, ',' order by x.id), 'UTF8')), 'hex') into h from (
    select a.id, count(b.id) n from public.connect_star_applications a
    left join public.connect_star_ballots b on b.application_id = a.id
    where a.cycle_id = p_cycle and a.status = 'approved' group by a.id) x;
  update public.connect_star_cycles set status = 'verified', winner_application_id = top_id, valid_votes = b_n,
         result_hash = h, verified_by = auth.uid(), verified_at = now(), tie = false where id = p_cycle;
  perform public.connect_star_log(p_cycle, 'result_verified',
          jsonb_build_object('valid_votes', b_n, 'result_hash', h, 'note', p_note));
  return jsonb_build_object('valid_votes', b_n, 'result_hash', h);
end $$;

-- =====================================================================
-- PRIZE LEDGER: funded -> announced -> approved -> paid
-- =====================================================================
create or replace function public.connect_star_prize_fund(
  p_cycle uuid, p_amount numeric, p_source text, p_sponsor_name text, p_sponsor_public boolean, p_reference text)
returns void language plpgsql security definer set search_path = public as $$
declare st text;
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  select status into st from public.connect_star_cycles where id = p_cycle for update;
  if st is null then raise exception 'Contest not found'; end if;
  if st not in ('draft','scheduled','applications','review') then raise exception 'The prize cannot be changed after voting has opened'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Enter the prize amount'; end if;
  if p_source not in ('zetra','sponsor') then raise exception 'Choose the source of the funds'; end if;
  if p_source = 'sponsor' and char_length(trim(coalesce(p_sponsor_name, ''))) < 2 then raise exception 'Record the sponsor name (kept private unless you make it public)'; end if;
  if char_length(trim(coalesce(p_reference, ''))) < 3 then raise exception 'Enter the funding reference (for example the bank transfer reference)'; end if;
  insert into public.connect_star_prizes (cycle_id, amount, source, sponsor_name, sponsor_public, funding_reference, funded_by)
  values (p_cycle, p_amount, p_source, nullif(trim(coalesce(p_sponsor_name, '')), ''),
          coalesce(p_sponsor_public, false) and p_source = 'sponsor', trim(p_reference), auth.uid())
  on conflict (cycle_id) do update set amount = excluded.amount, source = excluded.source,
    sponsor_name = excluded.sponsor_name, sponsor_public = excluded.sponsor_public,
    funding_reference = excluded.funding_reference, funded_by = auth.uid(), funded_at = now(),
    announced_at = null, announced_by = null;
  perform public.connect_star_log(p_cycle, 'prize_funded', jsonb_build_object('amount', p_amount, 'source', p_source));
end $$;

create or replace function public.connect_star_prize_announce(p_cycle uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  update public.connect_star_prizes set announced_at = now(), announced_by = auth.uid()
   where cycle_id = p_cycle and announced_at is null;
  if not found then raise exception 'Fund the prize first, or it is already announced'; end if;
  perform public.connect_star_log(p_cycle, 'prize_announced', '{}'::jsonb);
end $$;

create or replace function public.connect_star_prize_approve(p_cycle uuid)
returns void language plpgsql security definer set search_path = public as $$
declare st text;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can approve the prize'; end if;
  select status into st from public.connect_star_cycles where id = p_cycle;
  if st not in ('verified','published') then raise exception 'Approve the prize only after the result is verified'; end if;
  update public.connect_star_prizes set approved_at = now(), approved_by = auth.uid()
   where cycle_id = p_cycle and approved_at is null and announced_at is not null;
  if not found then raise exception 'The prize must be funded and announced, and not already approved'; end if;
  perform public.connect_star_log(p_cycle, 'prize_approved', '{}'::jsonb);
end $$;

create or replace function public.connect_star_prize_mark_paid(p_cycle uuid, p_reference text, p_confirmed boolean)
returns void language plpgsql security definer set search_path = public as $$
declare winner uuid;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can record payment'; end if;
  if not coalesce(p_confirmed, false) then raise exception 'Confirm that the payment has actually been made'; end if;
  if char_length(trim(coalesce(p_reference, ''))) < 4 then raise exception 'Enter the payment reference'; end if;
  select a.user_id into winner from public.connect_star_cycles c
    join public.connect_star_applications a on a.id = c.winner_application_id where c.id = p_cycle;
  update public.connect_star_prizes set paid_at = now(), paid_by = auth.uid(), payment_reference = trim(p_reference), paid_to = winner
   where cycle_id = p_cycle and approved_at is not null and paid_at is null;
  if not found then raise exception 'The prize must be approved first, and cannot be paid twice'; end if;
  perform public.connect_star_log(p_cycle, 'prize_paid', jsonb_build_object('reference', trim(p_reference)));
end $$;

create or replace function public.connect_star_prize_get(p_cycle uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r public.connect_star_prizes%rowtype;
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  select * into r from public.connect_star_prizes where cycle_id = p_cycle;
  if not found then return null; end if;
  return jsonb_build_object('amount', r.amount, 'currency', r.currency, 'source', r.source,
    'sponsor_name', r.sponsor_name, 'sponsor_public', r.sponsor_public, 'funding_reference', r.funding_reference,
    'funded_at', r.funded_at, 'announced_at', r.announced_at, 'approved_at', r.approved_at,
    'paid_at', r.paid_at, 'payment_reference', case when public.connect_is_super() then r.payment_reference end,
    'state', case when r.paid_at is not null then 'paid' when r.approved_at is not null then 'approved'
                  when r.announced_at is not null then 'announced' else 'funded' end);
end $$;

-- =====================================================================
-- WINNER PUBLICATION (Super Admin) AND HALL OF FAME
-- =====================================================================
create or replace function public.connect_star_winner_draft(p_cycle uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare c public.connect_star_cycles%rowtype; a public.connect_star_applications%rowtype; w public.connect_star_winners%rowtype;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can prepare the winner'; end if;
  select * into c from public.connect_star_cycles where id = p_cycle;
  if not found or c.status not in ('verified','published') then raise exception 'Verify the result first'; end if;
  select * into a from public.connect_star_applications where id = c.winner_application_id;
  select * into w from public.connect_star_winners where cycle_id = p_cycle;
  return jsonb_build_object(
    'winner_id', w.id, 'status', w.status, 'application_id', a.id,
    'full_name', coalesce(w.full_name, a.full_name), 'department', coalesce(w.department, a.department),
    'faculty', coalesce(w.faculty, a.faculty), 'bio', w.bio, 'photo_path', w.photo_path,
    'consent_confirmed', coalesce(w.consent_confirmed, false),
    'application_photo_path', a.photo_path, 'reason', a.reason, 'week_label', c.week_label,
    'valid_votes', c.valid_votes, 'consented_at', a.consented_at);
end $$;

create or replace function public.connect_star_winner_save(
  p_cycle uuid, p_full_name text, p_department text, p_faculty text, p_bio text, p_photo_path text, p_consent boolean)
returns uuid language plpgsql security definer set search_path = public as $$
declare c public.connect_star_cycles%rowtype; a public.connect_star_applications%rowtype; new_id uuid;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can prepare the winner'; end if;
  select * into c from public.connect_star_cycles where id = p_cycle for update;
  if not found or c.status <> 'verified' then raise exception 'The winner can be prepared after the result is verified and before publication'; end if;
  select * into a from public.connect_star_applications where id = c.winner_application_id;
  if char_length(trim(coalesce(p_full_name, ''))) < 3 then raise exception 'Enter the winner''s full name'; end if;
  if char_length(coalesce(p_bio, '')) > 600 then raise exception 'The biography is limited to 600 characters'; end if;
  if p_photo_path is null or p_photo_path not like (p_cycle::text || '/%') then raise exception 'Upload the winner''s photograph'; end if;
  insert into public.connect_star_winners (cycle_id, application_id, user_id, week_label, full_name, department, faculty, bio,
         photo_path, consent_confirmed, consent_confirmed_by, consent_confirmed_at, valid_votes)
  values (p_cycle, a.id, a.user_id, c.week_label, trim(p_full_name), nullif(trim(coalesce(p_department, '')), ''),
          nullif(trim(coalesce(p_faculty, '')), ''), nullif(trim(coalesce(p_bio, '')), ''), p_photo_path,
          coalesce(p_consent, false), case when coalesce(p_consent, false) then auth.uid() end,
          case when coalesce(p_consent, false) then now() end, c.valid_votes)
  on conflict (cycle_id) do update set
    full_name = excluded.full_name, department = excluded.department, faculty = excluded.faculty, bio = excluded.bio,
    photo_path = excluded.photo_path, consent_confirmed = excluded.consent_confirmed,
    consent_confirmed_by = excluded.consent_confirmed_by, consent_confirmed_at = excluded.consent_confirmed_at,
    valid_votes = excluded.valid_votes
  where public.connect_star_winners.status = 'draft'
  returning id into new_id;
  if new_id is null then raise exception 'This winner has already been published. Use edit instead'; end if;
  perform public.connect_star_log(p_cycle, 'winner_prepared', jsonb_build_object('winner', new_id));
  return new_id;
end $$;

create or replace function public.connect_star_winner_preview(p_cycle uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare w public.connect_star_winners%rowtype; pz jsonb;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can preview'; end if;
  select * into w from public.connect_star_winners where cycle_id = p_cycle;
  if not found then raise exception 'Prepare the winner first'; end if;
  select jsonb_build_object('amount', amount, 'currency', currency) into pz
    from public.connect_star_prizes where cycle_id = p_cycle and announced_at is not null;
  return jsonb_build_object('id', w.id, 'full_name', w.full_name, 'department', w.department, 'faculty', w.faculty,
    'bio', w.bio, 'photo_path', w.photo_path, 'week_label', w.week_label, 'valid_votes', w.valid_votes,
    'consent_confirmed', w.consent_confirmed, 'launch_days', 7, 'prize', pz, 'status', w.status);
end $$;

create or replace function public.connect_star_publish(p_cycle uuid)
returns void language plpgsql security definer set search_path = public as $$
declare c public.connect_star_cycles%rowtype; w public.connect_star_winners%rowtype;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can publish'; end if;
  select * into c from public.connect_star_cycles where id = p_cycle for update;
  if not found or c.status <> 'verified' then raise exception 'Verify the result before publishing'; end if;
  select * into w from public.connect_star_winners where cycle_id = p_cycle for update;
  if not found or w.status <> 'draft' then raise exception 'Prepare the winner details first'; end if;
  if not w.consent_confirmed then raise exception 'Confirm that the winner''s consent is on file'; end if;
  if w.user_id = auth.uid() then raise exception 'You cannot publish your own win. Ask another Super Admin'; end if;
  update public.connect_star_winners set status = 'published', published_at = now(),
         launch_starts_at = now(), launch_ends_at = now() + interval '7 days' where id = w.id;
  update public.connect_star_cycles set status = 'published', published_at = now() where id = p_cycle;
  perform public.connect_star_retain('connect-star-photos', a.photo_path, 30, 'contest finished')
    from public.connect_star_applications a where a.cycle_id = p_cycle and a.status = 'approved';
  perform public.connect_star_log(p_cycle, 'winner_published', jsonb_build_object('winner', w.id, 'valid_votes', c.valid_votes));
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select pr.id, 'announcement', 'Campus Star winner: ' || w.full_name,
         'Meet the winner of ' || w.week_label || ' with ' || c.valid_votes || ' valid votes.', '/explore/hall/' || w.id
  from public.connect_profiles pr
  where pr.account_status = 'active' and public.connect_wants_notification(pr.id, 'announcement');
end $$;

create or replace function public.connect_star_winner_edit(
  p_winner uuid, p_full_name text, p_department text, p_faculty text, p_bio text, p_photo_path text)
returns void language plpgsql security definer set search_path = public as $$
declare w public.connect_star_winners%rowtype;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can edit the winner'; end if;
  select * into w from public.connect_star_winners where id = p_winner for update;
  if not found or w.status <> 'published' then raise exception 'Only a published winner can be edited here'; end if;
  if char_length(trim(coalesce(p_full_name, ''))) < 3 then raise exception 'Enter the winner''s full name'; end if;
  if char_length(coalesce(p_bio, '')) > 600 then raise exception 'The biography is limited to 600 characters'; end if;
  if p_photo_path is not null and p_photo_path not like (w.cycle_id::text || '/%') then raise exception 'Invalid photo'; end if;
  if p_photo_path is not null and p_photo_path is distinct from w.photo_path then
    perform public.connect_star_retain('connect-hall', w.photo_path, 0, 'replaced winner photo');
  end if;
  update public.connect_star_winners set full_name = trim(p_full_name),
         department = nullif(trim(coalesce(p_department, '')), ''), faculty = nullif(trim(coalesce(p_faculty, '')), ''),
         bio = nullif(trim(coalesce(p_bio, '')), ''), photo_path = coalesce(p_photo_path, photo_path),
         edited_by = auth.uid(), edited_at = now() where id = p_winner;
  perform public.connect_star_log(w.cycle_id, 'winner_edited', jsonb_build_object('winner', p_winner));
end $$;

create or replace function public.connect_hall_list()
returns table (id uuid, week_label text, full_name text, department text, faculty text, photo_path text, published_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query select w.id, w.week_label, w.full_name, w.department, w.faculty, w.photo_path, w.published_at
    from public.connect_star_winners w where w.status = 'published' order by w.published_at desc limit 100;
end $$;

create or replace function public.connect_hall_get(p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare w public.connect_star_winners%rowtype;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  select * into w from public.connect_star_winners where id = p_id and status = 'published';
  if not found then return null; end if;
  return jsonb_build_object('id', w.id, 'week_label', w.week_label, 'full_name', w.full_name, 'department', w.department,
    'faculty', w.faculty, 'bio', w.bio, 'photo_path', w.photo_path, 'valid_votes', w.valid_votes,
    'published_at', w.published_at, 'is_me', w.user_id = auth.uid());
end $$;

create or replace function public.connect_star_banner()
returns table (id uuid, full_name text, department text, faculty text, photo_path text, week_label text, launch_ends_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query select w.id, w.full_name, w.department, w.faculty, w.photo_path, w.week_label, w.launch_ends_at
    from public.connect_star_winners w
    where w.status = 'published' and now() >= w.launch_starts_at and now() < w.launch_ends_at
    order by w.launch_starts_at desc limit 1;
end $$;

-- the ONE launch-screen composer: winner first, plus whatever Batch 8 offers
create or replace function public.connect_star_launch()
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); today date := public.connect_star_lagos_today(); w record; show boolean;
        w_json jsonb := null; ad jsonb := null; src text := null;
begin
  if me is null then raise exception 'Not signed in'; end if;
  select coalesce((select show_spotlight from public.connect_user_settings where user_id = me), true) into show;
  if show then
    select * into w from public.connect_star_winners
     where status = 'published' and now() >= launch_starts_at and now() < launch_ends_at
     order by launch_starts_at desc limit 1;
    if w.id is not null and not exists (select 1 from public.connect_star_launch_seen s
         where s.user_id = me and s.kind = 'star_winner' and s.item_id = w.id and s.seen_on = today) then
      w_json := jsonb_build_object('id', w.id, 'full_name', w.full_name, 'department', w.department, 'faculty', w.faculty,
                'bio', w.bio, 'photo_path', w.photo_path, 'week_label', w.week_label, 'launch_ends_at', w.launch_ends_at);
    end if;
  end if;
  -- Batch 8 integration point: never required, never allowed to break the launch
  if to_regprocedure('public.connect_ads_pick_launch_v2()') is not null then
    src := 'connect_ads_pick_launch_v2';
  elsif to_regprocedure('public.connect_ads_pick_launch()') is not null then
    src := 'connect_ads_pick_launch';
  end if;
  if src is not null then
    begin
      execute format('select to_jsonb(t) from public.%I() t limit 1', src) into ad;
    exception when others then
      ad := null; src := null;
    end;
  end if;
  return jsonb_build_object('winner', w_json, 'ad', ad, 'ad_source', src);
end $$;

create or replace function public.connect_star_launch_seen(p_kind text, p_item uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if p_kind <> 'star_winner' then raise exception 'Unknown item'; end if;
  insert into public.connect_star_launch_seen (user_id, kind, item_id, seen_on)
  values (auth.uid(), p_kind, p_item, public.connect_star_lagos_today())
  on conflict (user_id, kind, item_id) do update set seen_on = excluded.seen_on;
end $$;

create or replace function public.connect_star_get_spotlight()
returns boolean language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return coalesce((select show_spotlight from public.connect_user_settings where user_id = auth.uid()), true);
end $$;

create or replace function public.connect_star_set_spotlight(p_show boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  insert into public.connect_user_settings (user_id, show_spotlight) values (auth.uid(), coalesce(p_show, true))
  on conflict (user_id) do update set show_spotlight = excluded.show_spotlight;
end $$;

-- =====================================================================
-- CONSENT WITHDRAWAL AND DELETION REQUESTS
-- =====================================================================
create or replace function public.connect_star_winner_withdraw_consent(p_winner uuid)
returns void language plpgsql security definer set search_path = public as $$
declare w public.connect_star_winners%rowtype;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  select * into w from public.connect_star_winners where id = p_winner and user_id = auth.uid() for update;
  if not found or w.status <> 'published' then raise exception 'Nothing to withdraw'; end if;
  update public.connect_star_winners set status = 'withdrawn', launch_ends_at = least(launch_ends_at, now()) where id = w.id;
  perform public.connect_star_retain('connect-hall', w.photo_path, 0, 'consent withdrawn');
  insert into public.connect_star_consents (user_id, cycle_id, application_id, action, version)
  values (auth.uid(), w.cycle_id, w.application_id, 'withdrawn', 'star-consent-v1');
  insert into public.connect_privacy_requests (user_id, kind, subject, subject_id, note, status, handled_at, handler_note)
  values (auth.uid(), 'withdraw_consent', 'hall_entry', w.id, 'Winner withdrew consent', 'done', now(), 'Applied automatically');
  perform public.connect_star_log(w.cycle_id, 'winner_consent_withdrawn', jsonb_build_object('winner', w.id));
  perform public.connect_star_notify_supers('Winner withdrew consent', 'The Hall of Fame entry was hidden.', '/profile/admin/privacy');
end $$;

create or replace function public.connect_privacy_request_submit(p_kind text, p_subject text, p_subject_id uuid, p_note text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); ok boolean := false; new_id uuid;
begin
  if me is null then raise exception 'Not signed in'; end if;
  if p_kind not in ('withdraw_consent','delete_data') then raise exception 'Invalid request'; end if;
  if p_subject = 'hall_entry' then ok := exists (select 1 from public.connect_star_winners where id = p_subject_id and user_id = me);
  elsif p_subject = 'star_application' then ok := exists (select 1 from public.connect_star_applications where id = p_subject_id and user_id = me);
  elsif p_subject = 'verification' then ok := exists (select 1 from public.connect_student_verifications where id = p_subject_id and user_id = me);
  end if;
  if not ok then raise exception 'That record is not yours'; end if;
  if exists (select 1 from public.connect_privacy_requests where user_id = me and subject = p_subject
             and subject_id = p_subject_id and status = 'open') then
    raise exception 'You already have an open request for this';
  end if;
  insert into public.connect_privacy_requests (user_id, kind, subject, subject_id, note)
  values (me, p_kind, p_subject, p_subject_id, nullif(trim(coalesce(p_note, '')), '')) returning id into new_id;
  perform public.connect_star_notify_supers('New privacy request', 'A student asked to ' ||
          case when p_kind = 'delete_data' then 'delete' else 'withdraw consent for' end || ' their data. Respond within 30 days.',
          '/profile/admin/privacy');
  return new_id;
end $$;

create or replace function public.connect_admin_privacy_requests(p_status text default 'open')
returns table (id uuid, user_id uuid, full_name text, kind text, subject text, subject_id uuid, note text,
               status text, due_at timestamptz, overdue boolean, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can handle privacy requests'; end if;
  return query select r.id, r.user_id, pr.full_name, r.kind, r.subject, r.subject_id, r.note, r.status, r.due_at,
         (r.status = 'open' and r.due_at < now()), r.created_at
    from public.connect_privacy_requests r join public.connect_profiles pr on pr.id = r.user_id
    where r.status = coalesce(p_status, 'open') order by r.due_at asc limit 100;
end $$;

create or replace function public.connect_admin_resolve_privacy_request(p_id uuid, p_action text, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare r public.connect_privacy_requests%rowtype; w public.connect_star_winners%rowtype;
        a public.connect_star_applications%rowtype; v public.connect_student_verifications%rowtype; cst text;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can handle privacy requests'; end if;
  select * into r from public.connect_privacy_requests where id = p_id for update;
  if not found or r.status <> 'open' then raise exception 'This request is already closed'; end if;
  if p_action not in ('done','reject') then raise exception 'Unknown action'; end if;
  if p_action = 'reject' and char_length(trim(coalesce(p_note, ''))) < 5 then raise exception 'Explain why the request cannot be completed'; end if;
  if p_action = 'done' then
    if r.subject = 'hall_entry' then
      select * into w from public.connect_star_winners where id = r.subject_id;
      if found then
        perform public.connect_star_retain('connect-hall', w.photo_path, 0, 'privacy request');
        perform public.connect_star_retain('connect-star-photos', x.photo_path, 0, 'privacy request')
          from public.connect_star_applications x where x.id = w.application_id;
        if r.kind = 'delete_data' then
          update public.connect_star_winners set status = 'deleted', full_name = 'Removed at the winner''s request',
                 department = null, faculty = null, bio = null, photo_path = null,
                 launch_ends_at = least(launch_ends_at, now()) where id = w.id;
        else
          update public.connect_star_winners set status = 'withdrawn', launch_ends_at = least(launch_ends_at, now()) where id = w.id;
        end if;
      end if;
    elsif r.subject = 'star_application' then
      select * into a from public.connect_star_applications where id = r.subject_id;
      if found then
        select status into cst from public.connect_star_cycles where id = a.cycle_id;
        update public.connect_star_applications set photo_hidden = true where id = a.id;
        perform public.connect_star_retain('connect-star-photos', a.photo_path,
                case when cst in ('voting','closed') then 30 else 0 end, 'privacy request');
      end if;
    elsif r.subject = 'verification' then
      select * into v from public.connect_student_verifications where id = r.subject_id;
      if found then perform public.connect_star_retain('connect-verification', v.id_photo_path, 0, 'privacy request'); end if;
    end if;
  end if;
  update public.connect_privacy_requests set status = case when p_action = 'done' then 'done' else 'rejected' end,
         handled_by = auth.uid(), handled_at = now(), handler_note = nullif(trim(coalesce(p_note, '')), '') where id = p_id;
  perform public.connect_star_log(null, 'privacy_request_' || p_action, jsonb_build_object('request', p_id, 'subject', r.subject, 'kind', r.kind));
  insert into public.connect_notifications (user_id, kind, title, body, link)
  values (r.user_id, 'system', 'Your privacy request was ' || case when p_action = 'done' then 'completed' else 'answered' end,
          coalesce(nullif(trim(p_note), ''), 'Your data has been handled as requested.'), '/home/notifications');
end $$;

-- =====================================================================
-- AUDIT (Super Admin)
-- =====================================================================
create or replace function public.connect_star_audit_list(p_cycle uuid default null)
returns table (id bigint, action text, details jsonb, created_at timestamptz, actor_name text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can read the audit trail'; end if;
  return query select a.id, a.action, a.details, a.created_at, pr.full_name
    from public.connect_star_audit a left join public.connect_profiles pr on pr.id = a.actor_id
    where a.cycle_id is not distinct from p_cycle order by a.id desc limit 200;
end $$;

create or replace function public.connect_star_audit_verify(p_cycle uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r record; prev text := null; n int := 0; h text;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can verify the audit trail'; end if;
  for r in select * from public.connect_star_audit where cycle_id is not distinct from p_cycle order by id loop
    n := n + 1;
    h := encode(sha256(convert_to(
           coalesce(prev, '') || '|' || coalesce(r.cycle_id::text, '') || '|' || coalesce(r.actor_id::text, '') || '|' ||
           r.action || '|' || coalesce(r.details::text, '') || '|' ||
           to_char(r.created_at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US'), 'UTF8')), 'hex');
    if r.prev_hash is distinct from prev or r.hash <> h then
      return jsonb_build_object('ok', false, 'rows', n, 'broken_at', r.id);
    end if;
    prev := r.hash;
  end loop;
  return jsonb_build_object('ok', true, 'rows', n);
end $$;

-- =====================================================================
-- STORAGE: private evidence + photos, public winner photos
-- =====================================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('connect-verification', 'connect-verification', false, 3145728, array['image/jpeg','image/png','image/webp']),
  ('connect-star-photos', 'connect-star-photos', false, 2097152, array['image/jpeg','image/png','image/webp']),
  ('connect-hall', 'connect-hall', true, 1048576, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

create or replace function public.connect_star_photo_visible(_name text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.connect_star_is_eligible(auth.uid()) and exists (
    select 1 from public.connect_star_applications a join public.connect_star_cycles c on c.id = a.cycle_id
    where a.photo_path = _name and a.status = 'approved' and not a.photo_hidden and c.status = 'voting')
$$;

create policy "connect verification upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'connect-verification' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "connect verification read" on storage.objects for select to authenticated
  using (bucket_id = 'connect-verification' and ((storage.foldername(name))[1] = auth.uid()::text or public.connect_is_admin()));
create policy "connect star photos upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'connect-star-photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "connect star photos read" on storage.objects for select to authenticated
  using (bucket_id = 'connect-star-photos' and ((storage.foldername(name))[1] = auth.uid()::text
         or public.connect_is_admin() or public.connect_star_photo_visible(name)));
create policy "connect hall upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'connect-hall' and public.connect_is_super());
create policy "connect hall delete" on storage.objects for delete to authenticated
  using (bucket_id = 'connect-hall' and public.connect_is_super());

-- =====================================================================
-- WHO MAY CALL WHAT
-- =====================================================================
revoke all on function public.connect_star_log(uuid, text, jsonb) from public, anon, authenticated;
revoke all on function public.connect_star_retain(text, text, int, text) from public, anon, authenticated;
revoke all on function public.connect_star_notify_supers(text, text, text) from public, anon, authenticated;
revoke all on function public.connect_star_eligibility(uuid) from public, anon, authenticated;
revoke all on function public.connect_star_is_eligible(uuid) from public, anon, authenticated;
revoke all on function public.connect_star_tick() from public, anon, authenticated;
revoke all on function public.connect_star_limit_contestants() from public, anon, authenticated;
revoke all on function public.connect_star_prize_lock() from public, anon, authenticated;
revoke all on function public.connect_star_lagos_today() from public, anon;
grant execute on function public.connect_star_lagos_today() to authenticated;
revoke all on function public.connect_star_photo_visible(text) from public, anon;
grant execute on function public.connect_star_photo_visible(text) to authenticated;

do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in (
      'connect_star_my_eligibility','connect_verification_submit','connect_my_verification',
      'connect_admin_verifications','connect_admin_review_verification',
      'connect_star_default_dates','connect_star_cycle_save','connect_star_cycle_action','connect_star_admin_cycles',
      'connect_star_apply','connect_star_withdraw_application','connect_star_admin_applications',
      'connect_star_review_application','connect_star_current','connect_star_popup_seen','connect_star_cast_vote',
      'connect_star_tally','connect_star_fraud_overview','connect_star_verify',
      'connect_star_prize_fund','connect_star_prize_announce','connect_star_prize_approve',
      'connect_star_prize_mark_paid','connect_star_prize_get',
      'connect_star_winner_draft','connect_star_winner_save','connect_star_winner_preview','connect_star_publish',
      'connect_star_winner_edit','connect_hall_list','connect_hall_get','connect_star_banner',
      'connect_star_launch','connect_star_launch_seen','connect_star_get_spotlight','connect_star_set_spotlight',
      'connect_star_winner_withdraw_consent','connect_privacy_request_submit',
      'connect_admin_privacy_requests','connect_admin_resolve_privacy_request',
      'connect_star_audit_list','connect_star_audit_verify')
  loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
