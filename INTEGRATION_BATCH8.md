# INTEGRATION_BATCH8.md

Batch 8 (Businesses, Advertising & Commercial Infrastructure) adds NEW files only. No shared file was rewritten.
The snippets below are the only edits needed in shared files. I could not see your router, Explore, Home or admin
files, so each snippet shows the **shape** to add; match the path style of the existing `lost-and-found` / `clubs` routes.

## 0. What was added

```
lib/features/businesses/businesses_core.dart        theme adapter (BizTheme), models, repository, shared widgets
lib/features/businesses/businesses_directory.dart   directory, business profile, report sheet
lib/features/businesses/businesses_owner.dart       owner dashboard, forms, products, verification, featured, campaigns
lib/features/businesses/businesses_admin.dart       admin hub + 8 admin screens
lib/features/advertising/advertising.dart           HomeAdBanner, LaunchAdView, AdsRepo, campaign analytics widget
supabase/functions/connect-biz-admin/index.ts       Edge Function (evidence signed links + scheduled cleanup)
docs/batch8/*.md                                    setup, test checklist, Termux commands
```

**No new dependencies.** Everything uses packages you already have: `supabase_flutter`, `flutter_riverpod`,
`image_picker`, `file_picker`, `url_launcher`. (`go_router` is only needed for the entry routes below.)

## 1. Theme (optional, 2 minutes)

All Batch 8 colours/styles live in one class: `BizTheme` at the top of `businesses_core.dart`. It is pre-set to
primary `#008751`, dark `#00623B`, background `#F7F9F8`, surface `#E8F5EE`. If CONNECT already has theme tokens,
edit ONLY the values in that class and every Batch 8 screen follows.

## 2. `lib/core/router/app_router.dart`

Add imports:

```dart
import '../../features/businesses/businesses_directory.dart';
import '../../features/businesses/businesses_owner.dart';
import '../../features/businesses/businesses_admin.dart';
```

**Explore branch** (next to opportunities / elections / lost-and-found / clubs):

```dart
GoRoute(
  path: 'businesses',                       // becomes /explore/businesses (match your existing style)
  builder: (context, state) => const BusinessesScreen(),
),
GoRoute(
  path: 'my-businesses',
  builder: (context, state) => const MyBusinessesScreen(),
),
```

**Profile branch, next to the existing admin sub-routes:**

```dart
GoRoute(
  path: 'businesses',                       // becomes /profile/admin/businesses (match your admin path)
  builder: (context, state) => const BizAdminHub(),
),
```

All other Batch 8 navigation (profile, forms, tabs, admin sub-screens) uses `Navigator.push` internally, so no
other routes are required. If your routes are not nested like the above, use full paths instead.

## 3. `lib/features/explore/explore_screen.dart`

Add one tile in the same style as your other Explore tiles:

```dart
// icon: Icons.storefront_outlined   title: 'CONNECT Businesses'   subtitle: 'Shops & services on campus'
onTap: () => context.push('/explore/businesses'),   // use your real path
```

## 4. Admin dashboard (`lib/features/admin/admin_screens.dart`)

Add ONE entry to the existing admin menu list (reuse your tile widget):

```dart
// icon: Icons.storefront_outlined   title: 'Businesses & Ads'
onTap: () => context.push('/profile/admin/businesses'),   // use your real path
```

Show it to the same roles that can already open the admin dashboard. Permissions are enforced by the database:
moderators can handle reports; admins can approve, verify, record payments and manage campaigns; only Super Admins
can change prices, waive the two-person payment rule, void payments or place legal holds.

## 5. Home screen: advertising banner (`lib/features/home/home_screen.dart`)

```dart
import '../advertising/advertising.dart';

// anywhere in the Home column/list, e.g. below the greeting or the first section:
const HomeAdBanner(),
```

The banner renders nothing when there is no eligible campaign, never blocks the screen, records the impression
after about 1.2 seconds on screen and records the click on tap. All frequency limits are enforced by the server.

## 6. Launch screen: contract with Batch 7 (Batch 7 owns the launch system)

Batch 8 ships `connect_ads_pick_launch()` and `connect_ads_record(p_campaign, p_event)` exactly per the contract.
Nothing in Batch 8 references a Batch 7 object, and Batch 7 may be deployed before or after Batch 8.

**Rules for Batch 7:**

1. Run Batch 7's own higher-priority items first. Only if it has nothing to show, ask for an ad:

```sql
-- inside Batch 7's launch selector, safe whether or not Batch 8 is deployed
if to_regprocedure('public.connect_ads_pick_launch()') is not null then
  execute 'select kind, item_id, title, body, image_path, cta_label, cta_link
           from public.connect_ads_pick_launch()'
  into v_kind, v_item_id, v_title, v_body, v_image, v_cta_label, v_cta_link;
end if;
```

2. Batch 7 returns at most one launch item per app opening (Batch 8 itself returns zero or one row).
3. Batch 7 shows the ad, then reports it with `connect_ads_record(item_id, 'impression')`, and on tap
   `connect_ads_record(item_id, 'click')`. Duplicate or late calls are safely ignored by the server.
4. Flutter side: when `kind == 'ad'`, build the pick from the contract row and show the ready-made view:

```dart
import '../advertising/advertising.dart';

final ad = AdPick.fromRow(row);   // row = Map from connect_ads_pick_launch() (no view_id)
LaunchAdView(ad: ad, onDone: () { /* continue to the app */ });
```

`LaunchAdView` records the impression and click by itself, using `connect_ads_record` when there is no `view_id`.

**Optional, exact attribution:** `connect_ads_pick_launch_v2()` returns the same columns plus `view_id`.
If Batch 7 passes that `view_id` through, `AdPick.fromRow` will use `connect_ads_record_view` automatically,
which attributes every impression and click to the exact view. This is what the Home banner already uses.

## 7. Reporting and moderation

Existing `connect_reports`, `report_sheet.dart`, `connect_open_reports()` and `connect_resolve_report()` are NOT changed.
Batch 8 reports (business, listing, advert) use their own table and queue:

* Students report from the business profile ("Report suspicious business") and from each listing's menu.
* Moderators and admins handle them in **Businesses & Ads → Reports & moderation**.

## 8. Settings / Profile / MainShell

No changes needed. Owners reach their dashboard from the directory (store icon) or the optional
`/explore/my-businesses` route. If you want a shortcut in Profile, add a tile that pushes `MyBusinessesScreen()`.

## 9. Android

No manifest change is required (the app never calls `canLaunchUrl`; it uses `launchUrl`). Camera access for
verification photos is requested by `image_picker` at use time.
