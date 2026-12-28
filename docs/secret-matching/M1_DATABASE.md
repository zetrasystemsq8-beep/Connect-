# Secret Matching, M1 (database)

Status: written, **not yet run**. Run the migration, then the tests, then tell the author the results.

## What was inspected, what was assumed

Seen in your migrations: `connect_profiles` (full_name, avatar_url, faculty/department, current_level, account_status,
student_verified_at, adult_verified_at), `connect_blocks`, `connect_conversations` (+ members, messages),
`connect_notifications`, `connect_wants_notification`, `connect_block_user`.

Assumptions (all safe to be wrong, none cause a crash):
* Faculty and department names are read with `to_jsonb(row)->>'name'` (or `'title'`) and fall back to the free-text columns.
* `student_verified_at` / `adult_verified_at` are read through `to_jsonb(profile)`, so a missing column means "not verified", never an error.
* Interests and bio do not exist on profiles, so Secret Matching has its own display name, headline and interest tags.
* Notifications are inserted with `kind = 'match'` and `link = '/explore'` (safe default; change the link when a route exists).
* The chat hook (opening the conversation) is stage M3 and is not in this migration.

## Defaults (changeable, no code change)

Stored in `connect_match_config`: verified student + verified adult required, 10 sparks/day, 30 outstanding, 7-day re-spark
cooldown, 30-day reconnect cooldown, sparks expire after 30 days, 60 discovery pages/day. A Super Admin changes them with
`connect_match_admin_set_config`.

**To test with unverified accounts** (your own test users), temporarily run in the SQL editor:

```sql
update public.connect_match_config set require_adult_verified = false, require_student_verified = false where id = true;
```

Put it back to `true` before real students use the feature.

## Privacy rules built in

* Sparks are only readable by the sender, through `connect_match_my_sparks`. Admins cannot read them.
* Received interests: count only, no identities, no times, refreshed once a day at Lagos midnight.
* Discovery order is a daily per-viewer shuffle; it never depends on who sparked you.
* Sending to a blocked, hidden, paused or unavailable person looks exactly like a normal send and stores nothing.
* Blocking reuses `connect_blocks`; it also expires sparks and ends any match, and locks reconnecting.
* A match is created in one locked transaction, so two people tapping at the same moment give exactly one match.
* Ended pairs never auto-match again. Reconnecting needs a request after the cooldown and the other person's acceptance.
* Reports reuse your existing `user` report type from the profile and match screens (stage M2/M3), nothing new in the database.

## RPC reference (for the Flutter stages)

| Function | Returns | Purpose |
|---|---|---|
| `connect_match_my_state()` | jsonb | eligibility + reason, opted_in, paused, limits left, new matches, settings |
| `connect_match_tags_list()` | jsonb | interest tags |
| `connect_match_settings_save(name, headline, interests[], same_faculty, level_min, level_max, shared_interests)` | void | profile and preferences |
| `connect_match_opt_in(accept_terms)` / `opt_out()` / `set_paused(bool)` | void | participation |
| `connect_match_discover(limit, offset)` | jsonb[] cards | discover people |
| `connect_match_pass(user)` / `reset_passes()` | void | hide someone for me |
| `connect_match_profile_preview(user)` | jsonb card | preview (+ sparked, pair state) |
| `connect_match_send_spark(target)` | `{status: sent / matched / already_matched / closed / cooldown / limit_daily / limit_outstanding, pair_id, other}` | the secret interest button |
| `connect_match_withdraw_spark(target)` | boolean | withdraw |
| `connect_match_my_sparks()` | jsonb[] | sent interests |
| `connect_match_received_summary()` | `{count, as_of, joined}` | received interests |
| `connect_match_my_matches()` | jsonb[] | matches (`celebrate` = show the celebration) |
| `connect_match_ack_celebration(pair)` | void | mark celebration seen |
| `connect_match_history()` | jsonb[] | all matches incl. ended, with reconnect flags |
| `connect_match_disconnect(pair)` | void | end a match |
| `connect_match_request_reconnect(pair)` / `respond_reconnect(pair, accept)` | void | reconnect consent |
| `connect_match_block_user(user)` | void | block (uses the existing block list) |
| `connect_match_admin_restrict(user, days, reason)` / `admin_unrestrict(user, note)` | void | moderation, audited in `connect_admin_log` |
| `connect_match_admin_set_config(...)` | void | Super Admin only |
| `connect_match_admin_stats()` | jsonb | aggregate counts only |

## How to run

1. Push the ZIP with your usual Termux commands.
2. Open `supabase/migrations/20260114000000_secret_matching_m1.sql` on GitHub, choose **Raw**, copy all, paste into the Supabase SQL editor, **Run**.
3. Open `docs/secret-matching/M1_TESTS.sql` the same way, paste and run. You should see 6 rows, all starting with `PASSED`.
4. If anything errors, copy the exact message back.

## Not tested yet

Everything. The SQL has not run on a database. A real two-tab race test (two people tapping at the same instant) is worth doing once:
open two SQL tabs, set the claims for each user, and call `connect_match_send_spark` on each other at the same time.
