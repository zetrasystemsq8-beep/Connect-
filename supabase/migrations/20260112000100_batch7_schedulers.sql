-- Run AFTER the main Batch 7 migration. pg_cron is already enabled for CONNECT reminders.
do $$ begin perform cron.unschedule('connect-star-tick'); exception when others then null; end $$;
select cron.schedule('connect-star-tick', '*/5 * * * *', 'select public.connect_star_tick()');
