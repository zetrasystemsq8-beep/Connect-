import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/design_kit.dart';
import '../../core/widgets/section_header.dart';
import '../businesses/businesses_entry.dart';
import '../secret_matching/matching_entry.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void go(String route) => context.push(route);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          const ScreenHero(title: 'Explore', subtitle: 'Everything happening around campus'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FeatureBanner(
                icon: Icons.star_rounded,
                eyebrow: 'This week',
                title: 'Campus Star',
                subtitle: 'Nominate yourself or vote for the student of the week.',
                accent: Accent.indigo,
                onTap: () => go('/explore/campus-star'),
              ),
              const SizedBox(height: 24),
              const SectionHeader(title: 'Campus life', icon: Icons.celebration_rounded),
              const SizedBox(height: 12),
              TileGrid(children: [
                FeatureTile(icon: Icons.event_rounded, title: 'Events', subtitle: 'Verified campus events', accent: Accent.pink, onTap: () => go('/explore/events')),
                FeatureTile(icon: Icons.groups_2_rounded, title: 'Student Clubs', subtitle: 'Join clubs and societies', accent: Accent.purple, onTap: () => go('/explore/clubs')),
                FeatureTile(icon: Icons.search_rounded, title: 'Lost and Found', subtitle: 'Report or find lost items', accent: Accent.orange, onTap: () => go('/explore/lost-found')),
                FeatureTile(icon: Icons.support_agent_rounded, title: 'Student Services', subtitle: 'Campus contacts and help', accent: Accent.teal, onTap: () => go('/explore/services')),
              ]),
              const SizedBox(height: 24),
              const SectionHeader(title: 'Buy, rent and earn', icon: Icons.storefront_rounded),
              const SizedBox(height: 12),
              TileGrid(children: [
                FeatureTile(icon: Icons.storefront_rounded, title: 'Marketplace', subtitle: 'Buy, sell and offer services', accent: Accent.green, onTap: () => go('/explore/marketplace')),
                FeatureTile(icon: Icons.home_work_rounded, title: 'Accommodation', subtitle: 'Rooms and housing listings', accent: Accent.blue, onTap: () => go('/explore/accommodation')),
                FeatureTile(icon: Icons.store_mall_directory_rounded, title: 'Businesses', subtitle: 'Student businesses and services', accent: Accent.amber, onTap: () => openBusinesses(context)),
                FeatureTile(icon: Icons.work_rounded, title: 'Opportunities', subtitle: 'Scholarships and internships', accent: Accent.red, onTap: () => go('/explore/opportunities')),
              ]),
              const SizedBox(height: 24),
              const SectionHeader(title: 'Recognition and voice', icon: Icons.emoji_events_rounded),
              const SizedBox(height: 12),
              TileGrid(children: [
                FeatureTile(icon: Icons.emoji_events_rounded, title: 'Hall of Fame', subtitle: 'Past Campus Star winners', accent: Accent.amber, onTap: () => go('/explore/hall')),
                FeatureTile(icon: Icons.how_to_vote_rounded, title: 'Elections', subtitle: 'Vote, apply and see results', accent: Accent.indigo, onTap: () => go('/explore/elections')),
                FeatureTile(icon: Icons.account_balance_rounded, title: 'Governance', subtitle: 'Your elected representatives', accent: Accent.teal, onTap: () => go('/explore/governance')),
                FeatureTile(icon: Icons.auto_awesome_rounded, title: 'Secret Matching', subtitle: 'Private sparks, mutual matches', accent: Accent.orange, onTap: () => openSecretMatching(context)),
              ]),
            ]),
          ),
        ],
      ),
    );
  }
}
