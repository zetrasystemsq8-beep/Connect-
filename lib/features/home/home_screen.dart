import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/connect_logo.dart';
import '../../core/widgets/phase_badge.dart';
import '../../core/widgets/section_header.dart';
import '../academics/data/academics_models.dart';
import '../announcements/announcements.dart';
import '../advertising/advertising.dart';
import '../campus_star/star_hub.dart';
import '../updates/update_gate.dart';
import '../events/events_data.dart';
import '../events/events_screens.dart';
import '../marketplace/marketplace_data.dart';
import '../marketplace/marketplace_screen.dart';
import '../messaging/data/messaging_repository.dart';
import '../notifications/notifications.dart';
import '../academics/data/academics_repository.dart';
import '../profile/data/profile_repository.dart';
import '../profile/data/student_profile.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final unreadMessages = ref.watch(unreadMessagesProvider);
    final unreadNotifications = ref.watch(unreadNotificationsProvider);

    return Scaffold(
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref.invalidate(profileProvider);
          try {
            await ref.read(profileProvider.future);
          } catch (_) {}
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            _HomeHeader(
              profile: profile,
              unreadMessages: unreadMessages,
              unreadNotifications: unreadNotifications,
            ),
            // Pull the content up so the shortcut card overlaps the header.
            Transform.translate(
              offset: const Offset(0, -34),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _ShortcutCard(),
                    if (profile.hasError) ...[
                      const SizedBox(height: 14),
                      _RetryBanner(
                        onRetry: () => ref.invalidate(profileProvider),
                      ),
                    ],
                    const SizedBox(height: 16),
                    const StarWinnerBanner(),
                    const StarLaunchHost(),
                    const UpdateCard(),
                    const HomeAdBanner(),
                    const _AnnouncementsSection(),
                    const _CgpaCard(),
                    const SizedBox(height: 24),
                    const _ScheduleSection(),
                    const _DeadlineSection(),
                    const _EventsSection(),
                    const SizedBox(height: 22),
                    const _MarketSection(),
                    const SizedBox(height: 22),
                    const _ComingSoonCard(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- header

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.profile,
    required this.unreadMessages,
    required this.unreadNotifications,
  });

  final AsyncValue<StudentProfile?> profile;
  final int unreadMessages;
  final int unreadNotifications;

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final p = profile.valueOrNull;
    final top = MediaQuery.of(context).padding.top;

    return ClipPath(
      clipper: const _WaveClipper(),
      child: Container(
        color: AppColors.primaryDark,
        child: Stack(
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: FractionallySizedBox(
                  widthFactor: 0.78,
                  heightFactor: 1,
                  child: Image.asset(
                    'assets/images/campus.jpg',
                    fit: BoxFit.cover,
                    alignment: const Alignment(-0.7, 0),
                    cacheWidth: 800,
                  ),
                ),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0xFF00623B),
                      Color(0xF000623B),
                      Color(0x1A00623B),
                    ],
                    stops: [0.0, 0.3, 0.85],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, top + 14, 20, 68),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ConnectLogo(
                            light: true,
                            size: 44,
                            tagline: 'Your University Life, Connected',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _HeaderIcon(
                        icon: Icons.notifications_none_rounded,
                        tooltip: 'Notifications',
                        badge: unreadNotifications,
                        onTap: () => context.push('/home/notifications'),
                      ),
                      const SizedBox(width: 10),
                      _HeaderIcon(
                        icon: Icons.chat_bubble_outline_rounded,
                        tooltip: 'Messages',
                        badge: unreadMessages,
                        onTap: () => context.push('/home/messages'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  if (profile.isLoading && p == null)
                    const SizedBox(
                      height: 96,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    )
                  else if (p == null)
                    const Text(
                      'Welcome to CONNECT',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    )
                  else ...[
                    Text(
                      '${_greeting()},',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${p.firstName}! 👋',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _InfoPill(profile: p),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WaveClipper extends CustomClipper<Path> {
  const _WaveClipper();

  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    return Path()
      ..lineTo(0, h - 26)
      ..quadraticBezierTo(w * 0.28, h + 4, w * 0.62, h - 18)
      ..quadraticBezierTo(w * 0.86, h - 32, w, h - 14)
      ..lineTo(w, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Color(0x73003D26),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 23),
              ),
              if (badge > 0)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    constraints: const BoxConstraints(minWidth: 18),
                    decoration: BoxDecoration(
                      color: AppColors.error,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      badge > 99 ? '99+' : '$badge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.profile});

  final StudentProfile profile;

  @override
  Widget build(BuildContext context) {
    final dept = profile.departmentName;
    final studies = (dept != null && dept.isNotEmpty)
        ? '$dept · ${profile.levelLabel}'
        : profile.levelLabel;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0x4D003D26),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.school_rounded, size: 20, color: Colors.white),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              studies,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Container(
            width: 1,
            height: 20,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: const Color(0x66FFFFFF),
          ),
          const Icon(Icons.calendar_month_rounded,
              size: 19, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            profile.academicSession,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- shortcuts

class _ShortcutCard extends StatelessWidget {
  const _ShortcutCard();

  @override
  Widget build(BuildContext context) {
    final items = [
      _Shortcut(Icons.menu_book_rounded, 'Academics',
          () => context.go('/academics')),
      _Shortcut(Icons.groups_rounded, 'Community',
          () => context.go('/community')),
      _Shortcut(Icons.explore_rounded, 'Explore', () => context.go('/explore')),
      _Shortcut(Icons.chat_bubble_rounded, 'Messages',
          () => context.push('/home/messages')),
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F101828),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Container(width: 1, height: 44, color: AppColors.border),
            Expanded(child: _ShortcutTile(shortcut: items[i])),
          ],
        ],
      ),
    );
  }
}

class _Shortcut {
  const _Shortcut(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({required this.shortcut});

  final _Shortcut shortcut;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: shortcut.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(shortcut.icon, size: 30, color: AppColors.primary),
            const SizedBox(height: 6),
            Text(
              shortcut.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- cards

class _AnnouncementsSection extends ConsumerWidget {
  const _AnnouncementsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(announcementsProvider).valueOrNull ?? const <Announcement>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            icon: Icons.campaign_rounded,
            title: 'Important announcements',
            trailing: TextButton(
              onPressed: () => context.push('/home/announcements'),
              child: const Text('View all',
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary)),
            ),
          ),
          const SizedBox(height: 10),
          for (final a in items.take(2))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AnnouncementCard(item: a, compact: true),
            ),
        ],
      ),
    );
  }
}

class _CgpaCard extends ConsumerWidget {
  const _CgpaCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(myCoursesProvider).valueOrNull ?? const <Course>[];
    final g = computeGpa(courses);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceGreen,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFD3EBDD)),
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFD3EBDD),
              shape: BoxShape.circle,
            ),
            child: g == null
                ? const Icon(Icons.bar_chart_rounded,
                    size: 34, color: AppColors.primary)
                : Text(
                    g.gpa.toStringAsFixed(2),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CGPA',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  g == null
                      ? 'Set up your CGPA to track your academic progress.'
                      : '${degreeClass(g.gpa)} · ${g.units} graded units',
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    onPressed: () => context.push(
                      g == null ? '/academics/courses' : '/academics/cgpa',
                    ),
                    child: Text(
                      g == null ? 'Set Up Now' : 'View details',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleSection extends ConsumerWidget {
  const _ScheduleSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all =
        ref.watch(timetableProvider).valueOrNull ?? const <TimetableEntry>[];
    final today = all.where((e) => e.day == DateTime.now().weekday).toList()
      ..sort((a, b) => timeToMinutes(a.start).compareTo(timeToMinutes(b.start)));
    final nowMin = timeToMinutes(TimeOfDay.now());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          icon: Icons.calendar_month_rounded,
          title: "Today's Schedule",
          trailing: TextButton(
            onPressed: () => context.push('/academics/timetable'),
            child: const Text(
              'View all',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (today.isEmpty)
          const _EmptyStrip(
            icon: Icons.schedule_rounded,
            text: 'No lectures to show today',
          )
        else
          for (final e in today.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ClassRow(
                entry: e,
                inProgress: nowMin >= timeToMinutes(e.start) &&
                    nowMin < timeToMinutes(e.end),
              ),
            ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _ClassRow extends StatelessWidget {
  const _ClassRow({required this.entry, required this.inProgress});

  final TimetableEntry entry;
  final bool inProgress;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 78,
            child: Text(
              formatTime(entry.start),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.primaryDark,
              ),
            ),
          ),
          Container(width: 1, height: 34, color: AppColors.border),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title == null
                      ? entry.courseCode
                      : '${entry.courseCode} · ${entry.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (entry.venue != null)
                  Text(
                    entry.venue!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (inProgress) const PhaseBadge('In progress'),
        ],
      ),
    );
  }
}

class _DeadlineSection extends ConsumerWidget {
  const _DeadlineSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all =
        ref.watch(assignmentsProvider).valueOrNull ?? const <Assignment>[];
    final pending = all.where((a) => !a.isDone).toList();
    if (pending.isEmpty) return const SizedBox.shrink();
    final next = pending.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          icon: Icons.assignment_rounded,
          title: 'Next deadline',
          trailing: TextButton(
            onPressed: () => context.push('/academics/assignments'),
            child: const Text(
              'View all',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(next.title,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                next.isOverdue
                    ? 'Overdue · ${formatDateTime(next.dueAt)}'
                    : 'Due ${formatDateTime(next.dueAt)}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: next.isOverdue ? FontWeight.w700 : FontWeight.w400,
                  color: next.isOverdue
                      ? AppColors.error
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}


class _EventsSection extends ConsumerWidget {
  const _EventsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events =
        ref.watch(upcomingEventsProvider).valueOrNull ?? const <CampusEvent>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          icon: Icons.event_available_rounded,
          title: 'Upcoming Events',
          trailing: TextButton(
            onPressed: () => context.push('/explore/events'),
            child: const Text('View all',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary)),
          ),
        ),
        const SizedBox(height: 10),
        if (events.isEmpty)
          const _EmptyStrip(
            icon: Icons.event_busy_outlined,
            text: 'No verified events listed yet',
          )
        else
          for (final e in events.take(2))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EventTile(event: e),
            ),
      ],
    );
  }
}

class _MarketSection extends ConsumerWidget {
  const _MarketSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items =
        ref.watch(marketListProvider(const MarketQuery())).valueOrNull ?? const <Listing>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          icon: Icons.storefront_rounded,
          title: 'Marketplace',
          trailing: TextButton(
            onPressed: () => context.push('/explore/marketplace'),
            child: const Text('View all',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary)),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length > 6 ? 6 : items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final l = items[i];
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => context.push('/explore/marketplace/item/${l.id}'),
                child: Container(
                  width: 140,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListingThumb(listing: l, size: 122),
                      const SizedBox(height: 6),
                      Text(l.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      Text(l.priceLabel,
                          maxLines: 1,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                              color: AppColors.primaryDark)),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

class _EmptyStrip extends StatelessWidget {
  const _EmptyStrip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 21, color: AppColors.primary),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComingSoonCard extends StatelessWidget {
  const _ComingSoonCard();

  static const _upcoming = [
    'Lost and found',
    'Student clubs',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceGreen,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFD3EBDD)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.rocket_launch_rounded,
                  size: 34, color: AppColors.primary),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'More features coming soon',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      "We're building these next, one phase at a time.",
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final label in _upcoming)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RetryBanner extends StatelessWidget {
  const _RetryBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Could not load your profile. Check your connection.',
              style: TextStyle(fontSize: 13.5),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
