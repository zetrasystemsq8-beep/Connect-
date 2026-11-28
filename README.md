# CONNECT — Your university life, connected.
Student platform for OAUSTECH. Owned and developed by **Zetra Systems**.
Flutter + Supabase, Android-first. This is **Phase 1: Foundation**.

## What works in Phase 1
Welcome, 3-step registration, login, logout, student profile (view/edit),
home dashboard, five-tab navigation (Home, Academics, Community, Explore,
Profile), messages and notifications entry points in the header.
Academics, Community, Explore, Messages and Notifications are honest
"coming in Phase N" screens. Nothing is faked.

## 1. Supabase setup (once)
1. Create a project at supabase.com.
2. SQL Editor → paste and run `supabase/migrations/20260101000000_phase1_foundation.sql`.
3. Add your official faculties, departments and session using `supabase/seed_template.sql`.
   Until you do, registration lets students type their faculty/department.
4. Authentication → Providers → Email: keep enabled. "Confirm email" is your choice:
   ON = students confirm by email before login; OFF = instant access. The app handles both.
5. Project Settings → API: copy the **Project URL** and the **anon public** key.
   Never use the service_role key in the app.

## 2. GitHub secrets
Repo → Settings → Secrets and variables → Actions → New repository secret:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

## 3. Build the APK
Push to `main` (or Actions → "Build CONNECT APK" → Run workflow).
When it finishes, open the run → Artifacts → `connect-apk`.
Install `app-arm64-v8a-release.apk` on most phones (use armeabi-v7a for older 32-bit phones).
The workflow generates the Android project files automatically, so you do not need Flutter locally.

## Notes
- If an APK shows "Supabase is not configured", the secrets were missing at build time.
- Replace the default Android launcher icon and add a real campus photo later.
- Phases 2 to 6 are listed in the product brief.
