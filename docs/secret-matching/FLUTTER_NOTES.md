# Secret Matching: Flutter stage

Status: written against your real design kit, **never compiled or run**. Expect a few small compile errors on the first build.

## Files

```
lib/features/secret_matching/matching_core.dart     models, repository (RPC wrappers), shared widgets
lib/features/secret_matching/matching_screens.dart  every screen + the match celebration
lib/features/secret_matching/matching_entry.dart    Explore tile + openSecretMatching(context)
```

No new packages, no router change, no database change (the database stage is already installed).

## The one edit in a shared file

In `lib/features/explore/explore_screen.dart`, add the import and the tile in the same list as your other Explore items:

```dart
import '../secret_matching/matching_entry.dart';

const SecretMatchingExploreTile(),
```

If Explore uses `FeatureTile` + `TileGrid` instead, keep that style and just wire the tap:
`FeatureTile(... accent: Accent.orange, icon: Icons.auto_awesome_rounded, title: 'Secret Matching', onTap: () => openSecretMatching(context))`
(match the parameter names of your other tiles).

## What each screen does

* **Hub**: loads your state; shows the intro if you have not joined, the main tabs if you have.
* **Intro**: how it works, privacy promises, eligibility message (verified student + 18+), Get started.
* **Join** and **Settings**: display name, one-line bio, up to 6 interests, preferences (same faculty, level range, shared interests), pause, leave.
* **Discover**: private daily-shuffled cards, "Send a spark" and "Not now", preview on tap, hidden people can be reset.
* **Sparks** tab: received = a count only (updated daily), sent = your list with withdraw.
* **Matches** tab: your matches, "Say hello" (opens your existing chat at `/chat/:id` through `connect_start_direct`), disconnect, block, History.
* **History**: all matches, ended ones, reconnect request / accept / decline.
* **Celebration**: plays once (no looping), skipped when the phone has reduced motion on, medium haptic, no packages.

## Assumptions to confirm (tell me if any is wrong)

1. `UserAvatar(path: ...)` accepts the value stored in `connect_profiles.avatar_url`. If photos show as initials only, tell me what that column contains.
2. `ScreenHero.leading` takes a widget and `actions` a list of widgets (used exactly like that).
3. `connect_start_direct` returns the conversation id and the chat opens at `/chat/:id`. If the other person has messages turned off, the app shows the server's message.
4. Secret Matching uses `Accent.orange`. Change `kSmAccent` in `matching_core.dart` to switch family.

## Not included yet

* **Report.** Block is done. Reporting needs the signature of your existing report sheet (`lib/features/community/presentation/report_sheet.dart`); it will be wired in a small follow-up patch.
* Unit and widget tests.

## Test checklist (two accounts, A and B, both verified or with the test switch on)

- [ ] Explore shows the Secret Matching tile and opens the intro
- [ ] A cannot join without a profile photo or without verification (clear message)
- [ ] A and B join; each appears in the other's Discover; neither sees their own card
- [ ] A sparks B: A sees "Spark sent"; B sees only a count the next day, never a name
- [ ] A's Sparks tab lists B; withdrawing removes it; re-sparking right away is refused (cooldown message)
- [ ] B sparks A: B sees the celebration at once; A sees it the next time Matches loads
- [ ] "Say hello" opens the existing chat; messages work
- [ ] A disconnects: both see "Ended" in History; sparking again says the connection ended
- [ ] After 30 days (or by changing the date in the database for a test) a reconnect request can be sent, accepted or declined
- [ ] Blocking removes the person everywhere; the blocked person sees nothing unusual
- [ ] Daily limit message appears after the 10th spark
- [ ] Celebration is smooth on a low-end phone; with "remove animations" on it shows the final state immediately
- [ ] Pull to refresh works on every list; offline shows the retry state
