import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import 'elections_models.dart';
import 'elections_repository.dart';
import 'elections_widgets.dart';

class ElectionsScreen extends ConsumerWidget {
  const ElectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(electionsProvider);
    final isAdmin = ref.watch(isAdminProvider);
    final committees = ref.watch(myCommitteesProvider).valueOrNull ?? const <Committee>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Elections'),
        actions: [
          if (committees.isNotEmpty)
            IconButton(
              tooltip: 'Committee panel',
              icon: const Icon(Icons.how_to_vote_rounded),
              onPressed: () => context.push('/explore/elections/committee'),
            ),
          if (isAdmin)
            IconButton(
              tooltip: 'Electoral committees',
              icon: const Icon(Icons.admin_panel_settings_outlined),
              onPressed: () => context.push('/explore/elections/committees'),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref.invalidate(electionsProvider);
          ref.invalidate(myCommitteesProvider);
        },
        child: items.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [
            SizedBox(
              height: 420,
              child: ErrorState(
                message: friendlyError(e),
                onRetry: () => ref.invalidate(electionsProvider),
              ),
            ),
          ]),
          data: (list) {
            if (list.isEmpty) {
              return ListView(children: const [
                SizedBox(
                  height: 420,
                  child: EmptyState(
                    icon: Icons.how_to_vote_outlined,
                    title: 'No elections for you right now',
                    message: 'Official elections appear here when you are on a voter register, and published results are visible to everyone.',
                  ),
                ),
              ]);
            }
            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _ElectionTile(election: list[i]),
            );
          },
        ),
      ),
    );
  }
}

class _ElectionTile extends StatelessWidget {
  const _ElectionTile({required this.election});

  final Election election;

  @override
  Widget build(BuildContext context) {
    final e = election;
    String line;
    switch (e.status) {
      case 'announced':
        line = 'Applications close ${formatDate(e.applicationsCloseAt)}';
        break;
      case 'voting':
        line = 'Voting closes ${formatDateTime(e.votingClosesAt)}';
        break;
      case 'provisional':
      case 'final':
        line = 'Results published';
        break;
      default:
        line = 'Voting ${formatDate(e.votingOpensAt)}';
    }
    return AppCard(
      onTap: () => context.push('/explore/elections/e/${e.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusChip.forStatus(e.status, e.statusLabel),
              const SizedBox(width: 8),
              Text(e.levelLabel,
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 8),
          Text(e.title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
          if (e.scopeLabel != null)
            Text(e.scopeLabel!, style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          Text(line,
              style: const TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primaryDark)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ detail

class ElectionDetailScreen extends ConsumerWidget {
  const ElectionDetailScreen({super.key, required this.electionId});

  final String electionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(electionProvider(electionId));
    return Scaffold(
      appBar: AppBar(title: const Text('Election')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(electionProvider(electionId)),
        ),
        data: (e) {
          if (e == null) {
            return const EmptyState(
              icon: Icons.how_to_vote_outlined,
              title: 'Election not available',
              message: 'It may not be open to you.',
            );
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              ref.invalidate(electionProvider(electionId));
              ref.invalidate(candidatesProvider(electionId));
              ref.invalidate(publicResultsProvider(electionId));
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                _HeaderCard(e: e),
                const SizedBox(height: 14),
                _Actions(e: e),
                const SizedBox(height: 18),
                _Timeline(e: e),
                if (e.resultsPublished) ...[
                  const SizedBox(height: 20),
                  _ResultsSection(e: e),
                ],
                const SizedBox(height: 20),
                _CandidatesSection(e: e),
                const SizedBox(height: 20),
                _MyComplaints(e: e),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.e});

  final Election e;

  String get _message {
    switch (e.status) {
      case 'announced':
        return 'Candidate applications close ${formatDateTime(e.applicationsCloseAt)}. Voting opens ${formatDateTime(e.votingOpensAt)}.';
      case 'voting':
        return 'Voting is open until ${formatDateTime(e.votingClosesAt)}.';
      case 'closed':
        return 'Voting has ended. The electoral committee is counting and verifying the results.';
      case 'provisional':
        return e.disputeOpen
            ? 'Provisional results. Complaints are accepted until ${formatDateTime(e.disputeEndsAt!)}.'
            : 'Provisional results. The dispute period has ended and the committee is finalising.';
      case 'final':
        return 'These results are final.';
      case 'cancelled':
        return 'This election was cancelled.';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            StatusChip.forStatus(e.status, e.statusLabel),
            const SizedBox(width: 8),
            Text(e.levelLabel,
                style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          ]),
          const SizedBox(height: 10),
          Text(e.title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          if (e.scopeLabel != null)
            Text(e.scopeLabel!, style: const TextStyle(color: AppColors.textSecondary)),
          if (e.description != null) ...[
            const SizedBox(height: 8),
            Text(e.description!, style: const TextStyle(height: 1.4)),
          ],
          if (_message.isNotEmpty) ...[
            const SizedBox(height: 12),
            InfoBanner(_message, warn: e.status == 'closed'),
          ],
        ],
      ),
    );
  }
}

class _Actions extends ConsumerWidget {
  const _Actions({required this.e});

  final Election e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cands = ref.watch(candidatesProvider(e.id)).valueOrNull ?? const <Candidate>[];
    final mine = cands.where((c) => c.isMine).toList();
    final applyOpen = e.status == 'announced' && DateTime.now().isBefore(e.applicationsCloseAt);
    final canComplain = e.status == 'voting' || e.status == 'closed' || e.disputeOpen;

    return Column(
      children: [
        if (e.canMonitor) ...[
          SecondaryButton(
            label: e.canManage ? 'Open committee panel' : 'Monitor this election',
            onPressed: () => context.push('/explore/elections/committee/manage/${e.id}'),
          ),
          const SizedBox(height: 10),
        ],
        if (applyOpen && e.iAmEligible && mine.isEmpty) ...[
          PrimaryButton(
            label: 'Apply as a candidate',
            icon: Icons.how_to_reg_rounded,
            onPressed: () async {
              await context.push('/explore/elections/e/${e.id}/apply');
              ref.invalidate(candidatesProvider(e.id));
            },
          ),
          const SizedBox(height: 10),
        ],
        if (e.votingWindowOpen && e.iAmEligible && !e.iHaveVoted) ...[
          PrimaryButton(
            label: 'Vote now',
            icon: Icons.how_to_vote_rounded,
            onPressed: () async {
              await context.push('/explore/elections/e/${e.id}/vote');
              ref.invalidate(electionProvider(e.id));
            },
          ),
          const SizedBox(height: 10),
        ],
        if (e.iHaveVoted)
          const InfoBanner('You have voted. Your vote is secret and cannot be linked to you.',
              icon: Icons.verified_rounded),
        if (!e.iAmEligible && (e.status == 'announced' || e.status == 'voting'))
          const InfoBanner(
              'You are not on the voter register for this election. Contact the electoral committee if you think this is a mistake.',
              warn: true),
        if (canComplain) ...[
          const SizedBox(height: 10),
          SecondaryButton(
            label: 'Submit a complaint',
            onPressed: () async {
              await context.push('/explore/elections/e/${e.id}/complaint');
              ref.invalidate(myComplaintsProvider(e.id));
            },
          ),
        ],
      ],
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.e});

  final Election e;

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String label, DateTime d) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
            Text(formatDateTime(d),
                style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          ]),
        );
    return AppCard(
      child: Column(children: [
        row(Icons.edit_note_rounded, 'Applications close', e.applicationsCloseAt),
        row(Icons.play_circle_outline_rounded, 'Voting opens', e.votingOpensAt),
        row(Icons.stop_circle_outlined, 'Voting closes', e.votingClosesAt),
        if (e.disputeEndsAt != null) row(Icons.gavel_rounded, 'Dispute period ends', e.disputeEndsAt!),
      ]),
    );
  }
}

class _CandidatesSection extends ConsumerWidget {
  const _CandidatesSection({required this.e});

  final Election e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cands = ref.watch(candidatesProvider(e.id));
    final positions = ref.watch(positionsProvider(e.id)).valueOrNull ?? const <ElectionPosition>[];
    return cands.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Text(friendlyError(err)),
      data: (list) {
        final mine = list.where((c) => c.isMine && c.status != 'approved').toList();
        final approved = list.where((c) => c.status == 'approved').toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final c in mine) ...[
              _MyApplication(candidate: c, election: e),
              const SizedBox(height: 10),
            ],
            const Text('Candidates',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (approved.isEmpty)
              const Text('No approved candidates yet.',
                  style: TextStyle(color: AppColors.textSecondary)),
            for (final p in positions)
              if (approved.any((c) => c.positionId == p.id)) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 8),
                  child: Text(p.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
                ),
                for (final c in approved.where((c) => c.positionId == p.id)) ...[
                  _CandidateTile(candidate: c),
                  const SizedBox(height: 8),
                ],
              ],
          ],
        );
      },
    );
  }
}

class _MyApplication extends ConsumerWidget {
  const _MyApplication({required this.candidate, required this.election});

  final Candidate candidate;
  final Election election;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = candidate;
    final text = {
          'pending': 'Your application is waiting for the committee to review it.',
          'rejected': 'Your application was not approved.${c.reviewNote == null ? '' : ' Reason: ${c.reviewNote}'}',
          'withdrawn': 'You withdrew your application.',
        }[c.status] ??
        'Application status: ${c.status}';
    return Column(children: [
      InfoBanner(text, icon: Icons.how_to_reg_rounded, warn: c.status == 'rejected'),
      if (c.status == 'pending' && election.status == 'announced')
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              try {
                await ref.read(electionsRepositoryProvider).withdraw(c.id);
                ref.invalidate(candidatesProvider(election.id));
              } catch (err) {
                messenger.showSnackBar(SnackBar(content: Text(friendlyError(err))));
              }
            },
            child: const Text('Withdraw application'),
          ),
        ),
    ]);
  }
}

class _CandidateTile extends StatelessWidget {
  const _CandidateTile({required this.candidate});

  final Candidate candidate;

  @override
  Widget build(BuildContext context) {
    final c = candidate;
    return AppCard(
      padding: const EdgeInsets.all(12),
      onTap: () => showCandidateSheet(context, c),
      child: Row(children: [
        CandidateAvatar(path: c.photoPath, name: c.fullName, radius: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.fullName, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text([if (c.department != null) c.department!, if (c.faculty != null) c.faculty!].join(' · '),
                style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            const Text('Tap to read the manifesto',
                style: TextStyle(fontSize: 12, color: AppColors.primary)),
          ]),
        ),
      ]),
    );
  }
}

void showCandidateSheet(BuildContext context, Candidate c) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CandidateAvatar(path: c.photoPath, name: c.fullName, radius: 34),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.fullName, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  Text([if (c.department != null) c.department!, if (c.faculty != null) c.faculty!].join(' · '),
                      style: const TextStyle(color: AppColors.textSecondary)),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            const Text('Manifesto', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(c.manifesto, style: const TextStyle(fontSize: 15, height: 1.5)),
          ]),
        ),
      ),
    ),
  );
}

class _ResultsSection extends ConsumerWidget {
  const _ResultsSection({required this.e});

  final Election e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final res = ref.watch(publicResultsProvider(e.id));
    final turnoutPct = (e.eligibleCount ?? 0) == 0
        ? '0'
        : ((e.turnout ?? 0) * 100 / e.eligibleCount!).toStringAsFixed(1);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(e.status == 'final' ? 'Final results' : 'Provisional results',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      AppCard(
        child: Row(children: [
          _Stat('Turnout', '$turnoutPct%', '${e.turnout ?? 0} of ${e.eligibleCount ?? 0}'),
          _Stat('Valid votes', '${e.validVotes ?? 0}', ''),
          _Stat('Abstained', '${e.abstentions ?? 0}', ''),
        ]),
      ),
      const SizedBox(height: 10),
      res.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Text(friendlyError(err)),
        data: (rows) {
          final groups = <String, List<ResultRow>>{};
          for (final r in rows) {
            groups.putIfAbsent(r.positionTitle, () => []).add(r);
          }
          return Column(children: [
            for (final g in groups.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(g.key, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                    const SizedBox(height: 8),
                    for (final r in g.value)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(children: [
                          CandidateAvatar(path: r.photoPath, name: r.candidateName, radius: 18),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(r.candidateName,
                                style: TextStyle(
                                    fontWeight: r.isWinner ? FontWeight.w800 : FontWeight.w500)),
                          ),
                          if (r.isWinner)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: StatusChip(r.isTie ? 'Tie' : 'Winner',
                                  color: r.isTie ? const Color(0xFF93370D) : Colors.white,
                                  background: r.isTie ? const Color(0xFFFEF0C7) : AppColors.primary),
                            ),
                          Text('${r.votes}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        ]),
                      ),
                  ]),
                ),
              ),
          ]);
        },
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.sub);

  final String label;
  final String value;
  final String sub;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(children: [
        Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        if (sub.isNotEmpty)
          Text(sub, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
      ]),
    );
  }
}

class _MyComplaints extends ConsumerWidget {
  const _MyComplaints({required this.e});

  final Election e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(myComplaintsProvider(e.id)).valueOrNull ?? const <Complaint>[];
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Your complaints', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      for (final c in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(c.subject, style: const TextStyle(fontWeight: FontWeight.w700))),
                StatusChip(c.status),
              ]),
              if (c.resolutionNote != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Committee: ${c.resolutionNote}',
                      style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                ),
            ]),
          ),
        ),
    ]);
  }
}
