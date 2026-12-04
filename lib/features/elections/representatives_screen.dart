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
import '../auth/data/auth_repository.dart';
import '../community/data/community_repository.dart';
import 'elections_models.dart';
import 'elections_repository.dart';
import 'elections_widgets.dart';

class RepresentativesScreen extends ConsumerWidget {
  const RepresentativesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reps = ref.watch(repsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Governance')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(repsProvider),
        child: reps.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [
            SizedBox(
              height: 420,
              child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(repsProvider)),
            ),
          ]),
          data: (list) {
            if (list.isEmpty) {
              return ListView(children: const [
                SizedBox(
                  height: 420,
                  child: EmptyState(
                    icon: Icons.account_balance_outlined,
                    title: 'No representatives yet',
                    message: 'Winners of finalized elections appear here with their manifestos and progress updates.',
                  ),
                ),
              ]);
            }
            final groups = <String, List<Representative>>{};
            for (final r in list) {
              groups.putIfAbsent(electionLevels[r.level] ?? r.level, () => []).add(r);
            }
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                for (final g in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 8),
                    child: Text(g.key, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  ),
                  for (final r in g.value) ...[
                    AppCard(
                      padding: const EdgeInsets.all(12),
                      onTap: () => context.push('/explore/governance/rep/${r.id}', extra: r),
                      child: Row(children: [
                        CandidateAvatar(path: r.photoPath, name: r.fullName, radius: 28),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r.fullName, style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text(r.positionTitle, style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w600)),
                            if (r.scopeLabel != null)
                              Text(r.scopeLabel!, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                          ]),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                      ]),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class RepresentativeDetailScreen extends ConsumerStatefulWidget {
  const RepresentativeDetailScreen({super.key, required this.rep});

  final Representative rep;

  @override
  ConsumerState<RepresentativeDetailScreen> createState() => _RepDetailState();
}

class _RepDetailState extends ConsumerState<RepresentativeDetailScreen> {
  final _body = TextEditingController();
  bool _posting = false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final t = _body.text.trim();
    if (t.length < 5) return;
    setState(() => _posting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(electionsRepositoryProvider).postRepUpdate(widget.rep.id, t);
      _body.clear();
      ref.invalidate(repUpdatesProvider(widget.rep.id));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.rep;
    final me = ref.watch(currentUserIdProvider);
    final isMod = ref.watch(isModeratorProvider);
    final updates = ref.watch(repUpdatesProvider(r.id));
    return Scaffold(
      appBar: AppBar(title: const Text('Representative')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          AppCard(
            child: Column(children: [
              CandidateAvatar(path: r.photoPath, name: r.fullName, radius: 44),
              const SizedBox(height: 10),
              Text(r.fullName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text(r.positionTitle, style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w700)),
              if (r.scopeLabel != null) Text(r.scopeLabel!, style: const TextStyle(color: AppColors.textSecondary)),
              Text('In office since ${formatDate(r.termStart)}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            ]),
          ),
          if (r.manifesto != null) ...[
            const SizedBox(height: 16),
            const Text('Manifesto promises', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            AppCard(child: Text(r.manifesto!, style: const TextStyle(height: 1.5))),
          ],
          const SizedBox(height: 16),
          const Text('Progress updates', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (me == r.userId) ...[
            TextField(
              controller: _body,
              minLines: 2,
              maxLines: 5,
              maxLength: 1000,
              decoration: const InputDecoration(hintText: 'Tell students what you have done...'),
            ),
            PrimaryButton(label: 'Post update', loading: _posting, onPressed: _post),
            const SizedBox(height: 12),
          ],
          updates.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text(friendlyError(e)),
            data: (list) => list.isEmpty
                ? const Text('No updates yet. Students can hold their representative to the manifesto above.',
                    style: TextStyle(color: AppColors.textSecondary))
                : Column(children: [
                    for (final u in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(u.body, style: const TextStyle(height: 1.4)),
                                const SizedBox(height: 4),
                                Text(timeAgo(u.createdAt),
                                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                              ]),
                            ),
                            if (isMod || me == r.userId)
                              IconButton(
                                tooltip: 'Remove',
                                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                                onPressed: () async {
                                  final messenger = ScaffoldMessenger.of(context);
                                  try {
                                    await ref.read(electionsRepositoryProvider).removeRepUpdate(u.id);
                                    ref.invalidate(repUpdatesProvider(r.id));
                                  } catch (e) {
                                    messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
                                  }
                                },
                              ),
                          ]),
                        ),
                      ),
                  ]),
          ),
        ],
      ),
    );
  }
}
