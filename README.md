# CONNECT — Your university life, connected.
Student platform for OAUSTECH. Owned and developed by **Zetra Systems**.
Flutter + Supabase, Android-first.

## Status
- Phase 1 Foundation: done (welcome, registration, login, profile, home, 5-tab navigation)
- Phase 2 Academics: courses, CGPA, timetable, assignments, past questions, study materials
- Phase 3 Community: course/department/level/general communities, posts, comments, likes,
  anonymous posts, pinning, reporting, moderation queue
- Phase 4 Messaging: direct and group chats (realtime), photo/file sharing, unread badges, block/report, in-app notifications
- Phase 5 Campus ecosystem: marketplace (with accommodation), events, opportunities, student services
- Phase 6 Elections and governance: electoral committees, per-election voter register, candidate applications, secret ballot, committee-approved results, 48-hour disputes, audit chain, representatives

## Supabase setup
Run these in the SQL Editor, in order (all objects start with `connect_`):
1. `supabase/migrations/20260101000000_phase1_foundation.sql`
2. `supabase/migrations/20260102000000_phase2_academics.sql`
3. `supabase/migrations/20260103000000_phase3_community.sql`
4. `supabase/migrations/20260104000000_phase4_5_messaging_campus.sql`
5. `supabase/migrations/20260105000000_phase6_elections.sql`
6. `supabase/migrations/20260106000000_phase7a_settings_announcements_admin.sql`

Then add faculties, departments and the current session (`supabase/seed_template.sql`).

Make yourself a moderator/admin (needed to approve uploads and handle reports):
```sql
insert into public.connect_user_roles (user_id, role)
select id, 'super_admin' from auth.users where email = '<YOUR EMAIL>';
```
Use 'moderator' for people who should only review content.

## GitHub secrets
`SUPABASE_URL` and `SUPABASE_ANON_KEY` (Settings, Secrets and variables, Actions).

## Build
Push to `main`, or Actions, "Build CONNECT APK", Run workflow. Download `connect-apk`.
Install `app-arm64-v8a-release.apk` on most phones.

## Forgot password (one-time Supabase setting)
Supabase dashboard, Authentication, Email Templates, "Reset Password": make the message show the code, for example
`Your CONNECT password reset code is: {{ .Token }}`. The app asks students to type that code.

## Phone push notifications (optional)
1. Firebase console: create a free project, add an Android app with package name `com.zetrasystems.connect`,
   download `google-services.json`.
2. GitHub secret `GOOGLE_SERVICES_JSON` = the whole file:
   `gh secret set GOOGLE_SERVICES_JSON -R zetrasystemsq8-beep/Connect- < ~/storage/downloads/google-services.json`
3. Firebase project settings, Service accounts, Generate new private key. Put that JSON in a Supabase
   Edge Function secret named `CONNECT_FCM_SERVICE_ACCOUNT`, add secret `CONNECT_WEBHOOK_SECRET` (any long random text).
4. Deploy `supabase/functions/connect-send-push/index.ts` as a function named `connect-send-push` (turn off "Verify JWT").
5. Supabase, Database, Webhooks: new webhook on table `connect_notifications`, event Insert, call the
   `connect-send-push` function, add header `x-webhook-secret` with the same value.
6. Reminders: run the schedule step from the SQL instructions (pg_cron, every 5 minutes).

## Release signing (one time)
Create one permanent key and store it as GitHub secrets (`CONNECT_KEYSTORE_BASE64`,
`CONNECT_KEYSTORE_PASSWORD`, `CONNECT_KEY_ALIAS`). Never lose the key file: without it, installed
apps cannot be updated. The build then signs every APK with it and prints the certificate.

## App updates
`connect_app_config` (Super Admin only) controls latest version, minimum version, grace period,
forced update and maintenance mode. Build and version numbers come from GitHub Actions.

## Known limits
- Grade scale is the Nigerian 5-point scale (see `Grading` in academics_models.dart).
- No reminders or phone push notifications yet (in-app notifications only; push needs Firebase setup).
- Course representatives can post announcements anywhere and pin only in course communities;
  per-course representative assignment comes later.
