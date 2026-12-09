-- =====================================================================
-- CONNECT Phase 7B: image posts, polls, trending, lost and found, clubs,
-- profile photos in feeds and chats. Run AFTER Phase 7A.
-- =====================================================================

-- ---------- photos for posts and lost-and-found (public bucket, 2 MB) ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('connect-posts', 'connect-posts', true, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
create policy "connect posts upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'connect-posts' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "connect posts delete" on storage.objects for delete to authenticated
  using (bucket_id = 'connect-posts' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- posts: photo + poll ----------
alter table public.connect_posts add column if not exists image_path text;
alter table public.connect_posts drop constraint if exists connect_posts_kind_check;
alter table public.connect_posts add constraint connect_posts_kind_check
  check (kind in ('discussion','question','announcement','poll'));

create table public.connect_poll_options (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.connect_posts (id) on delete cascade,
  label text not null check (char_length(trim(label)) between 1 and 80),
  sort int not null default 0
);
create index connect_poll_options_idx on public.connect_poll_options (post_id, sort);
create table public.connect_poll_votes (
  post_id uuid not null references public.connect_posts (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  option_id uuid not null references public.connect_poll_options (id) on delete cascade,
  primary key (post_id, user_id)
);
alter table public.connect_poll_options enable row level security;
alter table public.connect_poll_votes enable row level security;
revoke all on public.connect_poll_options, public.connect_poll_votes from anon, authenticated;

drop function if exists public.connect_create_post(uuid, text, text, boolean);
create or replace function public.connect_create_post(
  p_community uuid, p_kind text, p_body text, p_anonymous boolean default false,
  p_image_path text default null, p_poll_options text[] default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare ck text; new_id uuid; opt text; i int := 0; n int;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if not exists (select 1 from public.connect_community_members m
                 where m.community_id = p_community and m.user_id = auth.uid()) then
    raise exception 'You are not a member of this community';
  end if;
  select c.kind into ck from public.connect_communities c where c.id = p_community;
  if p_kind not in ('discussion','question','announcement','poll') then raise exception 'Invalid post type'; end if;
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
  if p_image_path is not null and p_image_path not like (auth.uid()::text || '/%') then
    raise exception 'Invalid photo';
  end if;
  n := coalesce(array_length(p_poll_options, 1), 0);
  if p_kind = 'poll' and (n < 2 or n > 6) then raise exception 'A poll needs 2 to 6 options'; end if;
  if p_kind <> 'poll' and n > 0 then raise exception 'Only polls can have options'; end if;

  insert into public.connect_posts (community_id, author_id, kind, body, is_anonymous, image_path)
  values (p_community, auth.uid(), p_kind, trim(p_body), coalesce(p_anonymous, false), p_image_path)
  returning id into new_id;

  if p_kind = 'poll' then
    foreach opt in array p_poll_options loop
      i := i + 1;
      if char_length(trim(opt)) < 1 then raise exception 'Poll options cannot be empty'; end if;
      insert into public.connect_poll_options (post_id, label, sort) values (new_id, trim(opt), i);
    end loop;
  end if;
  return new_id;
end $$;

create or replace function public.connect_poll_get(p_post uuid)
returns table (option_id uuid, label text, votes bigint, my_vote boolean, total bigint)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not exists (select 1 from public.connect_posts p
                 join public.connect_community_members m on m.community_id = p.community_id and m.user_id = auth.uid()
                 where p.id = p_post and p.status = 'visible') then
    raise exception 'Post not available';
  end if;
  return query
  select o.id, o.label,
         (select count(*) from public.connect_poll_votes v where v.option_id = o.id),
         exists (select 1 from public.connect_poll_votes v where v.option_id = o.id and v.user_id = auth.uid()),
         (select count(*) from public.connect_poll_votes v where v.post_id = p_post)
  from public.connect_poll_options o where o.post_id = p_post order by o.sort;
end $$;

create or replace function public.connect_poll_vote(p_option uuid)
returns void language plpgsql security definer set search_path = public as $$
declare pid uuid;
begin
  select o.post_id into pid from public.connect_poll_options o where o.id = p_option;
  if pid is null then raise exception 'Option not found'; end if;
  if not exists (select 1 from public.connect_posts p
                 join public.connect_community_members m on m.community_id = p.community_id and m.user_id = auth.uid()
                 where p.id = pid and p.status = 'visible') then
    raise exception 'Post not available';
  end if;
  begin
    insert into public.connect_poll_votes (post_id, user_id, option_id) values (pid, auth.uid(), p_option);
  exception when unique_violation then
    raise exception 'You have already voted in this poll';
  end;
end $$;

-- ---------- feed + trending now include photo and author avatar ----------
drop function if exists public.connect_feed(uuid, uuid, text, int);
create or replace function public.connect_feed(
  p_community uuid default null, p_post uuid default null,
  p_search text default null, p_limit int default 50)
returns table (id uuid, community_id uuid, kind text, body text, is_pinned boolean,
               is_anonymous boolean, author_id uuid, author_name text, created_at timestamptz,
               like_count bigint, comment_count bigint, liked_by_me boolean, is_mine boolean,
               image_path text, author_avatar text)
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
         p.author_id = auth.uid(),
         p.image_path,
         case when p.is_anonymous then null else pr.avatar_url end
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

create or replace function public.connect_trending(p_limit int default 10)
returns table (id uuid, community_id uuid, kind text, body text, is_pinned boolean,
               is_anonymous boolean, author_id uuid, author_name text, created_at timestamptz,
               like_count bigint, comment_count bigint, liked_by_me boolean, is_mine boolean,
               image_path text, author_avatar text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select t.id, t.community_id, t.kind, t.body, t.is_pinned, t.is_anonymous, t.author_id, t.author_name,
         t.created_at, t.like_count, t.comment_count, t.liked_by_me, t.is_mine, t.image_path, t.author_avatar
  from (
    select p.id, p.community_id, p.kind, p.body, p.is_pinned, p.is_anonymous,
           case when p.is_anonymous then null else p.author_id end as author_id,
           case when p.is_anonymous then null else pr.full_name end as author_name,
           p.created_at,
           (select count(*) from public.connect_post_likes l where l.post_id = p.id) as like_count,
           (select count(*) from public.connect_comments c where c.post_id = p.id and c.status = 'visible') as comment_count,
           exists (select 1 from public.connect_post_likes l where l.post_id = p.id and l.user_id = auth.uid()) as liked_by_me,
           p.author_id = auth.uid() as is_mine,
           p.image_path,
           case when p.is_anonymous then null else pr.avatar_url end as author_avatar
    from public.connect_posts p
    join public.connect_community_members m on m.community_id = p.community_id and m.user_id = auth.uid()
    join public.connect_profiles pr on pr.id = p.author_id
    where p.status = 'visible' and p.created_at > now() - interval '7 days'
  ) t
  where t.like_count + t.comment_count > 0
  order by (t.like_count * 2 + t.comment_count * 3)::numeric
           / (1 + extract(epoch from (now() - t.created_at)) / 86400.0) desc
  limit least(greatest(p_limit, 1), 30);
end $$;

-- ---------- chat list shows the other student's photo ----------
drop function if exists public.connect_my_conversations();
create or replace function public.connect_my_conversations()
returns table (conversation_id uuid, kind text, title text, other_user_id uuid, last_body text,
               last_at timestamptz, last_sender_id uuid, unread_count bigint, member_count bigint,
               other_avatar text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Not signed in'; end if;
  return query
  select c.id, c.kind,
    case when c.kind = 'group' then coalesce(c.title, 'Group')
         else coalesce((select pr.full_name from public.connect_conversation_members om
                        join public.connect_profiles pr on pr.id = om.user_id
                        where om.conversation_id = c.id and om.user_id <> me limit 1), 'Student') end,
    case when c.kind = 'direct' then
      (select om.user_id from public.connect_conversation_members om
       where om.conversation_id = c.id and om.user_id <> me limit 1) end,
    lm.body_text, lm.created_at, lm.sender_id,
    (select count(*) from public.connect_messages m
     where m.conversation_id = c.id and m.created_at > mm.last_read_at and m.sender_id <> me),
    (select count(*) from public.connect_conversation_members x where x.conversation_id = c.id),
    case when c.kind = 'direct' then
      (select pr.avatar_url from public.connect_conversation_members om
       join public.connect_profiles pr on pr.id = om.user_id
       where om.conversation_id = c.id and om.user_id <> me limit 1) end
  from public.connect_conversations c
  join public.connect_conversation_members mm on mm.conversation_id = c.id and mm.user_id = me
  left join lateral (
    select coalesce(nullif(trim(m.body), ''),
                    case m.attachment_type when 'image' then 'Photo' else 'File' end) as body_text,
           m.created_at, m.sender_id
    from public.connect_messages m where m.conversation_id = c.id
    order by m.created_at desc limit 1) lm on true
  order by coalesce(lm.created_at, c.created_at) desc;
end $$;

-- ---------- lost and found ----------
create table public.connect_lost_found (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('lost','found')),
  title text not null check (char_length(trim(title)) between 3 and 120),
  description text check (description is null or char_length(description) <= 1500),
  location text,
  occurred_on date,
  image_path text,
  status text not null default 'open' check (status in ('open','resolved','removed')),
  created_at timestamptz not null default now()
);
create index connect_lost_found_idx on public.connect_lost_found (status, kind, created_at desc);
alter table public.connect_lost_found enable row level security;
revoke all on public.connect_lost_found from anon, authenticated;

create or replace function public.connect_lf_list(
  p_kind text default null, p_search text default null, p_mine boolean default false, p_id uuid default null)
returns table (id uuid, reporter_id uuid, reporter_name text, reporter_avatar text, kind text, title text,
               description text, location text, occurred_on date, image_path text, status text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Not signed in'; end if;
  return query
  select l.id, l.reporter_id, pr.full_name, pr.avatar_url, l.kind, l.title, l.description, l.location,
         l.occurred_on, l.image_path, l.status, l.created_at
  from public.connect_lost_found l join public.connect_profiles pr on pr.id = l.reporter_id
  where (p_id is null or l.id = p_id)
    and (case when p_id is not null then (l.status <> 'removed' or l.reporter_id = me or public.connect_is_moderator())
              when p_mine then l.reporter_id = me and l.status <> 'removed'
              else l.status = 'open' end)
    and (p_kind is null or l.kind = p_kind)
    and (p_search is null or l.title ilike '%' || p_search || '%' or l.description ilike '%' || p_search || '%')
  order by l.created_at desc limit 80;
end $$;

create or replace function public.connect_lf_save(
  p_id uuid, p_kind text, p_title text, p_description text, p_location text,
  p_occurred_on date, p_image_path text)
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); new_id uuid;
begin
  if me is null then raise exception 'Not signed in'; end if;
  if p_kind not in ('lost','found') then raise exception 'Invalid type'; end if;
  if p_image_path is not null and p_image_path not like (me::text || '/%') then raise exception 'Invalid photo'; end if;
  if p_id is null then
    if (select count(*) from public.connect_lost_found where reporter_id = me and status = 'open') >= 20 then
      raise exception 'You have too many open reports. Resolve some first';
    end if;
    insert into public.connect_lost_found (reporter_id, kind, title, description, location, occurred_on, image_path)
    values (me, p_kind, trim(p_title), p_description, p_location, p_occurred_on, p_image_path)
    returning id into new_id;
  else
    update public.connect_lost_found
       set kind = p_kind, title = trim(p_title), description = p_description, location = p_location,
           occurred_on = p_occurred_on, image_path = p_image_path
     where id = p_id and reporter_id = me and status <> 'removed' returning id into new_id;
    if new_id is null then raise exception 'You cannot edit this report'; end if;
  end if;
  return new_id;
end $$;

create or replace function public.connect_lf_set_status(p_id uuid, p_status text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_status not in ('open','resolved','removed') then raise exception 'Invalid status'; end if;
  update public.connect_lost_found set status = p_status
   where id = p_id and (reporter_id = auth.uid() or public.connect_is_moderator());
  if not found then raise exception 'You cannot change this report'; end if;
end $$;

-- ---------- student clubs ----------
create table public.connect_clubs (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (char_length(trim(name)) between 3 and 100),
  description text,
  category text,
  contact text,
  is_active boolean not null default true,
  created_by uuid references auth.users (id),
  created_at timestamptz not null default now()
);
create table public.connect_club_members (
  club_id uuid not null references public.connect_clubs (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (club_id, user_id)
);
alter table public.connect_clubs enable row level security;
alter table public.connect_club_members enable row level security;
revoke all on public.connect_clubs, public.connect_club_members from anon, authenticated;

create or replace function public.connect_clubs_list()
returns table (id uuid, name text, description text, category text, contact text,
               member_count bigint, joined boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select c.id, c.name, c.description, c.category, c.contact,
         (select count(*) from public.connect_club_members m where m.club_id = c.id),
         exists (select 1 from public.connect_club_members m where m.club_id = c.id and m.user_id = auth.uid())
  from public.connect_clubs c where c.is_active order by c.name;
end $$;

create or replace function public.connect_club_toggle_join(p_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.connect_clubs where id = p_id and is_active) then
    raise exception 'Club not found';
  end if;
  if exists (select 1 from public.connect_club_members where club_id = p_id and user_id = auth.uid()) then
    delete from public.connect_club_members where club_id = p_id and user_id = auth.uid();
    return false;
  end if;
  insert into public.connect_club_members (club_id, user_id) values (p_id, auth.uid());
  return true;
end $$;

create or replace function public.connect_club_save(
  p_id uuid, p_name text, p_description text, p_category text, p_contact text)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if not public.connect_is_moderator() then raise exception 'Only moderators can manage clubs'; end if;
  if p_id is null then
    insert into public.connect_clubs (name, description, category, contact, created_by)
    values (trim(p_name), p_description, p_category, p_contact, auth.uid()) returning id into new_id;
  else
    update public.connect_clubs set name = trim(p_name), description = p_description,
           category = p_category, contact = p_contact where id = p_id returning id into new_id;
    if new_id is null then raise exception 'Club not found'; end if;
  end if;
  return new_id;
end $$;

create or replace function public.connect_club_remove(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_moderator() then raise exception 'Not allowed'; end if;
  update public.connect_clubs set is_active = false where id = p_id;
end $$;

-- ---------- who may call what ----------
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in (
      'connect_create_post','connect_poll_get','connect_poll_vote','connect_feed','connect_trending',
      'connect_my_conversations','connect_lf_list','connect_lf_save','connect_lf_set_status',
      'connect_clubs_list','connect_club_toggle_join','connect_club_save','connect_club_remove')
  loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
