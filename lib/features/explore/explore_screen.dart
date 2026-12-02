import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/phase_badge.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tiles = [
      _Tile(Icons.storefront_rounded, 'Marketplace', 'Buy, sell and offer services', '/explore/marketplace'),
      _Tile(Icons.home_work_rounded, 'Accommodation', 'Rooms and housing listings', '/explore/accommodation'),
      _Tile(Icons.event_rounded, 'Events', 'Verified campus events', '/explore/events'),
      _Tile(Icons.work_rounded, 'Opportunities', 'Scholarships and internships', '/explore/opportunities'),
      _Tile(Icons.support_agent_rounded, 'Student Services', 'Campus contacts and help', '/explore/services'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Explore')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
            children: [for (final t in tiles) _TileCard(tile: t)],
          ),
          const SizedBox(height: 22),
          const Text('Student governance',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          const SoonTile(
            icon: Icons.account_balance_rounded,
            title: 'Governance',
            subtitle: 'Representatives and accountability',
            phase: 'Phase 6',
          ),
          const SizedBox(height: 10),
          const SoonTile(
            icon: Icons.how_to_vote_rounded,
            title: 'Elections',
            subtitle: 'Official, verified student elections',
            phase: 'Phase 6',
          ),
        ],
      ),
    );
  }
}

class _Tile {
  const _Tile(this.icon, this.title, this.subtitle, this.route);

  final IconData icon;
  final String title;
  final String subtitle;
  final String route;
}

class _TileCard extends StatelessWidget {
  const _TileCard({required this.tile});

  final _Tile tile;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => context.push(tile.route),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: AppColors.surfaceGreen,
              shape: BoxShape.circle,
            ),
            child: Icon(tile.icon, color: AppColors.primary),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tile.title,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(tile.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            ],
          ),
        ],
      ),
    );
  }
}
