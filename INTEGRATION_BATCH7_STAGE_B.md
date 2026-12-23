# Batch 7 Stage B: integration notes

New code: lib/features/campus_star/{star_data,verification_screens,star_hub,star_admin}.dart
Corrective SQL (run once): supabase/migrations/20260112000200_batch7_stageb_launch_flag.sql
Wiring script: tools/apply_batch7_integration.py (idempotent; says SKIPPED if an anchor moved)

## What the script touches (shared files)
router (campus-star, hall, verification, admin routes), Home (winner banner + launch host, Batch 8 ad banner),
Explore (Campus Star, Hall of Fame, Businesses tiles), Settings (spotlight switch), Profile (verify tile),
Admin dashboard (Campus Star, verification, privacy, Businesses and ads tiles).
Batch 8 wiring is applied only if lib/features/businesses/businesses_entry.dart and
lib/features/advertising/advertising.dart exist in the repo.

## Launch screen rule (Batch 8 contract)
One launch item per app opening. connect_star_launch() returns the winner if one is due; the Batch 8
picker (v2 preferred) is asked ONLY when there is no winner to show. The app records the impression and click
with connect_ads_record_view(view_id, event) (or connect_ads_record(campaign, event) when there is no view_id).
Kill switch: update public.connect_platform_settings set bool_value = false where key = 'campus_star_launch_ads';

## Testing shortcuts (SQL editor, owner only)
Verify a test account without waiting for review and backdate it past the 3-day rule:
update public.connect_profiles set student_verified_at = now(), adult_verified_at = now(),
  created_at = now() - interval '5 days' where id = (select id from auth.users where email = 'TEST@EMAIL');
