-- =====================================================================
-- CONNECT (Zetra Systems) - Phase 1 foundation
-- Run once in the Supabase SQL Editor of a NEW project.
-- Creates: roles, faculties/schools, departments, academic sessions,
-- student profiles, auto-profile trigger, RLS policies.
-- No institutional data is inserted: add the official OAUSTECH lists
-- yourself (see supabase/seed_template.sql).
-- =====================================================================

-- ---------- Roles (RBAC). University staff get NO automatic admin. ----------
create type public.connect_app_role as enum
  ('student', 'course_rep', 'moderator', 'admin', 'super_admin');

-- ---------- Configurable lookup tables ----------
create table public.connect_faculties (
  id          uuid primary key default gen_random_uuid(),
  name        text not null unique,
  kind        text not null default 'faculty' check (kind in ('faculty', 'school')),
  is_active   boolean not null default true,
  created_at  timestamptz not null default now()
);

create table public.connect_departments (
  id          uuid primary key default gen_random_uuid(),
  faculty_id  uuid not null references public.connect_faculties (id) on delete restrict,
  name        text not null,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  unique (faculty_id, name)
);
create index connect_departments_faculty_idx on public.connect_departments (faculty_id);

create table public.connect_academic_sessions (
  id          uuid primary key default gen_random_uuid(),
  name        text not null unique check (name ~ '^\d{4}/\d{4}$'),
  is_current  boolean not null default false,
  created_at  timestamptz not null default now()
);
-- only one current session at a time
create unique index connect_academic_sessions_one_current
  on public.connect_academic_sessions (is_current) where is_current;

-- ---------- Roles table ----------
create table public.connect_user_roles (
  user_id     uuid not null references auth.users (id) on delete cascade,
  role        public.connect_app_role not null,
  granted_by  uuid references auth.users (id),
  granted_at  timestamptz not null default now(),
  primary key (user_id, role)
);

-- ---------- Student profiles ----------
create table public.connect_profiles (
  id                uuid primary key references auth.users (id) on delete cascade,
  connect_id        text not null unique
                    default ('CNT-' || upper(substr(md5(gen_random_uuid()::text), 1, 8))),
  full_name         text not null check (char_length(trim(full_name)) between 2 and 120),
  matric_no         text not null check (char_length(trim(matric_no)) between 1 and 40),
  phone             text,
  faculty_id        uuid references public.connect_faculties (id),
  faculty_other     text,
  department_id     uuid references public.connect_departments (id),
  department_other  text,
  current_level     int  not null check (current_level in (100, 200, 300, 400, 500, 600)),
  academic_session  text not null,
  avatar_url        text,
  account_status    text not null default 'active' check (account_status in ('active', 'suspended')),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
-- one account per matric number (case/space-insensitive); no format imposed
create unique index connect_profiles_matric_unique on public.connect_profiles (upper(trim(matric_no)));
create index connect_profiles_department_idx on public.connect_profiles (department_id);
create index connect_profiles_faculty_idx    on public.connect_profiles (faculty_id);
create index connect_profiles_level_idx      on public.connect_profiles (current_level);

-- ---------- Helper functions ----------
create or replace function public.connect_set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

create trigger connect_profiles_set_updated_at
  before update on public.connect_profiles
  for each row execute function public.connect_set_updated_at();

create or replace function public.connect_has_role(_user_id uuid, _role public.connect_app_role)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.connect_user_roles where user_id = _user_id and role = _role
  )
$$;

create or replace function public.connect_is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.connect_user_roles
    where user_id = auth.uid() and role in ('admin', 'super_admin')
  )
$$;

-- ---------- Auto-create profile + student role on sign-up ----------
-- The app sends registration details as sign-up metadata. A trigger creates
-- the profile, so it works even when email confirmation is ON (no session yet).
-- Roles are NEVER taken from metadata: every new user is just a 'student'.
create or replace function public.connect_handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
begin
  -- only act on CONNECT sign-ups; other apps in this project are untouched
  if m->>'app' is distinct from 'connect' then
    return new;
  end if;

  insert into public.connect_profiles (
    id, full_name, matric_no, phone,
    faculty_id, faculty_other, department_id, department_other,
    current_level, academic_session
  ) values (
    new.id,
    trim(m->>'full_name'),
    upper(trim(m->>'matric_no')),
    nullif(trim(m->>'phone'), ''),
    nullif(m->>'faculty_id', '')::uuid,
    nullif(trim(m->>'faculty_other'), ''),
    nullif(m->>'department_id', '')::uuid,
    nullif(trim(m->>'department_other'), ''),
    (m->>'current_level')::int,
    trim(m->>'academic_session')
  );

  insert into public.connect_user_roles (user_id, role) values (new.id, 'student');
  return new;
end $$;

revoke execute on function public.connect_handle_new_user() from public, anon, authenticated;

create trigger connect_on_auth_user_created
  after insert on auth.users
  for each row execute function public.connect_handle_new_user();

-- ---------- Row Level Security ----------
alter table public.connect_faculties         enable row level security;
alter table public.connect_departments       enable row level security;
alter table public.connect_academic_sessions enable row level security;
alter table public.connect_user_roles        enable row level security;
alter table public.connect_profiles          enable row level security;

-- Lookup lists are readable before login (needed on the registration form).
create policy "faculties readable"  on public.connect_faculties
  for select to anon, authenticated using (is_active);
create policy "departments readable" on public.connect_departments
  for select to anon, authenticated using (is_active);
create policy "sessions readable"   on public.connect_academic_sessions
  for select to anon, authenticated using (true);

-- Only admins can change them.
create policy "faculties admin"   on public.connect_faculties
  for all to authenticated using (public.connect_is_admin()) with check (public.connect_is_admin());
create policy "departments admin" on public.connect_departments
  for all to authenticated using (public.connect_is_admin()) with check (public.connect_is_admin());
create policy "sessions admin"    on public.connect_academic_sessions
  for all to authenticated using (public.connect_is_admin()) with check (public.connect_is_admin());

-- Profiles: private. Students see and edit only their own; admins can read.
create policy "profile read own"   on public.connect_profiles
  for select to authenticated using (id = auth.uid());
create policy "profile read admin" on public.connect_profiles
  for select to authenticated using (public.connect_is_admin());
create policy "profile update own" on public.connect_profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- Column-level protection: students may change only these fields.
-- (connect_id, matric_no, account_status and id cannot be edited from the app.)
revoke insert, update, delete on public.connect_profiles from anon, authenticated;
grant update (full_name, phone, current_level, academic_session,
              faculty_id, faculty_other, department_id, department_other,
              avatar_url)
  on public.connect_profiles to authenticated;

-- Roles: users can see their own roles; only super_admin manages roles.
create policy "roles read own" on public.connect_user_roles
  for select to authenticated using (user_id = auth.uid());
create policy "roles manage super_admin" on public.connect_user_roles
  for all to authenticated
  using (public.connect_has_role(auth.uid(), 'super_admin'))
  with check (public.connect_has_role(auth.uid(), 'super_admin'));
