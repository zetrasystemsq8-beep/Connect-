import 'package:flutter/material.dart';
import '../businesses/businesses_entry.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_card.dart';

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
      _Tile(Icons.search_rounded, 'Lost and Found', 'Report or find lost items', '/explore/lost-found'),
      _Tile(Icons.groups_2_rounded, 'Student Clubs', 'Join clubs and societies', '/explore/clubs'),
      _Tile(Icons.star_rounded, 'Campus Star', 'Weekly student spotlight and vote', '/explore/campus-star'),
      _Tile(Icons.emoji_events_rounded, 'Hall of Fame', 'Past Campus Star winners', '/explore/hall'),
      _Tile(Icons.store_mall_directory_rounded, 'Businesses', 'Student businesses and services', 'app:businesses'),
      _Tile(Icons.how_to_vote_rounded, 'Elections', 'Vote, apply and see results', '/explore/elections'),
      _Tile(Icons.account_balance_rounded, 'Governance', 'Your elected representatives', '/explore/governance'),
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
      onTap: () => tile.route == 'app:businesses' ? openBusinesses(context) : context.push(tile.route),
      //       onTap: () => context.push(tile.route),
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
