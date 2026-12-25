import 'package:flutter/material.dart';
import '../../creator/presentation/creator_entry_cards.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/env.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/design_kit.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/nav_tile.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/data/auth_repository.dart';
import '../../campus_star/star_data.dart';
import '../../community/data/community_repository.dart';
import '../../elections/elections_repository.dart';
import '../../push/push_service.dart';
import '../data/profile_repository.dart';
import '../data/student_profile.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: profile.when(
        loading: () => const Column(children: [
          ScreenHero(title: 'Profile'),
          Expanded(child: ListSkeleton(count: 3)),
        ]),
        error: (_, __) => ErrorState(
          message: 'Could not load your profile.',
          onRetry: () => ref.invalidate(profileProvider),
        ),
        data: (p) => p == null
            ? ErrorState(message: 'Your profile was not found.', onRetry: () => ref.invalidate(profileProvider))
            : _ProfileBody(profile: p),
      ),
    );
  }
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({required this.profile});

  final StudentProfile profile;

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to log in again to use CONNECT.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Log out', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await unregisterPush(ref.read(supabaseClientProvider));
      await ref.read(authRepositoryProvider).signOut();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final verified = ref.watch(myVerificationProvider).valueOrNull?['student_verified'] == true;
    final affiliation = [
      if (profile.departmentName != null) profile.departmentName!,
      if (profile.facultyName != null) profile.facultyName!,
    ].join(' · ');

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        ScreenHero(
          title: 'Profile',
          actions: [
            HeroAction(icon: Icons.settings_rounded, tooltip: 'Settings', onTap: () => context.push('/profile/settings')),
          ],
          bottom: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(26),
              boxShadow: AppShadows.lifted,
            ),
            child: Column(children: [
              Transform.translate(
                offset: const Offset(0, -26),
                child: Stack(clipBehavior: Clip.none, children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.heroGradient),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                      child: UserAvatar(name: profile.fullName, path: profile.avatarUrl, radius: 40),
                    ),
                  ),
                  if (verified)
                    Positioned(
                      right: 0,
                      bottom: 2,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: const Icon(Icons.verified_rounded, color: AppColors.info, size: 24),
                      ),
                    ),
                ]),
              ),
              Transform.translate(
                offset: const Offset(0, -16),
                child: Column(children: [
                  Text(profile.fullName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                  const SizedBox(height: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: profile.connectId));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('CONNECT ID copied')));
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: AppColors.surfaceGreen, borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(profile.connectId,
                            style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w800, letterSpacing: 0.6, fontSize: 13)),
                        const SizedBox(width: 6),
                        const Icon(Icons.copy_rounded, size: 14, color: AppColors.primaryDark),
                      ]),
                    ),
                  ),
                  if (affiliation.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(affiliation,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textSecondary, height: 1.35, fontSize: 13.5)),
                  ],
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    _Pill(icon: Icons.school_rounded, text: profile.levelLabel, accent: Accent.blue),
                    _Pill(icon: Icons.calendar_today_rounded, text: profile.academicSession, accent: Accent.purple),
                    if (verified) const _Pill(icon: Icons.verified_rounded, text: 'Verified student', accent: Accent.green),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SectionHeader(title: 'Personal information', icon: Icons.badge_rounded),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(children: [
                _InfoRow(icon: Icons.confirmation_number_outlined, label: 'Matric number', value: profile.matricNo),
                const Divider(),
                _InfoRow(icon: Icons.alternate_email_rounded, label: 'Email', value: profile.email),
                const Divider(),
                _InfoRow(icon: Icons.phone_outlined, label: 'Phone', value: profile.phone ?? 'Not added'),
              ]),
            ),
            const SizedBox(height: 14),
            SecondaryButton(label: 'Edit profile', icon: Icons.edit_rounded, onPressed: () => context.push('/profile/edit')),
            const SizedBox(height: 26),
            const SectionHeader(title: 'Your space', icon: Icons.dashboard_customize_rounded),
            const SizedBox(height: 12),
            NavTile(
              icon: Icons.bookmark_rounded,
              title: 'Saved resources',
              subtitle: 'Past questions and materials you kept',
              accent: Accent.blue,
              onTap: () => context.push('/academics/library/saved'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.verified_user_rounded,
              title: verified ? 'Student verification' : 'Verify my student status',
              subtitle: verified ? 'You are a verified student' : 'Needed for Campus Star',
              accent: Accent.indigo,
              onTap: () => context.push('/profile/verification'),
            ),
            const SizedBox(height: 10),
            const CreatorEntryCard(),
            const SizedBox(height: 10),
            const CreatorAdminEntryCard(),
            if (ref.watch(isModeratorProvider)) ...[
              const SizedBox(height: 10),
              NavTile(
                icon: Icons.shield_rounded,
                title: 'Moderation',
                subtitle: 'Reports and upload reviews',
                accent: Accent.red,
                onTap: () => context.push('/profile/moderation'),
              ),
            ],
            const SizedBox(height: 26),
            const SectionHeader(title: 'Settings', icon: Icons.tune_rounded),
            const SizedBox(height: 12),
            NavTile(
              icon: Icons.notifications_active_rounded,
              title: 'Privacy and notifications',
              subtitle: 'Who can find you, and what alerts you get',
              accent: Accent.teal,
              onTap: () => context.push('/profile/settings'),
            ),
            if (ref.watch(isAdminProvider)) ...[
              const SizedBox(height: 10),
              NavTile(
                icon: Icons.admin_panel_settings_rounded,
                title: 'Admin dashboard',
                subtitle: 'Students, roles, contests, businesses and ads',
                accent: Accent.purple,
                onTap: () => context.push('/profile/admin'),
              ),
            ],
            const SizedBox(height: 26),
            SecondaryButton(
              label: 'Log out',
              icon: Icons.logout_rounded,
              color: AppColors.error,
              onPressed: () => _confirmLogout(context, ref),
            ),
            const SizedBox(height: 16),
            Center(
              child: Column(children: [
                const ConnectMarkSmall(),
                const SizedBox(height: 6),
                Text('CONNECT ${Env.appVersion} (build ${Env.appBuild})',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                const Text('by Zetra Systems', style: TextStyle(fontSize: 11.5, color: AppColors.textTertiary)),
              ]),
            ),
          ]),
        ),
      ],
    );
  }
}

class ConnectMarkSmall extends StatelessWidget {
  const ConnectMarkSmall({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(gradient: AppColors.heroGradient, borderRadius: BorderRadius.circular(9)),
        child: const Icon(Icons.link_rounded, color: Colors.white, size: 18),
      );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.accent});

  final IconData icon;
  final String text;
  final Accent accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(color: accent.soft, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: accent.end),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: accent.end)),
      ]),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: AppColors.surfaceGreen, borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, size: 18, color: AppColors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            const SizedBox(height: 1),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          ]),
        ),
      ]),
    );
  }
}
