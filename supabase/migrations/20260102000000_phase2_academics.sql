-- =====================================================================
-- CONNECT Phase 2: Academics  (run AFTER the Phase 1 script)
-- =====================================================================

-- moderator helper (also used by Phase 3)
create or replace function public.connect_is_moderator()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.connect_user_roles
    where user_id = auth.uid() and role in ('moderator','admin','super_admin')
  )
$$;

-- ---------- My courses (also drives CGPA) ----------
create table public.connect_student_courses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  code text not null check (char_length(trim(code)) between 2 and 20),
  title text not null check (char_length(trim(title)) between 2 and 150),
  units int not null check (units between 1 and 12),
  semester text not null check (semester in ('first','second')),
  session text not null check (session ~ '^\d{4}/\d{4}$'),
  lecturer text,
  grade text check (grade in ('A','B','C','D','E','F')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index connect_student_courses_unique
  on public.connect_student_courses (user_id, upper(trim(code)), session);
create index connect_student_courses_user_idx
  on public.connect_student_courses (user_id, session, semester);
create trigger connect_student_courses_updated
  before update on public.connect_student_courses
  for each row execute function public.connect_set_updated_at();

-- ---------- Timetable ----------
create table public.connect_timetable_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  course_code text not null check (char_length(trim(course_code)) between 2 and 20),
  title text,
  day_of_week int not null check (day_of_week between 1 and 7),
  start_time time not null,
  end_time time not null,
  venue text,
  created_at timestamptz not null default now(),
  check (end_time > start_time)
);
create index connect_timetable_user_idx
  on public.connect_timetable_entries (user_id, day_of_week, start_time);

-- ---------- Assignments ----------
create table public.connect_assignments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  title text not null check (char_length(trim(title)) between 1 and 200),
  course_code text,
  due_at timestamptz not null,
  is_done boolean not null default false,
  notes text,
  created_at timestamptz not null default now()
);
create index connect_assignments_user_idx
  on public.connect_assignments (user_id, is_done, due_at);

-- ---------- Past questions and study materials ----------
create table public.connect_materials (
  id uuid primary key default gen_random_uuid(),
  uploader_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('past_question','study_material')),
  title text not null check (char_length(trim(title)) between 3 and 150),
  course_code text not null check (char_length(trim(course_code)) between 2 and 20),
  department text,
  level int check (level in (100,200,300,400,500,600)),
  semester text check (semester in ('first','second')),
  exam_year int check (exam_year between 1990 and 2100),
  file_path text not null unique,
  file_name text not null,
  file_size bigint,
  mime_type text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  reviewed_by uuid references auth.users (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create index connect_materials_list_idx
  on public.connect_materials (status, kind, created_at desc);
create index connect_materials_course_idx on public.connect_materials (upper(course_code));
create index connect_materials_uploader_idx on public.connect_materials (uploader_id);

create table public.connect_saved_materials (
  user_id uuid not null references auth.users (id) on delete cascade,
  material_id uuid not null references public.connect_materials (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, material_id)
);

-- ---------- Row Level Security ----------
alter table public.connect_student_courses  enable row level security;
alter table public.connect_timetable_entries enable row level security;
alter table public.connect_assignments       enable row level security;
alter table public.connect_materials         enable row level security;
alter table public.connect_saved_materials   enable row level security;

create policy "connect own courses" on public.connect_student_courses
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "connect own timetable" on public.connect_timetable_entries
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "connect own assignments" on public.connect_assignments
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "connect own saved" on public.connect_saved_materials
  for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Materials: everyone sees approved ones; uploaders see their own; moderators see all.
create policy "connect materials read" on public.connect_materials
  for select to authenticated
  using (status = 'approved' or uploader_id = auth.uid() or public.connect_is_moderator());
create policy "connect materials insert" on public.connect_materials
  for insert to authenticated
  with check (uploader_id = auth.uid() and status = 'pending');
create policy "connect materials delete" on public.connect_materials
  for delete to authenticated
  using (uploader_id = auth.uid() or public.connect_is_moderator());

-- Students can never set status/reviewer themselves (new uploads are always 'pending').
revoke all on public.connect_materials from anon, authenticated;
grant select, delete on public.connect_materials to authenticated;
grant insert (uploader_id, kind, title, course_code, department, level, semester,
              exam_year, file_path, file_name, file_size, mime_type)
  on public.connect_materials to authenticated;

-- ---------- Storage: private bucket, 10 MB limit ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'connect-materials', 'connect-materials', false, 10485760,
  array[
    'application/pdf',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-powerpoint',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'image/jpeg', 'image/png'
  ]
)
on conflict (id) do nothing;

create policy "connect materials upload" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'connect-materials'
              and (storage.foldername(name))[1] = auth.uid()::text);

create policy "connect materials file read" on storage.objects
  for select to authenticated
  using (bucket_id = 'connect-materials' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.connect_is_moderator()
    or exists (select 1 from public.connect_materials m
               where m.file_path = name and m.status = 'approved')
  ));

create policy "connect materials file delete" on storage.objects
  for delete to authenticated
  using (bucket_id = 'connect-materials' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.connect_is_moderator()
  ));
