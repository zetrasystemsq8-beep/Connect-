// lib/features/secret_matching/matching_entry.dart
// Entry points for Secret Matching. No router change is needed: screens open with Navigator.push.

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_card.dart';
import 'matching_core.dart';
import 'matching_screens.dart';

/// Use from your own Explore tile if you prefer:  onTap: () => openSecretMatching(context)
Future<void> openSecretMatching(BuildContext context) => smPush<void>(context, const SecretMatchingHub());

/// A ready-made Explore card in the Secret Matching accent colour.
class SecretMatchingExploreTile extends StatelessWidget {
  const SecretMatchingExploreTile({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: AppCard(
          onTap: () => openSecretMatching(context),
          child: Row(children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(gradient: kSmAccent.gradient, borderRadius: BorderRadius.circular(AppRadius.field)),
              child: const Icon(Icons.auto_awesome_rounded, color: AppColors.white, size: 26),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Secret Matching', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                SizedBox(height: 2),
                Text('Private sparks. A match only if it is mutual.',
                    style: TextStyle(fontSize: 12.5, height: 1.35, color: AppColors.textSecondary)),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary),
          ]),
        ),
      );
}
