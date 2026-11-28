import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/connect_logo.dart';
import '../../core/widgets/empty_card.dart';
import '../../core/widgets/phase_badge.dart';
import '../../core/widgets/section_header.dart';
import '../profile/data/profile_repository.dart';
import '../profile/data/student_profile.dart';

class _SectionSpec {
  const _SectionSpec(
      this.icon, this.title, this.emptyTitle, this.message, this.phase);

  final IconData icon;
  final String title;
  final String emptyTitle;
  final String message;
  final String phase;
}

// Every section shows an honest empty state until its feature exists.
const _sections = [
  _SectionSpec(
    Icons.campaign_outlined,
    'Important announcements',
    'No announcements yet',
    'Official university and department notices will appear here.',
    'Phase 3',
  ),
  _SectionSpec(
    Icons.today_outlined,
    "Today's schedule",
    'No lectures to show',
    'Your timetable will appear here once Academics is released.',
    'Phase 2',
  ),
  _SectionSpec(
    Icons.insights_outlined,
    'Academic overview',
    'CGPA not set up',
    'Track your GPA and academic progress. Nothing is shown until you add your results.',
    'Phase 2',
  ),
  _SectionSpec(
    Icons.folder_copy_outlined,
    'Academic resources',
    'No resources yet',
    'Recommended notes and past questions will show up here.',
    'Phase 2',
  ),
  _SectionSpec(
    Icons.forum_outlined,
    'Course community activity',
    'No activity yet',
    'Discussions and course updates from your communities will appear here.',
    'Phase 3',
  ),
  _SectionSpec(
    Icons.event_outlined,
    'Upcoming campus events',
    'No events listed',
    'Only verified events will be shown here.',
    'Phase 5',
  ),
  _SectionSpec(
    Icons.storefront_outlined,
    'Marketplace highlights',
    'No listings yet',
    'Student listings will appear here.',
    'Phase 5',
  ),
];

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);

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
            _HomeHeader(profile: profile),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (profile.hasError) ...[
                    AppCard(
                      child: Row(
                        children: [
                          const Icon(Icons.cloud_off_rounded,
                              color: AppColors.textSecondary),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Could not load your profile. Check your connection.',
                              style: TextStyle(fontSize: 13.5),
                            ),
                          ),
                          TextButton(
                            onPressed: () => ref.invalidate(profileProvider),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                  ],
                  for (final s in _sections) ...[
                    SectionHeader(title: s.title, trailing: PhaseBadge(s.phase)),
                    const SizedBox(height: 10),
                    EmptyCard(
                      icon: s.icon,
                      title: s.emptyTitle,
                      message: s.message,
                    ),
                    const SizedBox(height: 22),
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

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.profile});

  final AsyncValue<StudentProfile?> profile;

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final p = profile.valueOrNull;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.primaryDark,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 12,
        20,
        24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ConnectLogo(light: true),
              const Spacer(),
              _HeaderIcon(
                icon: Icons.notifications_none_rounded,
                tooltip: 'Notifications',
                onTap: () => context.push('/home/notifications'),
              ),
              const SizedBox(width: 8),
              _HeaderIcon(
                icon: Icons.chat_bubble_outline_rounded,
                tooltip: 'Messages',
                onTap: () => context.push('/home/messages'),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => context.go('/profile'),
                child: CircleAvatar(
                  radius: 19,
                  backgroundColor: Colors.white,
                  child: p == null
                      ? const Icon(Icons.person_rounded,
                          color: AppColors.primary)
                      : Text(
                          p.initials,
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (profile.isLoading && p == null)
            const SizedBox(
              height: 70,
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
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            )
          else ...[
            Text(
              _greeting(),
              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 14),
            ),
            const SizedBox(height: 2),
            Text(
              '${p.firstName}!',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (p.departmentName != null && p.departmentName!.isNotEmpty)
                  _InfoChip(
                      icon: Icons.apartment_rounded, text: p.departmentName!),
                _InfoChip(icon: Icons.school_rounded, text: p.levelLabel),
                _InfoChip(
                    icon: Icons.event_rounded, text: p.academicSession),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(
            color: AppColors.onDarkSoft,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.onDarkSoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
