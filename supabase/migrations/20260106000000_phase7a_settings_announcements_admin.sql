-- =====================================================================
-- CONNECT Phase 7A: profile photos, settings, announcements, admin tools
-- Run AFTER Phases 1 to 6.
-- =====================================================================

-- ---------- profile photos (public bucket, 1 MB) ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('connect-avatars', 'connect-avatars', true, 1048576, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
create policy "connect avatars insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'connect-avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "connect avatars delete" on storage.objects for delete to authenticated
  using (bucket_id = 'connect-avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- privacy and notification settings ----------
create table public.connect_user_settings (
  user_id uuid primary key references auth.users (id) on delete cascade,
  searchable boolean not null default true,
  allow_messages boolean not null default true,
  notif_comments boolean not null default true,
  notif_announcements boolean not null default true,
  notif_elections boolean not null default true,
  notif_uploads boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table public.connect_user_settings enable row level security;
revoke all on public.connect_user_settings from anon, authenticated;

create or replace function public.connect_wants_notification(p_user uuid, p_kind text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select case p_kind
            when 'comment' then notif_comments
            when 'announcement' then notif_announcements
            when 'election' then notif_elections
            when 'material' then notif_uploads
            else true end
          from public.connect_user_settings where user_id = p_user), true)
$$;

create or replace function public.connect_my_settings()
returns table (searchable boolean, allow_messages boolean, notif_comments boolean,
               notif_announcements boolean, notif_elections boolean, notif_uploads boolean)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  insert into public.connect_user_settings (user_id) values (auth.uid()) on conflict do nothing;
  return query select s.searchable, s.allow_messages, s.notif_comments, s.notif_announcements,
                      s.notif_elections, s.notif_uploads
               from public.connect_user_settings s where s.user_id = auth.uid();
end $$;

create or replace function public.connect_save_settings(
  p_searchable boolean, p_allow_messages boolean, p_comments boolean,
  p_announcements boolean, p_elections boolean, p_uploads boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  insert into public.connect_user_settings
    (user_id, searchable, allow_messages, notif_comments, notif_announcements, notif_elections, notif_uploads)
  values (auth.uid(), p_searchable, p_allow_messages, p_comments, p_announcements, p_elections, p_uploads)
  on conflict (user_id) do update set
    searchable = excluded.searchable, allow_messages = excluded.allow_messages,
    notif_comments = excluded.notif_comments, notif_announcements = excluded.notif_announcements,
    notif_elections = excluded.notif_elections, notif_uploads = excluded.notif_uploads,
    updated_at = now();
end $$;

-- enforce the settings in existing features (same signatures, replaced bodies)
create or replace function public.connect_search_people(p_query text)
returns table (user_id uuid, full_name text, department text, level int)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare me uuid := auth.uid(); q text := trim(replace(coalesce(p_query, ''), '%', ''));
begin
  if me is null then raise exception 'Not signed in'; end if;
  if char_length(q) < 3 then return; end if;
  return query
  select pr.id, pr.full_name, coalesce(d.name, pr.department_other), pr.current_level
  from public.connect_profiles pr
  left join public.connect_departments d on d.id = pr.department_id
  left join public.connect_user_settings s on s.user_id = pr.id
  where pr.id <> me and pr.account_status = 'active' and coalesce(s.searchable, true)
    and pr.full_name ilike '%' || q || '%'
    and not exists (select 1 from public.connect_blocks b
                    where (b.blocker_id = me and b.blocked_id = pr.id) or (b.blocker_id = pr.id and b.blocked_id = me))
  order by pr.full_name limit 20;
end $$;

create or replace function public.connect_start_direct(p_other uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); k text; cid uuid;
begin
  if me is null then raise exception 'Not signed in'; end if;
  if p_other = me then raise exception 'You cannot message yourself'; end if;
  if not exists (select 1 from public.connect_profiles where id = p_other and account_status = 'active') then
    raise exception 'Student not found';
  end if;
  if exists (select 1 from public.connect_blocks
             where (blocker_id = me and blocked_id = p_other) or (blocker_id = p_other and blocked_id = me)) then
    raise exception 'You cannot message this student';
  end if;
  k := least(me::text, p_other::text) || ':' || greatest(me::text, p_other::text);
  select id into cid from public.connect_conversations where direct_key = k;
  if cid is null then
    if not coalesce((select allow_messages from public.connect_user_settings where user_id = p_other), true) then
      raise exception 'This student is not accepting new messages';
    end if;
    insert into public.connect_conversations (kind, direct_key, created_by) values ('direct', k, me)
    returning id into cid;
    insert into public.connect_conversation_members (conversation_id, user_id) values (cid, me), (cid, p_other);
  end if;
  return cid;
end $$;

create or replace function public.connect_notify_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  select p.author_id into a from public.connect_posts p where p.id = new.post_id;
  if a is not null and a <> new.author_id and public.connect_wants_notification(a, 'comment') then
    insert into public.connect_notifications (user_id, kind, title, body, link)
    values (a, 'comment', 'New comment on your post', left(new.body, 120),
            '/community/post/' || new.post_id::text);
  end if;
  return new;
end $$;

create or replace function public.connect_notify_announcement()
returns trigger language plpgsql security definer set search_path = public as $$
declare cname text;
begin
  if new.kind <> 'announcement' then return new; end if;
  select c.name into cname from public.connect_communities c where c.id = new.community_id;
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select m.user_id, 'announcement', 'Announcement in ' || coalesce(cname, 'your community'),
         left(new.body, 120), '/community/post/' || new.id::text
  from public.connect_community_members m
  where m.community_id = new.community_id and m.user_id <> new.author_id
    and public.connect_wants_notification(m.user_id, 'announcement');
  return new;
end $$;

create or replace function public.connect_notify_register(_e uuid, _title text, _body text)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select pr.id, 'election', _title, _body, '/explore/elections/e/' || _e::text
  from public.connect_voter_register r
  join public.connect_profiles pr on public.connect_norm_matric(pr.matric_no) = r.matric_norm
  where r.election_id = _e and r.status = 'active'
    and public.connect_wants_notification(pr.id, 'election');
end $$;

create or replace function public.connect_review_material(p_material uuid, p_approve boolean)
returns void language plpgsql security definer set search_path = public as $$
declare m public.connect_materials%rowtype;
begin
  if not public.connect_is_moderator() then raise exception 'Not allowed'; end if;
  update public.connect_materials
     set status = case when p_approve then 'approved' else 'rejected' end,
         reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_material and status = 'pending'
   returning * into m;
  if found and public.connect_wants_notification(m.uploader_id, 'material') then
    insert into public.connect_notifications (user_id, kind, title, body, link)
    values (m.uploader_id, 'material',
            case when p_approve then 'Your upload was approved' else 'Your upload was not approved' end,
            m.title,
            case when m.kind = 'past_question' then '/academics/library/past_questions'
                 else '/academics/library/study_materials' end);
  end if;
end $$;

-- ---------- official announcements ----------
create table public.connect_announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 150),
  body text not null check (char_length(trim(body)) between 3 and 4000),
  source_kind text not null check (source_kind in ('university','faculty','department','students_union','committee','platform')),
  source_label text not null check (char_length(trim(source_label)) between 2 and 80),
  is_pinned boolean not null default false,
  status text not null default 'published' check (status in ('published','removed')),
  created_by uuid references auth.users (id),
  created_at timestamptz not null default now()
);
create index connect_announcements_idx on public.connect_announcements (status, is_pinned desc, created_at desc);
alter table public.connect_announcements enable row level security;
revoke all on public.connect_announcements from anon, authenticated;

create or replace function public.connect_announcements_list(p_limit int default 20)
returns table (id uuid, title text, body text, source_kind text, source_label text,
               is_pinned boolean, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select a.id, a.title, a.body, a.source_kind, a.source_label, a.is_pinned, a.created_at
  from public.connect_announcements a where a.status = 'published'
  order by a.is_pinned desc, a.created_at desc limit least(greatest(p_limit, 1), 100);
end $$;

create or replace function public.connect_announcement_save(
  p_id uuid, p_title text, p_body text, p_source_kind text, p_source_label text, p_pinned boolean)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if not public.connect_is_moderator() then raise exception 'Only moderators and administrators can publish announcements'; end if;
  if p_id is null then
    insert into public.connect_announcements (title, body, source_kind, source_label, is_pinned, created_by)
    values (trim(p_title), trim(p_body), p_source_kind, trim(p_source_label), coalesce(p_pinned, false), auth.uid())
    returning id into new_id;
    insert into public.connect_notifications (user_id, kind, title, body, link)
    select pr.id, 'announcement', trim(p_source_label) || ': ' || trim(p_title), left(trim(p_body), 120),
           '/home/announcements'
    from public.connect_profiles pr
    where pr.account_status = 'active' and public.connect_wants_notification(pr.id, 'announcement');
  else
    update public.connect_announcements
       set title = trim(p_title), body = trim(p_body), source_kind = p_source_kind,
           source_label = trim(p_source_label), is_pinned = coalesce(p_pinned, false)
     where id = p_id returning id into new_id;
    if new_id is null then raise exception 'Announcement not found'; end if;
  end if;
  return new_id;
end $$;

create or replace function public.connect_announcement_remove(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_moderator() then raise exception 'Not allowed'; end if;
  update public.connect_announcements set status = 'removed' where id = p_id;
end $$;

-- ---------- admin tools ----------
create table public.connect_admin_log (
  id bigserial primary key,
  actor_id uuid references auth.users (id),
  action text not null,
  target_id uuid,
  details jsonb,
  created_at timestamptz not null default now()
);
alter table public.connect_admin_log enable row level security;
revoke all on public.connect_admin_log from anon, authenticated;
create trigger connect_admin_log_immutable before update or delete on public.connect_admin_log
  for each row execute function public.connect_block_mutation();

create or replace function public.connect_admin_stats()
returns table (students bigint, new_week bigint, suspended bigint, posts bigint, active_listings bigint,
               open_reports bigint, pending_uploads bigint, upcoming_events bigint, active_elections bigint)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  return query select
    (select count(*) from public.connect_profiles),
    (select count(*) from public.connect_profiles where created_at > now() - interval '7 days'),
    (select count(*) from public.connect_profiles where account_status = 'suspended'),
    (select count(*) from public.connect_posts where status = 'visible'),
    (select count(*) from public.connect_listings where status = 'active'),
    (select count(*) from public.connect_reports where status = 'open'),
    (select count(*) from public.connect_materials where status = 'pending'),
    (select count(*) from public.connect_events where status = 'published' and starts_at > now()),
    (select count(*) from public.connect_elections where status in ('announced','voting','closed','provisional'));
end $$;

create or replace function public.connect_admin_search_students(p_query text default null)
returns table (user_id uuid, full_name text, matric_no text, email text, department text, level int,
               status text, roles text[], created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare q text := trim(replace(coalesce(p_query, ''), '%', ''));
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  return query
  select pr.id, pr.full_name, pr.matric_no, u.email::text, coalesce(d.name, pr.department_other),
         pr.current_level, pr.account_status,
         coalesce((select array_agg(r.role::text order by r.role::text) from public.connect_user_roles r
                   where r.user_id = pr.id and r.role <> 'student'), '{}'::text[]),
         pr.created_at
  from public.connect_profiles pr
  join auth.users u on u.id = pr.id
  left join public.connect_departments d on d.id = pr.department_id
  where q = '' or pr.full_name ilike '%' || q || '%' or pr.matric_no ilike '%' || q || '%'
        or u.email ilike '%' || q || '%'
  order by pr.created_at desc limit 30;
end $$;

create or replace function public.connect_admin_set_suspended(p_user uuid, p_suspended boolean, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare banned boolean := true;
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  if p_user = auth.uid() then raise exception 'You cannot suspend yourself'; end if;
  if public.connect_has_role(p_user, 'super_admin') then raise exception 'Super Admins cannot be suspended'; end if;
  if p_suspended and char_length(trim(coalesce(p_reason, ''))) < 5 then raise exception 'Give a reason'; end if;
  update public.connect_profiles
     set account_status = case when p_suspended then 'suspended' else 'active' end where id = p_user;
  begin
    update auth.users set banned_until = case when p_suspended then 'infinity'::timestamptz else null end
     where id = p_user;
  exception when others then banned := false;
  end;
  insert into public.connect_admin_log (actor_id, action, target_id, details)
  values (auth.uid(), case when p_suspended then 'suspended' else 'unsuspended' end, p_user,
          jsonb_build_object('reason', nullif(trim(p_reason), ''), 'sign_in_blocked', banned));
end $$;

create or replace function public.connect_admin_set_role(p_user uuid, p_role text, p_grant boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  if p_role not in ('moderator','course_rep','admin') then raise exception 'That role cannot be changed here'; end if;
  if p_role = 'admin' and not public.connect_is_super() then raise exception 'Only a Super Admin can manage administrators'; end if;
  if p_grant then
    insert into public.connect_user_roles (user_id, role, granted_by)
    values (p_user, p_role::public.connect_app_role, auth.uid()) on conflict do nothing;
  else
    delete from public.connect_user_roles where user_id = p_user and role = p_role::public.connect_app_role;
  end if;
  insert into public.connect_admin_log (actor_id, action, target_id, details)
  values (auth.uid(), case when p_grant then 'role_granted' else 'role_revoked' end, p_user,
          jsonb_build_object('role', p_role));
end $$;

create or replace function public.connect_admin_log_list()
returns table (id bigint, action text, details jsonb, created_at timestamptz, actor_name text, target_name text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  return query
  select l.id, l.action, l.details, l.created_at, a.full_name, t.full_name
  from public.connect_admin_log l
  left join public.connect_profiles a on a.id = l.actor_id
  left join public.connect_profiles t on t.id = l.target_id
  order by l.id desc limit 100;
end $$;

-- ---------- who may call what ----------
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in (
      'connect_my_settings','connect_save_settings','connect_search_people','connect_start_direct',
      'connect_announcements_list','connect_announcement_save','connect_announcement_remove',
      'connect_admin_stats','connect_admin_search_students','connect_admin_set_suspended',
      'connect_admin_set_role','connect_admin_log_list')
  loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
