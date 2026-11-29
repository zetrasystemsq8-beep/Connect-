-- =====================================================================
-- CONNECT Phase 3: Community + moderation  (run AFTER Phase 1 and 2)
-- All reads/writes go through checked functions (RPC); tables are locked.
-- =====================================================================

create table public.connect_communities (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('general','department','level','course')),
  key text not null,
  name text not null,
  created_at timestamptz not null default now(),
  unique (kind, key)
);

create table public.connect_community_members (
  community_id uuid not null references public.connect_communities (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (community_id, user_id)
);
create index connect_community_members_user_idx on public.connect_community_members (user_id);

create table public.connect_posts (
  id uuid primary key default gen_random_uuid(),
  community_id uuid not null references public.connect_communities (id) on delete cascade,
  author_id uuid not null references auth.users (id) on delete cascade,
  kind text not null default 'discussion' check (kind in ('discussion','question','announcement')),
  body text not null check (char_length(trim(body)) between 3 and 2000),
  is_anonymous boolean not null default false,
  is_pinned boolean not null default false,
  status text not null default 'visible' check (status in ('visible','removed')),
  created_at timestamptz not null default now()
);
create index connect_posts_feed_idx
  on public.connect_posts (community_id, status, is_pinned desc, created_at desc);
create index connect_posts_author_idx on public.connect_posts (author_id);

create table public.connect_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.connect_posts (id) on delete cascade,
  author_id uuid not null references auth.users (id) on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 1000),
  status text not null default 'visible' check (status in ('visible','removed')),
  created_at timestamptz not null default now()
);
create index connect_comments_post_idx on public.connect_comments (post_id, created_at);

create table public.connect_post_likes (
  post_id uuid not null references public.connect_posts (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create table public.connect_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users (id) on delete cascade,
  target_type text not null check (target_type in ('post','comment','material')),
  target_id uuid not null,
  reason text not null check (reason in ('spam','harassment','inappropriate','misinformation','other')),
  details text,
  status text not null default 'open' check (status in ('open','dismissed','actioned')),
  handled_by uuid references auth.users (id),
  handled_at timestamptz,
  created_at timestamptz not null default now(),
  unique (reporter_id, target_type, target_id)
);
create index connect_reports_open_idx on public.connect_reports (status, created_at);

-- Lock the tables: no direct access, RPC functions only.
alter table public.connect_communities        enable row level security;
alter table public.connect_community_members  enable row level security;
alter table public.connect_posts              enable row level security;
alter table public.connect_comments           enable row level security;
alter table public.connect_post_likes         enable row level security;
alter table public.connect_reports            enable row level security;
revoke all on public.connect_communities, public.connect_community_members,
  public.connect_posts, public.connect_comments, public.connect_post_likes,
  public.connect_reports from anon, authenticated;

-- ---------- internal helper (not callable from the app) ----------
create or replace function public.connect_join_community(_kind text, _key text, _name text)
returns uuid language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  insert into public.connect_communities (kind, key, name)
  values (_kind, _key, _name) on conflict (kind, key) do nothing;
  select c.id into cid from public.connect_communities c where c.kind = _kind and c.key = _key;
  insert into public.connect_community_members (community_id, user_id)
  values (cid, auth.uid()) on conflict do nothing;
  return cid;
end $$;

-- ---------- my communities (joins from profile + courses) ----------
create or replace function public.connect_my_communities()
returns table (community_id uuid, community_kind text, community_name text, member_count bigint)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare
  uid uuid := auth.uid();
  p public.connect_profiles%rowtype;
  dept_name text;
  dept_key text;
  ids uuid[] := '{}';
  c record;
begin
  if uid is null then raise exception 'Not signed in'; end if;
  select * into p from public.connect_profiles where id = uid;
  if not found then return; end if;

  ids := ids || public.connect_join_community('general', 'all', 'OAUSTECH General');

  if p.department_id is not null then
    select d.name into dept_name from public.connect_departments d where d.id = p.department_id;
    dept_key := p.department_id::text;
  elsif p.department_other is not null then
    dept_name := p.department_other;
    dept_key := 'text:' || lower(regexp_replace(trim(p.department_other), '\s+', ' ', 'g'));
  end if;
  if dept_key is not null then
    ids := ids || public.connect_join_community('department', dept_key, coalesce(dept_name, 'Department'));
  end if;

  ids := ids || public.connect_join_community('level', p.current_level::text, p.current_level::text || ' Level');

  for c in
    select upper(regexp_replace(sc.code, '\s+', '', 'g')) as ckey
    from public.connect_student_courses sc where sc.user_id = uid group by 1
  loop
    ids := ids || public.connect_join_community('course', c.ckey, c.ckey);
  end loop;

  return query
    select cm.id, cm.kind, cm.name,
           (select count(*) from public.connect_community_members m where m.community_id = cm.id)
    from public.connect_communities cm
    where cm.id = any(ids)
    order by case cm.kind when 'general' then 1 when 'department' then 2 when 'level' then 3 else 4 end, cm.name;
end $$;

-- ---------- feed (anonymous authors are hidden here) ----------
create or replace function public.connect_feed(
  p_community uuid default null, p_post uuid default null,
  p_search text default null, p_limit int default 50)
returns table (id uuid, community_id uuid, kind text, body text, is_pinned boolean,
               is_anonymous boolean, author_id uuid, author_name text, created_at timestamptz,
               like_count bigint, comment_count bigint, liked_by_me boolean, is_mine boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select p.id, p.community_id, p.kind, p.body, p.is_pinned, p.is_anonymous,
         case when p.is_anonymous then null else p.author_id end,
         case when p.is_anonymous then null else pr.full_name end,
         p.created_at,
         (select count(*) from public.connect_post_likes l where l.post_id = p.id),
         (select count(*) from public.connect_comments c where c.post_id = p.id and c.status = 'visible'),
         exists (select 1 from public.connect_post_likes l where l.post_id = p.id and l.user_id = auth.uid()),
         p.author_id = auth.uid()
  from public.connect_posts p
  join public.connect_community_members m on m.community_id = p.community_id and m.user_id = auth.uid()
  join public.connect_profiles pr on pr.id = p.author_id
  where p.status = 'visible'
    and (p_community is null or p.community_id = p_community)
    and (p_post is null or p.id = p_post)
    and (p_search is null or p_search = '' or p.body ilike '%' || p_search || '%')
  order by p.is_pinned desc, p.created_at desc
  limit least(greatest(p_limit, 1), 100);
end $$;

-- ---------- posts ----------
create or replace function public.connect_create_post(
  p_community uuid, p_kind text, p_body text, p_anonymous boolean default false)
returns uuid language plpgsql security definer set search_path = public as $$
declare ck text; new_id uuid;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if not exists (select 1 from public.connect_community_members m
                 where m.community_id = p_community and m.user_id = auth.uid()) then
    raise exception 'You are not a member of this community';
  end if;
  select c.kind into ck from public.connect_communities c where c.id = p_community;
  if p_kind not in ('discussion','question','announcement') then
    raise exception 'Invalid post type';
  end if;
  if p_kind = 'announcement'
     and not (public.connect_is_moderator() or public.connect_has_role(auth.uid(), 'course_rep')) then
    raise exception 'Only course representatives and moderators can post announcements';
  end if;
  if coalesce(p_anonymous, false) and ck not in ('general','department') then
    raise exception 'Anonymous posts are only allowed in general and department communities';
  end if;
  if coalesce(p_anonymous, false) and p_kind = 'announcement' then
    raise exception 'Announcements cannot be anonymous';
  end if;
  insert into public.connect_posts (community_id, author_id, kind, body, is_anonymous)
  values (p_community, auth.uid(), p_kind, trim(p_body), coalesce(p_anonymous, false))
  returning id into new_id;
  return new_id;
end $$;

create or replace function public.connect_delete_post(p_post uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.connect_posts p
                 where p.id = p_post and (p.author_id = auth.uid() or public.connect_is_moderator())) then
    raise exception 'You cannot delete this post';
  end if;
  delete from public.connect_posts where id = p_post;
end $$;

create or replace function public.connect_set_pinned(p_post uuid, p_pinned boolean)
returns void language plpgsql security definer set search_path = public as $$
declare ck text;
begin
  select c.kind into ck from public.connect_posts p
    join public.connect_communities c on c.id = p.community_id where p.id = p_post;
  if ck is null then raise exception 'Post not found'; end if;
  if not (public.connect_is_moderator()
          or (public.connect_has_role(auth.uid(), 'course_rep') and ck = 'course')) then
    raise exception 'Only moderators and course representatives can pin posts';
  end if;
  update public.connect_posts set is_pinned = p_pinned where id = p_post;
end $$;

create or replace function public.connect_toggle_like(p_post uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.connect_posts p
                 join public.connect_community_members m
                   on m.community_id = p.community_id and m.user_id = auth.uid()
                 where p.id = p_post and p.status = 'visible') then
    raise exception 'Post not available';
  end if;
  if exists (select 1 from public.connect_post_likes where post_id = p_post and user_id = auth.uid()) then
    delete from public.connect_post_likes where post_id = p_post and user_id = auth.uid();
    return false;
  end if;
  insert into public.connect_post_likes (post_id, user_id) values (p_post, auth.uid());
  return true;
end $$;

-- ---------- comments ----------
create or replace function public.connect_post_comments(p_post uuid)
returns table (id uuid, post_id uuid, body text, author_id uuid, author_name text,
               created_at timestamptz, is_mine boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select c.id, c.post_id, c.body, c.author_id, pr.full_name, c.created_at, c.author_id = auth.uid()
  from public.connect_comments c
  join public.connect_posts p on p.id = c.post_id
  join public.connect_community_members m on m.community_id = p.community_id and m.user_id = auth.uid()
  join public.connect_profiles pr on pr.id = c.author_id
  where c.post_id = p_post and c.status = 'visible' and p.status = 'visible'
  order by c.created_at;
end $$;

create or replace function public.connect_add_comment(p_post uuid, p_body text)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if not exists (select 1 from public.connect_posts p
                 join public.connect_community_members m
                   on m.community_id = p.community_id and m.user_id = auth.uid()
                 where p.id = p_post and p.status = 'visible') then
    raise exception 'Post not available';
  end if;
  insert into public.connect_comments (post_id, author_id, body)
  values (p_post, auth.uid(), trim(p_body)) returning id into new_id;
  return new_id;
end $$;

create or replace function public.connect_delete_comment(p_comment uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.connect_comments c
                 where c.id = p_comment and (c.author_id = auth.uid() or public.connect_is_moderator())) then
    raise exception 'You cannot delete this comment';
  end if;
  delete from public.connect_comments where id = p_comment;
end $$;

-- ---------- reports and moderation ----------
create or replace function public.connect_submit_report(
  p_type text, p_target uuid, p_reason text, p_details text default null)
returns void language plpgsql security definer set search_path = public as $$
declare ok boolean;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if p_type = 'post' then
    select exists (select 1 from public.connect_posts where id = p_target) into ok;
  elsif p_type = 'comment' then
    select exists (select 1 from public.connect_comments where id = p_target) into ok;
  elsif p_type = 'material' then
    select exists (select 1 from public.connect_materials where id = p_target) into ok;
  else
    raise exception 'Invalid report type';
  end if;
  if not ok then raise exception 'That content no longer exists'; end if;
  insert into public.connect_reports (reporter_id, target_type, target_id, reason, details)
  values (auth.uid(), p_type, p_target, p_reason, nullif(trim(p_details), ''))
  on conflict (reporter_id, target_type, target_id) do nothing;
end $$;

create or replace function public.connect_open_reports()
returns table (report_id uuid, target_type text, target_id uuid, reason text, details text,
               created_at timestamptz, snippet text, author_name text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_moderator() then raise exception 'Not allowed'; end if;
  return query
  select r.id, r.target_type, r.target_id, r.reason, r.details, r.created_at,
    case r.target_type
      when 'post' then (select left(p.body, 200) from public.connect_posts p where p.id = r.target_id)
      when 'comment' then (select left(c.body, 200) from public.connect_comments c where c.id = r.target_id)
      else (select m.title from public.connect_materials m where m.id = r.target_id)
    end,
    case r.target_type
      when 'post' then (select pr.full_name from public.connect_posts p
                        join public.connect_profiles pr on pr.id = p.author_id where p.id = r.target_id)
      when 'comment' then (select pr.full_name from public.connect_comments c
                           join public.connect_profiles pr on pr.id = c.author_id where c.id = r.target_id)
      else (select pr.full_name from public.connect_materials m
            join public.connect_profiles pr on pr.id = m.uploader_id where m.id = r.target_id)
    end
  from public.connect_reports r
  where r.status = 'open'
  order by r.created_at;
end $$;

create or replace function public.connect_resolve_report(p_report uuid, p_action text)
returns void language plpgsql security definer set search_path = public as $$
declare r public.connect_reports%rowtype;
begin
  if not public.connect_is_moderator() then raise exception 'Not allowed'; end if;
  select * into r from public.connect_reports where id = p_report;
  if not found then raise exception 'Report not found'; end if;

  if p_action = 'remove' then
    if r.target_type = 'post' then
      update public.connect_posts set status = 'removed' where id = r.target_id;
    elsif r.target_type = 'comment' then
      update public.connect_comments set status = 'removed' where id = r.target_id;
    else
      update public.connect_materials
        set status = 'rejected', reviewed_by = auth.uid(), reviewed_at = now()
        where id = r.target_id;
    end if;
    update public.connect_reports
      set status = 'actioned', handled_by = auth.uid(), handled_at = now()
      where target_type = r.target_type and target_id = r.target_id and status = 'open';
  elsif p_action = 'dismiss' then
    update public.connect_reports
      set status = 'dismissed', handled_by = auth.uid(), handled_at = now()
      where id = p_report;
  else
    raise exception 'Unknown action';
  end if;
end $$;

create or replace function public.connect_pending_materials()
returns table (id uuid, kind text, title text, course_code text, level int, semester text,
               exam_year int, file_name text, file_path text, created_at timestamptz,
               uploader_name text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_moderator() then raise exception 'Not allowed'; end if;
  return query
  select m.id, m.kind, m.title, m.course_code, m.level, m.semester, m.exam_year,
         m.file_name, m.file_path, m.created_at, pr.full_name
  from public.connect_materials m
  join public.connect_profiles pr on pr.id = m.uploader_id
  where m.status = 'pending'
  order by m.created_at;
end $$;

create or replace function public.connect_review_material(p_material uuid, p_approve boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_moderator() then raise exception 'Not allowed'; end if;
  update public.connect_materials
    set status = case when p_approve then 'approved' else 'rejected' end,
        reviewed_by = auth.uid(), reviewed_at = now()
    where id = p_material and status = 'pending';
end $$;

-- ---------- who may call what ----------
revoke all on function public.connect_join_community(text, text, text) from public, anon, authenticated;

do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in (
      'connect_my_communities','connect_feed','connect_create_post','connect_delete_post',
      'connect_set_pinned','connect_toggle_like','connect_post_comments','connect_add_comment',
      'connect_delete_comment','connect_submit_report','connect_open_reports',
      'connect_resolve_report','connect_pending_materials','connect_review_material')
  loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
