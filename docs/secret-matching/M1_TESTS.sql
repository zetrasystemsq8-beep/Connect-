-- Secret Matching M1: self-checking tests. Run AFTER 20260114000000_secret_matching_m1.sql.
-- Every test works inside a sub-transaction that is rolled back, so nothing is left behind.
-- Needs at least TWO active rows in connect_profiles. Expect a table of PASSED rows at the end.
-- A failure shows as a real error starting with FAIL. Run in a quiet period (it briefly edits matching rows, then undoes it).

create or replace function pg_temp.zz_as(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
end $$;

create or replace function pg_temp.zz_setup() returns uuid[] language plpgsql as $$
declare a uuid; b uuid;
begin
  select id into a from public.connect_profiles where account_status = 'active' order by created_at, id limit 1;
  select id into b from public.connect_profiles where account_status = 'active' and id <> a order by created_at, id limit 1;
  if a is null or b is null then raise exception 'TEST SETUP: need two active profiles in connect_profiles'; end if;
  update public.connect_match_config set require_adult_verified = false, require_student_verified = false,
         daily_spark_limit = 10, outstanding_limit = 30, respark_cooldown_days = 7, reconnect_cooldown_days = 30,
         spark_expiry_days = 30, daily_discover_limit = 500 where id = true;
  delete from public.connect_match_sparks where from_user in (a, b) or to_user in (a, b);
  delete from public.connect_match_pairs where user_low in (a, b) or user_high in (a, b);
  delete from public.connect_match_passes where user_id in (a, b) or target_id in (a, b);
  delete from public.connect_match_counters where user_id in (a, b);
  delete from public.connect_blocks where blocker_id in (a, b) and blocked_id in (a, b);
  insert into public.connect_match_settings (user_id, opted_in, paused, terms_accepted_at, opted_in_at, interests)
  values (a, true, false, now(), now(), array['music', 'tech']),
         (b, true, false, now(), now(), array['music', 'art'])
  on conflict (user_id) do update set opted_in = true, paused = false, restricted_until = null,
         interests = excluded.interests, pref_same_faculty = false, pref_level_min = null,
         pref_level_max = null, pref_shared_interests = false;
  return array[a, b];
end $$;

-- Finds a person in the viewer's discovery pages (null if they never appear)
create or replace function pg_temp.zz_find(viewer uuid, target uuid) returns jsonb language plpgsql as $$
declare i int := 0; r jsonb; e jsonb;
begin
  perform pg_temp.zz_as(viewer);
  loop
    r := public.connect_match_discover(30, i * 30);
    exit when jsonb_array_length(r) = 0 or i > 40;
    for e in select * from jsonb_array_elements(r) loop
      if e->>'user_id' = target::text then return e; end if;
    end loop;
    i := i + 1;
  end loop;
  return null;
end $$;

-- T1: tables locked down, RPC privileges correct
create or replace function pg_temp.zz_ms_static() returns text language plpgsql as $$
declare t text;
begin
  foreach t in array array['connect_match_config', 'connect_match_tags', 'connect_match_settings', 'connect_match_sparks',
                           'connect_match_pairs', 'connect_match_pair_events', 'connect_match_passes', 'connect_match_counters'] loop
    if not (select relrowsecurity from pg_class where oid = ('public.' || t)::regclass) then
      raise exception 'FAIL T1: RLS is off on %', t;
    end if;
    if has_table_privilege('authenticated', 'public.' || t, 'select,insert,update,delete,truncate')
       or has_table_privilege('anon', 'public.' || t, 'select,insert,update,delete,truncate') then
      raise exception 'FAIL T1: clients can touch table %', t;
    end if;
  end loop;
  if has_function_privilege('anon', 'public.connect_match_send_spark(uuid)', 'execute') then
    raise exception 'FAIL T1: anon can call send_spark';
  end if;
  if not has_function_privilege('authenticated', 'public.connect_match_send_spark(uuid)', 'execute') then
    raise exception 'FAIL T1: signed-in users cannot call send_spark';
  end if;
  if has_function_privilege('authenticated', 'public.connect_match_card(uuid)', 'execute')
     or has_function_privilege('authenticated', 'public.connect_match_profile_ok(uuid)', 'execute')
     or has_function_privilege('authenticated', 'public.connect_match_maintenance()', 'execute') then
    raise exception 'FAIL T1: an internal function is callable by clients';
  end if;
  return 'PASSED: all 8 tables are RLS-locked with no client access; only the intended RPCs are callable';
end $$;

-- T2: the matching core, privacy and discovery
create or replace function pg_temp.zz_ms_flow() returns text language plpgsql as $$
declare ab uuid[]; a uuid; b uuid; r jsonb; n int; msg text; na int; nb int; card jsonb; st text;
begin
  begin
    ab := pg_temp.zz_setup(); a := ab[1]; b := ab[2];

    card := pg_temp.zz_find(a, b);
    if card is null then raise exception 'FAIL 0: an opted-in person is not discoverable'; end if;
    if card ? 'phone' or card ? 'email' or card ? 'matric_no' or card ? 'full_name' then
      raise exception 'FAIL 0b: discovery card exposes private fields: %', card;
    end if;

    perform pg_temp.zz_as(a);
    r := public.connect_match_send_spark(b);
    if r->>'status' <> 'sent' then raise exception 'FAIL 1: first spark returned %', r; end if;
    r := public.connect_match_send_spark(b);
    select count(*) into n from public.connect_match_sparks where from_user = a and to_user = b and status = 'active';
    if r->>'status' <> 'sent' or n <> 1 then raise exception 'FAIL 2: duplicate spark (% rows, %)', n, r; end if;
    msg := 'NO ERROR';
    begin perform public.connect_match_send_spark(a); exception when others then msg := sqlerrm; end;
    if msg not like '%someone else%' then raise exception 'FAIL 3: self spark -> %', msg; end if;
    if pg_temp.zz_find(a, b) is not null then raise exception 'FAIL 3b: a person I sparked still appears in discovery'; end if;

    perform pg_temp.zz_as(b);
    r := public.connect_match_received_summary();
    if (r->>'count')::int <> 0 then raise exception 'FAIL 4: received count must lag until Lagos midnight, got %', r; end if;
    if jsonb_array_length(public.connect_match_my_sparks()) <> 0 then raise exception 'FAIL 5: b can see sparks it never sent'; end if;

    select count(*) into na from public.connect_notifications where user_id = a and kind = 'match';
    select count(*) into nb from public.connect_notifications where user_id = b and kind = 'match';
    r := public.connect_match_send_spark(a);
    if r->>'status' <> 'matched' then raise exception 'FAIL 6: mutual spark did not match: %', r; end if;
    select state into st from public.connect_match_pairs where user_low = least(a, b) and user_high = greatest(a, b);
    if st is distinct from 'matched' then raise exception 'FAIL 7: pair row is %', st; end if;
    select count(*) into n from public.connect_match_sparks
     where status = 'matched' and ((from_user = a and to_user = b) or (from_user = b and to_user = a));
    if n <> 2 then raise exception 'FAIL 8: expected 2 matched sparks, found %', n; end if;
    if (select count(*) from public.connect_notifications where user_id = a and kind = 'match') <> na + 1
       or (select count(*) from public.connect_notifications where user_id = b and kind = 'match') <> nb + 1 then
      raise exception 'FAIL 9: both people must receive exactly one match notification';
    end if;

    r := public.connect_match_my_matches();
    if jsonb_array_length(r) <> 1 or (r->0->>'celebrate')::boolean then
      raise exception 'FAIL 10: the person who completed the match should not be shown a pending celebration: %', r;
    end if;
    perform pg_temp.zz_as(a);
    r := public.connect_match_my_matches();
    if jsonb_array_length(r) <> 1 or not (r->0->>'celebrate')::boolean then
      raise exception 'FAIL 11: the first person should see a pending celebration: %', r;
    end if;
    perform public.connect_match_ack_celebration((r->0->>'pair_id')::uuid);
    if (public.connect_match_my_matches()->0->>'celebrate')::boolean then raise exception 'FAIL 12: celebration did not clear'; end if;
    r := public.connect_match_send_spark(b);
    if r->>'status' <> 'already_matched' then raise exception 'FAIL 13: %', r; end if;
    if pg_temp.zz_find(a, b) is not null then raise exception 'FAIL 14: a matched person appears in discovery'; end if;

    raise exception 'ZZ rollback' using errcode = 'ZZ001';
  exception when others then
    if sqlstate = 'ZZ001' then return 'PASSED: duplicates, self-spark, privacy, mutual match, notifications, celebration, discovery'; end if;
    raise;
  end;
end $$;

-- T3: withdrawal, re-spark cooldown, daily limit
create or replace function pg_temp.zz_ms_limits() returns text language plpgsql as $$
declare ab uuid[]; a uuid; b uuid; r jsonb; ok boolean;
begin
  begin
    ab := pg_temp.zz_setup(); a := ab[1]; b := ab[2];
    perform pg_temp.zz_as(a);
    perform public.connect_match_send_spark(b);
    ok := public.connect_match_withdraw_spark(b);
    if not ok then raise exception 'FAIL 1: withdraw did nothing'; end if;
    perform pg_temp.zz_as(b);
    r := public.connect_match_send_spark(a);
    if r->>'status' <> 'sent' then raise exception 'FAIL 2: a withdrawn spark must not match: %', r; end if;
    perform pg_temp.zz_as(a);
    r := public.connect_match_send_spark(b);
    if r->>'status' <> 'cooldown' then raise exception 'FAIL 3: re-spark inside the cooldown returned %', r; end if;
    update public.connect_match_sparks set resolved_at = now() - interval '8 days'
     where from_user = a and to_user = b and status = 'withdrawn';
    r := public.connect_match_send_spark(b);
    if r->>'status' <> 'matched' then raise exception 'FAIL 4: after the cooldown the mutual spark should match: %', r; end if;

    ab := pg_temp.zz_setup(); a := ab[1]; b := ab[2];
    update public.connect_match_config set daily_spark_limit = 1, respark_cooldown_days = 0 where id = true;
    perform pg_temp.zz_as(a);
    perform public.connect_match_send_spark(b);
    perform public.connect_match_withdraw_spark(b);
    r := public.connect_match_send_spark(b);
    if r->>'status' <> 'limit_daily' then raise exception 'FAIL 5: daily limit not enforced: %', r; end if;

    raise exception 'ZZ rollback' using errcode = 'ZZ001';
  exception when others then
    if sqlstate = 'ZZ001' then return 'PASSED: withdraw, cooldown, cooldown expiry, daily limit'; end if;
    raise;
  end;
end $$;

-- T4: blocking stays silent and removes people from discovery
create or replace function pg_temp.zz_ms_block() returns text language plpgsql as $$
declare ab uuid[]; a uuid; b uuid; r jsonb; n int;
begin
  begin
    ab := pg_temp.zz_setup(); a := ab[1]; b := ab[2];
    perform pg_temp.zz_as(b);
    perform public.connect_match_block_user(a);
    if not exists (select 1 from public.connect_blocks where blocker_id = b and blocked_id = a) then
      raise exception 'FAIL 1: the existing block list was not used';
    end if;
    perform pg_temp.zz_as(a);
    r := public.connect_match_send_spark(b);
    if r->>'status' <> 'sent' then raise exception 'FAIL 2: a blocked send must look like a normal send: %', r; end if;
    select count(*) into n from public.connect_match_sparks where from_user = a and to_user = b;
    if n <> 0 then raise exception 'FAIL 3: a spark to someone who blocked me was stored'; end if;
    if pg_temp.zz_find(a, b) is not null then raise exception 'FAIL 4: blocker visible to the blocked person'; end if;
    if pg_temp.zz_find(b, a) is not null then raise exception 'FAIL 5: blocked person visible to the blocker'; end if;
    raise exception 'ZZ rollback' using errcode = 'ZZ001';
  exception when others then
    if sqlstate = 'ZZ001' then return 'PASSED: blocks reuse connect_blocks, stay silent and hide both people'; end if;
    raise;
  end;
end $$;

-- T5: disconnect, no auto-rematch, reconnect consent
create or replace function pg_temp.zz_ms_rematch() returns text language plpgsql as $$
declare ab uuid[]; a uuid; b uuid; r jsonb; pid uuid; msg text; st text; locked boolean;
begin
  begin
    ab := pg_temp.zz_setup(); a := ab[1]; b := ab[2];
    perform pg_temp.zz_as(a);
    perform public.connect_match_send_spark(b);
    perform pg_temp.zz_as(b);
    r := public.connect_match_send_spark(a);
    pid := (r->>'pair_id')::uuid;
    if pid is null then raise exception 'FAIL 1: no match to work with: %', r; end if;

    perform pg_temp.zz_as(a);
    perform public.connect_match_disconnect(pid);
    select state into st from public.connect_match_pairs where id = pid;
    if st <> 'ended' then raise exception 'FAIL 2: disconnect left state %', st; end if;

    perform pg_temp.zz_as(b);
    r := public.connect_match_send_spark(a);
    if r->>'status' <> 'closed' then raise exception 'FAIL 3: a closed pair must not auto-rematch: %', r; end if;
    msg := 'NO ERROR';
    begin perform public.connect_match_request_reconnect(pid); exception when others then msg := sqlerrm; end;
    if msg not like '%not available yet%' then raise exception 'FAIL 4: reconnect inside the cooldown -> %', msg; end if;

    update public.connect_match_pairs set ended_at = now() - interval '31 days' where id = pid;
    perform public.connect_match_request_reconnect(pid);
    perform pg_temp.zz_as(a);
    perform public.connect_match_respond_reconnect(pid, true);
    select state into st from public.connect_match_pairs where id = pid;
    if st <> 'matched' then raise exception 'FAIL 5: accepted reconnect left state %', st; end if;

    perform public.connect_match_disconnect(pid);
    update public.connect_match_pairs set ended_at = now() - interval '31 days' where id = pid;
    perform pg_temp.zz_as(b);
    perform public.connect_match_request_reconnect(pid);
    perform pg_temp.zz_as(a);
    perform public.connect_match_respond_reconnect(pid, false);
    select reconnect_locked into locked from public.connect_match_pairs where id = pid;
    if not locked then raise exception 'FAIL 6: a declined reconnect must lock the pair'; end if;
    perform pg_temp.zz_as(b);
    msg := 'NO ERROR';
    begin perform public.connect_match_request_reconnect(pid); exception when others then msg := sqlerrm; end;
    if msg not like '%not available yet%' then raise exception 'FAIL 7: locked pair accepted another request -> %', msg; end if;

    raise exception 'ZZ rollback' using errcode = 'ZZ001';
  exception when others then
    if sqlstate = 'ZZ001' then return 'PASSED: disconnect, no auto-rematch, cooldown, accepted and declined reconnect'; end if;
    raise;
  end;
end $$;

-- T6: settings validation, opt-in gate, leaving
create or replace function pg_temp.zz_ms_settings() returns text language plpgsql as $$
declare ab uuid[]; a uuid; b uuid; msg text; r jsonb; st text;
begin
  begin
    ab := pg_temp.zz_setup(); a := ab[1]; b := ab[2];
    perform pg_temp.zz_as(a);
    msg := 'NO ERROR';
    begin perform public.connect_match_settings_save('Sam', 'hi', array['music','tech','art','anime','gaming','football','reading'], false, null, null, false);
    exception when others then msg := sqlerrm; end;
    if msg not like '%up to 6%' then raise exception 'FAIL 1: too many interests -> %', msg; end if;
    msg := 'NO ERROR';
    begin perform public.connect_match_settings_save('Sam', 'hi', array['not-a-real-tag'], false, null, null, false);
    exception when others then msg := sqlerrm; end;
    if msg not like '%Unknown interest%' then raise exception 'FAIL 2: unknown interest -> %', msg; end if;
    perform public.connect_match_settings_save('Sam', 'Coffee and code', array['music','tech'], false, 200, 400, true);
    r := public.connect_match_my_state();
    if r->'settings'->>'headline' <> 'Coffee and code' or (r->'settings'->>'pref_level_min')::int <> 200 then
      raise exception 'FAIL 3: settings did not round-trip: %', r;
    end if;
    msg := 'NO ERROR';
    begin perform public.connect_match_opt_in(false); exception when others then msg := sqlerrm; end;
    if msg not like '%accept%' then raise exception 'FAIL 4: opt-in without accepting the rules -> %', msg; end if;

    update public.connect_match_settings set restricted_until = now() + interval '1 day' where user_id = a;
    msg := 'NO ERROR';
    begin perform public.connect_match_send_spark(b); exception when others then msg := sqlerrm; end;
    if msg not like '%Join Secret Matching%' then raise exception 'FAIL 5: a restricted user could send -> %', msg; end if;
    update public.connect_match_settings set restricted_until = null where user_id = a;

    perform public.connect_match_send_spark(b);
    perform public.connect_match_opt_out();
    select count(*) into st from public.connect_match_sparks where from_user = a and status = 'active';
    if st::int <> 0 then raise exception 'FAIL 6: leaving must withdraw my sparks'; end if;
    if (select opted_in from public.connect_match_settings where user_id = a) then raise exception 'FAIL 7: still opted in after leaving'; end if;

    raise exception 'ZZ rollback' using errcode = 'ZZ001';
  exception when others then
    if sqlstate = 'ZZ001' then return 'PASSED: validation, opt-in rules, restriction, leaving'; end if;
    raise;
  end;
end $$;

select 'T1 locked down' as test, pg_temp.zz_ms_static() as result
union all select 'T2 matching flow', pg_temp.zz_ms_flow()
union all select 'T3 limits', pg_temp.zz_ms_limits()
union all select 'T4 blocking', pg_temp.zz_ms_block()
union all select 'T5 rematch rules', pg_temp.zz_ms_rematch()
union all select 'T6 settings', pg_temp.zz_ms_settings();
