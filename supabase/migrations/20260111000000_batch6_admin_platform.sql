-- =====================================================================
-- CONNECT Batch 6: platform analytics, notification campaigns, platform
-- settings, secure Super Admin promotion. Run AFTER Batch 5.
-- =====================================================================

-- ---------- platform settings (two real, enforced switches) ----------
create table public.connect_platform_settings (
  key text primary key,
  bool_value boolean not null,
  description text,
  updated_by uuid references auth.users (id),
  updated_at timestamptz not null default now()
);
insert into public.connect_platform_settings (key, bool_value, description) values
  ('registration_open', true, 'New students can create accounts'),
  ('messaging_enabled', true, 'Students can send chat messages')
on conflict (key) do nothing;
alter table public.connect_platform_settings enable row level security;
revoke all on public.connect_platform_settings from anon, authenticated;

create or replace function public.connect_flag(p_key text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select bool_value from public.connect_platform_settings where key = p_key), true)
$$;

create or replace function public.connect_admin_settings()
returns table (key text, bool_value boolean, description text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  return query select s.key, s.bool_value, s.description from public.connect_platform_settings s order by s.key;
end $$;

create or replace function public.connect_admin_set_flag(p_key text, p_value boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can change platform settings'; end if;
  update public.connect_platform_settings set bool_value = coalesce(p_value, true),
         updated_by = auth.uid(), updated_at = now() where key = p_key;
  if not found then raise exception 'Unknown setting'; end if;
  insert into public.connect_admin_log (actor_id, action, details)
  values (auth.uid(), 'setting_changed', jsonb_build_object('key', p_key, 'value', p_value));
end $$;

-- enforcement: chat can be switched off platform-wide
create policy "connect messaging switch" on public.connect_messages
  as restrictive for insert to authenticated with check (public.connect_flag('messaging_enabled'));

-- enforcement: sign-ups can be closed (same function as before plus one check)
create or replace function public.connect_handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
begin
  -- only act on CONNECT sign-ups; other apps in this project are untouched
  if m->>'app' is distinct from 'connect' then
    return new;
  end if;
  if not public.connect_flag('registration_open') then
    raise exception 'Registration is closed right now. Please try again later.';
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

-- ---------- notification campaigns ----------
create table public.connect_campaigns (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  link text,
  audience_kind text not null check (audience_kind in ('all','level','department','faculty')),
  audience_value text,
  recipients int not null default 0,
  created_by uuid references auth.users (id),
  created_at timestamptz not null default now()
);
alter table public.connect_campaigns enable row level security;
revoke all on public.connect_campaigns from anon, authenticated;

create or replace function public.connect_audience(p_kind text, p_value text)
returns setof uuid language sql stable security definer set search_path = public as $$
  select pr.id from public.connect_profiles pr
  where pr.account_status = 'active' and (
    p_kind = 'all'
    or (p_kind = 'level' and pr.current_level::text = p_value)
    or (p_kind = 'department' and (pr.department_id::text = p_value
                                   or lower(coalesce(pr.department_other, '')) = lower(coalesce(p_value, ''))))
    or (p_kind = 'faculty' and (pr.faculty_id::text = p_value
                                or lower(coalesce(pr.faculty_other, '')) = lower(coalesce(p_value, '')))))
$$;
revoke all on function public.connect_audience(text, text) from public, anon, authenticated;

create or replace function public.connect_admin_audience_count(p_kind text, p_value text)
returns int language plpgsql stable security definer set search_path = public as $$
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  return (select count(*)::int from public.connect_audience(p_kind, p_value));
end $$;

create or replace function public.connect_admin_send_campaign(
  p_title text, p_body text, p_link text, p_kind text, p_value text)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  if p_kind not in ('all','level','department','faculty') then raise exception 'Invalid audience'; end if;
  if char_length(trim(coalesce(p_title, ''))) < 3 or char_length(trim(p_title)) > 80 then
    raise exception 'The title must be 3 to 80 characters';
  end if;
  if char_length(trim(coalesce(p_body, ''))) < 3 or char_length(trim(p_body)) > 300 then
    raise exception 'The message must be 3 to 300 characters';
  end if;
  if p_link is not null and p_link <> '' and left(p_link, 1) <> '/' then
    raise exception 'The link must start with /';
  end if;
  if (select count(*) from public.connect_campaigns where created_at > now() - interval '24 hours') >= 5 then
    raise exception 'Limit reached: at most 5 campaigns per 24 hours, to avoid spamming students';
  end if;
  insert into public.connect_notifications (user_id, kind, title, body, link)
  select u, 'announcement', trim(p_title), trim(p_body), nullif(trim(coalesce(p_link, '')), '')
  from public.connect_audience(p_kind, p_value) u
  where public.connect_wants_notification(u, 'announcement');
  get diagnostics n = row_count;
  insert into public.connect_campaigns (title, body, link, audience_kind, audience_value, recipients, created_by)
  values (trim(p_title), trim(p_body), nullif(trim(coalesce(p_link, '')), ''), p_kind, p_value, n, auth.uid());
  insert into public.connect_admin_log (actor_id, action, details)
  values (auth.uid(), 'campaign_sent', jsonb_build_object('title', trim(p_title), 'audience', p_kind, 'recipients', n));
  return n;
end $$;

create or replace function public.connect_admin_campaigns()
returns table (id uuid, title text, audience_kind text, audience_value text, recipients int,
               created_at timestamptz, sender text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  return query
  select c.id, c.title, c.audience_kind, c.audience_value, c.recipients, c.created_at, pr.full_name
  from public.connect_campaigns c left join public.connect_profiles pr on pr.id = c.created_by
  order by c.created_at desc limit 30;
end $$;

-- ---------- platform analytics (counts only, no private content) ----------
create or replace function public.connect_admin_analytics(p_days int default 14)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare d int := least(greatest(coalesce(p_days, 14), 7), 60);
        today date := (now() at time zone 'Africa/Lagos')::date;
begin
  if not public.connect_is_admin() then raise exception 'Administrators only'; end if;
  return jsonb_build_object(
    'signups', (select coalesce(jsonb_agg(jsonb_build_object('day', g.day, 'n', coalesce(c.n, 0)) order by g.day), '[]'::jsonb)
                from (select generate_series(today - (d - 1), today, interval '1 day')::date as day) g
                left join (select (created_at at time zone 'Africa/Lagos')::date as day, count(*) as n
                           from public.connect_profiles
                           where (created_at at time zone 'Africa/Lagos')::date >= today - (d - 1) group by 1) c on c.day = g.day),
    'posts', (select coalesce(jsonb_agg(jsonb_build_object('day', g.day, 'n', coalesce(c.n, 0)) order by g.day), '[]'::jsonb)
              from (select generate_series(today - (d - 1), today, interval '1 day')::date as day) g
              left join (select (created_at at time zone 'Africa/Lagos')::date as day, count(*) as n
                         from public.connect_posts
                         where (created_at at time zone 'Africa/Lagos')::date >= today - (d - 1) group by 1) c on c.day = g.day),
    'messages', (select coalesce(jsonb_agg(jsonb_build_object('day', g.day, 'n', coalesce(c.n, 0)) order by g.day), '[]'::jsonb)
                 from (select generate_series(today - (d - 1), today, interval '1 day')::date as day) g
                 left join (select (created_at at time zone 'Africa/Lagos')::date as day, count(*) as n
                            from public.connect_messages
                            where (created_at at time zone 'Africa/Lagos')::date >= today - (d - 1) group by 1) c on c.day = g.day),
    'engaged_7d', (select count(distinct u) from (
                     select author_id as u from public.connect_posts where created_at > now() - interval '7 days'
                     union select author_id from public.connect_comments where created_at > now() - interval '7 days'
                     union select sender_id from public.connect_messages where created_at > now() - interval '7 days'
                     union select user_id from public.connect_post_likes where created_at > now() - interval '7 days') x),
    'by_level', (select coalesce(jsonb_agg(jsonb_build_object('level', current_level, 'n', n) order by current_level), '[]'::jsonb)
                 from (select current_level, count(*) as n from public.connect_profiles group by 1) t),
    'top_communities', (select coalesce(jsonb_agg(jsonb_build_object('name', name, 'kind', kind, 'posts', posts, 'members', members)), '[]'::jsonb)
                        from (select c.name, c.kind,
                                     (select count(*) from public.connect_posts p where p.community_id = c.id and p.status = 'visible') as posts,
                                     (select count(*) from public.connect_community_members m where m.community_id = c.id) as members
                              from public.connect_communities c order by posts desc, members desc limit 8) x)
  );
end $$;

-- ---------- secure Super Admin promotion (SQL Editor only) ----------
create or replace function public.connect_promote_super_admin(p_email text)
returns text language plpgsql security definer set search_path = public as $$
declare uid uuid;
begin
  select id into uid from auth.users where lower(email) = lower(trim(p_email));
  if uid is null then return 'No account with that email yet. Register in the app first, then run this again.'; end if;
  if not exists (select 1 from public.connect_profiles where id = uid) then
    return 'That account has no CONNECT profile yet. Complete registration in the app first.';
  end if;
  insert into public.connect_user_roles (user_id, role) values (uid, 'super_admin') on conflict do nothing;
  insert into public.connect_admin_log (actor_id, action, target_id, details)
  values (null, 'super_admin_promoted', uid, jsonb_build_object('via', 'sql editor'));
  return 'OK: ' || trim(p_email) || ' is now Super Admin';
end $$;
revoke all on function public.connect_promote_super_admin(text) from public, anon, authenticated;

-- ---------- who may call what ----------
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in (
      'connect_admin_settings','connect_admin_set_flag','connect_admin_audience_count',
      'connect_admin_send_campaign','connect_admin_campaigns','connect_admin_analytics')
  loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
