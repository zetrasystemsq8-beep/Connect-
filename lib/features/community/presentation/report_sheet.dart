import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/errors.dart';
import '../data/community_models.dart';
import '../data/community_repository.dart';

/// Asks for a reason, then files a report for moderators to review.
Future<void> showReportSheet(
  BuildContext context,
  WidgetRef ref, {
  required String type,
  required String targetId,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final reason = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Why are you reporting this?',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
          ),
          for (final e in reportReasons.entries)
            ListTile(
              title: Text(e.value),
              onTap: () => Navigator.of(ctx).pop(e.key),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (reason == null) return;
  try {
    await ref
        .read(communityRepositoryProvider)
        .report(type: type, targetId: targetId, reason: reason);
    messenger.showSnackBar(
      const SnackBar(content: Text('Thanks. A moderator will review this.')),
    );
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
  }
}
