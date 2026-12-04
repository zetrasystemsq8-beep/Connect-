import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/pick_tile.dart';
import '../../core/widgets/picker_field.dart';
import '../auth/presentation/error_banner.dart';
import '../lookups/lookup_item.dart';
import '../messaging/presentation/people_search.dart';
import 'elections_models.dart';
import 'elections_repository.dart';
import 'elections_widgets.dart';

// ------------------------------------------------------------------ committee dashboard

class CommitteeScreen extends ConsumerWidget {
  const CommitteeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final committees = ref.watch(myCommitteesProvider);
    final elections = ref.watch(electionsProvider).valueOrNull ?? const <Election>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Committee panel')),
      body: committees.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
            message: friendlyError(e), onRetry: () => ref.invalidate(myCommitteesProvider)),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.groups_outlined,
              title: 'You are not on a committee',
              message: 'A Super Admin adds members to electoral committees.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              for (final c in list) ...[
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    Text('${c.levelLabel} elections · you are ${c.myRole == 'chair' ? 'the chair' : 'a member'}',
                        style: const TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: 'Create an election',
                      icon: Icons.add_rounded,
                      onPressed: () async {
                        await context.push('/explore/elections/committee/new', extra: c);
                        ref.invalidate(electionsProvider);
                      },
                    ),
                  ]),
                ),
                const SizedBox(height: 10),
                for (final e in elections.where((e) => e.committeeId == c.id)) ...[
                  AppCard(
                    onTap: () => context.push('/explore/elections/committee/manage/${e.id}'),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(e.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          StatusChip.forStatus(e.status, e.statusLabel),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                    ]),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 14),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ create or edit election

class ElectionFormScreen extends ConsumerStatefulWidget {
  const ElectionFormScreen({super.key, this.committee, this.election});

  final Committee? committee;
  final Election? election;

  @override
  ConsumerState<ElectionFormScreen> createState() => _ElectionFormState();
}

class _ElectionFormState extends ConsumerState<ElectionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _scope;
  late final TextEditingController _desc;
  DateTime? _appsClose;
  DateTime? _voteOpen;
  DateTime? _voteClose;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.election;
    _title = TextEditingController(text: e?.title ?? '');
    _scope = TextEditingController(text: e?.scopeLabel ?? '');
    _desc = TextEditingController(text: e?.description ?? '');
    _appsClose = e?.applicationsCloseAt;
    _voteOpen = e?.votingOpensAt;
    _voteClose = e?.votingClosesAt;
  }

  @override
  void dispose() {
    _title.dispose();
    _scope.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? current) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (d == null || !mounted) return null;
    final t = await showTimePicker(
      context: context,
      initialTime: current == null ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay.fromDateTime(current),
    );
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_appsClose == null || _voteOpen == null || _voteClose == null) {
      setState(() => _error = 'Set all three dates and times.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final id = await ref.read(electionsRepositoryProvider).saveElection(
            id: widget.election?.id,
            committee: widget.committee?.id ?? widget.election!.committeeId,
            title: _title.text,
            scope: _scope.text.trim().isEmpty ? null : _scope.text.trim(),
            description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            appsClose: _appsClose!,
            voteOpen: _voteOpen!,
            voteClose: _voteClose!,
          );
      ref.invalidate(electionsProvider);
      ref.invalidate(electionProvider(id));
      if (!mounted) return;
      if (widget.election == null) {
        context.pushReplacement('/explore/elections/committee/manage/$id');
      } else {
        context.pop();
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.election != null;
    final levelLabel = widget.committee?.levelLabel ?? widget.election?.levelLabel ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit election' : 'New election')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(children: [
              InfoBanner('Level: $levelLabel (set by your committee).'),
              const SizedBox(height: 14),
              AppTextField(
                controller: _title,
                label: 'Election title',
                icon: Icons.how_to_vote_rounded,
                textCapitalization: TextCapitalization.words,
                validator: (v) =>
                    (v == null || v.trim().length < 3) ? 'Enter a title' : null,
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _scope,
                label: 'Who is it for? (optional)',
                icon: Icons.groups_outlined,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 14),
              PickTile(
                label: 'Candidate applications close',
                icon: Icons.edit_note_rounded,
                value: _appsClose == null ? null : formatDateTime(_appsClose!),
                onTap: () async {
                  final d = await _pick(_appsClose);
                  if (d != null) setState(() => _appsClose = d);
                },
              ),
              const SizedBox(height: 14),
              PickTile(
                label: 'Voting opens',
                icon: Icons.play_circle_outline_rounded,
                value: _voteOpen == null ? null : formatDateTime(_voteOpen!),
                onTap: () async {
                  final d = await _pick(_voteOpen);
                  if (d != null) setState(() => _voteOpen = d);
                },
              ),
              const SizedBox(height: 14),
              PickTile(
                label: 'Voting closes',
                icon: Icons.stop_circle_outlined,
                value: _voteClose == null ? null : formatDateTime(_voteClose!),
                onTap: () async {
                  final d = await _pick(_voteClose);
                  if (d != null) setState(() => _voteClose = d);
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _desc,
                minLines: 3,
                maxLines: 6,
                maxLength: 1500,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    labelText: 'Description (optional)', alignLabelWithHint: true),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                ErrorBanner(message: _error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                label: editing ? 'Save changes' : 'Create election',
                loading: _saving,
                onPressed: _save,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ super admin: committees

class CommitteesAdminScreen extends ConsumerWidget {
  const CommitteesAdminScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, Committee? c) async {
    final name = TextEditingController(text: c?.name ?? '');
    final scope = TextEditingController(text: c?.scopeLabel ?? '');
    String? level = c?.level;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(c == null ? 'New committee' : 'Edit committee'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Committee name')),
              const SizedBox(height: 12),
              TextField(controller: scope, decoration: const InputDecoration(labelText: 'Scope (e.g. Computer Science, 400 Level)')),
              const SizedBox(height: 12),
              if (c == null)
                Wrap(spacing: 8, children: [
                  for (final e in electionLevels.entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: level == e.key,
                      onSelected: (_) => setS(() => level = e.key),
                    ),
                ])
              else
                Text('Level: ${c.levelLabel}'),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (level == null || name.text.trim().length < 3) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Enter a name and choose a level.')));
      }
      return;
    }
    try {
      await ref.read(electionsRepositoryProvider).saveCommittee(
            id: c?.id, name: name.text, level: level!,
            scope: scope.text.trim().isEmpty ? null : scope.text.trim());
      ref.invalidate(allCommitteesProvider);
      ref.invalidate(myCommitteesProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(allCommitteesProvider);
    final isSuper = ref.watch(isSuperAdminProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Electoral committees')),
      floatingActionButton: isSuper
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () => _edit(context, ref, null),
              icon: const Icon(Icons.add_rounded),
              label: const Text('New committee'),
            )
          : null,
      body: list.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
            message: friendlyError(e), onRetry: () => ref.invalidate(allCommitteesProvider)),
        data: (items) => items.isEmpty
            ? EmptyState(
                icon: Icons.groups_outlined,
                title: 'No committees yet',
                message: isSuper
                    ? 'Create a committee, then add its chair and members.'
                    : 'A Super Admin creates electoral committees.',
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final c = items[i];
                  return AppCard(
                    onTap: () => context.push('/explore/elections/committees/${c.id}', extra: c),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          Text('${c.levelLabel} · ${c.memberCount} member${c.memberCount == 1 ? '' : 's'}',
                              style: const TextStyle(color: AppColors.textSecondary)),
                          if (c.scopeLabel != null)
                            Text(c.scopeLabel!, style: const TextStyle(fontSize: 12.5)),
                        ]),
                      ),
                      if (isSuper)
                        IconButton(
                          tooltip: 'Edit',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _edit(context, ref, c),
                        ),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}

class CommitteeMembersScreen extends ConsumerWidget {
  const CommitteeMembersScreen({super.key, required this.committee});

  final Committee committee;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(committeeMembersProvider(committee.id));
    final isSuper = ref.watch(isSuperAdminProvider);
    final repo = ref.read(electionsRepositoryProvider);

    Future<void> change(String user, String? role) async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await repo.setMember(committee.id, user, role);
        ref.invalidate(committeeMembersProvider(committee.id));
        ref.invalidate(allCommitteesProvider);
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }

    Future<void> add() async {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.8,
          child: Column(children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Add a member', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            Expanded(
              child: PeopleSearch(
                itemBuilder: (c, p) => ListTile(
                  title: Text(p.name),
                  subtitle: p.subtitle.isEmpty ? null : Text(p.subtitle),
                  trailing: Wrap(spacing: 6, children: [
                    OutlinedButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        change(p.id, 'member');
                      },
                      child: const Text('Member'),
                    ),
                    FilledButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        change(p.id, 'chair');
                      },
                      child: const Text('Chair'),
                    ),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(committee.name)),
      floatingActionButton: isSuper
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: add,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Add member'),
            )
          : null,
      body: members.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
            message: friendlyError(e),
            onRetry: () => ref.invalidate(committeeMembersProvider(committee.id))),
        data: (list) => list.isEmpty
            ? const EmptyState(
                icon: Icons.person_add_alt_1_rounded,
                title: 'No members yet',
                message: 'Add a chair and members. Only the chair can approve and publish results.',
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final m = list[i];
                  return AppCard(
                    child: Row(children: [
                      Expanded(child: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                      StatusChip(m.role == 'chair' ? 'Chair' : 'Member'),
                      if (isSuper)
                        IconButton(
                          tooltip: 'Remove',
                          icon: const Icon(Icons.remove_circle_outline_rounded, color: AppColors.error),
                          onPressed: () => change(m.userId, null),
                        ),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}
