# Batch 8 setup (Supabase dashboard, works from a phone browser)

The SQL (Part A, Part B and the corrective patch) is already applied in your Supabase project and all 8 database tests
passed. This page covers the manual, non-SQL parts. Menu names in the Supabase dashboard change over time, so treat
labels as a guide.

## 1. Storage buckets (already created by the SQL)

Check in **Storage**:

| Bucket | Public | Size limit | Allowed types |
|---|---|---|---|
| `connect-biz-public` | OFF | 1 MB | image/jpeg, image/png, image/webp |
| `connect-biz-private` | OFF | 5 MB | image/jpeg, image/png, image/webp, application/pdf |

Both must show **Private**. The app reads `connect-biz-public` through short-lived signed links, which is why it is
not public. Verification documents live only in `connect-biz-private`; no student or business owner can read them back.

Quick SQL check (SQL editor):

```sql
select id, public, file_size_limit, allowed_mime_types from storage.buckets
 where id in ('connect-biz-public','connect-biz-private');
```

Expect `public = false` on both rows.

## 2. Edge Function `connect-biz-admin`

Purpose: (a) gives admins a 2-minute secure link to a verification document (the database checks the admin role and
writes an audit log entry), and (b) deletes verification evidence 30 days after the decision.

**Deploy (dashboard):** Edge Functions → Create/Deploy a new function → name it exactly `connect-biz-admin` → paste the
contents of `supabase/functions/connect-biz-admin/index.ts` → Deploy.

**Settings:** keep **Verify JWT ON** (the default). The function additionally checks the admin role itself.

**Secret:** Edge Functions → Secrets → add `CRON_SECRET` with a long random value (save it; you need it in step 3).
`SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` are provided automatically.

**If you use the Supabase CLI (Codespaces):**

```bash
supabase functions deploy connect-biz-admin
supabase secrets set CRON_SECRET=PUT_A_LONG_RANDOM_VALUE_HERE
```

## 3. Scheduled jobs

Two things must run regularly.

**a) Housekeeping (every 15 minutes)** ends expired featured periods and campaigns and purges old ad bookkeeping.
Correctness does not depend on it (expiry is computed from timestamps at read time), but it keeps tables small.
The SQL tried to schedule it with `pg_cron`. Check:

```sql
select jobname, schedule from cron.job where jobname = 'connect-biz-maintenance';
```

No row? Add it from **Integrations → Cron** (or Database → Cron): schedule `*/15 * * * *`, SQL snippet:

```sql
select public.connect_biz_maintenance();
```

**b) Evidence deletion (daily)** calls the Edge Function so the real files are removed from storage:

* Schedule: `0 2 * * *`
* Type: HTTP request / Edge Function, method `POST`
* URL: `https://YOUR-PROJECT-REF.supabase.co/functions/v1/connect-biz-admin`
* Headers: `Authorization: Bearer YOUR_SERVICE_ROLE_KEY`, `x-cron-secret: YOUR_CRON_SECRET`,
  `Content-Type: application/json`
* Body: `{"action":"cleanup"}`

The response shows `files_removed` and `verifications_marked`. Evidence under a Super Admin **legal hold** is never
deleted. The function handles up to 200 files per run; if more are due, the next run continues.

## 4. Commercial prices (nothing is hard-coded)

Open the app as a **Super Admin**: Admin → Businesses & Ads → Commercial prices. Three rows exist with no amounts:

* `verification_fee` — optional; leave inactive for free verification.
* `featured_period` — set amount **and** duration, then activate, before any business can be featured.
* `ad_campaign_base` — optional minimum; if set and active, campaigns need a confirmed payment (or a logged waiver).

Until a price is set and active, the paid action is blocked or free, as appropriate.

## 5. Payment workflow (no payment gateway)

1. Business pays by bank transfer outside CONNECT.
2. Admin A records the payment (amount, reference, date, purpose, business, optional campaign).
3. Admin B confirms it (a Super Admin may confirm their own entry only through a logged waiver with a 20+ character reason).
4. Admin activates Featured, or approves the campaign using that confirmed payment.

Confirmed payments cannot be edited or deleted; a Super Admin can void one, which also ends what it funded.

## 6. Do NOT do these

* Do not create test businesses with real-looking names in production. Use a clearly named test account and delete the data after.
* Do not make either bucket public.
* Do not paste the service role key into the Flutter app. It is only used server-side (Edge Function, scheduler).
