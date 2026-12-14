-- Batch 4: push diagnostics helpers
create or replace function public.connect_my_devices_count()
returns int language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  return (select count(*)::int from public.connect_device_tokens where user_id = auth.uid());
end $$;

create or replace function public.connect_test_push()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if exists (select 1 from public.connect_notifications
             where user_id = auth.uid() and kind = 'system'
               and created_at > now() - interval '30 seconds') then
    raise exception 'Please wait 30 seconds between tests';
  end if;
  insert into public.connect_notifications (user_id, kind, title, body, link)
  values (auth.uid(), 'system', 'CONNECT test notification',
          'If you can see this on your lock screen, phone notifications are working.', '/home/notifications');
end $$;

do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in ('connect_my_devices_count','connect_test_push')
  loop
    execute format('revoke all on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
