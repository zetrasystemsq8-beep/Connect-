-- =====================================================================
-- CONNECT Phase 7C: phone push notifications + reminders. Run AFTER 7B.
-- =====================================================================

-- ---------- phones registered for push ----------
create table public.connect_device_tokens (
  token text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  platform text not null default 'android',
  updated_at timestamptz not null default now()
);
create index connect_device_tokens_user_idx on public.connect_device_tokens (user_id);
alter table public.connect_device_tokens enable row level security;
revoke all on public.connect_device_tokens from anon, authenticated;

create or replace function public.connect_register_device(p_token text, p_platform text default 'android')
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if char_length(coalesce(p_token, '')) < 20 then raise exception 'Invalid token'; end if;
  insert into public.connect_device_tokens (token, user_id, platform)
  values (p_token, auth.uid(), coalesce(p_platform, 'android'))
  on conflict (token) do update set user_id = auth.uid(), updated_at = now();
end $$;

create or replace function public.connect_unregister_device(p_token text)
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from public.connect_device_tokens where token = p_token and user_id = auth.uid();
end $$;

-- ---------- reminder preference ----------
alter table public.connect_user_settings add column if not exists notif_reminders boolean not null default true;

create or replace function public.connect_wants_notification(p_user uuid, p_kind text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select case p_kind
            when 'comment' then notif_comments
            when 'announcement' then notif_announcements
            when 'election' then notif_elections
            when 'material' then notif_uploads
            when 'reminder' then notif_reminders
            else true end
          from public.connect_user_settings where user_id = p_user), true)
$$;

drop function if exists public.connect_my_settings();
create or replace function public.connect_my_settings()
returns table (searchable boolean, allow_messages boolean, notif_comments boolean,
               notif_announcements boolean, notif_elections boolean, notif_uploads boolean,
               notif_reminders boolean)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  insert into public.connect_user_settings (user_id) values (auth.uid()) on conflict do nothing;
  return query select s.searchable, s.allow_messages, s.notif_comments, s.notif_announcements,
                      s.notif_elections, s.notif_uploads, s.notif_reminders
               from public.connect_user_settings s where s.user_id = auth.uid();
end $$;

drop function if exists public.connect_save_settings(boolean, boolean, boolean, boolean, boolean, boolean);
create or replace function public.connect_save_settings(
  p_searchable boolean, p_allow_messages boolean, p_comments boolean,
  p_announcements boolean, p_elections boolean, p_uploads boolean, p_reminders boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  insert into public.connect_user_settings
    (user_id, searchable, allow_messages, notif_comments, notif_announcements, notif_elections,
     notif_uploads, notif_reminders)
  values (auth.uid(), p_searchable, p_allow_messages, p_comments, p_announcements, p_elections,
          p_uploads, p_reminders)
  on conflict (user_id) do update set
    searchable = excluded.searchable, allow_messages = excluded.allow_messages,
    notif_comments = excluded.notif_comments, notif_announcements = excluded.notif_announcements,
    notif_elections = excluded.notif_elections, notif_uploads = excluded.notif_uploads,
    notif_reminders = excluded.notif_reminders, updated_at = now();
end $$;

-- ---------- reminders (classes and assignments) ----------
create table public.connect_reminders_sent (
  kind text not null,
  ref_id uuid not null,
  user_id uuid not null,
  day date not null,
  primary key (kind, ref_id, user_id, day)
);
alter table public.connect_reminders_sent enable row level security;
revoke all on public.connect_reminders_sent from anon, authenticated;

create or replace function public.connect_send_reminders()
returns void language plpgsql security definer set search_path = public as $$
declare
  lagos timestamp := (now() at time zone 'Africa/Lagos');
  dow int := extract(isodow from (now() at time zone 'Africa/Lagos'))::int;
  t time := (now() at time zone 'Africa/Lagos')::time;
begin
  -- classes starting in 10 to 20 minutes
  with due as (
    select e.id, e.user_id, e.course_code, e.venue, e.start_time
    from public.connect_timetable_entries e
    where e.day_of_week = dow
      and e.start_time > t + interval '10 minutes' and e.start_time <= t + interval '20 minutes'
  ), ins as (
    insert into public.connect_reminders_sent (kind, ref_id, user_id, day)
    select 'class', d.id, d.user_id, lagos::date from due d
    on conflict do nothing returning ref_id, user_id
  )
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select d.user_id, 'reminder', 'Class soon: ' || d.course_code,
         to_char(d.start_time, 'HH12:MI AM') || coalesce(' at ' || d.venue, ''), '/academics/timetable'
  from due d join ins i on i.ref_id = d.id and i.user_id = d.user_id
  where public.connect_wants_notification(d.user_id, 'reminder');

  -- assignments due within 24 hours
  with due as (
    select a.id, a.user_id, a.title, a.due_at from public.connect_assignments a
    where not a.is_done and a.due_at > now() + interval '1 hour' and a.due_at <= now() + interval '24 hours'
  ), ins as (
    insert into public.connect_reminders_sent (kind, ref_id, user_id, day)
    select 'assign24', d.id, d.user_id, lagos::date from due d
    on conflict do nothing returning ref_id, user_id
  )
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select d.user_id, 'reminder', 'Due within 24 hours', d.title, '/academics/assignments'
  from due d join ins i on i.ref_id = d.id and i.user_id = d.user_id
  where public.connect_wants_notification(d.user_id, 'reminder');

  -- assignments due within the hour
  with due as (
    select a.id, a.user_id, a.title from public.connect_assignments a
    where not a.is_done and a.due_at > now() and a.due_at <= now() + interval '1 hour'
  ), ins as (
    insert into public.connect_reminders_sent (kind, ref_id, user_id, day)
    select 'assign1', d.id, d.user_id, lagos::date from due d
    on conflict do nothing returning ref_id, user_id
  )
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select d.user_id, 'reminder', 'Due within the hour', d.title, '/academics/assignments'
  from due d join ins i on i.ref_id = d.id and i.user_id = d.user_id
  where public.connect_wants_notification(d.user_id, 'reminder');

  -- housekeeping: forget old reminder records
  delete from public.connect_reminders_sent where day < (lagos::date - 7);
end $$;
revoke all on function public.connect_send_reminders() from public, anon, authenticated;

-- ---------- who may call what ----------
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in (
      'connect_register_device','connect_unregister_device','connect_my_settings','connect_save_settings')
  loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
