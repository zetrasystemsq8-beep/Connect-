import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/nav_tile.dart';
import '../../community/data/community_repository.dart';
import '../../elections/elections_repository.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../core/widgets/phase_badge.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/config/env.dart';
import '../../auth/data/auth_repository.dart';
import '../../push/push_service.dart';
import '../data/profile_repository.dart';
import '../data/student_profile.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => ErrorState(
          message: 'Could not load your profile.',
          onRetry: () => ref.invalidate(profileProvider),
        ),
        data: (p) => p == null
            ? ErrorState(
                message: 'Your profile was not found.',
                onRetry: () => ref.invalidate(profileProvider),
              )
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
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Log out',
                style: TextStyle(color: AppColors.error)),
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
    final affiliation = [
      if (profile.departmentName != null) profile.departmentName!,
      if (profile.facultyName != null) profile.facultyName!,
    ].join(' · ');

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        AppCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              UserAvatar(name: profile.fullName, path: profile.avatarUrl, radius: 38),
              const SizedBox(height: 12),
              Text(
                profile.fullName,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () async {
                  await Clipboard.setData(
                      ClipboardData(text: profile.connectId));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('CONNECT ID copied')),
                    );
                  }
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceGreen,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        profile.connectId,
                        style: const TextStyle(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.copy_rounded,
                          size: 14, color: AppColors.primaryDark),
                    ],
                  ),
                ),
              ),
              if (affiliation.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  affiliation,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                '${profile.levelLabel} · ${profile.academicSession}',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const SectionHeader(title: 'Personal information'),
        const SizedBox(height: 10),
        AppCard(
          child: Column(
            children: [
              _InfoRow(label: 'Matric number', value: profile.matricNo),
              const Divider(height: 22),
              _InfoRow(label: 'Email', value: profile.email),
              const Divider(height: 22),
              _InfoRow(label: 'Phone', value: profile.phone ?? 'Not added'),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SecondaryButton(
          label: 'Edit profile',
          onPressed: () => context.push('/profile/edit'),
        ),
        const SizedBox(height: 24),
        const SectionHeader(title: 'Your activity'),
        const SizedBox(height: 10),
        NavTile(
          icon: Icons.bookmark_border_rounded,
          title: 'Saved resources',
          subtitle: 'Past questions and materials you kept',
          onTap: () => context.push('/academics/library/saved'),
        ),
        const SizedBox(height: 10),
        const SoonTile(
            icon: Icons.storefront_outlined,
            title: 'My marketplace listings',
            phase: 'Phase 5'),
        const SizedBox(height: 10),
        const SoonTile(
            icon: Icons.forum_outlined,
            title: 'Community activity',
            phase: 'Coming soon'),
        const SizedBox(height: 10),
        NavTile(
          icon: Icons.verified_user_outlined,
          title: 'Verify my student status',
          subtitle: 'Needed for Campus Star',
          onTap: () => context.push('/profile/verification'),
        ),
        if (ref.watch(isModeratorProvider)) ...[
          const SizedBox(height: 10),
          NavTile(
            icon: Icons.shield_outlined,
            title: 'Moderation',
            subtitle: 'Reports and upload reviews',
            onTap: () => context.push('/profile/moderation'),
          ),
        ],
        const SizedBox(height: 24),
        const SectionHeader(title: 'Settings'),
        const SizedBox(height: 10),
        NavTile(
          icon: Icons.lock_outline_rounded,
          title: 'Privacy and notifications',
          subtitle: 'Who can find or message you, what alerts you get',
          onTap: () => context.push('/profile/settings'),
        ),
        if (ref.watch(isAdminProvider)) ...[
          const SizedBox(height: 10),
          NavTile(
            icon: Icons.admin_panel_settings_outlined,
            title: 'Admin dashboard',
            subtitle: 'Students, roles, announcements and lists',
            onTap: () => context.push('/profile/admin'),
          ),
        ],
        const SizedBox(height: 24),
        SecondaryButton(
          label: 'Log out',
          color: AppColors.error,
          onPressed: () => _confirmLogout(context, ref),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text('CONNECT ${Env.appVersion} (build ${Env.appBuild})',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
