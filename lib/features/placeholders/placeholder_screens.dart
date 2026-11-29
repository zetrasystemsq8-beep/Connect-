import 'package:flutter/material.dart';

import 'phase_preview_screen.dart';

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PhasePreviewScreen(
      title: 'Explore',
      icon: Icons.explore_rounded,
      headline: 'Everything happening on campus',
      description:
          'Campus life, marketplace, events, opportunities and student '
          'governance will be discoverable from here.',
      phase: 'Phase 5 and 6',
      items: [
        PhaseItem(Icons.location_city_outlined, 'Campus Life',
            'Services, clubs, lost and found, contacts'),
        PhaseItem(Icons.storefront_outlined, 'Marketplace',
            'Buy, sell and offer services on campus'),
        PhaseItem(Icons.event_outlined, 'Events',
            'Verified campus and department events'),
        PhaseItem(Icons.home_work_outlined, 'Accommodation',
            'Listings and housing information'),
        PhaseItem(Icons.work_outline_rounded, 'Opportunities',
            'Scholarships, internships and competitions'),
        PhaseItem(Icons.account_balance_outlined, 'Governance',
            'Representatives and accountability'),
        PhaseItem(Icons.how_to_vote_outlined, 'Elections',
            'Official, verified student elections'),
        PhaseItem(Icons.support_agent_outlined, 'Student Services',
            'Useful services in one place'),
      ],
    );
  }
}

class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PhasePreviewScreen(
      title: 'Messages',
      icon: Icons.chat_bubble_outline_rounded,
      headline: 'Private messaging is coming',
      description:
          'One-to-one and group conversations with image and file sharing.',
      phase: 'Phase 4',
      items: [
        PhaseItem(Icons.person_outline_rounded, 'Direct messages',
            'Private one-to-one chats'),
        PhaseItem(Icons.group_outlined, 'Group chats',
            'Conversations with course mates'),
        PhaseItem(Icons.search_rounded, 'Conversation search',
            'Find past messages quickly'),
      ],
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PhasePreviewScreen(
      title: 'Notifications',
      icon: Icons.notifications_none_rounded,
      headline: 'No notifications yet',
      description:
          'Reminders, announcements and message alerts will appear here once '
          'those features are released.',
      phase: 'Phase 4',
      items: [
        PhaseItem(Icons.campaign_outlined, 'Announcements',
            'Official updates from your university and department'),
        PhaseItem(Icons.alarm_outlined, 'Reminders',
            'Lectures, assignments and deadlines'),
        PhaseItem(Icons.chat_outlined, 'Messages',
            'New message alerts'),
      ],
    );
  }
}
