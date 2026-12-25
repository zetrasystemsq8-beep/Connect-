"""Wires Batch 9 (Creator Partnerships) into the shared app files. Safe to run twice.
Run from the repo root:  python3 tools/apply_batch9_integration.py
It only does anything when lib/features/creator/ is present."""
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
        results.append(("SKIPPED", path, note + "  (anchor not found)"))
        return
    s = s.replace(anchor, (new + anchor) if before else (anchor + new), 1)
    open(path, "w", encoding="utf-8").write(s)
    results.append(("patched", path, note))


have_routes = os.path.exists("lib/features/creator/creator_routes.dart")
have_cards = os.path.exists("lib/features/creator/presentation/creator_entry_cards.dart")
if not have_routes or not have_cards:
    print("Batch 9 files not found under lib/features/creator/. Pull or unzip Batch 9 first, then run this again.")
    raise SystemExit(0)

R = "lib/core/router/app_router.dart"
patch(R, "creator/creator_routes.dart", "import '../../features/admin/admin_screens.dart';",
      "import '../../features/creator/creator_routes.dart';\n", note="router import")
patch(R, "...creatorRoutes", "      StatefulShellRoute.indexedStack(",
      "      ...creatorRoutes,\n", note="router: creator routes (outside the bottom navigation)")

P = "lib/features/profile/presentation/profile_screen.dart"
patch(P, "creator_entry_cards.dart", "import 'package:flutter/material.dart';",
      "\nimport '../../creator/presentation/creator_entry_cards.dart';", before=False, note="profile import")
patch(P, "CreatorEntryCard()", "if (ref.watch(isModeratorProvider)) ...[",
      "const SizedBox(height: 10),\n            const CreatorEntryCard(),\n            const SizedBox(height: 10),\n            const CreatorAdminEntryCard(),\n            ",
      note="profile: creator cards")

N = "lib/features/notifications/notifications.dart"
patch(N, "case 'creator':", "      case 'election':\n        return Icons.how_to_vote_outlined;",
      "      case 'creator':\n        return Icons.auto_awesome_rounded;\n", note="notifications: creator icon")
patch(N, "item.kind == 'creator'", "        if (item.link != null && context.mounted) context.push(item.link!);",
      "        final target = item.link ?? (item.kind == 'creator' ? '/creator' : null);\n        if (target != null && context.mounted) context.push(target);\n//",
      note="notifications: tapping a creator alert opens /creator")

S = "lib/features/push/push_service.dart"
patch(S, "m.data['kind'] == 'creator'", "    final link = m.data['link'];\n    if (link is String && link.isNotEmpty) {\n      ref.read(routerProvider).push(link);\n    }",
      "    final link = m.data['link'];\n    final target = (link is String && link.isNotEmpty) ? link : (m.data['kind'] == 'creator' ? '/creator' : null);\n    if (target != null) {\n      ref.read(routerProvider).push(target);\n    }\n    // ",
      note="push: tapping a creator push opens /creator")

for status, path, note in results:
    print(f"{status:14} {path}  {note}")
print("\nSome spots were not found: send me that file." if any(r[0] in ("SKIPPED", "MISSING FILE") for r in results) else "\nBatch 9 is wired in.")
