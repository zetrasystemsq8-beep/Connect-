import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/creator_providers.dart';
import 'creator_ui.dart';

/// Drop-in card for the profile or home screen: opens Creator Studio.
class CreatorEntryCard extends StatelessWidget {
  const CreatorEntryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      gradient: CP.heroGradient,
      onTap: () => context.push('/creator'),
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: white(0.18), borderRadius: BorderRadius.circular(15)),
          child: const Icon(Icons.auto_awesome_rounded, color: Colors.white),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Creator Studio', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16.5)),
            SizedBox(height: 2),
            Text('Design, write and earn monthly for CONNECT',
                style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 12.5)),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded, color: Colors.white),
      ]),
    );
  }
}

/// Shown only to administrators.
class CreatorAdminEntryCard extends ConsumerWidget {
  const CreatorAdminEntryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(creatorIsAdminProvider).valueOrNull == true;
    if (!isAdmin) return const SizedBox.shrink();
    return SoftCard(
      onTap: () => context.push('/creator-admin'),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(color: tint(CP.violet, 0.12), borderRadius: BorderRadius.circular(14)),
          child: const Icon(Icons.admin_panel_settings_rounded, color: CP.violet),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Creator management', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
            SizedBox(height: 2),
            Text('Contracts, reviews, payroll and analytics', style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B))),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded),
      ]),
    );
  }
}
