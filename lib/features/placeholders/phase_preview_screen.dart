import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/phase_badge.dart';

class PhaseItem {
  const PhaseItem(this.icon, this.title, this.subtitle);

  final IconData icon;
  final String title;
  final String subtitle;
}

/// Honest "not built yet" screen: says what is coming and when.
class PhasePreviewScreen extends StatelessWidget {
  const PhasePreviewScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.headline,
    required this.description,
    required this.phase,
    required this.items,
  });

  final String title;
  final IconData icon;
  final String headline;
  final String description;
  final String phase;
  final List<PhaseItem> items;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          AppCard(
            color: AppColors.surfaceGreen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: AppColors.primary),
                    ),
                    const Spacer(),
                    PhaseBadge(phase),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  headline,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: const TextStyle(
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Planned',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          for (final item in items) ...[
            SoonTile(
              icon: item.icon,
              title: item.title,
              subtitle: item.subtitle,
              phase: phase,
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}
