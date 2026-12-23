import 'package:flutter/material.dart';
import '../businesses/businesses_entry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/nav_tile.dart';
import '../elections/elections_repository.dart';
import 'admin_data.dart';

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isAdminProvider)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin dashboard')),
        body: const EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Not available',
          message: 'This area is only for administrators.',
        ),
      );
    }
    final stats = ref.watch(adminStatsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Admin dashboard')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(adminStatsProvider),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          children: [
            stats.when(
              loading: () => const SizedBox(height: 160, child: Center(child: CircularProgressIndicator())),
              error: (e, _) => SizedBox(
                height: 200,
                child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(adminStatsProvider)),
              ),
              data: (s) => GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.05,
                children: [
                  _Stat('Students', s.get('students')),
                  _Stat('New (7 days)', s.get('new_week')),
                  _Stat('Suspended', s.get('suspended')),
                  _Stat('Posts', s.get('posts')),
                  _Stat('Listings', s.get('active_listings')),
                  _Stat('Open reports', s.get('open_reports')),
                  _Stat('Pending uploads', s.get('pending_uploads')),
                  _Stat('Upcoming events', s.get('upcoming_events')),
                  _Stat('Live elections', s.get('active_elections')),
                ],
              ),
            ),
            const SizedBox(height: 18),
            NavTile(
              icon: Icons.people_alt_outlined,
              title: 'Students and roles',
              subtitle: 'Search, suspend, assign moderators',
              onTap: () => context.push('/profile/admin/students'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.account_tree_outlined,
              title: 'Faculties, departments and sessions',
              subtitle: 'The lists students pick when registering',
              onTap: () => context.push('/profile/admin/lists'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.campaign_outlined,
              title: 'Announcements',
              subtitle: 'Publish official announcements',
              onTap: () => context.push('/home/announcements'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.star_rounded,
              title: 'Campus Star',
              subtitle: 'Weekly contest, prize, winner',
              onTap: () => context.push('/profile/admin/campus-star'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.verified_user_outlined,
              title: 'Student verification',
              subtitle: 'Review ID photos and ages',
              onTap: () => context.push('/profile/admin/verifications'),
            ),
            const SizedBox(height: 10),
            if (ref.watch(isSuperAdminProvider)) ...[
              NavTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy requests',
                subtitle: 'Consent withdrawals and deletions',
                onTap: () => context.push('/profile/admin/privacy'),
              ),
              const SizedBox(height: 10),
            ],
            NavTile(
              icon: Icons.storefront_rounded,
              title: 'Businesses and ads',
              subtitle: 'Approvals, verification, payments, campaigns',
              onTap: () => openBizAdmin(context),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.insights_rounded,
              title: 'Platform analytics',
              subtitle: 'Sign-ups, activity and top communities',
              onTap: () => context.push('/profile/admin/analytics'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.notifications_active_outlined,
              title: 'Notification campaigns',
              subtitle: 'Message a level, faculty or everyone',
              onTap: () => context.push('/profile/admin/campaigns'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.event_available_outlined,
              title: 'Campus events',
              subtitle: 'Publish and manage events',
              onTap: () => context.push('/explore/events'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.tune_rounded,
              title: 'Platform settings',
              subtitle: 'Registration and messaging switches',
              onTap: () => context.push('/profile/admin/settings'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.shield_outlined,
              title: 'Moderation queue',
              subtitle: 'Reports and upload reviews',
              onTap: () => context.push('/profile/moderation'),
            ),
            const SizedBox(height: 10),
            NavTile(
              icon: Icons.how_to_vote_outlined,
              title: 'Electoral committees',
              subtitle: 'Committees and election oversight',
              onTap: () => context.push('/explore/elections/committees'),
            ),
            const SizedBox(height: 10),
            if (ref.watch(isSuperAdminProvider)) ...[
              NavTile(
                icon: Icons.system_update_rounded,
                title: 'App versions and updates',
                subtitle: 'Releases, grace period, forced updates',
                onTap: () => context.push('/profile/admin/app'),
              ),
              const SizedBox(height: 10),
            ],
            NavTile(
              icon: Icons.history_rounded,
              title: 'Admin activity log',
              subtitle: 'Who suspended or promoted whom',
              onTap: () => context.push('/profile/admin/log'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('$value', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ students

class AdminStudentsScreen extends ConsumerStatefulWidget {
  const AdminStudentsScreen({super.key});

  @override
  ConsumerState<AdminStudentsScreen> createState() => _AdminStudentsState();
}

class _AdminStudentsState extends ConsumerState<AdminStudentsScreen> {
  final _ctrl = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<String?> _askReason() {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reason for suspension'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Reason')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (c.text.trim().length >= 5) Navigator.of(ctx).pop(c.text.trim());
            },
            child: const Text('Suspend'),
          ),
        ],
      ),
    );
  }

  Future<void> _open(AdminStudent s) async {
    final isSuper = ref.read(isSuperAdminProvider);
    final repo = ref.read(adminRepositoryProvider);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          Future<void> role(String r, bool grant) async {
            try {
              await repo.setRole(s.userId, r, grant);
              ref.invalidate(adminStudentsProvider);
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (mounted) _toast(grant ? 'Role granted.' : 'Role removed.');
            } catch (e) {
              if (mounted) _toast(friendlyError(e));
            }
          }

          Widget roleRow(String r, String label) {
            final has = s.roles.contains(r);
            return ListTile(
              dense: true,
              title: Text(label),
              trailing: has
                  ? OutlinedButton(onPressed: () => role(r, false), child: const Text('Remove'))
                  : FilledButton(onPressed: () => role(r, true), child: const Text('Grant')),
            );
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.fullName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                Text('${s.matricNo} · ${s.email}', style: const TextStyle(color: AppColors.textSecondary)),
                Text('${s.department ?? ''} · ${s.level} Level',
                    style: const TextStyle(color: AppColors.textSecondary)),
                const SizedBox(height: 14),
                const Text('Roles', style: TextStyle(fontWeight: FontWeight.w800)),
                roleRow('moderator', 'Moderator'),
                roleRow('course_rep', 'Course representative'),
                if (isSuper) roleRow('admin', 'Administrator'),
                const SizedBox(height: 10),
                if (s.suspended)
                  PrimaryButton(
                    label: 'Restore account',
                    onPressed: () async {
                      try {
                        await repo.setSuspended(s.userId, false, null);
                        ref.invalidate(adminStudentsProvider);
                        ref.invalidate(adminStatsProvider);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) _toast('Account restored.');
                      } catch (e) {
                        if (mounted) _toast(friendlyError(e));
                      }
                    },
                  )
                else
                  SecondaryButton(
                    label: 'Suspend account',
                    color: AppColors.error,
                    onPressed: () async {
                      final reason = await _askReason();
                      if (reason == null) return;
                      try {
                        await repo.setSuspended(s.userId, true, reason);
                        ref.invalidate(adminStudentsProvider);
                        ref.invalidate(adminStatsProvider);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) _toast('Account suspended.');
                      } catch (e) {
                        if (mounted) _toast(friendlyError(e));
                      }
                    },
                  ),
              ]),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(adminStudentsProvider(_q));
    return Scaffold(
      appBar: AppBar(title: const Text('Students and roles')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _ctrl,
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => setState(() => _q = v.trim()),
            decoration: const InputDecoration(
              hintText: 'Search by name, matric number or email',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        Expanded(
          child: list.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorState(
                message: friendlyError(e), onRetry: () => ref.invalidate(adminStudentsProvider(_q))),
            data: (items) => items.isEmpty
                ? const EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No students found',
                    message: 'Try a different search.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final s = items[i];
                      return AppCard(
                        onTap: () => _open(s),
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(s.fullName, style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('${s.matricNo} · ${s.level} Level',
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                              if (s.roles.isNotEmpty)
                                Text(s.roles.join(', '),
                                    style: const TextStyle(
                                        fontSize: 12, color: AppColors.primaryDark, fontWeight: FontWeight.w700)),
                            ]),
                          ),
                          if (s.suspended)
                            const Text('SUSPENDED',
                                style: TextStyle(
                                    fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.error)),
                        ]),
                      );
                    },
                  ),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ academic lists

class AdminListsScreen extends ConsumerWidget {
  const AdminListsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Academic lists'),
          bottom: const TabBar(
            labelColor: AppColors.primaryDark,
            indicatorColor: AppColors.primary,
            tabs: [Tab(text: 'Faculties'), Tab(text: 'Departments'), Tab(text: 'Sessions')],
          ),
        ),
        body: const TabBarView(children: [_FacultiesTab(), _DepartmentsTab(), _SessionsTab()]),
      ),
    );
  }
}

Future<String?> _askName(BuildContext context, String title, String label) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: label)),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (c.text.trim().length >= 2) Navigator.of(ctx).pop(c.text.trim());
          },
          child: const Text('Add'),
        ),
      ],
    ),
  );
}

void _snack(BuildContext context, Object e) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));

class _FacultiesTab extends ConsumerWidget {
  const _FacultiesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(adminFacultiesProvider);
    final repo = ref.read(adminRepositoryProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add faculty or school'),
        onPressed: () async {
          final name = await _askName(context, 'New faculty or school', 'Official name');
          if (name == null || !context.mounted) return;
          final kind = await showDialog<String>(
            context: context,
            builder: (ctx) => SimpleDialog(title: const Text('Type'), children: [
              SimpleDialogOption(onPressed: () => Navigator.of(ctx).pop('faculty'), child: const Text('Faculty')),
              SimpleDialogOption(onPressed: () => Navigator.of(ctx).pop('school'), child: const Text('School')),
            ]),
          );
          if (kind == null) return;
          try {
            await repo.addFaculty(name, kind);
            ref.invalidate(adminFacultiesProvider);
          } catch (e) {
            if (context.mounted) _snack(context, e);
          }
        },
      ),
      body: list.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(adminFacultiesProvider)),
        data: (items) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No faculties yet. Add the official list so students can pick theirs when registering.',
                    style: TextStyle(color: AppColors.textSecondary)),
              ),
            for (final f in items)
              SwitchListTile(
                activeColor: AppColors.primary,
                title: Text(f.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(f.extra == 'school' ? 'School' : 'Faculty'),
                value: f.active,
                onChanged: (v) async {
                  try {
                    await repo.setFacultyActive(f.id, v);
                    ref.invalidate(adminFacultiesProvider);
                  } catch (e) {
                    if (context.mounted) _snack(context, e);
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _DepartmentsTab extends ConsumerStatefulWidget {
  const _DepartmentsTab();

  @override
  ConsumerState<_DepartmentsTab> createState() => _DepartmentsTabState();
}

class _DepartmentsTabState extends ConsumerState<_DepartmentsTab> {
  String? _facultyId;

  @override
  Widget build(BuildContext context) {
    final faculties = ref.watch(adminFacultiesProvider);
    final repo = ref.read(adminRepositoryProvider);
    return Scaffold(
      floatingActionButton: _facultyId == null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add department'),
              onPressed: () async {
                final name = await _askName(context, 'New department', 'Official name');
                if (name == null) return;
                try {
                  await repo.addDepartment(_facultyId!, name);
                  ref.invalidate(adminDepartmentsProvider(_facultyId!));
                } catch (e) {
                  if (context.mounted) _snack(context, e);
                }
              },
            ),
      body: faculties.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(adminFacultiesProvider)),
        data: (fs) {
          if (fs.isEmpty) {
            return const EmptyState(
              icon: Icons.account_tree_outlined,
              title: 'Add a faculty first',
              message: 'Departments belong to a faculty or school.',
            );
          }
          return Column(children: [
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                children: [
                  for (final f in fs)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f.name),
                        selected: _facultyId == f.id,
                        showCheckmark: false,
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(
                            color: _facultyId == f.id ? Colors.white : AppColors.textPrimary,
                            fontWeight: FontWeight.w600),
                        onSelected: (_) => setState(() => _facultyId = f.id),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _facultyId == null
                  ? const Center(child: Text('Choose a faculty above.', style: TextStyle(color: AppColors.textSecondary)))
                  : ref.watch(adminDepartmentsProvider(_facultyId!)).when(
                        loading: () => const Center(child: CircularProgressIndicator()),
                        error: (e, _) => Center(child: Text(friendlyError(e))),
                        data: (ds) => ListView(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                          children: [
                            if (ds.isEmpty)
                              const Padding(
                                padding: EdgeInsets.all(24),
                                child: Text('No departments in this faculty yet.',
                                    style: TextStyle(color: AppColors.textSecondary)),
                              ),
                            for (final d in ds)
                              SwitchListTile(
                                activeColor: AppColors.primary,
                                title: Text(d.name),
                                value: d.active,
                                onChanged: (v) async {
                                  try {
                                    await repo.setDepartmentActive(d.id, v);
                                    ref.invalidate(adminDepartmentsProvider(_facultyId!));
                                  } catch (e) {
                                    if (context.mounted) _snack(context, e);
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
            ),
          ]);
        },
      ),
    );
  }
}

class _SessionsTab extends ConsumerWidget {
  const _SessionsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(adminSessionsProvider);
    final repo = ref.read(adminRepositoryProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add session'),
        onPressed: () async {
          final name = await _askName(context, 'New academic session', 'Format: 2025/2026');
          if (name == null || !context.mounted) return;
          if (!RegExp(r'^\d{4}/\d{4}$').hasMatch(name)) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('Use the format 2025/2026.')));
            return;
          }
          try {
            await repo.addSession(name, false);
            ref.invalidate(adminSessionsProvider);
          } catch (e) {
            if (context.mounted) _snack(context, e);
          }
        },
      ),
      body: list.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(adminSessionsProvider)),
        data: (items) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No sessions yet. Add the current academic session.',
                    style: TextStyle(color: AppColors.textSecondary)),
              ),
            for (final s in items)
              ListTile(
                title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: s.active
                    ? const Text('Current',
                        style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800))
                    : TextButton(
                        onPressed: () async {
                          try {
                            await repo.makeSessionCurrent(s.id);
                            ref.invalidate(adminSessionsProvider);
                          } catch (e) {
                            if (context.mounted) _snack(context, e);
                          }
                        },
                        child: const Text('Make current'),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ log

class AdminLogScreen extends ConsumerWidget {
  const AdminLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final log = ref.watch(adminLogProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Admin activity log')),
      body: log.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(adminLogProvider)),
        data: (list) => list.isEmpty
            ? const EmptyState(
                icon: Icons.history_rounded,
                title: 'Nothing logged yet',
                message: 'Suspensions and role changes will be recorded here.',
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final l = list[i];
                  final extra = l.details == null
                      ? ''
                      : l.details!.entries.where((e) => e.value != null).map((e) => '${e.key}: ${e.value}').join(', ');
                  return AppCard(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.action.replaceAll('_', ' '), style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${l.actor ?? 'Admin'} → ${l.target ?? 'student'} · ${timeAgo(l.createdAt)}',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                      if (extra.isNotEmpty) Text(extra, style: const TextStyle(fontSize: 12)),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}
