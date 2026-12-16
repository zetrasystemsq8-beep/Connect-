-- =====================================================================
-- CONNECT Batch 5: remote app version control (update, grace period,
-- forced update, maintenance mode). Run AFTER Batch 4.
-- =====================================================================
create table public.connect_app_config (
  id int primary key default 1 check (id = 1),
  latest_version text not null default '1.0.0',
  latest_build int not null default 0,
  min_version text not null default '1.0.0',
  min_build int not null default 0,
  update_url text,
  release_notes text,
  force_update boolean not null default false,
  grace_hours int not null default 168 check (grace_hours between 0 and 8760),
  released_at timestamptz,
  grace_ends_at timestamptz,
  maintenance_mode boolean not null default false,
  maintenance_message text,
  updated_by uuid references auth.users (id),
  updated_at timestamptz not null default now()
);
insert into public.connect_app_config (id) values (1) on conflict do nothing;
alter table public.connect_app_config enable row level security;
revoke all on public.connect_app_config from anon, authenticated;

-- The app asks this before login. The SERVER decides (using its own clock).
create or replace function public.connect_app_status(p_build int default 0)
returns table (status text, latest_version text, latest_build int, min_version text, update_url text,
               release_notes text, grace_ends_at timestamptz, message text, server_now timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare c public.connect_app_config%rowtype; st text := 'ok';
begin
  select * into c from public.connect_app_config where id = 1;
  if not found then
    return query select 'ok'::text, '0.0.0'::text, 0, '0.0.0'::text, null::text, null::text,
                        null::timestamptz, null::text, now();
    return;
  end if;
  if c.maintenance_mode then
    st := 'maintenance';
  elsif coalesce(p_build, 0) < c.min_build then
    st := 'required';
  elsif coalesce(p_build, 0) < c.latest_build then
    if c.force_update or (c.grace_ends_at is not null and now() >= c.grace_ends_at) then
      st := 'required';
    else
      st := 'available';
    end if;
  end if;
  return query select st, c.latest_version, c.latest_build, c.min_version, c.update_url, c.release_notes,
                      c.grace_ends_at, case when st = 'maintenance' then c.maintenance_message end, now();
end $$;

-- Server-side gate: reads the build number the app sends in a request header.
-- Fails open if anything is unclear, so a glitch can never lock everyone out.
create or replace function public.connect_app_ok()
returns boolean language plpgsql stable security definer set search_path = public as $$
declare c public.connect_app_config%rowtype; b int := 0; hdr text;
begin
  select * into c from public.connect_app_config where id = 1;
  if not found then return true; end if;
  begin
    hdr := (current_setting('request.headers', true))::json ->> 'x-connect-build';
    b := coalesce(nullif(hdr, '')::int, 0);
  exception when others then
    return true;
  end;
  if c.maintenance_mode then return false; end if;
  if b < c.min_build then return false; end if;
  if b < c.latest_build and (c.force_update or (c.grace_ends_at is not null and now() >= c.grace_ends_at)) then
    return false;
  end if;
  return true;
exception when others then
  return true;
end $$;

-- Old builds can no longer send new chat messages once they are blocked.
create policy "connect app version gate" on public.connect_messages
  as restrictive for insert to authenticated with check (public.connect_app_ok());

-- ---------- super admin controls ----------
create or replace function public.connect_admin_app_config()
returns table (latest_version text, latest_build int, min_version text, min_build int, update_url text,
               release_notes text, force_update boolean, grace_hours int, released_at timestamptz,
               grace_ends_at timestamptz, maintenance_mode boolean, maintenance_message text)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can manage app versions'; end if;
  return query select c.latest_version, c.latest_build, c.min_version, c.min_build, c.update_url,
                      c.release_notes, c.force_update, c.grace_hours, c.released_at, c.grace_ends_at,
                      c.maintenance_mode, c.maintenance_message
               from public.connect_app_config c where c.id = 1;
end $$;

create or replace function public.connect_admin_publish_release(
  p_version text, p_build int, p_url text, p_notes text, p_grace_hours int,
  p_force boolean, p_notify boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare c public.connect_app_config%rowtype;
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can publish releases'; end if;
  select * into c from public.connect_app_config where id = 1 for update;
  if p_build is null or p_build < c.latest_build then raise exception 'The build number cannot go down'; end if;
  if char_length(trim(coalesce(p_version, ''))) < 3 then raise exception 'Enter the version, for example 1.1.0'; end if;
  if p_url is not null and p_url !~* '^https://' then raise exception 'The update link must start with https://'; end if;
  update public.connect_app_config set
    latest_version = trim(p_version), latest_build = p_build,
    update_url = coalesce(nullif(trim(p_url), ''), update_url),
    release_notes = nullif(trim(p_notes), ''),
    grace_hours = greatest(coalesce(p_grace_hours, 168), 0),
    force_update = coalesce(p_force, false),
    released_at = now(),
    grace_ends_at = case when coalesce(p_force, false) then now()
                         else now() + make_interval(hours => greatest(coalesce(p_grace_hours, 168), 0)) end,
    updated_by = auth.uid(), updated_at = now()
  where id = 1;
  insert into public.connect_admin_log (actor_id, action, details)
  values (auth.uid(), 'release_published',
          jsonb_build_object('version', trim(p_version), 'build', p_build,
                             'grace_hours', p_grace_hours, 'force', coalesce(p_force, false)));
  if p_notify then
    insert into public.connect_notifications (user_id, kind, title, body, link)
    select pr.id, 'system', 'Update available: CONNECT ' || trim(p_version),
           coalesce(left(trim(p_notes), 110), 'Tap to update.'), '/update'
    from public.connect_profiles pr where pr.account_status = 'active';
  end if;
end $$;

create or replace function public.connect_admin_set_minimum(p_min_version text, p_min_build int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can do that'; end if;
  if coalesce(p_min_build, -1) < 0 then raise exception 'Invalid build number'; end if;
  update public.connect_app_config set min_version = trim(p_min_version), min_build = p_min_build,
         updated_by = auth.uid(), updated_at = now() where id = 1;
  insert into public.connect_admin_log (actor_id, action, details)
  values (auth.uid(), 'minimum_version_set', jsonb_build_object('version', trim(p_min_version), 'build', p_min_build));
end $$;

create or replace function public.connect_admin_set_grace(p_hours int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can do that'; end if;
  if p_hours is null or p_hours < 0 or p_hours > 8760 then raise exception 'Choose between 0 and 8760 hours'; end if;
  update public.connect_app_config set grace_hours = p_hours,
         grace_ends_at = case when released_at is null or force_update then grace_ends_at
                              else released_at + make_interval(hours => p_hours) end,
         updated_by = auth.uid(), updated_at = now() where id = 1;
  insert into public.connect_admin_log (actor_id, action, details)
  values (auth.uid(), 'grace_period_set', jsonb_build_object('hours', p_hours));
end $$;

create or replace function public.connect_admin_set_maintenance(p_on boolean, p_message text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.connect_is_super() then raise exception 'Only the Super Admin can do that'; end if;
  update public.connect_app_config set maintenance_mode = coalesce(p_on, false),
         maintenance_message = nullif(trim(p_message), ''), updated_by = auth.uid(), updated_at = now()
   where id = 1;
  insert into public.connect_admin_log (actor_id, action, details)
  values (auth.uid(), case when coalesce(p_on, false) then 'maintenance_on' else 'maintenance_off' end,
          jsonb_build_object('message', nullif(trim(p_message), '')));
end $$;

-- ---------- who may call what ----------
revoke all on function public.connect_app_status(int) from public;
grant execute on function public.connect_app_status(int) to anon, authenticated;
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in (
      'connect_admin_app_config','connect_admin_publish_release',
      'connect_admin_set_minimum','connect_admin_set_grace','connect_admin_set_maintenance')
  loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
