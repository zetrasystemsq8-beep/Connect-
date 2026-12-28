-- 20260114000000_secret_matching_m1.sql
-- CONNECT Secret Matching, stage M1 (database). Idempotent: safe to run more than once.
--
-- Reuses (never modifies): connect_profiles, connect_blocks, connect_block_user(), connect_notifications,
--   connect_wants_notification(), connect_admin_log, connect_is_admin/moderator/super().
-- Verification gate reads profile columns through to_jsonb(), so a missing column never crashes a function.
-- All objects use the connect_match_ prefix. Every table: RLS on, no policies, no client privileges.

-- ============ 0. HELPERS ============

create or replace function public.connect_match_lagos_date() returns date
language sql stable set search_path = public as $$
  select (now() at time zone 'Africa/Lagos')::date;
$$;

-- ============ 1. TABLES ============

create table if not exists public.connect_match_config (
  id boolean primary key default true check (id),
  require_adult_verified boolean not null default true,
  require_student_verified boolean not null default true,
  daily_spark_limit int not null default 10 check (daily_spark_limit between 1 and 100),
  outstanding_limit int not null default 30 check (outstanding_limit between 1 and 200),
  respark_cooldown_days int not null default 7 check (respark_cooldown_days between 0 and 90),
  reconnect_cooldown_days int not null default 30 check (reconnect_cooldown_days between 0 and 365),
  spark_expiry_days int not null default 30 check (spark_expiry_days between 7 and 180),
  daily_discover_limit int not null default 60 check (daily_discover_limit between 5 and 500),
  updated_by uuid,
  updated_at timestamptz not null default now()
);
insert into public.connect_match_config (id) values (true) on conflict (id) do nothing;

create table if not exists public.connect_match_tags (
  slug text primary key check (slug ~ '^[a-z0-9-]{2,30}$'),
  label text not null check (char_length(label) between 2 and 30),
  sort_order int not null default 0,
  is_active boolean not null default true
);
insert into public.connect_match_tags (slug, label, sort_order) values
  ('music','Music',1),('movies','Movies & series',2),('anime','Anime',3),('gaming','Gaming',4),
  ('football','Football',5),('basketball','Basketball',6),('fitness','Fitness',7),('reading','Reading',8),
  ('writing','Writing',9),('tech','Tech & coding',10),('business','Entrepreneurship',11),
  ('photography','Photography',12),('fashion','Fashion',13),('cooking','Cooking',14),('travel','Travel',15),
  ('art','Art & design',16),('dance','Dance',17),('debate','Debate',18),('volunteering','Volunteering',19),
  ('podcasts','Podcasts',20)
on conflict (slug) do nothing;

create table if not exists public.connect_match_settings (
  user_id uuid primary key references auth.users (id) on delete cascade,
  opted_in boolean not null default false,
  paused boolean not null default false,
  display_name text check (display_name is null or char_length(btrim(display_name)) between 2 and 30),
  headline text check (headline is null or char_length(headline) <= 140),
  interests text[] not null default '{}' check (cardinality(interests) <= 6),
  pref_same_faculty boolean not null default false,
  pref_level_min int check (pref_level_min in (100, 200, 300, 400, 500, 600)),
  pref_level_max int check (pref_level_max in (100, 200, 300, 400, 500, 600)),
  pref_shared_interests boolean not null default false,
  terms_accepted_at timestamptz,
  opted_in_at timestamptz,
  restricted_until timestamptz,
  restricted_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (pref_level_min is null or pref_level_max is null or pref_level_min <= pref_level_max)
);

create table if not exists public.connect_match_sparks (
  id uuid primary key default gen_random_uuid(),
  from_user uuid not null references auth.users (id) on delete cascade,
  to_user uuid not null references auth.users (id) on delete cascade,
  status text not null default 'active' check (status in ('active', 'withdrawn', 'matched', 'expired')),
  created_at timestamptz not null default now(),
  resolved_at timestamptz,
  check (from_user <> to_user)
);
create unique index if not exists connect_match_sparks_one_active
  on public.connect_match_sparks (from_user, to_user) where status = 'active';
create index if not exists connect_match_sparks_to_idx
  on public.connect_match_sparks (to_user) where status = 'active';
create index if not exists connect_match_sparks_from_idx
  on public.connect_match_sparks (from_user, status, created_at desc);

create table if not exists public.connect_match_pairs (
  id uuid primary key default gen_random_uuid(),
  user_low uuid not null references auth.users (id) on delete cascade,
  user_high uuid not null references auth.users (id) on delete cascade,
  state text not null default 'matched' check (state in ('matched', 'ended')),
  matched_at timestamptz not null default now(),
  ended_at timestamptz,
  ended_by uuid,
  conversation_id uuid references public.connect_conversations (id) on delete set null,
  celebrated_low boolean not null default false,
  celebrated_high boolean not null default false,
  reconnect_requested_by uuid,
  reconnect_requested_at timestamptz,
  reconnect_locked boolean not null default false,
  created_at timestamptz not null default now(),
  check (user_low < user_high),
  unique (user_low, user_high)
);
create index if not exists connect_match_pairs_high_idx on public.connect_match_pairs (user_high);

create table if not exists public.connect_match_pair_events (
  id bigint generated always as identity primary key,
  pair_id uuid not null references public.connect_match_pairs (id) on delete cascade,
  event text not null check (event in ('matched', 'ended', 'reconnect_requested', 'reconnect_declined', 'reconnected')),
  actor uuid,
  created_at timestamptz not null default now()
);
create index if not exists connect_match_pair_events_idx on public.connect_match_pair_events (pair_id, created_at);

create table if not exists public.connect_match_passes (
  user_id uuid not null references auth.users (id) on delete cascade,
  target_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, target_id),
  check (user_id <> target_id)
);

create table if not exists public.connect_match_counters (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null,
  sparks_sent int not null default 0 check (sparks_sent >= 0),
  discover_calls int not null default 0 check (discover_calls >= 0),
  primary key (user_id, day)
);

-- ============ 2. RLS + NO CLIENT ACCESS ============

do $$
declare t text;
begin
  foreach t in array array[
    'connect_match_config', 'connect_match_tags', 'connect_match_settings', 'connect_match_sparks',
    'connect_match_pairs', 'connect_match_pair_events', 'connect_match_passes', 'connect_match_counters'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated', t);
  end loop;
end $$;
revoke all on sequence public.connect_match_pair_events_id_seq from public, anon, authenticated;

-- ============ 3. PRIVATE HELPERS ============

create or replace function public.connect_match_profile_ok(p_user uuid) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare c public.connect_match_config; j jsonb;
begin
  select * into c from public.connect_match_config where id = true;
  select to_jsonb(p) into j from public.connect_profiles p where p.id = p_user;
  if j is null then return false; end if;
  if coalesce(j->>'account_status', 'active') <> 'active' then return false; end if;
  if c.require_student_verified and (j->>'student_verified_at') is null then return false; end if;
  if c.require_adult_verified and (j->>'adult_verified_at') is null then return false; end if;
  return true;
end $$;

-- Can this person use Secret Matching right now, and be seen by others?
create or replace function public.connect_match_active(p_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.connect_match_profile_ok(p_user)
     and exists (select 1 from public.connect_match_settings s
                  where s.user_id = p_user and s.opted_in and not s.paused
                    and (s.restricted_until is null or s.restricted_until <= now()));
$$;

create or replace function public.connect_match_blocked(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.connect_blocks
                  where (blocker_id = a and blocked_id = b) or (blocker_id = b and blocked_id = a));
$$;

create or replace function public.connect_match_notify(p_user uuid, p_title text, p_body text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_user is null then return; end if;
  if not public.connect_wants_notification(p_user, 'match') then return; end if;
  insert into public.connect_notifications (user_id, kind, title, body, link)
  values (p_user, 'match', p_title, left(coalesce(p_body, ''), 200), '/explore');
exception when others then
  null;
end $$;

-- Public-safe profile card: never includes phone, email or matric number.
create or replace function public.connect_match_card(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'user_id', p.id,
    'display_name', coalesce(nullif(btrim(s.display_name), ''), split_part(btrim(p.full_name), ' ', 1)),
    'avatar_url', p.avatar_url,
    'faculty', coalesce(to_jsonb(f)->>'name', to_jsonb(f)->>'title', p.faculty_other),
    'department', coalesce(to_jsonb(d)->>'name', to_jsonb(d)->>'title', p.department_other),
    'level', p.current_level,
    'headline', s.headline,
    'interests', to_jsonb(coalesce(s.interests, '{}'::text[])))
  from public.connect_profiles p
  left join public.connect_match_settings s on s.user_id = p.id
  left join public.connect_faculties f on f.id = p.faculty_id
  left join public.connect_departments d on d.id = p.department_id
  where p.id = p_user;
$$;

create or replace function public.connect_match_log(p_action text, p_target uuid, p_details jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into public.connect_admin_log (actor_id, action, target_id, details)
  values (auth.uid(), p_action, p_target, coalesce(p_details, '{}'::jsonb));
end $$;

create or replace function public.connect_match_need_staff() returns uuid
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null
     or not (coalesce(public.connect_is_admin(), false) or coalesce(public.connect_is_moderator(), false)
             or coalesce(public.connect_is_super(), false)) then
    raise exception 'Moderator access required';
  end if;
  return auth.uid();
end $$;

-- ============ 4. SETTINGS, OPT-IN, PREFERENCES ============

create or replace function public.connect_match_tags_list() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('slug', t.slug, 'label', t.label) order by t.sort_order, t.label)
                     from public.connect_match_tags t where t.is_active), '[]'::jsonb);
end $$;

create or replace function public.connect_match_my_state() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  c public.connect_match_config;
  s public.connect_match_settings;
  j jsonb;
  v_day date := public.connect_match_lagos_date();
  v_sent int; v_out int; v_matches int; v_new int;
  v_reason text;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  select * into c from public.connect_match_config where id = true;
  select * into s from public.connect_match_settings where user_id = v_uid;
  select to_jsonb(p) into j from public.connect_profiles p where p.id = v_uid;

  if j is null then v_reason := 'no_profile';
  elsif coalesce(j->>'account_status', 'active') <> 'active' then v_reason := 'account_suspended';
  elsif c.require_student_verified and (j->>'student_verified_at') is null then v_reason := 'needs_student_verification';
  elsif c.require_adult_verified and (j->>'adult_verified_at') is null then v_reason := 'needs_adult_verification';
  end if;

  select mc.sparks_sent into v_sent from public.connect_match_counters mc where mc.user_id = v_uid and mc.day = v_day;
  select count(*) into v_out from public.connect_match_sparks k where k.from_user = v_uid and k.status = 'active';
  select count(*) into v_matches from public.connect_match_pairs q
   where q.state = 'matched' and v_uid in (q.user_low, q.user_high);
  select count(*) into v_new from public.connect_match_pairs q
   where q.state = 'matched'
     and ((q.user_low = v_uid and not q.celebrated_low) or (q.user_high = v_uid and not q.celebrated_high));

  return jsonb_build_object(
    'eligible', v_reason is null,
    'reason', v_reason,
    'opted_in', coalesce(s.opted_in, false),
    'paused', coalesce(s.paused, false),
    'restricted', coalesce(s.restricted_until > now(), false),
    'has_photo', nullif(btrim(coalesce(j->>'avatar_url', '')), '') is not null,
    'sparks_left_today', greatest(c.daily_spark_limit - coalesce(v_sent, 0), 0),
    'daily_limit', c.daily_spark_limit,
    'outstanding', v_out,
    'outstanding_limit', c.outstanding_limit,
    'matches', v_matches,
    'new_matches', v_new,
    'settings', jsonb_build_object(
      'display_name', s.display_name,
      'headline', s.headline,
      'interests', to_jsonb(coalesce(s.interests, '{}'::text[])),
      'pref_same_faculty', coalesce(s.pref_same_faculty, false),
      'pref_level_min', s.pref_level_min,
      'pref_level_max', s.pref_level_max,
      'pref_shared_interests', coalesce(s.pref_shared_interests, false)));
end $$;

create or replace function public.connect_match_settings_save(
  p_display_name text, p_headline text, p_interests text[],
  p_same_faculty boolean, p_level_min int, p_level_max int, p_shared_interests boolean)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_name text := nullif(btrim(coalesce(p_display_name, '')), '');
  v_head text := nullif(btrim(coalesce(p_headline, '')), '');
  v_int text[];
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  if v_name is not null and char_length(v_name) not between 2 and 30 then
    raise exception 'Display name must be 2 to 30 characters';
  end if;
  if v_head is not null and char_length(v_head) > 140 then raise exception 'Headline is too long (max 140)'; end if;
  select coalesce(array_agg(distinct x order by x), '{}') into v_int from unnest(coalesce(p_interests, '{}')) x;
  if cardinality(v_int) > 6 then raise exception 'Choose up to 6 interests'; end if;
  if exists (select 1 from unnest(v_int) t
              where not exists (select 1 from public.connect_match_tags g where g.slug = t and g.is_active)) then
    raise exception 'Unknown interest';
  end if;
  if p_level_min is not null and p_level_min not in (100, 200, 300, 400, 500, 600) then raise exception 'Invalid level'; end if;
  if p_level_max is not null and p_level_max not in (100, 200, 300, 400, 500, 600) then raise exception 'Invalid level'; end if;
  if p_level_min is not null and p_level_max is not null and p_level_min > p_level_max then
    raise exception 'The minimum level cannot be above the maximum';
  end if;

  insert into public.connect_match_settings as s
    (user_id, display_name, headline, interests, pref_same_faculty, pref_level_min, pref_level_max, pref_shared_interests)
  values (v_uid, v_name, v_head, v_int, coalesce(p_same_faculty, false), p_level_min, p_level_max, coalesce(p_shared_interests, false))
  on conflict (user_id) do update set
    display_name = excluded.display_name, headline = excluded.headline, interests = excluded.interests,
    pref_same_faculty = excluded.pref_same_faculty, pref_level_min = excluded.pref_level_min,
    pref_level_max = excluded.pref_level_max, pref_shared_interests = excluded.pref_shared_interests,
    updated_at = now();
end $$;

create or replace function public.connect_match_opt_in(p_accept_terms boolean) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); j jsonb;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  if not coalesce(p_accept_terms, false) then raise exception 'Please accept the Secret Matching rules to continue'; end if;
  if not public.connect_match_profile_ok(v_uid) then
    raise exception 'Secret Matching needs a verified student account (18+). Complete verification first.';
  end if;
  select to_jsonb(p) into j from public.connect_profiles p where p.id = v_uid;
  if nullif(btrim(coalesce(j->>'avatar_url', '')), '') is null then raise exception 'Add a profile photo before joining'; end if;
  if exists (select 1 from public.connect_match_settings where user_id = v_uid and restricted_until > now()) then
    raise exception 'Secret Matching is not available for your account right now';
  end if;
  insert into public.connect_match_settings (user_id, opted_in, paused, terms_accepted_at, opted_in_at)
  values (v_uid, true, false, now(), now())
  on conflict (user_id) do update set
    opted_in = true, paused = false, terms_accepted_at = now(), opted_in_at = now(), updated_at = now();
end $$;

-- Leave: withdraw my sparks, expire sparks aimed at me. Existing matches stay until disconnected.
create or replace function public.connect_match_opt_out() returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  update public.connect_match_sparks set status = 'withdrawn', resolved_at = now()
   where from_user = v_uid and status = 'active';
  update public.connect_match_sparks set status = 'expired', resolved_at = now()
   where to_user = v_uid and status = 'active';
  update public.connect_match_settings set opted_in = false, paused = false, updated_at = now() where user_id = v_uid;
end $$;

create or replace function public.connect_match_set_paused(p_paused boolean) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  update public.connect_match_settings set paused = coalesce(p_paused, false), updated_at = now()
   where user_id = v_uid and opted_in;
  if not found then raise exception 'Join Secret Matching first'; end if;
end $$;

-- ============ 5. DISCOVERY ============

create or replace function public.connect_match_discover(p_limit int default 12, p_offset int default 0) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  c public.connect_match_config;
  me public.connect_match_settings;
  v_fac uuid;
  v_day date := public.connect_match_lagos_date();
  v_calls int;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  if not public.connect_match_active(v_uid) then raise exception 'Join Secret Matching to discover people'; end if;
  p_limit := least(greatest(coalesce(p_limit, 12), 1), 30);
  p_offset := greatest(coalesce(p_offset, 0), 0);
  select * into c from public.connect_match_config where id = true;

  insert into public.connect_match_counters as mc (user_id, day, discover_calls) values (v_uid, v_day, 1)
  on conflict (user_id, day) do update set discover_calls = mc.discover_calls + 1
  returning mc.discover_calls into v_calls;
  if v_calls > c.daily_discover_limit then raise exception 'You have browsed a lot today. Come back tomorrow.'; end if;

  select * into me from public.connect_match_settings where user_id = v_uid;
  select p.faculty_id into v_fac from public.connect_profiles p where p.id = v_uid;

  -- Order is a per-viewer daily shuffle. It never depends on who has sparked whom.
  return coalesce((
    select jsonb_agg(public.connect_match_card(x.id) || jsonb_build_object('shared_interests', x.shared) order by x.ord)
    from (
      select s.user_id as id,
             (select count(*) from unnest(s.interests) t where t = any (me.interests))::int as shared,
             row_number() over (order by md5(v_uid::text || s.user_id::text || v_day::text)) as ord
        from public.connect_match_settings s
        join public.connect_profiles p on p.id = s.user_id
       where s.opted_in and not s.paused
         and s.user_id <> v_uid
         and public.connect_match_active(s.user_id)
         and not public.connect_match_blocked(v_uid, s.user_id)
         and not exists (select 1 from public.connect_match_sparks k
                          where k.from_user = v_uid and k.to_user = s.user_id and k.status = 'active')
         and not exists (select 1 from public.connect_match_pairs q
                          where q.user_low = least(v_uid, s.user_id) and q.user_high = greatest(v_uid, s.user_id))
         and not exists (select 1 from public.connect_match_passes ps
                          where ps.user_id = v_uid and ps.target_id = s.user_id)
         and (not me.pref_same_faculty or (p.faculty_id is not null and p.faculty_id = v_fac))
         and (me.pref_level_min is null or p.current_level >= me.pref_level_min)
         and (me.pref_level_max is null or p.current_level <= me.pref_level_max)
         and (not me.pref_shared_interests or s.interests && me.interests)
       order by ord
       limit p_limit offset p_offset) x), '[]'::jsonb);
end $$;

create or replace function public.connect_match_pass(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if p_user is null or p_user = auth.uid() then return; end if;
  insert into public.connect_match_passes (user_id, target_id) values (auth.uid(), p_user) on conflict do nothing;
end $$;

create or replace function public.connect_match_reset_passes() returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  delete from public.connect_match_passes where user_id = auth.uid();
end $$;

create or replace function public.connect_match_profile_preview(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_pair public.connect_match_pairs; v_sparked boolean;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  if p_user is null then raise exception 'Profile unavailable'; end if;
  if p_user = v_uid then
    return public.connect_match_card(v_uid) || jsonb_build_object('is_self', true);
  end if;
  select * into v_pair from public.connect_match_pairs q
   where q.user_low = least(v_uid, p_user) and q.user_high = greatest(v_uid, p_user);
  if not found then
    if not (public.connect_match_active(v_uid) and public.connect_match_active(p_user)
            and not public.connect_match_blocked(v_uid, p_user)) then
      raise exception 'Profile unavailable';
    end if;
  elsif public.connect_match_blocked(v_uid, p_user) then
    raise exception 'Profile unavailable';
  end if;
  select exists (select 1 from public.connect_match_sparks k
                  where k.from_user = v_uid and k.to_user = p_user and k.status = 'active') into v_sparked;
  return public.connect_match_card(p_user) || jsonb_build_object(
    'sparked', v_sparked,
    'pair_id', v_pair.id,
    'pair_state', v_pair.state);
end $$;

-- ============ 6. SPARKS AND THE MATCHING CORE ============

create or replace function public.connect_match_send_spark(p_target uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  c public.connect_match_config;
  v_low uuid; v_high uuid;
  v_day date := public.connect_match_lagos_date();
  v_pair public.connect_match_pairs;
  v_sent int; v_out int;
  v_rev uuid; v_pair_id uuid;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  if p_target is null or p_target = v_uid then raise exception 'Choose someone else'; end if;
  if not public.connect_match_active(v_uid) then raise exception 'Join Secret Matching first'; end if;
  select * into c from public.connect_match_config where id = true;

  -- Lock order everywhere: my lock, then the pair lock.
  perform pg_advisory_xact_lock(hashtextextended('connect_match_user:' || v_uid::text, 0));
  v_low := least(v_uid, p_target);
  v_high := greatest(v_uid, p_target);
  perform pg_advisory_xact_lock(hashtextextended('connect_match_pair:' || v_low::text || ':' || v_high::text, 0));

  select * into v_pair from public.connect_match_pairs q where q.user_low = v_low and q.user_high = v_high;
  if found then
    if v_pair.state = 'matched' then
      return jsonb_build_object('status', 'already_matched', 'pair_id', v_pair.id);
    end if;
    return jsonb_build_object('status', 'closed', 'pair_id', v_pair.id);
  end if;

  -- Unavailable, blocked or hidden targets look exactly like a normal send and store nothing.
  if not public.connect_match_active(p_target) or public.connect_match_blocked(v_uid, p_target) then
    return jsonb_build_object('status', 'sent');
  end if;
  if exists (select 1 from public.connect_match_sparks k
              where k.from_user = v_uid and k.to_user = p_target and k.status = 'active') then
    return jsonb_build_object('status', 'sent');
  end if;

  select mc.sparks_sent into v_sent from public.connect_match_counters mc where mc.user_id = v_uid and mc.day = v_day;
  if coalesce(v_sent, 0) >= c.daily_spark_limit then return jsonb_build_object('status', 'limit_daily'); end if;
  select count(*) into v_out from public.connect_match_sparks k where k.from_user = v_uid and k.status = 'active';
  if v_out >= c.outstanding_limit then return jsonb_build_object('status', 'limit_outstanding'); end if;
  if c.respark_cooldown_days > 0 and exists (
       select 1 from public.connect_match_sparks k
        where k.from_user = v_uid and k.to_user = p_target and k.status = 'withdrawn'
          and k.resolved_at > now() - make_interval(days => c.respark_cooldown_days)) then
    return jsonb_build_object('status', 'cooldown');
  end if;

  insert into public.connect_match_counters as mc (user_id, day, sparks_sent) values (v_uid, v_day, 1)
  on conflict (user_id, day) do update set sparks_sent = mc.sparks_sent + 1;

  select k.id into v_rev from public.connect_match_sparks k
   where k.from_user = p_target and k.to_user = v_uid and k.status = 'active'
     and k.created_at > now() - make_interval(days => c.spark_expiry_days)
   for update;

  if v_rev is not null then
    update public.connect_match_sparks set status = 'matched', resolved_at = now() where id = v_rev;
    insert into public.connect_match_sparks (from_user, to_user, status, resolved_at)
    values (v_uid, p_target, 'matched', now());
    insert into public.connect_match_pairs (user_low, user_high, celebrated_low, celebrated_high)
    values (v_low, v_high, v_uid = v_low, v_uid = v_high)
    returning id into v_pair_id;
    insert into public.connect_match_pair_events (pair_id, event) values (v_pair_id, 'matched');
    perform public.connect_match_notify(v_uid, 'It''s a match!', 'You have a new match on CONNECT. Open Secret Matching to say hello.');
    perform public.connect_match_notify(p_target, 'It''s a match!', 'You have a new match on CONNECT. Open Secret Matching to say hello.');
    return jsonb_build_object('status', 'matched', 'pair_id', v_pair_id, 'other', public.connect_match_card(p_target));
  end if;

  insert into public.connect_match_sparks (from_user, to_user) values (v_uid, p_target);
  return jsonb_build_object('status', 'sent');
end $$;

create or replace function public.connect_match_withdraw_spark(p_target uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  update public.connect_match_sparks set status = 'withdrawn', resolved_at = now()
   where from_user = auth.uid() and to_user = p_target and status = 'active';
  get diagnostics n = row_count;
  return n > 0;
end $$;

-- Sparks I sent. Only I can ever see this list.
create or replace function public.connect_match_my_sparks() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); c public.connect_match_config;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  select * into c from public.connect_match_config where id = true;
  return coalesce((
    select jsonb_agg(public.connect_match_card(k.to_user) || jsonb_build_object(
             'sent_on', (k.created_at at time zone 'Africa/Lagos')::date,
             'expires_on', ((k.created_at + make_interval(days => c.spark_expiry_days)) at time zone 'Africa/Lagos')::date)
           order by k.created_at desc)
      from public.connect_match_sparks k
     where k.from_user = v_uid and k.status = 'active'
       and k.created_at > now() - make_interval(days => c.spark_expiry_days)
       and public.connect_match_active(k.to_user)
       and not public.connect_match_blocked(v_uid, k.to_user)), '[]'::jsonb);
end $$;

-- Received interests: a count only, no identities, no times, refreshed once a day (Lagos midnight).
create or replace function public.connect_match_received_summary() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); c public.connect_match_config;
  v_day date := public.connect_match_lagos_date(); v_n int := 0;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  if not public.connect_match_active(v_uid) then
    return jsonb_build_object('count', 0, 'as_of', v_day, 'joined', false);
  end if;
  select * into c from public.connect_match_config where id = true;
  select count(*) into v_n from public.connect_match_sparks k
   where k.to_user = v_uid and k.status = 'active'
     and k.created_at < (v_day::timestamp at time zone 'Africa/Lagos')
     and k.created_at > now() - make_interval(days => c.spark_expiry_days)
     and public.connect_match_active(k.from_user)
     and not public.connect_match_blocked(v_uid, k.from_user)
     and not exists (select 1 from public.connect_match_pairs q
                      where q.user_low = least(v_uid, k.from_user) and q.user_high = greatest(v_uid, k.from_user));
  return jsonb_build_object('count', v_n, 'as_of', v_day, 'joined', true);
end $$;

-- ============ 7. MATCHES, HISTORY, DISCONNECT, RECONNECT ============

create or replace function public.connect_match_my_matches() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'pair_id', q.id,
             'matched_at', q.matched_at,
             'conversation_id', q.conversation_id,
             'celebrate', (q.user_low = v_uid and not q.celebrated_low) or (q.user_high = v_uid and not q.celebrated_high),
             'other', public.connect_match_card(o.other_id))
           order by q.matched_at desc)
      from public.connect_match_pairs q
      cross join lateral (select case when q.user_low = v_uid then q.user_high else q.user_low end as other_id) o
     where q.state = 'matched' and v_uid in (q.user_low, q.user_high)
       and not public.connect_match_blocked(v_uid, o.other_id)
       and public.connect_match_profile_ok(o.other_id)), '[]'::jsonb);
end $$;

create or replace function public.connect_match_ack_celebration(p_pair uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  update public.connect_match_pairs set
    celebrated_low = celebrated_low or (user_low = auth.uid()),
    celebrated_high = celebrated_high or (user_high = auth.uid())
   where id = p_pair and auth.uid() in (user_low, user_high);
end $$;

create or replace function public.connect_match_history() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); c public.connect_match_config;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  select * into c from public.connect_match_config where id = true;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'pair_id', q.id,
             'state', q.state,
             'matched_at', q.matched_at,
             'ended_at', q.ended_at,
             'ended_by_me', q.ended_by = v_uid,
             'reconnect_from_me', q.reconnect_requested_by = v_uid,
             'reconnect_for_me', q.reconnect_requested_at is not null and q.reconnect_requested_by <> v_uid,
             'can_request_reconnect',
               (q.state = 'ended' and not q.reconnect_locked and q.reconnect_requested_at is null
                and q.ended_at <= now() - make_interval(days => c.reconnect_cooldown_days)
                and not public.connect_match_blocked(v_uid, o.other_id)
                and public.connect_match_active(v_uid) and public.connect_match_active(o.other_id)),
             'other', public.connect_match_card(o.other_id))
           order by coalesce(q.ended_at, q.matched_at) desc)
      from public.connect_match_pairs q
      cross join lateral (select case when q.user_low = v_uid then q.user_high else q.user_low end as other_id) o
     where v_uid in (q.user_low, q.user_high)), '[]'::jsonb);
end $$;

create or replace function public.connect_match_disconnect(p_pair uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_pair public.connect_match_pairs;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  select * into v_pair from public.connect_match_pairs where id = p_pair;
  if not found or v_uid not in (v_pair.user_low, v_pair.user_high) then raise exception 'Match not found'; end if;
  perform pg_advisory_xact_lock(hashtextextended('connect_match_pair:' || v_pair.user_low::text || ':' || v_pair.user_high::text, 0));
  update public.connect_match_pairs set state = 'ended', ended_at = now(), ended_by = v_uid,
         reconnect_requested_by = null, reconnect_requested_at = null
   where id = p_pair and state = 'matched';
  if not found then raise exception 'This match has already ended'; end if;
  insert into public.connect_match_pair_events (pair_id, event, actor) values (p_pair, 'ended', v_uid);
end $$;

create or replace function public.connect_match_request_reconnect(p_pair uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_pair public.connect_match_pairs; c public.connect_match_config; v_other uuid;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  select * into c from public.connect_match_config where id = true;
  select * into v_pair from public.connect_match_pairs where id = p_pair;
  if not found or v_uid not in (v_pair.user_low, v_pair.user_high) then raise exception 'Match not found'; end if;
  perform pg_advisory_xact_lock(hashtextextended('connect_match_pair:' || v_pair.user_low::text || ':' || v_pair.user_high::text, 0));
  select * into v_pair from public.connect_match_pairs where id = p_pair;
  v_other := case when v_pair.user_low = v_uid then v_pair.user_high else v_pair.user_low end;
  if v_pair.state <> 'ended' or v_pair.reconnect_locked or v_pair.reconnect_requested_at is not null
     or v_pair.ended_at > now() - make_interval(days => c.reconnect_cooldown_days)
     or public.connect_match_blocked(v_uid, v_other)
     or not public.connect_match_active(v_uid) or not public.connect_match_active(v_other) then
    raise exception 'Reconnecting is not available yet';
  end if;
  update public.connect_match_pairs set reconnect_requested_by = v_uid, reconnect_requested_at = now() where id = p_pair;
  insert into public.connect_match_pair_events (pair_id, event, actor) values (p_pair, 'reconnect_requested', v_uid);
  perform public.connect_match_notify(v_other, 'Reconnect request', 'A past match would like to reconnect. Open Secret Matching to respond.');
end $$;

create or replace function public.connect_match_respond_reconnect(p_pair uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_pair public.connect_match_pairs; v_requester uuid;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  select * into v_pair from public.connect_match_pairs where id = p_pair;
  if not found or v_uid not in (v_pair.user_low, v_pair.user_high) then raise exception 'Match not found'; end if;
  perform pg_advisory_xact_lock(hashtextextended('connect_match_pair:' || v_pair.user_low::text || ':' || v_pair.user_high::text, 0));
  select * into v_pair from public.connect_match_pairs where id = p_pair;
  v_requester := v_pair.reconnect_requested_by;
  if v_pair.state <> 'ended' or v_requester is null or v_requester = v_uid then
    raise exception 'There is no reconnect request to answer';
  end if;
  if coalesce(p_accept, false) then
    if public.connect_match_blocked(v_uid, v_requester)
       or not public.connect_match_active(v_uid) or not public.connect_match_active(v_requester) then
      raise exception 'Reconnecting is not available';
    end if;
    update public.connect_match_pairs set state = 'matched', matched_at = now(), ended_at = null, ended_by = null,
           reconnect_requested_by = null, reconnect_requested_at = null,
           celebrated_low = false, celebrated_high = false
     where id = p_pair;
    insert into public.connect_match_pair_events (pair_id, event, actor) values (p_pair, 'reconnected', v_uid);
    perform public.connect_match_notify(v_requester, 'You are connected again', 'Your reconnect request was accepted.');
  else
    update public.connect_match_pairs set reconnect_locked = true,
           reconnect_requested_by = null, reconnect_requested_at = null
     where id = p_pair;
    insert into public.connect_match_pair_events (pair_id, event, actor) values (p_pair, 'reconnect_declined', v_uid);
  end if;
end $$;

-- ============ 8. BLOCKING (reuses the existing block list) ============

create or replace function public.connect_match_block_user(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid(); v_pair_id uuid;
begin
  if v_uid is null then raise exception 'Sign in required'; end if;
  if p_user is null or p_user = v_uid then raise exception 'Choose someone else'; end if;
  perform public.connect_block_user(p_user, true);
  update public.connect_match_sparks set status = 'expired', resolved_at = now()
   where status = 'active'
     and ((from_user = v_uid and to_user = p_user) or (from_user = p_user and to_user = v_uid));
  update public.connect_match_pairs set state = 'ended', ended_at = coalesce(ended_at, now()), ended_by = coalesce(ended_by, v_uid),
         reconnect_locked = true, reconnect_requested_by = null, reconnect_requested_at = null
   where user_low = least(v_uid, p_user) and user_high = greatest(v_uid, p_user)
  returning id into v_pair_id;
  if v_pair_id is not null then
    insert into public.connect_match_pair_events (pair_id, event, actor) values (v_pair_id, 'ended', v_uid);
  end if;
end $$;

-- ============ 9. MODERATION AND ADMIN (audited; admins can never read sparks) ============

create or replace function public.connect_match_admin_restrict(p_user uuid, p_days int, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.connect_match_need_staff();
  if p_user is null then raise exception 'Choose a user'; end if;
  if p_days is null or p_days not between 1 and 3650 then raise exception 'Choose 1 to 3650 days'; end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 5 then raise exception 'A reason is required'; end if;
  insert into public.connect_match_settings (user_id, restricted_until, restricted_reason)
  values (p_user, now() + make_interval(days => p_days), btrim(p_reason))
  on conflict (user_id) do update set
    restricted_until = now() + make_interval(days => p_days), restricted_reason = btrim(p_reason), updated_at = now();
  perform public.connect_match_log('match_restrict', p_user, jsonb_build_object('days', p_days, 'reason', btrim(p_reason)));
end $$;

create or replace function public.connect_match_admin_unrestrict(p_user uuid, p_note text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.connect_match_need_staff();
  update public.connect_match_settings set restricted_until = null, restricted_reason = null, updated_at = now()
   where user_id = p_user;
  if not found then raise exception 'That user has no Secret Matching record'; end if;
  perform public.connect_match_log('match_unrestrict', p_user, jsonb_build_object('note', p_note));
end $$;

create or replace function public.connect_match_admin_set_config(
  p_require_adult boolean, p_require_student boolean, p_daily_sparks int, p_outstanding int,
  p_respark_days int, p_reconnect_days int, p_expiry_days int, p_daily_discover int) returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or not coalesce(public.connect_is_super(), false) then raise exception 'Super Admin access required'; end if;
  update public.connect_match_config set
    require_adult_verified = coalesce(p_require_adult, require_adult_verified),
    require_student_verified = coalesce(p_require_student, require_student_verified),
    daily_spark_limit = coalesce(p_daily_sparks, daily_spark_limit),
    outstanding_limit = coalesce(p_outstanding, outstanding_limit),
    respark_cooldown_days = coalesce(p_respark_days, respark_cooldown_days),
    reconnect_cooldown_days = coalesce(p_reconnect_days, reconnect_cooldown_days),
    spark_expiry_days = coalesce(p_expiry_days, spark_expiry_days),
    daily_discover_limit = coalesce(p_daily_discover, daily_discover_limit),
    updated_by = v_uid, updated_at = now()
   where id = true;
  perform public.connect_match_log('match_config', null, jsonb_build_object(
    'require_adult', p_require_adult, 'require_student', p_require_student, 'daily_sparks', p_daily_sparks,
    'outstanding', p_outstanding, 'respark_days', p_respark_days, 'reconnect_days', p_reconnect_days,
    'expiry_days', p_expiry_days, 'daily_discover', p_daily_discover));
end $$;

-- Aggregate numbers only. Never individuals, never who sparked whom.
create or replace function public.connect_match_admin_stats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.connect_match_need_staff();
  return jsonb_build_object(
    'joined', (select count(*) from public.connect_match_settings where opted_in),
    'paused', (select count(*) from public.connect_match_settings where opted_in and paused),
    'restricted', (select count(*) from public.connect_match_settings where restricted_until > now()),
    'active_matches', (select count(*) from public.connect_match_pairs where state = 'matched'),
    'ended_matches', (select count(*) from public.connect_match_pairs where state = 'ended'));
end $$;

-- ============ 10. MAINTENANCE ============

create or replace function public.connect_match_maintenance() returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.connect_match_config; a int; b int; d int;
begin
  select * into c from public.connect_match_config where id = true;
  update public.connect_match_sparks set status = 'expired', resolved_at = now()
   where status = 'active' and created_at < now() - make_interval(days => c.spark_expiry_days);
  get diagnostics a = row_count;
  delete from public.connect_match_sparks
   where (status in ('withdrawn', 'expired') and resolved_at < now() - interval '90 days')
      or (status = 'matched' and resolved_at < now() - interval '180 days');
  get diagnostics b = row_count;
  delete from public.connect_match_counters where day < public.connect_match_lagos_date() - 30;
  get diagnostics d = row_count;
  return jsonb_build_object('sparks_expired', a, 'sparks_purged', b, 'counters_purged', d);
end $$;

do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('connect-match-maintenance', '17 * * * *', 'select public.connect_match_maintenance()');
  end if;
exception when others then null;
end $cron$;

-- ============ 11. EXECUTE GRANTS (deny by default, then allow-list) ============

do $grants$
declare
  r record;
  v_auth text[] := array[
    'connect_match_tags_list', 'connect_match_my_state', 'connect_match_settings_save', 'connect_match_opt_in',
    'connect_match_opt_out', 'connect_match_set_paused', 'connect_match_discover', 'connect_match_pass',
    'connect_match_reset_passes', 'connect_match_profile_preview', 'connect_match_send_spark',
    'connect_match_withdraw_spark', 'connect_match_my_sparks', 'connect_match_received_summary',
    'connect_match_my_matches', 'connect_match_ack_celebration', 'connect_match_history',
    'connect_match_disconnect', 'connect_match_request_reconnect', 'connect_match_respond_reconnect',
    'connect_match_block_user', 'connect_match_admin_restrict', 'connect_match_admin_unrestrict',
    'connect_match_admin_set_config', 'connect_match_admin_stats'];
begin
  for r in
    select p.oid::regprocedure::text as sig, p.proname
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.prokind = 'f' and p.proname like 'connect\_match\_%' escape '\'
  loop
    execute format('revoke all on function %s from public, anon, authenticated', r.sig);
    if r.proname = any (v_auth) then
      execute format('grant execute on function %s to authenticated', r.sig);
    end if;
    if r.proname = 'connect_match_maintenance' then
      execute format('grant execute on function %s to service_role', r.sig);
    end if;
  end loop;
end $grants$;

-- END OF M1 MIGRATION
