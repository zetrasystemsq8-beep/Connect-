-- =====================================================================
-- CONNECT Phase 4 (messaging, notifications) + Phase 5 (campus ecosystem)
-- Run AFTER Phases 1, 2 and 3. All objects start with connect_.
-- =====================================================================

-- ======================= MESSAGING =======================
create table public.connect_conversations (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('direct','group')),
  title text,
  direct_key text unique,
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  last_message_at timestamptz
);

create table public.connect_conversation_members (
  conversation_id uuid not null references public.connect_conversations (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null default 'member' check (role in ('member','admin')),
  joined_at timestamptz not null default now(),
  last_read_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);
create index connect_conv_members_user_idx on public.connect_conversation_members (user_id);

create table public.connect_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.connect_conversations (id) on delete cascade,
  sender_id uuid not null references auth.users (id) on delete cascade,
  body text check (body is null or char_length(body) <= 2000),
  attachment_path text,
  attachment_name text,
  attachment_type text check (attachment_type in ('image','file')),
  attachment_size bigint,
  created_at timestamptz not null default now(),
  check (coalesce(char_length(trim(body)), 0) > 0 or attachment_path is not null)
);
create index connect_messages_conv_idx on public.connect_messages (conversation_id, created_at desc);

create table public.connect_blocks (
  blocker_id uuid not null references auth.users (id) on delete cascade,
  blocked_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create or replace function public.connect_in_conversation(_cid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.connect_conversation_members
                 where conversation_id = _cid and user_id = auth.uid())
$$;

create or replace function public.connect_can_send(_cid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.connect_in_conversation(_cid) and not exists (
    select 1 from public.connect_conversations c
    join public.connect_conversation_members m on m.conversation_id = c.id and m.user_id <> auth.uid()
    join public.connect_blocks b on (b.blocker_id = auth.uid() and b.blocked_id = m.user_id)
                                 or (b.blocker_id = m.user_id and b.blocked_id = auth.uid())
    where c.id = _cid and c.kind = 'direct')
$$;

-- safe for every bucket: never errors on non-uuid folder names
create or replace function public.connect_chat_path_ok(_name text, _send boolean)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare f text := split_part(_name, '/', 1);
begin
  if f !~ '^[0-9a-fA-F-]{36}$' then return false; end if;
  if _send then return public.connect_can_send(f::uuid); end if;
  return public.connect_in_conversation(f::uuid);
end $$;

alter table public.connect_conversations        enable row level security;
alter table public.connect_conversation_members enable row level security;
alter table public.connect_messages             enable row level security;
alter table public.connect_blocks               enable row level security;

create policy "connect conv read" on public.connect_conversations
  for select to authenticated using (public.connect_in_conversation(id));
create policy "connect conv member read own" on public.connect_conversation_members
  for select to authenticated using (user_id = auth.uid());
create policy "connect msg read" on public.connect_messages
  for select to authenticated using (public.connect_in_conversation(conversation_id));
create policy "connect msg send" on public.connect_messages
  for insert to authenticated
  with check (sender_id = auth.uid()
              and public.connect_can_send(conversation_id)
              and (attachment_path is null or attachment_path like (conversation_id::text || '/%')));
create policy "connect blocks own" on public.connect_blocks
  for all to authenticated using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());

revoke all on public.connect_conversations, public.connect_conversation_members,
  public.connect_messages, public.connect_blocks from anon, authenticated;
grant select on public.connect_conversations, public.connect_conversation_members to authenticated;
grant select on public.connect_messages to authenticated;
grant insert (conversation_id, sender_id, body, attachment_path, attachment_name,
              attachment_type, attachment_size) on public.connect_messages to authenticated;
grant select, insert, delete on public.connect_blocks to authenticated;

create or replace function public.connect_touch_conversation()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.connect_conversations set last_message_at = new.created_at where id = new.conversation_id;
  return new;
end $$;
create trigger connect_message_touch after insert on public.connect_messages
  for each row execute function public.connect_touch_conversation();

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
    insert into public.connect_conversations (kind, direct_key, created_by) values ('direct', k, me)
    returning id into cid;
    insert into public.connect_conversation_members (conversation_id, user_id) values (cid, me), (cid, p_other);
  end if;
  return cid;
end $$;

create or replace function public.connect_create_group(p_title text, p_members uuid[])
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); cid uuid; ids uuid[];
begin
  if me is null then raise exception 'Not signed in'; end if;
  if char_length(trim(coalesce(p_title, ''))) < 2 then raise exception 'Give the group a name'; end if;
  select array_agg(distinct x) into ids from unnest(coalesce(p_members, '{}')) x where x <> me;
  if ids is null or array_length(ids, 1) < 1 then raise exception 'Add at least one student'; end if;
  if array_length(ids, 1) > 49 then raise exception 'A group can have up to 50 members'; end if;
  if (select count(*) from public.connect_profiles where id = any(ids) and account_status = 'active')
     <> array_length(ids, 1) then
    raise exception 'One or more students were not found';
  end if;
  insert into public.connect_conversations (kind, title, created_by)
  values ('group', trim(p_title), me) returning id into cid;
  insert into public.connect_conversation_members (conversation_id, user_id, role) values (cid, me, 'admin');
  insert into public.connect_conversation_members (conversation_id, user_id)
  select cid, x from unnest(ids) x;
  return cid;
end $$;

create or replace function public.connect_my_conversations()
returns table (conversation_id uuid, kind text, title text, other_user_id uuid, last_body text,
               last_at timestamptz, last_sender_id uuid, unread_count bigint, member_count bigint)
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
    (select count(*) from public.connect_conversation_members x where x.conversation_id = c.id)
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

create or replace function public.connect_conversation_members(p_conversation uuid)
returns table (user_id uuid, full_name text, role text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_in_conversation(p_conversation) then raise exception 'Not allowed'; end if;
  return query
  select m.user_id, pr.full_name, m.role
  from public.connect_conversation_members m
  join public.connect_profiles pr on pr.id = m.user_id
  where m.conversation_id = p_conversation order by pr.full_name;
end $$;

create or replace function public.connect_mark_read(p_conversation uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.connect_conversation_members set last_read_at = now()
  where conversation_id = p_conversation and user_id = auth.uid();
end $$;

create or replace function public.connect_leave_conversation(p_conversation uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.connect_conversations where id = p_conversation and kind = 'group') then
    raise exception 'You can only leave group chats';
  end if;
  delete from public.connect_conversation_members
  where conversation_id = p_conversation and user_id = auth.uid();
  if not exists (select 1 from public.connect_conversation_members where conversation_id = p_conversation) then
    delete from public.connect_conversations where id = p_conversation;
  end if;
end $$;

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
  where pr.id <> me and pr.account_status = 'active' and pr.full_name ilike '%' || q || '%'
    and not exists (select 1 from public.connect_blocks b
                    where (b.blocker_id = me and b.blocked_id = pr.id) or (b.blocker_id = pr.id and b.blocked_id = me))
  order by pr.full_name limit 20;
end $$;

create or replace function public.connect_block_user(p_user uuid, p_block boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if p_block then
    insert into public.connect_blocks (blocker_id, blocked_id) values (auth.uid(), p_user) on conflict do nothing;
  else
    delete from public.connect_blocks where blocker_id = auth.uid() and blocked_id = p_user;
  end if;
end $$;

-- chat attachments bucket (private, 8 MB)
insert into storage.buckets (id, name, public, file_size_limit)
values ('connect-chat', 'connect-chat', false, 8388608) on conflict (id) do nothing;
create policy "connect chat upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'connect-chat' and public.connect_chat_path_ok(name, true));
create policy "connect chat read" on storage.objects for select to authenticated
  using (bucket_id = 'connect-chat' and public.connect_chat_path_ok(name, false));

-- ======================= NOTIFICATIONS =======================
create table public.connect_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null,
  title text not null,
  body text,
  link text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index connect_notifications_user_idx on public.connect_notifications (user_id, is_read, created_at desc);
alter table public.connect_notifications enable row level security;
create policy "connect notif read" on public.connect_notifications
  for select to authenticated using (user_id = auth.uid());
create policy "connect notif update" on public.connect_notifications
  for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
revoke all on public.connect_notifications from anon, authenticated;
grant select on public.connect_notifications to authenticated;
grant update (is_read) on public.connect_notifications to authenticated;

create or replace function public.connect_notify_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  select p.author_id into a from public.connect_posts p where p.id = new.post_id;
  if a is not null and a <> new.author_id then
    insert into public.connect_notifications (user_id, kind, title, body, link)
    values (a, 'comment', 'New comment on your post', left(new.body, 120),
            '/community/post/' || new.post_id::text);
  end if;
  return new;
end $$;
create trigger connect_comment_notify after insert on public.connect_comments
  for each row execute function public.connect_notify_comment();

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
  where m.community_id = new.community_id and m.user_id <> new.author_id;
  return new;
end $$;
create trigger connect_post_announce after insert on public.connect_posts
  for each row execute function public.connect_notify_announcement();

-- live updates for messages and notifications
do $$
begin
  begin alter publication supabase_realtime add table public.connect_messages;
  exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.connect_notifications;
  exception when duplicate_object then null; end;
end $$;

-- ======================= MARKETPLACE =======================
create table public.connect_listings (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references auth.users (id) on delete cascade,
  category text not null check (category in ('items','services','accommodation','student_business')),
  title text not null check (char_length(trim(title)) between 3 and 120),
  description text check (description is null or char_length(description) <= 2000),
  price numeric(12,2) check (price is null or price >= 0),
  condition text check (condition in ('new','used')),
  location text,
  image_paths text[] not null default '{}' check (cardinality(image_paths) <= 3),
  status text not null default 'active' check (status in ('active','sold','removed')),
  created_at timestamptz not null default now()
);
create index connect_listings_list_idx on public.connect_listings (status, category, created_at desc);
create index connect_listings_seller_idx on public.connect_listings (seller_id, status);
alter table public.connect_listings enable row level security;
revoke all on public.connect_listings from anon, authenticated;

create or replace function public.connect_market_list(
  p_category text default null, p_search text default null, p_mine boolean default false,
  p_seller uuid default null, p_limit int default 60)
returns table (id uuid, seller_id uuid, seller_name text, category text, title text, description text,
               price numeric, condition text, location text, image_paths text[], status text,
               created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Not signed in'; end if;
  return query
  select l.id, l.seller_id, pr.full_name, l.category, l.title, l.description, l.price, l.condition,
         l.location, l.image_paths, l.status, l.created_at
  from public.connect_listings l
  join public.connect_profiles pr on pr.id = l.seller_id
  where (case when p_mine then l.seller_id = me and l.status <> 'removed' else l.status = 'active' end)
    and (p_category is null or l.category = p_category)
    and (p_seller is null or l.seller_id = p_seller)
    and (p_search is null or l.title ilike '%' || p_search || '%' or l.description ilike '%' || p_search || '%')
  order by l.created_at desc
  limit least(greatest(p_limit, 1), 100);
end $$;

create or replace function public.connect_market_get(p_id uuid)
returns table (id uuid, seller_id uuid, seller_name text, category text, title text, description text,
               price numeric, condition text, location text, image_paths text[], status text,
               created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Not signed in'; end if;
  return query
  select l.id, l.seller_id, pr.full_name, l.category, l.title, l.description, l.price, l.condition,
         l.location, l.image_paths, l.status, l.created_at
  from public.connect_listings l
  join public.connect_profiles pr on pr.id = l.seller_id
  where l.id = p_id
    and (l.status in ('active','sold') or l.seller_id = me or public.connect_is_moderator());
end $$;

create or replace function public.connect_market_save(
  p_id uuid, p_category text, p_title text, p_description text, p_price numeric,
  p_condition text, p_location text, p_images text[])
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); new_id uuid; img text;
begin
  if me is null then raise exception 'Not signed in'; end if;
  if p_category not in ('items','services','accommodation','student_business') then
    raise exception 'Invalid category';
  end if;
  if coalesce(array_length(p_images, 1), 0) > 3 then raise exception 'You can add up to 3 photos'; end if;
  foreach img in array coalesce(p_images, '{}') loop
    if img not like (me::text || '/%') then raise exception 'Invalid image'; end if;
  end loop;
  if p_id is null then
    if (select count(*) from public.connect_listings where seller_id = me and status = 'active') >= 30 then
      raise exception 'You have reached the limit of 30 active listings';
    end if;
    insert into public.connect_listings
      (seller_id, category, title, description, price, condition, location, image_paths)
    values (me, p_category, trim(p_title), p_description, p_price, p_condition, p_location, coalesce(p_images, '{}'))
    returning id into new_id;
  else
    update public.connect_listings
       set category = p_category, title = trim(p_title), description = p_description, price = p_price,
           condition = p_condition, location = p_location, image_paths = coalesce(p_images, '{}')
     where id = p_id and seller_id = me and status <> 'removed'
     returning id into new_id;
    if new_id is null then raise exception 'You cannot edit this listing'; end if;
  end if;
  return new_id;
end $$;

create or replace function public.connect_market_set_status(p_id uuid, p_status text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_status not in ('active','sold','removed') then raise exception 'Invalid status'; end if;
  update public.connect_listings set status = p_status
   where id = p_id and (seller_id = auth.uid() or public.connect_is_moderator());
  if not found then raise exception 'You cannot change this listing'; end if;
end $$;

create or replace function public.connect_seller_profile(p_user uuid)
returns table (full_name text, department text, level int, active_listings bigint)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select pr.full_name, coalesce(d.name, pr.department_other), pr.current_level,
         (select count(*) from public.connect_listings l where l.seller_id = pr.id and l.status = 'active')
  from public.connect_profiles pr
  left join public.connect_departments d on d.id = pr.department_id
  where pr.id = p_user and pr.account_status = 'active';
end $$;

-- listing photos: public bucket (2 MB each, compressed by the app)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('connect-market', 'connect-market', true, 2097152, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;
create policy "connect market upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'connect-market' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "connect market delete" on storage.objects for delete to authenticated
  using (bucket_id = 'connect-market' and (storage.foldername(name))[1] = auth.uid()::text);

-- ======================= EVENTS (moderator-published) =======================
create table public.connect_events (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 150),
  description text,
  category text not null default 'general'
    check (category in ('general','academic','career','social','sports','religious','department')),
  starts_at timestamptz not null,
  ends_at timestamptz,
  venue text,
  organizer text,
  status text not null default 'published' check (status in ('published','cancelled')),
  created_by uuid references auth.users (id),
  created_at timestamptz not null default now()
);
create index connect_events_start_idx on public.connect_events (status, starts_at);
create table public.connect_event_attendees (
  event_id uuid not null references public.connect_events (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (event_id, user_id)
);
alter table public.connect_events enable row level security;
alter table public.connect_event_attendees enable row level security;
revoke all on public.connect_events, public.connect_event_attendees from anon, authenticated;

create or replace function public.connect_events_list(p_past boolean default false, p_id uuid default null)
returns table (id uuid, title text, description text, category text, starts_at timestamptz,
               ends_at timestamptz, venue text, organizer text, going_count bigint, going_by_me boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select e.id, e.title, e.description, e.category, e.starts_at, e.ends_at, e.venue, e.organizer,
         (select count(*) from public.connect_event_attendees a where a.event_id = e.id),
         exists (select 1 from public.connect_event_attendees a where a.event_id = e.id and a.user_id = auth.uid())
  from public.connect_events e
  where e.status = 'published'
    and (p_id is null or e.id = p_id)
    and (p_id is not null
         or (case when p_past then coalesce(e.ends_at, e.starts_at + interval '3 hours') < now()
                  else coalesce(e.ends_at, e.starts_at + interval '3 hours') >= now() end))
  order by (case when p_past then -extract(epoch from e.starts_at) else extract(epoch from e.starts_at) end)
  limit 100;
end $$;

create or replace function public.connect_event_toggle_going(p_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.connect_events where id = p_id and status = 'published') then
    raise exception 'Event not available';
  end if;
  if exists (select 1 from public.connect_event_attendees where event_id = p_id and user_id = auth.uid()) then
    delete from public.connect_event_attendees where event_id = p_id and user_id = auth.uid();
    return false;
  end if;
  insert into public.connect_event_attendees (event_id, user_id) values (p_id, auth.uid());
  return true;
end $$;

create or replace function public.connect_event_save(
  p_id uuid, p_title text, p_category text, p_starts timestamptz, p_ends timestamptz,
  p_venue text, p_organizer text, p_description text)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if not public.connect_is_moderator() then raise exception 'Only moderators can publish events'; end if;
  if p_ends is not null and p_ends <= p_starts then raise exception 'The end time must be after the start time'; end if;
  if p_id is null then
    insert into public.connect_events (title, category, starts_at, ends_at, venue, organizer, description, created_by)
    values (trim(p_title), p_category, p_starts, p_ends, p_venue, p_organizer, p_description, auth.uid())
    returning id into new_id;
  else
    update public.connect_events
       set title = trim(p_title), category = p_category, starts_at = p_starts, ends_at = p_ends,
           venue = p_venue, organizer = p_organizer, description = p_description
     where id = p_id returning id into new_id;
    if new_id is null then raise exception 'Event not found'; end if;
  end if;
  return new_id;
end $$;

create or replace function public.connect_event_cancel(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_moderator() then raise exception 'Not allowed'; end if;
  update public.connect_events set status = 'cancelled' where id = p_id;
end $$;

-- ======================= OPPORTUNITIES (moderator-published) =======================
create table public.connect_opportunities (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 150),
  organisation text,
  kind text not null check (kind in ('scholarship','internship','competition','programme','job')),
  description text,
  apply_url text check (apply_url is null or apply_url ~* '^https?://'),
  deadline date,
  location text,
  status text not null default 'published' check (status in ('published','closed')),
  created_by uuid references auth.users (id),
  created_at timestamptz not null default now()
);
create index connect_opportunities_idx on public.connect_opportunities (status, deadline);
alter table public.connect_opportunities enable row level security;
revoke all on public.connect_opportunities from anon, authenticated;

create or replace function public.connect_opportunities_list(p_kind text default null, p_id uuid default null)
returns table (id uuid, title text, organisation text, kind text, description text, apply_url text,
               deadline date, location text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select o.id, o.title, o.organisation, o.kind, o.description, o.apply_url, o.deadline, o.location
  from public.connect_opportunities o
  where o.status = 'published'
    and (p_id is null or o.id = p_id)
    and (p_kind is null or o.kind = p_kind)
    and (o.deadline is null or o.deadline >= current_date)
  order by o.deadline asc nulls last, o.created_at desc
  limit 100;
end $$;

create or replace function public.connect_opportunity_save(
  p_id uuid, p_title text, p_kind text, p_organisation text, p_description text,
  p_apply_url text, p_deadline date, p_location text)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if not public.connect_is_moderator() then raise exception 'Only moderators can publish opportunities'; end if;
  if p_id is null then
    insert into public.connect_opportunities
      (title, kind, organisation, description, apply_url, deadline, location, created_by)
    values (trim(p_title), p_kind, p_organisation, p_description, p_apply_url, p_deadline, p_location, auth.uid())
    returning id into new_id;
  else
    update public.connect_opportunities
       set title = trim(p_title), kind = p_kind, organisation = p_organisation, description = p_description,
           apply_url = p_apply_url, deadline = p_deadline, location = p_location
     where id = p_id returning id into new_id;
    if new_id is null then raise exception 'Opportunity not found'; end if;
  end if;
  return new_id;
end $$;

create or replace function public.connect_opportunity_close(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_moderator() then raise exception 'Not allowed'; end if;
  update public.connect_opportunities set status = 'closed' where id = p_id;
end $$;

-- ======================= STUDENT SERVICES DIRECTORY =======================
create table public.connect_services (
  id uuid primary key default gen_random_uuid(),
  category text not null check (category in ('health','security','admin','library','ict','finance','transport','accommodation','other')),
  name text not null check (char_length(trim(name)) between 3 and 120),
  description text,
  phone text,
  email text,
  location text,
  hours text,
  is_active boolean not null default true,
  created_by uuid references auth.users (id),
  created_at timestamptz not null default now()
);
alter table public.connect_services enable row level security;
revoke all on public.connect_services from anon, authenticated;

create or replace function public.connect_services_list()
returns table (id uuid, category text, name text, description text, phone text, email text,
               location text, hours text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return query
  select s.id, s.category, s.name, s.description, s.phone, s.email, s.location, s.hours
  from public.connect_services s where s.is_active order by s.category, s.name;
end $$;

create or replace function public.connect_service_save(
  p_id uuid, p_category text, p_name text, p_description text, p_phone text,
  p_email text, p_location text, p_hours text)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if not public.connect_is_moderator() then raise exception 'Only moderators can edit services'; end if;
  if p_id is null then
    insert into public.connect_services (category, name, description, phone, email, location, hours, created_by)
    values (p_category, trim(p_name), p_description, p_phone, p_email, p_location, p_hours, auth.uid())
    returning id into new_id;
  else
    update public.connect_services
       set category = p_category, name = trim(p_name), description = p_description, phone = p_phone,
           email = p_email, location = p_location, hours = p_hours
     where id = p_id returning id into new_id;
    if new_id is null then raise exception 'Service not found'; end if;
  end if;
  return new_id;
end $$;

create or replace function public.connect_service_remove(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_moderator() then raise exception 'Not allowed'; end if;
  update public.connect_services set is_active = false where id = p_id;
end $$;

-- ======================= REPORTS: listings + users =======================
alter table public.connect_reports drop constraint if exists connect_reports_target_type_check;
alter table public.connect_reports add constraint connect_reports_target_type_check
  check (target_type in ('post','comment','material','listing','user'));

create or replace function public.connect_submit_report(
  p_type text, p_target uuid, p_reason text, p_details text default null)
returns void language plpgsql security definer set search_path = public as $$
declare ok boolean;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if p_type = 'post' then select exists (select 1 from public.connect_posts where id = p_target) into ok;
  elsif p_type = 'comment' then select exists (select 1 from public.connect_comments where id = p_target) into ok;
  elsif p_type = 'material' then select exists (select 1 from public.connect_materials where id = p_target) into ok;
  elsif p_type = 'listing' then select exists (select 1 from public.connect_listings where id = p_target) into ok;
  elsif p_type = 'user' then select exists (select 1 from public.connect_profiles where id = p_target) into ok;
  else raise exception 'Invalid report type';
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
      when 'material' then (select m.title from public.connect_materials m where m.id = r.target_id)
      when 'listing' then (select l.title from public.connect_listings l where l.id = r.target_id)
      else 'Reported student'
    end,
    case r.target_type
      when 'post' then (select pr.full_name from public.connect_posts p
                        join public.connect_profiles pr on pr.id = p.author_id where p.id = r.target_id)
      when 'comment' then (select pr.full_name from public.connect_comments c
                           join public.connect_profiles pr on pr.id = c.author_id where c.id = r.target_id)
      when 'material' then (select pr.full_name from public.connect_materials m
                            join public.connect_profiles pr on pr.id = m.uploader_id where m.id = r.target_id)
      when 'listing' then (select pr.full_name from public.connect_listings l
                           join public.connect_profiles pr on pr.id = l.seller_id where l.id = r.target_id)
      else (select pr.full_name from public.connect_profiles pr where pr.id = r.target_id)
    end
  from public.connect_reports r where r.status = 'open' order by r.created_at;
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
    elsif r.target_type = 'material' then
      update public.connect_materials set status = 'rejected', reviewed_by = auth.uid(), reviewed_at = now()
       where id = r.target_id;
    elsif r.target_type = 'listing' then
      update public.connect_listings set status = 'removed' where id = r.target_id;
    else
      raise exception 'Use "handled" for student reports';
    end if;
    update public.connect_reports set status = 'actioned', handled_by = auth.uid(), handled_at = now()
     where target_type = r.target_type and target_id = r.target_id and status = 'open';
  elsif p_action = 'handled' then
    update public.connect_reports set status = 'actioned', handled_by = auth.uid(), handled_at = now()
     where target_type = r.target_type and target_id = r.target_id and status = 'open';
  elsif p_action = 'dismiss' then
    update public.connect_reports set status = 'dismissed', handled_by = auth.uid(), handled_at = now()
     where id = p_report;
  else
    raise exception 'Unknown action';
  end if;
end $$;

-- approving/rejecting an upload now notifies the uploader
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
  if found then
    insert into public.connect_notifications (user_id, kind, title, body, link)
    values (m.uploader_id, 'material',
            case when p_approve then 'Your upload was approved' else 'Your upload was not approved' end,
            m.title,
            case when m.kind = 'past_question' then '/academics/library/past_questions'
                 else '/academics/library/study_materials' end);
  end if;
end $$;

-- ======================= WHO MAY CALL WHAT =======================
revoke all on function public.connect_touch_conversation() from public, anon, authenticated;
revoke all on function public.connect_notify_comment() from public, anon, authenticated;
revoke all on function public.connect_notify_announcement() from public, anon, authenticated;

do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in (
      'connect_my_conversations','connect_start_direct','connect_create_group',
      'connect_conversation_members','connect_mark_read','connect_leave_conversation',
      'connect_search_people','connect_block_user',
      'connect_market_list','connect_market_get','connect_market_save',
      'connect_market_set_status','connect_seller_profile',
      'connect_events_list','connect_event_toggle_going','connect_event_save','connect_event_cancel',
      'connect_opportunities_list','connect_opportunity_save','connect_opportunity_close',
      'connect_services_list','connect_service_save','connect_service_remove',
      'connect_submit_report','connect_open_reports','connect_resolve_report',
      'connect_review_material')
  loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
