# Batch 7 Stage A: integration notes

Files: supabase/migrations/20260112000000_batch7_campus_star.sql (main),
supabase/migrations/20260112000100_batch7_schedulers.sql (run second),
supabase/functions/connect-star-cleanup/index.ts, supabase/verification/batch7_stage_a_checks.sql.

Nothing in Flutter changes in Stage A, so the app is unaffected until Stage B.

## One launch composer (no competing selectors)
connect_star_launch() returns {winner, ad, ad_source}. It prefers public.connect_ads_pick_launch_v2()
and falls back to public.connect_ads_pick_launch() if only that exists; if neither exists, or the picker
errors, ad is null and the winner still shows. Batch 7 never writes to, replaces or re-implements any
connect_ads_* function. Impression/click recording stays 100% in Batch 8
(connect_ads_record / connect_ads_record_view); Stage B reads the shapes of the real functions first.

## Roles
Admin: verifications, cycle dates, applications, prize funding/announcement.
Super Admin only: results (tally, fraud overview), verify, winner preparation, publish, edit, prize approval and
payment, privacy requests, audit. Ordinary admins never see votes, ties or the winner before publication.

## Names reserved by Batch 7
connect_star_*, connect_hall_*, connect_student_verifications, connect_privacy_requests (+ functions
connect_verification_submit, connect_my_verification, connect_admin_verifications,
connect_admin_review_verification, connect_privacy_request_submit, connect_admin_privacy_requests,
connect_admin_resolve_privacy_request). Buckets: connect-verification, connect-star-photos, connect-hall.
