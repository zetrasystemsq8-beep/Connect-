"""Wires Campus Star into the shared app files. Safe to run twice.
Run from the repo root:  python3 tools/apply_batch7_integration.py
If a spot cannot be found it says SKIPPED and tells you what to add by hand."""
import os

results = []


def patch(path, marker, anchor, new, before=True, note=""):
    if not os.path.exists(path):
        results.append(("MISSING FILE", path, note))
        return
    s = open(path, encoding="utf-8").read()
    if marker in s:
        results.append(("already done", path, note))
        return
    if anchor not in s:
        results.append(("SKIPPED", path, note or anchor.strip()[:60]))
        return
    s = s.replace(anchor, (new + anchor) if before else (anchor + new), 1)
    open(path, "w", encoding="utf-8").write(s)
    results.append(("patched", path, note))


R = "lib/core/router/app_router.dart"
patch(R, "campus_star/star_hub.dart", "import '../../features/admin/admin_platform.dart';",
      "import '../../features/campus_star/star_admin.dart';\nimport '../../features/campus_star/star_hub.dart';\nimport '../../features/campus_star/verification_screens.dart';\n",
      note="router imports")
patch(R, "path: 'campus-star',\n                  builder: (_, __) => const StarHubScreen()",
      "                GoRoute(\n                  path: 'governance',",
      """                GoRoute(
                  path: 'campus-star',
                  builder: (_, __) => const StarHubScreen(),
                  routes: [
                    GoRoute(path: 'apply', builder: (_, __) => const StarApplyScreen()),
                  ],
                ),
                GoRoute(
                  path: 'hall',
                  builder: (_, __) => const HallListScreen(),
                  routes: [
                    GoRoute(path: ':id', builder: (_, s) => HallDetailScreen(id: s.pathParameters['id']!)),
                  ],
                ),
""", note="explore routes: campus-star and hall")
patch(R, "path: 'verification',", "                GoRoute(\n                  path: 'moderation',",
      """                GoRoute(
                  path: 'verification',
                  builder: (_, __) => const VerificationScreen(),
                ),
""", note="profile route: verification")
patch(R, "StarAdminScreen()",
      "                    GoRoute(path: 'settings', builder: (_, __) => const PlatformSettingsScreen()),\n",
      """                    GoRoute(
                      path: 'campus-star',
                      builder: (_, __) => const StarAdminScreen(),
                      routes: [
                        GoRoute(path: 'form', builder: (_, s) => StarCycleFormScreen(existing: s.extra as Map<String, dynamic>?)),
                        GoRoute(path: 'cycle/:id', builder: (_, s) => StarCycleAdminScreen(cycleId: s.pathParameters['id']!)),
                        GoRoute(path: 'winner/:id', builder: (_, s) => WinnerPrepScreen(cycleId: s.pathParameters['id']!)),
                        GoRoute(path: 'audit', builder: (_, s) => StarAuditScreen(cycleId: s.uri.queryParameters['cycle'])),
                      ],
                    ),
                    GoRoute(path: 'verifications', builder: (_, __) => const VerificationQueueScreen()),
                    GoRoute(path: 'privacy', builder: (_, __) => const PrivacyQueueScreen()),
""", before=False, note="admin routes")

H = "lib/features/home/home_screen.dart"
patch(H, "campus_star/star_hub.dart", "import '../updates/update_gate.dart';",
      "import '../campus_star/star_hub.dart';\n", note="home import")
patch(H, "StarWinnerBanner()", "                    const UpdateCard(),",
      "                    const StarWinnerBanner(),\n                    const StarLaunchHost(),\n", note="home banner + launch host")

E = "lib/features/explore/explore_screen.dart"
patch(E, "'/explore/campus-star'", "      _Tile(Icons.how_to_vote_rounded, 'Elections',",
      "      _Tile(Icons.star_rounded, 'Campus Star', 'Weekly student spotlight and vote', '/explore/campus-star'),\n"
      "      _Tile(Icons.emoji_events_rounded, 'Hall of Fame', 'Past Campus Star winners', '/explore/hall'),\n",
      note="explore tiles")

S = "lib/features/settings/settings.dart"
patch(S, "campus_star/star_hub.dart", "import '../push/push_diagnostics.dart';",
      "import '../campus_star/star_hub.dart';\n", note="settings import")
patch(S, "SpotlightSetting()", "            const PushDiagnostics(),", "            const SpotlightSetting(),\n", note="settings switch")

P = "lib/features/profile/presentation/profile_screen.dart"
patch(P, "/profile/verification", "        if (ref.watch(isModeratorProvider)) ...[",
      """        const SizedBox(height: 10),
        NavTile(
          icon: Icons.verified_user_outlined,
          title: 'Verify my student status',
          subtitle: 'Needed for Campus Star',
          onTap: () => context.push('/profile/verification'),
        ),
""", note="profile tile")

A = "lib/features/admin/admin_screens.dart"
patch(A, "/profile/admin/campus-star", "            NavTile(\n              icon: Icons.insights_rounded,",
      """            NavTile(
              icon: Icons.star_rounded,
              title: 'Campus Star',
              subtitle: 'Weekly contest, prize, winner',
              onTap: () => context.push('/profile/admin/campus-star'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.verified_user_outlined,
              title: 'Student verification',
              subtitle: 'Review ID photos and ages',
              onTap: () => context.push('/profile/admin/verifications'),
            ),
            const SizedBox(height: 10),
            if (ref.watch(isSuperAdminProvider)) ...[
              NavTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy requests',
                subtitle: 'Consent withdrawals and deletions',
                onTap: () => context.push('/profile/admin/privacy'),
              ),
              const SizedBox(height: 10),
            ],
""", note="admin dashboard tiles")


# ---------------- Batch 8 (Businesses + Advertising): only when its files are in the repo ----------------
B8 = os.path.exists("lib/features/businesses/businesses_entry.dart") and os.path.exists("lib/features/advertising/advertising.dart")
if B8:
    patch(E, "businesses/businesses_entry.dart", "import 'package:flutter/material.dart';",
          "\nimport '../businesses/businesses_entry.dart';", before=False, note="explore: Batch 8 import")
    patch(E, "'app:businesses'", "      _Tile(Icons.how_to_vote_rounded, 'Elections',",
          "      _Tile(Icons.store_mall_directory_rounded, 'Businesses', 'Student businesses and services', 'app:businesses'),\n",
          note="explore: Batch 8 tile")
    patch(E, "onTap: () => tile.route == 'app:businesses'", "      onTap: () => context.push(tile.route),",
          "      onTap: () => tile.route == 'app:businesses' ? openBusinesses(context) : context.push(tile.route),\n      // ",
          note="explore: open Batch 8 directory")
    patch(H, "advertising/advertising.dart", "import '../campus_star/star_hub.dart';",
          "import '../advertising/advertising.dart';\n", note="home: Batch 8 import")
    patch(H, "HomeAdBanner()", "                    const UpdateCard(),",
          "\n                    const HomeAdBanner(),", before=False, note="home: Batch 8 ad banner")
    patch(A, "businesses/businesses_entry.dart", "import 'package:flutter/material.dart';",
          "\nimport '../businesses/businesses_entry.dart';", before=False, note="admin: Batch 8 import")
    patch(A, "openBizAdmin(context)", "            NavTile(\n              icon: Icons.insights_rounded,",
          """            NavTile(
              icon: Icons.storefront_rounded,
              title: 'Businesses and ads',
              subtitle: 'Approvals, verification, payments, campaigns',
              onTap: () => openBizAdmin(context),
            ),
            const SizedBox(height: 10),
""", note="admin: Batch 8 tile")
else:
    results.append(("not applied", "Batch 8 wiring", "lib/features/businesses or advertising files not found. Pull Batch 8 first, then run this again"))

for status, path, note in results:
    print(f"{status:14} {path}  {note}")
if any(r[0] in ("SKIPPED", "MISSING FILE") for r in results):
    print("\nSome spots were not found. Send me that file and I will give you the exact lines.")
else:
    print("\nAll shared files are wired up.")
