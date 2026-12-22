-- Run these in the Supabase SQL Editor AFTER the Batch 7 migration. Nothing here changes data.

-- 1. All Batch 7 tables exist and are locked (rls must be true for every row)
select c.relname as table_name, c.relrowsecurity as rls_enabled
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r'
  and (c.relname like 'connect\_star\_%' or c.relname in ('connect_student_verifications','connect_privacy_requests'))
order by 1;

-- 2. Nobody but the server can touch the tables directly (expect ZERO rows)
select table_name, grantee, privilege_type
from information_schema.role_table_grants
where table_schema = 'public' and grantee in ('anon','authenticated')
  and (table_name like 'connect\_star\_%' or table_name in ('connect_student_verifications','connect_privacy_requests'));

-- 3. Immutability and limit triggers are present (expect 9 rows)
select event_object_table, trigger_name from information_schema.triggers
where trigger_schema = 'public' and trigger_name like 'connect\_star\_%' order by 1, 2;

-- 4. Functions the app may call (expect roughly 42 rows, all executable by authenticated)
select p.proname, has_function_privilege('authenticated', p.oid, 'execute') as app_can_call,
       has_function_privilege('anon', p.oid, 'execute') as anon_can_call
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and (p.proname like 'connect\_star\_%' or p.proname like 'connect\_hall\_%'
  or p.proname in ('connect_verification_submit','connect_my_verification','connect_admin_verifications',
    'connect_admin_review_verification','connect_privacy_request_submit','connect_admin_privacy_requests',
    'connect_admin_resolve_privacy_request'))
order by 1;
-- Internal helpers must NOT be callable by the app (expect app_can_call = false):
select proname, has_function_privilege('authenticated', oid, 'execute') as app_can_call
from pg_proc where pronamespace = 'public'::regnamespace
  and proname in ('connect_star_log','connect_star_retain','connect_star_tick','connect_star_eligibility',
                  'connect_star_is_eligible','connect_star_notify_supers');

-- 5. Storage buckets and sizes
select id, public, file_size_limit from storage.buckets
where id in ('connect-verification','connect-star-photos','connect-hall');

-- 6. Kill switch and Batch 8 picker detection (the launch hook uses whichever exists)
select key, bool_value from public.connect_platform_settings where key = 'campus_star_enabled';
select to_regprocedure('public.connect_ads_pick_launch_v2()') as v2,
       to_regprocedure('public.connect_ads_pick_launch()') as v1;

-- 7. After the scheduler file is run: the tick job should be listed
select jobname, schedule, active from cron.job where jobname = 'connect-star-tick';

-- 8. Afterwards, with the audit chain: ask the app (Super Admin) to verify it, or run:
select count(*) as audit_rows from public.connect_star_audit;
