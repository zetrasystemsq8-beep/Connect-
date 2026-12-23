import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/connect_logo.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../auth/presentation/error_banner.dart';
import 'star_data.dart';

const _missingText = {
  'student_verified': 'Verify that you are an OAUSTECH student',
  'adult_verified': 'Confirm you are 18 or older (done in the same verification)',
  'account_age': 'Your account must be at least 3 days old',
  'profile_complete': 'Complete your profile: name, matric number, faculty and department',
  'account_active': 'Your account must be active',
  'profile': 'Create your profile first',
};

String _when(dynamic iso) => '${formatDateTime(lagosFromIso(iso as String))} (Lagos time)';

// ------------------------------------------------------------------ student hub

class StarHubScreen extends ConsumerWidget {
  const StarHubScreen({super.key});

  Future<void> _vote(BuildContext context, WidgetRef ref, Json c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Vote for ${c['full_name']}?'),
        content: const Text('Your vote is secret and cannot be changed. You can only vote once this week.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Vote')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(starRepositoryProvider).vote(c['application_id'] as String);
      ref.invalidate(starCurrentProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Your vote has been recorded.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> _withdraw(BuildContext context, WidgetRef ref, String id, bool approved) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Withdraw your nomination?'),
        content: Text(approved
            ? 'Your photo and details will no longer be shown. Your photo will be deleted from our storage.'
            : 'Your application will be cancelled and your photo deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep it')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Withdraw')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(starRepositoryProvider).withdrawApplication(id);
      ref.invalidate(starCurrentProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Done.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(starCurrentProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Campus Star')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(starCurrentProvider),
        child: data.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [
            SizedBox(height: 420, child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(starCurrentProvider))),
          ]),
          data: (d) {
            final cycle = d['cycle'] as Map?;
            final elig = (d['eligibility'] as Map?) ?? const {};
            final eligible = elig['eligible'] == true;
            final missing = ((elig['missing'] as List?) ?? const []).cast<String>();
            final app = d['my_application'] as Map?;
            final stage = cycle?['stage'] as String?;
            final prize = d['prize'] as Map?;
            final contestants = ((d['contestants'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
            final voted = d['has_voted'] == true;

            if (d['enabled'] == false) {
              return ListView(children: const [
                SizedBox(height: 420, child: EmptyState(icon: Icons.pause_circle_outline_rounded,
                    title: 'Campus Star is paused', message: 'Please check back soon.')),
              ]);
            }

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                _Hero(cycle: cycle, stage: stage),
                const SizedBox(height: 14),
                if (prize != null) ...[
                  AppCard(
                    color: const Color(0xFFFEF0C7),
                    child: Row(children: [
                      const Icon(Icons.emoji_events_rounded, color: Color(0xFF93370D), size: 30),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('First place wins ${formatNaira(prize['amount'] as num)}',
                              style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF93370D), fontSize: 16)),
                          Text(prize['sponsor'] != null ? 'Sponsored by ${prize['sponsor']}. ' : 'Funded and secured. ',
                              style: const TextStyle(color: Color(0xFF93370D))),
                          const Text('Only first place receives a cash award.',
                              style: TextStyle(fontSize: 12.5, color: Color(0xFF93370D))),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                ],
                if (!eligible && cycle != null) ...[
                  AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Before you can take part', style: TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      for (final m in missing)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Icon(Icons.radio_button_unchecked, size: 16, color: AppColors.error),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_missingText[m] ?? m)),
                          ]),
                        ),
                      if (missing.contains('student_verified') || missing.contains('adult_verified')) ...[
                        const SizedBox(height: 10),
                        PrimaryButton(label: 'Verify my student status', onPressed: () => context.push('/profile/verification')),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 14),
                ],
                if (cycle != null && stage == 'applications') ...[
                  if (app == null)
                    PrimaryButton(
                      label: 'Nominate myself',
                      icon: Icons.star_rounded,
                      onPressed: eligible ? () => context.push('/explore/campus-star/apply') : null,
                    )
                  else
                    _MyApplication(app: app, onWithdraw: () => _withdraw(context, ref, app['id'] as String, app['status'] == 'approved')),
                ],
                if (cycle != null && stage == 'review') ...[
                  AppCard(
                    child: Text(app == null
                        ? 'Applications are closed. Admins are choosing this week\'s contestants.'
                        : 'Applications are closed. Admins are choosing this week\'s contestants.'),
                  ),
                  if (app != null) ...[const SizedBox(height: 10), _MyApplication(app: app, onWithdraw: () => _withdraw(context, ref, app['id'] as String, app['status'] == 'approved'))],
                ],
                if (cycle != null && stage == 'voting') ...[
                  if (voted)
                    const AppCard(
                      color: AppColors.surfaceGreen,
                      child: Row(children: [
                        Icon(Icons.how_to_vote_rounded, color: AppColors.primary),
                        SizedBox(width: 12),
                        Expanded(child: Text('Your vote has been recorded. Votes are secret and results stay hidden until the winner is verified.')),
                      ]),
                    ),
                  const SizedBox(height: 10),
                  for (final c in contestants) ...[
                    _ContestantCard(
                      c: c,
                      canVote: eligible && !voted && c['is_me'] != true,
                      onVote: () => _vote(context, ref, c),
                      note: c['is_me'] == true ? 'This is you' : (!eligible ? 'Verify your student status to vote' : null),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const Text('Results are hidden until voting closes and the winner is verified.',
                      style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                ],
                if (cycle != null && stage == 'counting')
                  const AppCard(child: Text('Voting has closed. The result is being verified and will be announced soon.')),
                if (cycle != null && stage == 'published') ...[
                  AppCard(
                    color: AppColors.surfaceGreen,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('The winner has been announced', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      if (cycle['valid_votes'] != null) Text('Final valid votes: ${cycle['valid_votes']}'),
                    ]),
                  ),
                ],
                if (cycle != null) ...[
                  const SizedBox(height: 16),
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Eligibility and judging criteria', style: TextStyle(fontWeight: FontWeight.w700)),
                      children: [Align(alignment: Alignment.centerLeft, child: Text('${cycle['criteria']}', style: const TextStyle(height: 1.45)))],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                SecondaryButton(label: 'Hall of Fame', onPressed: () => context.push('/explore/hall')),
                const SizedBox(height: 12),
                const Text(
                  'Campus Star is free to enter and to vote. One vote per verified student, no live counts. Nominations need your consent to show your name and photo.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.cycle, required this.stage});

  final Map? cycle;
  final String? stage;

  @override
  Widget build(BuildContext context) {
    String title = 'No contest right now';
    String sub = 'A new Campus Star week will be announced soon.';
    if (cycle != null) {
      title = 'Campus Star: ${cycle!['week_label']}';
      switch (stage) {
        case 'applications':
          title = 'Nominations are open';
          sub = 'Closes ${_when(cycle!['apps_close_at'])}';
          break;
        case 'review':
          title = 'Choosing contestants';
          sub = 'Voting opens ${_when(cycle!['voting_opens_at'])}';
          break;
        case 'voting':
          title = 'Voting is open';
          sub = 'Closes ${_when(cycle!['voting_closes_at'])}';
          break;
        case 'counting':
          title = 'Verifying the result';
          sub = 'The winner will be announced soon.';
          break;
        case 'published':
          title = 'Winner announced';
          sub = cycle!['week_label'] as String;
          break;
      }
    }
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primaryDark], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(children: [
        const ConnectMark(size: 54),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('CAMPUS STAR', style: TextStyle(color: Color(0xFFFFC83D), fontWeight: FontWeight.w800, letterSpacing: 1.2, fontSize: 12)),
            Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20)),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 13)),
          ]),
        ),
      ]),
    );
  }
}

class _MyApplication extends StatelessWidget {
  const _MyApplication({required this.app, required this.onWithdraw});

  final Map app;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    final status = app['status'] as String;
    final label = {
      'pending': 'Waiting for admin review',
      'approved': 'You are a contestant',
      'rejected': 'Not approved this week',
      'withdrawn': 'You withdrew this nomination',
    }[status] ?? status;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Your nomination', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 15)),
        if (app['note'] != null) Text('Note: ${app['note']}', style: const TextStyle(color: AppColors.textSecondary)),
        if (status == 'pending' || status == 'approved') ...[
          const SizedBox(height: 10),
          SecondaryButton(label: 'Withdraw my nomination', color: AppColors.error, onPressed: onWithdraw),
        ],
      ]),
    );
  }
}

class _ContestantCard extends StatelessWidget {
  const _ContestantCard({required this.c, required this.canVote, required this.onVote, this.note});

  final Json c;
  final bool canVote;
  final VoidCallback onVote;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        StarPhoto(bucket: 'connect-star-photos', path: c['photo_path'] as String?, height: 260, width: double.infinity, radius: 20),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${c['full_name']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text([if (c['department'] != null) c['department'], if (c['faculty'] != null) c['faculty']].join(' · '),
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Text('${c['reason']}', style: const TextStyle(height: 1.4)),
            const SizedBox(height: 12),
            if (note != null)
              Text(note!, style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600))
            else
              PrimaryButton(label: 'Vote', icon: Icons.how_to_vote_rounded, onPressed: canVote ? onVote : null),
          ]),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ apply

class StarApplyScreen extends ConsumerStatefulWidget {
  const StarApplyScreen({super.key});

  @override
  ConsumerState<StarApplyScreen> createState() => _StarApplyState();
}

class _StarApplyState extends ConsumerState<StarApplyScreen> {
  final _reason = TextEditingController();
  String? _photoLocal;
  bool _consent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit(String cycleId) async {
    if (_photoLocal == null) {
      setState(() => _error = 'Add your photo.');
      return;
    }
    final text = _reason.text.trim();
    if (text.length < 20) {
      setState(() => _error = 'Write at least 20 characters about why you deserve recognition.');
      return;
    }
    if (!_consent) {
      setState(() => _error = 'You must agree to the display of your name and photo.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(starRepositoryProvider);
      final path = await repo.uploadPhoto('connect-star-photos', _photoLocal!);
      await repo.apply(cycleId, path, text);
      ref.invalidate(starCurrentProvider);
      if (mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nomination sent. Admins will review it.')));
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = ref.watch(starCurrentProvider);
    final cycle = cur.valueOrNull?['cycle'] as Map?;
    return Scaffold(
      appBar: AppBar(title: const Text('Nominate myself')),
      body: cycle == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Campus Star ${cycle['week_label']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                const Text('Your name, faculty and department are taken from your profile.',
                    style: TextStyle(color: AppColors.textSecondary)),
                const SizedBox(height: 16),
                AppCard(
                  child: Row(children: [
                    SizedBox(
                      width: 84,
                      height: 84,
                      child: _photoLocal == null
                          ? Container(
                              decoration: BoxDecoration(color: AppColors.surfaceGreen, borderRadius: BorderRadius.circular(14)),
                              child: const Icon(Icons.add_a_photo_outlined, color: AppColors.primary, size: 30))
                          : ClipRRect(borderRadius: BorderRadius.circular(14), child: _LocalImage(path: _photoLocal!)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: SecondaryButton(
                        label: _photoLocal == null ? 'Choose your photo' : 'Change photo',
                        onPressed: _busy
                            ? null
                            : () async {
                                final f = await StarRepository.pickPhoto();
                                if (f != null) setState(() => _photoLocal = f.path);
                              },
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _reason,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Why do you deserve recognition?', alignLabelWithHint: true),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: AppColors.primary,
                  value: _consent,
                  onChanged: (v) => setState(() => _consent = v ?? false),
                  title: const Text(
                    'I agree that my name, photograph, faculty, department and reason may be shown to verified students during voting, and to everyone if I win. I can withdraw this consent at any time.',
                    style: TextStyle(fontSize: 13, height: 1.4),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 6),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 14),
                PrimaryButton(label: 'Send nomination', loading: _busy, onPressed: () => _submit(cycle['id'] as String)),
              ]),
            ),
    );
  }
}

class _LocalImage extends StatelessWidget {
  const _LocalImage({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) => Image.file(File(path), fit: BoxFit.cover, cacheWidth: 300);
}

// ------------------------------------------------------------------ Hall of Fame

class HallListScreen extends ConsumerWidget {
  const HallListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(hallListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Hall of Fame')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(hallListProvider),
        child: list.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [
            SizedBox(height: 420, child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(hallListProvider))),
          ]),
          data: (items) => items.isEmpty
              ? ListView(children: const [
                  SizedBox(height: 420, child: EmptyState(icon: Icons.emoji_events_outlined,
                      title: 'No winners yet', message: 'Campus Star winners will appear here.')),
                ])
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final w = items[i];
                    return AppCard(
                      padding: const EdgeInsets.all(12),
                      onTap: () => context.push('/explore/hall/${w['id']}'),
                      child: Row(children: [
                        StarPhoto(bucket: 'connect-hall', path: w['photo_path'] as String?, width: 76, height: 76, radius: 16),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${w['week_label']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                            Text('${w['full_name']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                            Text([if (w['department'] != null) w['department'], if (w['faculty'] != null) w['faculty']].join(' · '),
                                maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                          ]),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ]),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class HallDetailScreen extends ConsumerWidget {
  const HallDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(hallEntryProvider(id));
    final repo = ref.read(starRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Campus Star winner')),
      body: entry.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(hallEntryProvider(id))),
        data: (w) {
          if (w == null) {
            return const EmptyState(icon: Icons.emoji_events_outlined, title: 'Not available',
                message: 'This entry is no longer on display.');
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              StarPhoto(bucket: 'connect-hall', path: w['photo_path'] as String?, height: 340, width: double.infinity, radius: 22),
              const SizedBox(height: 16),
              Text('${w['week_label']}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
              Text('${w['full_name']}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              Text([if (w['department'] != null) w['department'], if (w['faculty'] != null) w['faculty']].join(' · '),
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 15)),
              if (w['valid_votes'] != null) ...[
                const SizedBox(height: 8),
                Text('Won with ${w['valid_votes']} valid votes', style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
              if (w['bio'] != null) ...[
                const SizedBox(height: 14),
                Text('${w['bio']}', style: const TextStyle(fontSize: 15.5, height: 1.5)),
              ],
              if (w['is_me'] == true) ...[
                const SizedBox(height: 24),
                const Text('Your privacy', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 8),
                SecondaryButton(
                  label: 'Withdraw my consent (hide my entry)',
                  color: AppColors.error,
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Hide your entry?'),
                        content: const Text('Your name, photo and details will be removed from the Hall of Fame and the launch screen at once. Your photo will be deleted.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Hide it')),
                        ],
                      ),
                    );
                    if (ok != true || !context.mounted) return;
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await repo.withdrawWinnerConsent(id);
                      ref.invalidate(hallListProvider);
                      ref.invalidate(starBannerProvider);
                      ref.invalidate(hallEntryProvider(id));
                      messenger.showSnackBar(const SnackBar(content: Text('Your entry has been hidden.')));
                    } catch (e) {
                      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
                    }
                  },
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Ask to delete my data',
                  onPressed: () async {
                    final note = TextEditingController();
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Request deletion'),
                        content: Column(mainAxisSize: MainAxisSize.min, children: [
                          const Text('A Super Admin will respond within 30 days. Records the law requires us to keep, such as the prize payment, stay without your photo or biography.'),
                          const SizedBox(height: 10),
                          TextField(controller: note, decoration: const InputDecoration(labelText: 'Note (optional)')),
                        ]),
                        actions: [
                          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Send request')),
                        ],
                      ),
                    );
                    if (ok != true || !context.mounted) return;
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await repo.privacyRequest('delete_data', 'hall_entry', id, note.text.trim().isEmpty ? null : note.text.trim());
                      messenger.showSnackBar(const SnackBar(content: Text('Request sent.')));
                    } catch (e) {
                      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
                    }
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ Home banner + launch spotlight

class StarWinnerBanner extends ConsumerWidget {
  const StarWinnerBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.watch(starBannerProvider).valueOrNull;
    if (b == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/explore/hall/${b['id']}'),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primaryDark]),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(children: [
            StarPhoto(bucket: 'connect-hall', path: b['photo_path'] as String?, width: 68, height: 68, circle: true),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('CAMPUS STAR WINNER', style: TextStyle(color: Color(0xFFFFC83D), fontWeight: FontWeight.w800, fontSize: 11.5, letterSpacing: 1)),
                Text('${b['full_name']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
                Text('${b['week_label']} · tap to see the Hall of Fame entry',
                    style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 12.5)),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white),
          ]),
        ),
      ),
    );
  }
}

bool _launchHandledThisSession = false;

/// Invisible widget placed on Home. Once per app session it shows the winner
/// spotlight (server decides: once a day, 7 days, respects the skip setting),
/// then the Friday invitation. Advertising stays in Batch 8 and is not shown here.
class StarLaunchHost extends ConsumerStatefulWidget {
  const StarLaunchHost({super.key});

  @override
  ConsumerState<StarLaunchHost> createState() => _StarLaunchHostState();
}

class _StarLaunchHostState extends ConsumerState<StarLaunchHost> {
  @override
  void initState() {
    super.initState();
    if (!_launchHandledThisSession) {
      _launchHandledThisSession = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _run());
    }
  }

  Future<void> _run() async {
    final repo = ref.read(starRepositoryProvider);
    try {
      final launch = await repo.launch();
      final winner = launch['winner'] as Map?;
      final adRow = launch['ad'] as Map?;
      if (winner == null && adRow != null && mounted) {
        // one launch item per app opening: an ad is only offered when there is no winner to show
        final ad = Map<String, dynamic>.from(adRow);
        await showDialog<void>(
          context: context,
          builder: (ctx) => _AdLaunchDialog(ad: ad, repo: repo),
        );
      }
      if (winner != null && mounted) {
        final w = Map<String, dynamic>.from(winner);
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => Dialog.fullscreen(child: _SpotlightView(w: w, repo: repo)),
        );
        try {
          await repo.launchSeen(w['id'] as String);
        } catch (_) {}
      }
    } catch (_) {}
    try {
      if (!mounted) return;
      final cur = await repo.current();
      final cycle = cur['cycle'] as Map?;
      if (cycle != null && cur['show_friday_popup'] == true && mounted) {
        final go = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Campus Star is open'),
            content: const Text('Nominate yourself this week. It is free, voluntary and you can withdraw any time.'),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Not now')),
              FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('See details')),
            ],
          ),
        );
        try {
          await repo.popupSeen(cycle['id'] as String);
        } catch (_) {}
        if (go == true && mounted) context.push('/explore/campus-star');
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _SpotlightView extends StatelessWidget {
  const _SpotlightView({required this.w, required this.repo});

  final Json w;
  final StarRepository repo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryDark,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const ConnectLogo(light: true, size: 30),
              IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded, color: Colors.white)),
            ]),
            const Spacer(),
            const Text('CAMPUS STAR WINNER', style: TextStyle(color: Color(0xFFFFC83D), fontWeight: FontWeight.w800, letterSpacing: 1.6)),
            const SizedBox(height: 14),
            StarPhoto(bucket: 'connect-hall', path: w['photo_path'] as String?, width: 240, height: 240, circle: true),
            const SizedBox(height: 18),
            Text('${w['full_name']}', textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text([if (w['department'] != null) w['department'], if (w['faculty'] != null) w['faculty']].join(' · '),
                textAlign: TextAlign.center, style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 15)),
            const SizedBox(height: 4),
            Text('${w['week_label']}', style: const TextStyle(color: Color(0xFFFFC83D), fontWeight: FontWeight.w700)),
            if (w['bio'] != null) ...[
              const SizedBox(height: 12),
              Text('${w['bio']}', textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xDDFFFFFF), height: 1.4)),
            ],
            const Spacer(),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primaryDark,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () {
                final id = w['id'];
                Navigator.of(context).pop();
                GoRouter.of(context).push('/explore/hall/$id');
              },
              child: const Text('See the Hall of Fame entry', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            TextButton(
              onPressed: () async {
                try {
                  await repo.setSpotlight(false);
                } catch (_) {}
                if (context.mounted) Navigator.of(context).pop();
              },
              child: const Text("Don't show this at launch", style: TextStyle(color: Color(0xCCFFFFFF))),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Launch-time advertisement from Batch 8. Shown only when there is no winner spotlight.
class _AdLaunchDialog extends StatefulWidget {
  const _AdLaunchDialog({required this.ad, required this.repo});

  final Json ad;
  final StarRepository repo;

  @override
  State<_AdLaunchDialog> createState() => _AdLaunchDialogState();
}

class _AdLaunchDialogState extends State<_AdLaunchDialog> {
  @override
  void initState() {
    super.initState();
    widget.repo.adRecord(widget.ad, 'impression');
  }

  Future<void> _open() async {
    final link = widget.ad['cta_link'] as String?;
    await widget.repo.adRecord(widget.ad, 'click');
    if (!mounted) return;
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    if (link == null || link.isEmpty) return;
    if (link.startsWith('/')) {
      router.push(link);
    } else if (link.startsWith('https://')) {
      await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    final hasLink = (ad['cta_link'] as String?)?.isNotEmpty ?? false;
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (ad['image_path'] != null)
            StarPhoto(bucket: 'connect-biz-public', path: ad['image_path'] as String?, height: 200, width: double.infinity, radius: 0, icon: Icons.campaign_rounded),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('SPONSORED', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: AppColors.textSecondary)),
              const SizedBox(height: 4),
              Text('${ad['title'] ?? ''}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              if (ad['body'] != null) ...[
                const SizedBox(height: 6),
                Text('${ad['body']}', style: const TextStyle(height: 1.4)),
              ],
              const SizedBox(height: 14),
              if (hasLink)
                PrimaryButton(label: '${ad['cta_label'] ?? 'Learn more'}', onPressed: _open),
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Switch for Settings: show or skip the launch spotlight.
class SpotlightSetting extends ConsumerWidget {
  const SpotlightSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(spotlightPrefProvider).valueOrNull ?? true;
    return SwitchListTile(
      activeColor: AppColors.primary,
      title: const Text('Winner spotlight at launch', style: TextStyle(fontWeight: FontWeight.w700)),
      subtitle: const Text('Show the Campus Star winner once a day for a week. The Home banner stays.'),
      value: v,
      onChanged: (x) async {
        try {
          await ref.read(starRepositoryProvider).setSpotlight(x);
          ref.invalidate(spotlightPrefProvider);
        } catch (e) {
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
        }
      },
    );
  }
}
