import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import 'elections_models.dart';
import 'elections_repository.dart';
import 'elections_screens.dart';
import 'elections_widgets.dart';

Future<String?> _askText(BuildContext context, String title, String label, {int minLen = 5, bool optional = false}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        minLines: 1,
        maxLines: 4,
        decoration: InputDecoration(labelText: label),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final t = c.text.trim();
            if (!optional && t.length < minLen) return;
            Navigator.of(ctx).pop(t);
          },
          child: const Text('Confirm'),
        ),
      ],
    ),
  );
}

Future<bool> _confirm(BuildContext context, String title, String message) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Yes, continue')),
      ],
    ),
  );
  return ok == true;
}

class ElectionManageScreen extends ConsumerWidget {
  const ElectionManageScreen({super.key, required this.electionId});

  final String electionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(electionProvider(electionId));
    return async.when(
      loading: () => Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(electionProvider(electionId))),
      ),
      data: (e) {
        if (e == null || !e.canMonitor) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'Not available',
              message: 'Only the electoral committee and administrators can open this panel.',
            ),
          );
        }
        final manage = e.canManage;
        final tabs = [
          const Tab(text: 'Overview'),
          if (manage) ...const [Tab(text: 'Register'), Tab(text: 'Candidates'), Tab(text: 'Count'), Tab(text: 'Complaints')],
          const Tab(text: 'Audit'),
        ];
        final views = <Widget>[
          _OverviewTab(e: e),
          if (manage) ...[
            _RegisterTab(e: e),
            _CandidatesTab(e: e),
            _CountTab(e: e),
            _ComplaintsTab(e: e),
          ],
          _AuditTab(e: e),
        ];
        return DefaultTabController(
          length: tabs.length,
          child: Scaffold(
            appBar: AppBar(
              title: Text(manage ? 'Manage election' : 'Monitor election'),
              bottom: TabBar(
                isScrollable: true,
                labelColor: AppColors.primaryDark,
                indicatorColor: AppColors.primary,
                tabs: tabs,
              ),
            ),
            body: TabBarView(children: views),
          ),
        );
      },
    );
  }
}

void _refreshAll(WidgetRef ref, String id) {
  ref.invalidate(electionProvider(id));
  ref.invalidate(electionsProvider);
  ref.invalidate(statsProvider(id));
  ref.invalidate(auditProvider(id));
  ref.invalidate(positionsProvider(id));
  ref.invalidate(candidatesProvider(id));
  ref.invalidate(registerProvider(id));
  ref.invalidate(complaintsProvider(id));
  ref.invalidate(tallyProvider(id));
  ref.invalidate(publicResultsProvider(id));
}

Future<void> _run(BuildContext context, WidgetRef ref, String id, Future<void> Function() job, String done) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await job();
    _refreshAll(ref, id);
    messenger.showSnackBar(SnackBar(content: Text(done)));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
  }
}

// ------------------------------------------------------------------ overview

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({required this.e});

  final Election e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(electionsRepositoryProvider);
    final stats = ref.watch(statsProvider(e.id));
    final positions = ref.watch(positionsProvider(e.id)).valueOrNull ?? const <ElectionPosition>[];
    final manage = e.canManage;

    Widget action(String label, VoidCallback onTap, {bool danger = false, bool secondary = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: secondary || danger
              ? SecondaryButton(label: label, onPressed: onTap, color: danger ? AppColors.error : AppColors.primary)
              : PrimaryButton(label: label, onPressed: onTap),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            StatusChip.forStatus(e.status, e.statusLabel),
            const SizedBox(height: 8),
            Text(e.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            Text('${e.levelLabel}${e.scopeLabel == null ? '' : ' · ${e.scopeLabel}'}',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 10),
            Text('Applications close: ${formatDateTime(e.applicationsCloseAt)}'),
            Text('Voting: ${formatDateTime(e.votingOpensAt)} to ${formatDateTime(e.votingClosesAt)}'),
            if (e.disputeEndsAt != null) Text('Dispute period ends: ${formatDateTime(e.disputeEndsAt!)}'),
          ]),
        ),
        const SizedBox(height: 12),
        stats.when(
          loading: () => const SizedBox(height: 60, child: Center(child: CircularProgressIndicator())),
          error: (err, _) => Text(friendlyError(err)),
          data: (s) => AppCard(
            child: Column(children: [
              Row(children: [
                _Num('Registered', '${s.eligible}'),
                _Num('Voted', '${s.voters}'),
                _Num('Turnout', s.eligible == 0 ? '0%' : '${(s.voters * 100 / s.eligible).toStringAsFixed(0)}%'),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                _Num('Candidates', '${s.approved}'),
                _Num('Pending', '${s.pending}'),
                _Num('Open complaints', '${s.openComplaints}'),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        const Text('Positions', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (positions.isEmpty)
          const Text('No positions yet.', style: TextStyle(color: AppColors.textSecondary)),
        for (final p in positions)
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(children: [
              Expanded(child: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w700))),
              if (manage && e.status == 'draft')
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                  onPressed: () => _run(context, ref, e.id, () => repo.removePosition(p.id), 'Position removed.'),
                ),
            ]),
          ),
        if (manage && e.status == 'draft')
          TextButton.icon(
            onPressed: () async {
              final t = await _askText(context, 'Add a position', 'Position title (e.g. Course Representative)', minLen: 2);
              if (t != null && context.mounted) {
                await _run(context, ref, e.id, () => repo.addPosition(e.id, t), 'Position added.');
              }
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add position'),
          ),
        if (manage) ...[
          const SizedBox(height: 18),
          const Text('Actions', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (e.status == 'draft' || e.status == 'announced')
            action('Edit dates and details', () async {
              await context.push('/explore/elections/committee/edit', extra: e);
              _refreshAll(ref, e.id);
            }, secondary: true),
          if (e.status == 'draft')
            action('Announce election', () async {
              if (await _confirm(context, 'Announce this election?',
                  'Students on the register will be notified and can apply as candidates. Positions can no longer be changed.') &&
                  context.mounted) {
                await _run(context, ref, e.id, () => repo.action(e.id, 'announce'), 'Election announced.');
              }
            }),
          if (e.status == 'announced')
            action('Open voting', () async {
              if (await _confirm(context, 'Open voting?',
                  'All applications must be reviewed and every position needs an approved candidate. Voters will be notified.') &&
                  context.mounted) {
                await _run(context, ref, e.id, () => repo.action(e.id, 'open_voting'), 'Voting is open.');
              }
            }),
          if (e.status == 'voting')
            action('Close voting', () async {
              if (await _confirm(context, 'Close voting now?', 'No more votes can be cast after this.') && context.mounted) {
                await _run(context, ref, e.id, () => repo.action(e.id, 'close_voting'), 'Voting closed.');
              }
            }),
          if (e.status == 'closed' && e.isChair)
            action('Approve and publish provisional results', () async {
              if (await _confirm(context, 'Publish provisional results?',
                  'Make sure you have reviewed the Count tab. Winners and vote counts become public and a 48-hour dispute period starts.') &&
                  context.mounted) {
                final note = await _askText(context, 'Note (required only if there is a tie)', 'Note', optional: true);
                if (note != null && context.mounted) {
                  await _run(context, ref, e.id, () => repo.publish(e.id, note.isEmpty ? null : note), 'Provisional results published.');
                }
              }
            }),
          if (e.status == 'closed' && !e.isChair)
            const InfoBanner('Only the committee chair can approve publication of results.'),
          if (e.status == 'provisional' && e.isChair) ...[
            action('Finalize results', () async {
              if (await _confirm(context, 'Finalize results?',
                  'This needs the 48-hour dispute period to be over and every complaint resolved. Winners become representatives.') &&
                  context.mounted) {
                await _run(context, ref, e.id, () => repo.finalize(e.id), 'Results are final.');
              }
            }),
            action('Withdraw results for correction', () async {
              final r = await _askText(context, 'Withdraw provisional results', 'Reason (shown in the audit log)', minLen: 10);
              if (r != null && context.mounted) {
                await _run(context, ref, e.id, () => repo.withdrawResults(e.id, r), 'Results withdrawn. You can recount and publish again.');
              }
            }, danger: true),
          ],
          if (e.status == 'closed' || e.status == 'provisional')
            action('Recount and verify', () async {
              final r = await _askText(context, 'Recount', 'Reason for the recount');
              if (r == null || !context.mounted) return;
              final messenger = ScaffoldMessenger.of(context);
              try {
                final same = await repo.recount(e.id, r);
                _refreshAll(ref, e.id);
                messenger.showSnackBar(SnackBar(
                  content: Text(same
                      ? 'Recount complete. The count matches the published results.'
                      : 'Recount complete. The count differs from the published results. Withdraw and republish.'),
                ));
              } catch (err) {
                messenger.showSnackBar(SnackBar(content: Text(friendlyError(err))));
              }
            }, secondary: true),
          if ((e.status == 'draft' || e.status == 'announced') && e.isChair)
            action('Cancel election', () async {
              if (await _confirm(context, 'Cancel this election?', 'This cannot be undone.') && context.mounted) {
                await _run(context, ref, e.id, () => repo.action(e.id, 'cancel'), 'Election cancelled.');
              }
            }, danger: true),
        ] else
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: InfoBanner(
                'Administrator view: you can monitor activity and the audit trail, but you cannot access ballots, the register or tallies.'),
          ),
      ],
    );
  }
}

class _Num extends StatelessWidget {
  const _Num(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(children: [
        Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      ]),
    );
  }
}

// ------------------------------------------------------------------ register

(List<String>, List<String?>) parseRegister(String text) {
  final matrics = <String>[];
  final names = <String?>[];
  for (final raw in text.split(RegExp(r'[\r\n]+'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final parts = line.split(RegExp(r'[,\t;]'));
    final m = parts.first.trim();
    if (m.isEmpty || m.toLowerCase().contains('matric')) continue;
    matrics.add(m);
    names.add(parts.length > 1 && parts[1].trim().isNotEmpty ? parts[1].trim() : null);
  }
  return (matrics, names);
}

class _RegisterTab extends ConsumerWidget {
  const _RegisterTab({required this.e});

  final Election e;

  Future<void> _add(BuildContext context, WidgetRef ref, String text, String source) async {
    final (m, n) = parseRegister(text);
    if (m.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No matriculation numbers found.')));
      return;
    }
    final repo = ref.read(electionsRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final added = await repo.addRegister(e.id, m, n, source);
      _refreshAll(ref, e.id);
      messenger.showSnackBar(SnackBar(content: Text('$added added (${m.length - added} were already listed or invalid).')));
    } catch (err) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(err))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reg = ref.watch(registerProvider(e.id));
    final editable = e.status == 'draft' || e.status == 'announced' || e.status == 'voting';
    return reg.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorState(message: friendlyError(err), onRetry: () => ref.invalidate(registerProvider(e.id))),
      data: (list) {
        final active = list.where((r) => r.status == 'active').length;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            InfoBanner('$active eligible voters on this election\'s register. Only students whose account matriculation number matches an active entry can vote.'),
            const SizedBox(height: 12),
            if (editable) ...[
              PrimaryButton(
                label: 'Paste a list',
                icon: Icons.content_paste_rounded,
                onPressed: () async {
                  final c = TextEditingController();
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Paste the official list'),
                      content: TextField(
                        controller: c,
                        minLines: 6,
                        maxLines: 10,
                        decoration: const InputDecoration(
                          hintText: 'One per line:\nMATRIC NUMBER, Full name (name optional)',
                        ),
                      ),
                      actions: [
                        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Add to register')),
                      ],
                    ),
                  );
                  if (ok == true && context.mounted) await _add(context, ref, c.text, 'upload');
                },
              ),
              const SizedBox(height: 10),
              SecondaryButton(
                label: 'Upload a .csv or .txt file',
                onPressed: () async {
                  final res = await FilePicker.platform.pickFiles(
                    type: FileType.custom,
                    allowedExtensions: const ['csv', 'txt'],
                    withData: true,
                  );
                  if (res == null || res.files.isEmpty || res.files.single.bytes == null) return;
                  if (!context.mounted) return;
                  await _add(context, ref, String.fromCharCodes(res.files.single.bytes!), 'upload');
                },
              ),
              const SizedBox(height: 10),
              SecondaryButton(
                label: 'Verify and add one student manually',
                onPressed: () async {
                  final m = await _askText(context, 'Add one student', 'Matriculation number', minLen: 3);
                  if (m != null && context.mounted) await _add(context, ref, m, 'manual');
                },
              ),
              const SizedBox(height: 16),
            ],
            const Text('Register', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (list.isEmpty)
              const Text('Nobody on the register yet.', style: TextStyle(color: AppColors.textSecondary)),
            for (final r in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.matric, style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(
                          r.hasAccount
                              ? 'Account: ${r.accountName}${r.fullName != null ? ' (list: ${r.fullName})' : ''}'
                              : (r.fullName ?? 'No CONNECT account yet'),
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                        ),
                        Text(r.source == 'manual' ? 'Added manually' : 'From official list',
                            style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                      ]),
                    ),
                    if (r.status == 'revoked')
                      const StatusChip('Revoked', color: AppColors.error, background: Color(0xFFFEF3F2))
                    else if (editable)
                      TextButton(
                        onPressed: () async {
                          final reason = await _askText(context, 'Remove from register', 'Reason (recorded in the audit log)');
                          if (reason != null && context.mounted) {
                            await _run(context, ref, e.id,
                                () => ref.read(electionsRepositoryProvider).revoke(r.id, reason), 'Removed from the register.');
                          }
                        },
                        child: const Text('Remove'),
                      ),
                  ]),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ------------------------------------------------------------------ candidates

class _CandidatesTab extends ConsumerWidget {
  const _CandidatesTab({required this.e});

  final Election e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cands = ref.watch(candidatesProvider(e.id));
    final positions = ref.watch(positionsProvider(e.id)).valueOrNull ?? const <ElectionPosition>[];
    final repo = ref.read(electionsRepositoryProvider);
    String posName(String id) => positions.where((p) => p.id == id).map((p) => p.title).firstOrNull ?? '';
    return cands.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorState(message: friendlyError(err), onRetry: () => ref.invalidate(candidatesProvider(e.id))),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.how_to_reg_outlined,
            title: 'No applications yet',
            message: 'Students on the register can apply while applications are open.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final c = list[i];
            return AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CandidateAvatar(path: c.photoPath, name: c.fullName, radius: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.fullName, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${posName(c.positionId)} · ${c.matricNo ?? ''}',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                      Text([if (c.department != null) c.department!, if (c.faculty != null) c.faculty!].join(' · '),
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                    ]),
                  ),
                  StatusChip(c.status),
                ]),
                const SizedBox(height: 8),
                Text(
                  c.inRegister == true ? 'On the voter register' : 'NOT on the active voter register',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: c.inRegister == true ? AppColors.primaryDark : AppColors.error,
                  ),
                ),
                if (c.eligibilityInfo != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Eligibility: ${c.eligibilityInfo}', style: const TextStyle(fontSize: 13)),
                  ),
                TextButton(
                  onPressed: () => showCandidateSheet(context, c),
                  child: const Text('Read manifesto'),
                ),
                if (c.status == 'pending' && e.status == 'announced')
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final note = await _askText(context, 'Reject application', 'Reason (the student will see this)');
                          if (note != null && context.mounted) {
                            await _run(context, ref, e.id, () => repo.review(c.id, false, note), 'Application rejected.');
                          }
                        },
                        child: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                        onPressed: () => _run(context, ref, e.id, () => repo.review(c.id, true, null), 'Candidate approved.'),
                        child: const Text('Approve'),
                      ),
                    ),
                  ]),
              ]),
            );
          },
        );
      },
    );
  }
}

// ------------------------------------------------------------------ count

class _CountTab extends ConsumerWidget {
  const _CountTab({required this.e});

  final Election e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!(e.status == 'closed' || e.status == 'provisional' || e.status == 'final')) {
      return const EmptyState(
        icon: Icons.lock_clock_outlined,
        title: 'Counts are hidden',
        message: 'Nobody can see vote counts until voting has closed.',
      );
    }
    final tally = ref.watch(tallyProvider(e.id));
    return tally.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorState(message: friendlyError(err), onRetry: () => ref.invalidate(tallyProvider(e.id))),
      data: (rows) {
        final groups = <String, List<ResultRow>>{};
        for (final r in rows) {
          groups.putIfAbsent(r.positionTitle, () => []).add(r);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            const InfoBanner('Private count for the committee. This is hidden from students until the chair approves publication.'),
            const SizedBox(height: 12),
            for (final g in groups.entries) ...[
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(g.key, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 8),
                  for (final r in g.value)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        Expanded(child: Text(r.candidateName)),
                        Text('${r.votes}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  Builder(builder: (_) {
                    final real = g.value.where((r) => r.candidateId != null).toList();
                    if (real.length < 2) return const SizedBox.shrink();
                    final mx = real.map((r) => r.votes).reduce((a, b) => a > b ? a : b);
                    final tied = real.where((r) => r.votes == mx).length > 1 && mx > 0;
                    return tied
                        ? const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: InfoBanner('There is a tie for first place.', warn: true),
                          )
                        : const SizedBox.shrink();
                  }),
                ]),
              ),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}

// ------------------------------------------------------------------ complaints

class _ComplaintsTab extends ConsumerWidget {
  const _ComplaintsTab({required this.e});

  final Election e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(complaintsProvider(e.id));
    final repo = ref.read(electionsRepositoryProvider);
    return list.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorState(message: friendlyError(err), onRetry: () => ref.invalidate(complaintsProvider(e.id))),
      data: (items) {
        if (items.isEmpty) {
          return const EmptyState(
            icon: Icons.gavel_rounded,
            title: 'No complaints',
            message: 'Complaints filed by students will appear here.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final c = items[i];
            return AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(c.subject, style: const TextStyle(fontWeight: FontWeight.w800))),
                  StatusChip(c.status),
                ]),
                Text('${c.complainantName ?? ''} · ${timeAgo(c.createdAt)}',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                const SizedBox(height: 6),
                Text(c.description, style: const TextStyle(height: 1.35)),
                if (c.resolutionNote != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Resolution: ${c.resolutionNote}',
                        style: const TextStyle(fontSize: 13, color: AppColors.primaryDark)),
                  ),
                Wrap(spacing: 8, children: [
                  if (c.evidencePath != null)
                    TextButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final url = await repo.evidenceUrl(c.evidencePath!);
                          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                        } catch (err) {
                          messenger.showSnackBar(SnackBar(content: Text(friendlyError(err))));
                        }
                      },
                      icon: const Icon(Icons.attach_file_rounded, size: 18),
                      label: const Text('View evidence'),
                    ),
                  if (c.status == 'open')
                    TextButton(
                      onPressed: () => _run(context, ref, e.id, () => repo.updateComplaint(c.id, 'investigating', null), 'Marked as investigating.'),
                      child: const Text('Start investigating'),
                    ),
                  if (c.unresolved)
                    TextButton(
                      onPressed: () async {
                        final status = await showDialog<String>(
                          context: context,
                          builder: (ctx) => SimpleDialog(
                            title: const Text('Resolve complaint'),
                            children: [
                              for (final s in const ['upheld', 'rejected', 'resolved'])
                                SimpleDialogOption(
                                  onPressed: () => Navigator.of(ctx).pop(s),
                                  child: Text(s[0].toUpperCase() + s.substring(1)),
                                ),
                            ],
                          ),
                        );
                        if (status == null || !context.mounted) return;
                        final note = await _askText(context, 'Resolution note', 'Explain your decision (the student will see this)');
                        if (note != null && context.mounted) {
                          await _run(context, ref, e.id, () => repo.updateComplaint(c.id, status, note), 'Complaint updated.');
                        }
                      },
                      child: const Text('Resolve'),
                    ),
                ]),
              ]),
            );
          },
        );
      },
    );
  }
}

// ------------------------------------------------------------------ audit

class _AuditTab extends ConsumerStatefulWidget {
  const _AuditTab({required this.e});

  final Election e;

  @override
  ConsumerState<_AuditTab> createState() => _AuditTabState();
}

class _AuditTabState extends ConsumerState<_AuditTab> {
  bool? _intact;
  bool _checking = false;

  Future<void> _verify() async {
    setState(() => _checking = true);
    try {
      final ok = await ref.read(electionsRepositoryProvider).verifyAudit(widget.e.id);
      if (mounted) setState(() => _intact = ok);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final audit = ref.watch(auditProvider(widget.e.id));
    return audit.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorState(message: friendlyError(err), onRetry: () => ref.invalidate(auditProvider(widget.e.id))),
      data: (list) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          const InfoBanner('Every action is recorded in a chain. Individual votes are never logged, so voters stay anonymous.'),
          const SizedBox(height: 12),
          SecondaryButton(label: _checking ? 'Checking...' : 'Verify the audit chain', onPressed: _checking ? null : _verify),
          if (_intact != null) ...[
            const SizedBox(height: 10),
            InfoBanner(
              _intact! ? 'The audit trail is intact. No record has been altered.' : 'WARNING: the audit chain is broken. Records may have been tampered with.',
              icon: _intact! ? Icons.verified_rounded : Icons.warning_amber_rounded,
              warn: !_intact!,
            ),
          ],
          const SizedBox(height: 14),
          for (final a in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.action.replaceAll('_', ' '), style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('${a.actorName ?? 'System'} · ${formatDateTime(a.createdAt)}',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                  if (a.details != null && a.details!.isNotEmpty)
                    Text(a.details!.entries.map((e) => '${e.key}: ${e.value}').join(', '),
                        style: const TextStyle(fontSize: 12)),
                  Text(a.hash.substring(0, 16),
                      style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary, fontFamily: 'monospace')),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
