import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/pick_tile.dart';
import '../auth/presentation/error_banner.dart';
import '../elections/elections_repository.dart';
import 'star_data.dart';

String _lagos(dynamic iso) => formatDateTime(lagosFromIso(iso as String));

void _toast(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Future<String?> _askText(BuildContext context, String title, String label, {bool required = true, String? hint}) async {
  final c = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: label, hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Continue')),
      ],
    ),
  );
  if (ok != true) return null;
  final t = c.text.trim();
  if (required && t.isEmpty) return null;
  return t;
}

Future<bool> _confirm(BuildContext context, String title, String body, {String ok = 'Confirm'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

Future<DateTime?> _pickLagosDateTime(BuildContext context, DateTime? initial) async {
  final base = initial ?? DateTime.now();
  final d = await showDatePicker(
      context: context, initialDate: base, firstDate: DateTime(2025), lastDate: DateTime(2035));
  if (d == null || !context.mounted) return null;
  final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: base.hour, minute: base.minute));
  if (t == null) return null;
  return DateTime(d.year, d.month, d.day, t.hour, t.minute);
}

// ------------------------------------------------------------------ list of weeks

class StarAdminScreen extends ConsumerWidget {
  const StarAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cycles = ref.watch(starCyclesProvider);
    final isSuper = ref.watch(isSuperAdminProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Campus Star admin')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () async {
          await context.push('/profile/admin/campus-star/form');
          ref.invalidate(starCyclesProvider);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New week'),
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(starCyclesProvider),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
          children: [
            Row(children: [
              Expanded(child: SecondaryButton(label: 'Verification queue', onPressed: () => context.push('/profile/admin/verifications'))),
              const SizedBox(width: 10),
              Expanded(
                child: SecondaryButton(
                  label: isSuper ? 'Privacy requests' : 'Audit (Super Admin)',
                  onPressed: isSuper ? () => context.push('/profile/admin/privacy') : null,
                ),
              ),
            ]),
            if (isSuper) ...[
              const SizedBox(height: 10),
              SecondaryButton(label: 'Global audit trail', onPressed: () => context.push('/profile/admin/campus-star/audit')),
            ],
            const SizedBox(height: 16),
            cycles.when(
              loading: () => const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
              error: (e, _) => SizedBox(height: 300, child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(starCyclesProvider))),
              data: (list) => list.isEmpty
                  ? const SizedBox(height: 300, child: EmptyState(icon: Icons.star_outline_rounded, title: 'No weeks yet',
                      message: 'Tap New week to create the first Campus Star contest.'))
                  : Column(children: [
                      for (final c in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                            onTap: () async {
                              await context.push('/profile/admin/campus-star/cycle/${c['id']}');
                              ref.invalidate(starCyclesProvider);
                            },
                            child: Row(children: [
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${c['week_label']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                  Text('Applications ${_lagos(c['apps_open_at'])}', style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                                  Text('${c['pending_count']} pending · ${c['approved_count']} approved',
                                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                                ]),
                              ),
                              _StatusChip('${c['status']}'),
                            ]),
                          ),
                        ),
                    ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.status);

  final String status;

  @override
  Widget build(BuildContext context) {
    final hot = status == 'voting' || status == 'applications';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: hot ? AppColors.primary : (status == 'void' ? const Color(0xFFFEF3F2) : AppColors.surfaceGreen),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(status.toUpperCase(),
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: hot ? Colors.white : (status == 'void' ? AppColors.error : AppColors.primaryDark))),
    );
  }
}

// ------------------------------------------------------------------ create / edit a week

class StarCycleFormScreen extends ConsumerStatefulWidget {
  const StarCycleFormScreen({super.key, this.existing});

  final Map<String, dynamic>? existing;

  @override
  ConsumerState<StarCycleFormScreen> createState() => _StarCycleFormState();
}

class _StarCycleFormState extends ConsumerState<StarCycleFormScreen> {
  static const _defaultCriteria =
      'Open to verified OAUSTECH students aged 18 or older with a complete profile. Contestants should show outstanding contribution to campus life through academics, leadership, service, creativity or community impact. Admins review applications and approve up to three contestants. One vote per verified student, no self-voting, results hidden until verified.';
  final _week = TextEditingController();
  final _criteria = TextEditingController(text: _defaultCriteria);
  DateTime? _appsOpen, _appsClose, _votingOpen, _votingClose;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _week.text = '${e['week_label']}';
      _criteria.text = '${e['criteria']}';
      _appsOpen = lagosFromIso(e['apps_open_at'] as String);
      _appsClose = lagosFromIso(e['apps_close_at'] as String);
      _votingOpen = lagosFromIso(e['voting_opens_at'] as String);
      _votingClose = lagosFromIso(e['voting_closes_at'] as String);
    } else {
      _fillDefaults();
    }
  }

  Future<void> _fillDefaults() async {
    try {
      final d = await ref.read(starRepositoryProvider).defaultDates();
      if (!mounted) return;
      setState(() {
        _week.text = '${d['week_label']}';
        _appsOpen = lagosFromIso(d['apps_open_at'] as String);
        _appsClose = lagosFromIso(d['apps_close_at'] as String);
        _votingOpen = lagosFromIso(d['voting_opens_at'] as String);
        _votingClose = lagosFromIso(d['voting_closes_at'] as String);
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  void dispose() {
    _week.dispose();
    _criteria.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_week.text.trim().length < 3 || _appsOpen == null || _appsClose == null || _votingOpen == null || _votingClose == null) {
      setState(() => _error = 'Fill in the week label and all four dates.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(starRepositoryProvider).cycleSave(
            id: widget.existing?['id'] as String?,
            week: _week.text.trim(),
            appsOpen: _appsOpen!,
            appsClose: _appsClose!,
            votingOpen: _votingOpen!,
            votingClose: _votingClose!,
            criteria: _criteria.text.trim(),
          );
      ref.invalidate(starCyclesProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _dateTile(String label, DateTime? v, void Function(DateTime) set) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: PickTile(
          label: label,
          icon: Icons.event_rounded,
          value: v == null ? null : '${formatDateTime(v)} (Lagos)',
          onTap: () async {
            final d = await _pickLagosDateTime(context, v);
            if (d != null) setState(() => set(d));
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? 'New Campus Star week' : 'Edit week')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppTextField(controller: _week, label: 'Week label', hint: '2026-W52', icon: Icons.label_outline_rounded),
          const SizedBox(height: 12),
          _dateTile('Applications open', _appsOpen, (d) => _appsOpen = d),
          _dateTile('Applications close', _appsClose, (d) => _appsClose = d),
          _dateTile('Voting opens', _votingOpen, (d) => _votingOpen = d),
          _dateTile('Voting closes', _votingClose, (d) => _votingClose = d),
          if (widget.existing == null)
            TextButton.icon(onPressed: _fillDefaults, icon: const Icon(Icons.restart_alt_rounded), label: const Text('Reset to the standard Friday to Friday schedule')),
          const SizedBox(height: 6),
          TextField(
            controller: _criteria,
            minLines: 5,
            maxLines: 10,
            decoration: const InputDecoration(labelText: 'Published eligibility criteria', alignLabelWithHint: true),
          ),
          if (_error != null) ...[const SizedBox(height: 10), ErrorBanner(message: _error!)],
          const SizedBox(height: 16),
          PrimaryButton(label: 'Save week', loading: _busy, onPressed: _save),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ one week: everything an admin does

class StarCycleAdminScreen extends ConsumerWidget {
  const StarCycleAdminScreen({super.key, required this.cycleId});

  final String cycleId;

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() job, String done) async {
    try {
      await job();
      ref.invalidate(starCyclesProvider);
      ref.invalidate(starApplicationsProvider(cycleId));
      ref.invalidate(starPrizeProvider(cycleId));
      ref.invalidate(starCurrentProvider);
      if (context.mounted) _toast(context, done);
    } catch (e) {
      if (context.mounted) _toast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cycles = ref.watch(starCyclesProvider);
    final isSuper = ref.watch(isSuperAdminProvider);
    final repo = ref.read(starRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Campus Star week')),
      body: cycles.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(starCyclesProvider)),
        data: (list) {
          final matches = list.where((x) => x['id'] == cycleId).toList();
          if (matches.isEmpty) return const EmptyState(icon: Icons.search_off_rounded, title: 'Not found', message: 'This week was not found.');
          final c = matches.first;
          final status = c['status'] as String;
          final inReview = status == 'applications' || status == 'review';
          final apps = ref.watch(starApplicationsProvider(cycleId));
          final prize = ref.watch(starPrizeProvider(cycleId));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
            children: [
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('${c['week_label']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
                    _StatusChip(status),
                  ]),
                  const SizedBox(height: 8),
                  Text('Applications: ${_lagos(c['apps_open_at'])} to ${_lagos(c['apps_close_at'])}', style: const TextStyle(fontSize: 13)),
                  Text('Voting: ${_lagos(c['voting_opens_at'])} to ${_lagos(c['voting_closes_at'])}', style: const TextStyle(fontSize: 13)),
                  const Text('All times are Lagos time.', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  if (c['void_reason'] != null) Text('Voided: ${c['void_reason']}', style: const TextStyle(color: AppColors.error)),
                  const SizedBox(height: 10),
                  if (status == 'draft' || status == 'scheduled')
                    SecondaryButton(
                      label: 'Edit dates and criteria',
                      onPressed: () async {
                        await context.push('/profile/admin/campus-star/form', extra: c);
                        ref.invalidate(starCyclesProvider);
                      },
                    ),
                  if (status == 'draft') ...[
                    const SizedBox(height: 8),
                    PrimaryButton(label: 'Schedule this week', onPressed: () => _run(context, ref, () => repo.cycleAction(cycleId, 'schedule'), 'Scheduled. Applications open automatically.')),
                  ],
                  if (status == 'scheduled')
                    SecondaryButton(label: 'Back to draft', onPressed: () => _run(context, ref, () => repo.cycleAction(cycleId, 'unschedule'), 'Moved back to draft.')),
                  if (status == 'review') ...[
                    const SizedBox(height: 8),
                    Text(c['ready_for_voting'] == true
                            ? 'Ready: contestants approved and prize funded. Voting opens automatically at the set time, or open it now.'
                            : 'Not ready: you need at least 2 approved contestants and a funded prize.',
                        style: TextStyle(fontSize: 13, color: c['ready_for_voting'] == true ? AppColors.primaryDark : AppColors.error)),
                    const SizedBox(height: 8),
                    PrimaryButton(
                      label: 'Open voting now',
                      onPressed: () async {
                        if (await _confirm(context, 'Open voting now?', 'Students will be notified and can start voting. The prize can no longer change.', ok: 'Open voting')) {
                          if (context.mounted) await _run(context, ref, () => repo.cycleAction(cycleId, 'open_voting'), 'Voting is open.');
                        }
                      },
                    ),
                  ],
                  if (status == 'voting' && isSuper) ...[
                    const SizedBox(height: 8),
                    SecondaryButton(
                      label: 'Close voting early',
                      color: AppColors.error,
                      onPressed: () async {
                        if (await _confirm(context, 'Close voting now?', 'Nobody can vote after this.', ok: 'Close voting')) {
                          if (context.mounted) await _run(context, ref, () => repo.cycleAction(cycleId, 'close_voting'), 'Voting closed.');
                        }
                      },
                    ),
                  ],
                  if (status == 'voting' && !isSuper)
                    const Text('Votes are hidden from administrators. Only the Super Admin can see results after voting closes.',
                        style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                  if (status != 'published' && status != 'void') ...[
                    const SizedBox(height: 8),
                    SecondaryButton(
                      label: 'Void this week',
                      color: AppColors.error,
                      onPressed: () async {
                        final why = await _askText(context, 'Void this week', 'Reason (required)');
                        if (why != null && context.mounted) await _run(context, ref, () => repo.cycleAction(cycleId, 'void', note: why), 'The week was voided.');
                      },
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 16),
              const Text('Prize', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              prize.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(friendlyError(e)),
                data: (p) => _PrizeCard(
                  cycleId: cycleId,
                  prize: p,
                  cycleStatus: status,
                  isSuper: isSuper,
                  onChanged: () => _run(context, ref, () async {}, 'Updated.'),
                ),
              ),
              const SizedBox(height: 16),
              Text('Nominations (${c['pending_count']} pending, ${c['approved_count']} approved)',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              apps.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text(friendlyError(e)),
                data: (items) => items.isEmpty
                    ? const Text('No nominations yet.', style: TextStyle(color: AppColors.textSecondary))
                    : Column(children: [
                        for (final a in items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppCard(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  StarPhoto(bucket: 'connect-star-photos', path: a['photo_path'] as String?, width: 84, height: 84, radius: 14),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('${a['full_name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                      Text([if (a['department'] != null) a['department'], if (a['faculty'] != null) a['faculty']].join(' · '),
                                          style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                                      _StatusChip('${a['status']}'),
                                    ]),
                                  ),
                                ]),
                                const SizedBox(height: 8),
                                Text('${a['reason']}', style: const TextStyle(height: 1.4)),
                                if (a['eligible'] != true)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 6),
                                    child: Text('No longer meets the eligibility rules', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700)),
                                  ),
                                if (a['status'] == 'pending' && inReview) ...[
                                  const SizedBox(height: 10),
                                  Row(children: [
                                    Expanded(
                                      child: SecondaryButton(
                                        label: 'Reject',
                                        color: AppColors.error,
                                        onPressed: () async {
                                          final why = await _askText(context, 'Reject nomination', 'Reason for the student');
                                          if (why != null && context.mounted) {
                                            await _run(context, ref, () => repo.reviewApplication(a['id'] as String, false, why), 'Rejected.');
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: PrimaryButton(
                                        label: 'Approve',
                                        onPressed: () => _run(context, ref, () => repo.reviewApplication(a['id'] as String, true, null), 'Approved.'),
                                      ),
                                    ),
                                  ]),
                                ],
                              ]),
                            ),
                          ),
                      ]),
              ),
              if (isSuper && (status == 'closed' || status == 'verified' || status == 'published' || status == 'voting')) ...[
                const SizedBox(height: 16),
                _SuperResults(cycleId: cycleId, cycle: c, onChanged: () => _run(context, ref, () async {}, 'Updated.')),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PrizeCard extends ConsumerWidget {
  const _PrizeCard({required this.cycleId, required this.prize, required this.cycleStatus, required this.isSuper, required this.onChanged});

  final String cycleId;
  final Json? prize;
  final String cycleStatus;
  final bool isSuper;
  final VoidCallback onChanged;

  Future<void> _fund(BuildContext context, WidgetRef ref) async {
    final amount = TextEditingController(text: prize == null ? '' : '${prize!['amount']}');
    final sponsor = TextEditingController(text: '${prize?['sponsor_name'] ?? ''}');
    final reference = TextEditingController();
    String source = (prize?['source'] as String?) ?? 'zetra';
    bool sponsorPublic = prize?['sponsor_public'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Record the funded prize'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (NGN)')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: source,
                decoration: const InputDecoration(labelText: 'Source of funds'),
                items: const [
                  DropdownMenuItem(value: 'zetra', child: Text('Zetra Systems')),
                  DropdownMenuItem(value: 'sponsor', child: Text('A sponsor')),
                ],
                onChanged: (v) => setS(() => source = v ?? 'zetra'),
              ),
              if (source == 'sponsor') ...[
                TextField(controller: sponsor, decoration: const InputDecoration(labelText: 'Sponsor name (private)')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sponsor agreed to be named publicly'),
                  value: sponsorPublic,
                  onChanged: (v) => setS(() => sponsorPublic = v),
                ),
              ],
              TextField(controller: reference, decoration: const InputDecoration(labelText: 'Funding reference (transfer ref)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final value = double.tryParse(amount.text.trim());
    if (value == null) {
      _toast(context, 'Enter a valid amount.');
      return;
    }
    try {
      await ref.read(starRepositoryProvider).prizeFund(
          cycleId, value, source, sponsor.text.trim().isEmpty ? null : sponsor.text.trim(), sponsorPublic, reference.text.trim());
      ref.invalidate(starPrizeProvider(cycleId));
      ref.invalidate(starCyclesProvider);
      onChanged();
    } catch (e) {
      if (context.mounted) _toast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(starRepositoryProvider);
    final state = prize?['state'] as String?;
    Future<void> act(Future<void> Function() f, String done) async {
      try {
        await f();
        ref.invalidate(starPrizeProvider(cycleId));
        ref.invalidate(starCyclesProvider);
        if (context.mounted) _toast(context, done);
      } catch (e) {
        if (context.mounted) _toast(context, friendlyError(e));
      }
    }

    final steps = ['funded', 'announced', 'approved', 'paid'];
    final reached = state == null ? -1 : steps.indexOf(state);
    final locked = const ['voting', 'closed', 'verified', 'published'].contains(cycleStatus);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (prize == null)
          const Text('No prize recorded. The prize must be funded before voting can open.', style: TextStyle(color: AppColors.error))
        else ...[
          Text('${formatNaira(prize!['amount'] as num)} for first place', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text('Source: ${prize!['source'] == 'sponsor' ? 'Sponsor ${prize!['sponsor_name'] ?? ''} (${prize!['sponsor_public'] == true ? 'public' : 'private'})' : 'Zetra Systems'}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          Text('Reference: ${prize!['funding_reference']}', style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        ],
        const SizedBox(height: 10),
        Row(children: [
          for (var i = 0; i < steps.length; i++) ...[
            Expanded(
              child: Column(children: [
                Icon(i <= reached ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                    color: i <= reached ? AppColors.primary : AppColors.border),
                Text(steps[i], style: TextStyle(fontSize: 11.5, fontWeight: i <= reached ? FontWeight.w800 : FontWeight.w500)),
              ]),
            ),
          ],
        ]),
        const SizedBox(height: 10),
        if (!locked && (state == null || state == 'funded' || state == 'announced'))
          SecondaryButton(label: prize == null ? 'Record funded prize' : 'Change funding details', onPressed: () => _fund(context, ref)),
        if (state == 'funded') ...[
          const SizedBox(height: 8),
          PrimaryButton(label: 'Announce prize to students', onPressed: () => act(() => repo.prizeAnnounce(cycleId), 'Prize announced.')),
        ],
        if (isSuper && state == 'announced' && (cycleStatus == 'verified' || cycleStatus == 'published')) ...[
          const SizedBox(height: 8),
          PrimaryButton(label: 'Approve payout to the winner', onPressed: () => act(() => repo.prizeApprove(cycleId), 'Prize approved.')),
        ],
        if (isSuper && state == 'approved') ...[
          const SizedBox(height: 8),
          PrimaryButton(
            label: 'Record that payment was made',
            onPressed: () async {
              final ref2 = await _askText(context, 'Payment made', 'Payment reference (transfer ref)');
              if (ref2 == null || !context.mounted) return;
              if (!await _confirm(context, 'Confirm payment', 'Only confirm after the money has actually been sent to the winner. This cannot be undone.', ok: 'It has been paid')) return;
              await act(() => repo.prizePaid(cycleId, ref2), 'Marked as paid.');
            },
          ),
        ],
        if (state == 'paid') Text('Paid ${_lagos(prize!['paid_at'])}', style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Super Admin: results

class _SuperResults extends ConsumerWidget {
  const _SuperResults({required this.cycleId, required this.cycle, required this.onChanged});

  final String cycleId;
  final Json cycle;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = cycle['status'] as String;
    final repo = ref.read(starRepositoryProvider);
    final fraud = ref.watch(starFraudProvider(cycleId));
    final showTally = status != 'voting';
    final tally = showTally ? ref.watch(starTallyProvider(cycleId)) : null;

    Future<void> act(Future<void> Function() f, String done) async {
      try {
        await f();
        ref.invalidate(starCyclesProvider);
        ref.invalidate(starTallyProvider(cycleId));
        if (context.mounted) _toast(context, done);
      } catch (e) {
        if (context.mounted) _toast(context, friendlyError(e));
      }
    }

    return AppCard(
      color: const Color(0xFFF2F4F7),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.lock_rounded, size: 18),
          SizedBox(width: 6),
          Text('Super Admin only', style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 8),
        fraud.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text(friendlyError(e)),
          data: (f) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Turnout: ${f['votes']} votes of ${f['eligible_students']} eligible students (${f['turnout_percent']}%)'),
            Text('Votes from accounts under 7 days old: ${f['votes_from_new_accounts']}'),
            Text('Receipts ${f['receipts']} · Ballots ${f['ballots']}${f['receipts'] == f['ballots'] ? '' : '  MISMATCH'}',
                style: TextStyle(color: f['receipts'] == f['ballots'] ? AppColors.textPrimary : AppColors.error, fontWeight: FontWeight.w700)),
          ]),
        ),
        if (!showTally)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Per-contestant results stay hidden until voting closes.', style: TextStyle(color: AppColors.textSecondary)),
          ),
        if (tally != null)
          tally.when(
            loading: () => const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator()),
            error: (e, _) => Text(friendlyError(e)),
            data: (rows) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 10),
              const Text('Results', style: TextStyle(fontWeight: FontWeight.w800)),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    Expanded(child: Text('${r['full_name']}')),
                    Text('${r['votes']} votes', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                ),
            ]),
          ),
        const SizedBox(height: 12),
        if (status == 'closed' && cycle['tie'] == true) ...[
          const Text('The top places are tied. You may extend voting once (up to 24 hours) or void the week.',
              style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (cycle['extension_used'] != true)
            SecondaryButton(
              label: 'Extend voting by 24 hours',
              onPressed: () async {
                if (await _confirm(context, 'Extend voting?', 'Voting reopens for 24 hours. This can only be done once.', ok: 'Extend')) {
                  await act(() => repo.cycleAction(cycleId, 'extend_voting', newCloseUtc: DateTime.now().toUtc().add(const Duration(hours: 24))), 'Voting extended.');
                  onChanged();
                }
              },
            ),
        ],
        if (status == 'closed' && cycle['tie'] != true)
          PrimaryButton(
            label: 'Verify the result',
            icon: Icons.fact_check_rounded,
            onPressed: () async {
              if (await _confirm(context, 'Verify the result?', 'This checks that receipts and ballots match, fixes the final vote count and names the winner. It cannot be undone.', ok: 'Verify')) {
                await act(() async {
                  await repo.verify(cycleId, null);
                }, 'Result verified.');
                onChanged();
              }
            },
          ),
        if (status == 'verified') ...[
          PrimaryButton(
            label: 'Prepare and publish the winner',
            icon: Icons.emoji_events_rounded,
            onPressed: () => context.push('/profile/admin/campus-star/winner/$cycleId'),
          ),
        ],
        if (status == 'published')
          SecondaryButton(label: 'Edit the published winner', onPressed: () => context.push('/profile/admin/campus-star/winner/$cycleId')),
        const SizedBox(height: 8),
        SecondaryButton(label: 'Audit trail for this week', onPressed: () => context.push('/profile/admin/campus-star/audit?cycle=$cycleId')),
      ]),
    );
  }
}

// ------------------------------------------------------------------ winner preparation, preview, publish, edit

class WinnerPrepScreen extends ConsumerStatefulWidget {
  const WinnerPrepScreen({super.key, required this.cycleId});

  final String cycleId;

  @override
  ConsumerState<WinnerPrepScreen> createState() => _WinnerPrepState();
}

class _WinnerPrepState extends ConsumerState<WinnerPrepScreen> {
  final _name = TextEditingController();
  final _dept = TextEditingController();
  final _fac = TextEditingController();
  final _bio = TextEditingController();
  String? _photoPath; // already stored in connect-hall
  String? _newLocal;
  bool _consent = false;
  bool _seeded = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _dept, _fac, _bio]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<String?> _uploadIfNeeded() async {
    if (_newLocal == null) return _photoPath;
    final p = await ref.read(starRepositoryProvider)
        .uploadPhoto('connect-hall', _newLocal!, folder: widget.cycleId, maxBytes: 1000000);
    return p;
  }

  Future<void> _save({required bool published, String? winnerId}) async {
    if (_name.text.trim().length < 3) {
      setState(() => _error = 'Enter the winner\'s full name.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(starRepositoryProvider);
      final photo = await _uploadIfNeeded();
      if (published) {
        await repo.winnerEdit(winnerId!, _name.text.trim(), _dept.text.trim(), _fac.text.trim(), _bio.text.trim(), photo);
      } else {
        if (photo == null) throw Exception('Upload the winner\'s photograph.');
        await repo.winnerSave(widget.cycleId, _name.text.trim(), _dept.text.trim(), _fac.text.trim(), _bio.text.trim(), photo, _consent);
      }
      _photoPath = photo;
      _newLocal = null;
      ref.invalidate(winnerDraftProvider(widget.cycleId));
      ref.invalidate(starBannerProvider);
      ref.invalidate(hallListProvider);
      if (mounted) _toast(context, published ? 'Changes saved.' : 'Draft saved.');
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preview() async {
    try {
      final p = await ref.read(starRepositoryProvider).winnerPreview(widget.cycleId);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Preview'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.primaryDark, borderRadius: BorderRadius.circular(16)),
                child: Column(children: [
                  const Text('CAMPUS STAR WINNER', style: TextStyle(color: Color(0xFFFFC83D), fontWeight: FontWeight.w800, fontSize: 12)),
                  const SizedBox(height: 10),
                  StarPhoto(bucket: 'connect-hall', path: p['photo_path'] as String?, width: 150, height: 150, circle: true),
                  const SizedBox(height: 10),
                  Text('${p['full_name']}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  Text([if (p['department'] != null) p['department'], if (p['faculty'] != null) p['faculty']].join(' · '),
                      textAlign: TextAlign.center, style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 13)),
                  Text('${p['week_label']}', style: const TextStyle(color: Color(0xFFFFC83D))),
                  if (p['bio'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${p['bio']}', textAlign: TextAlign.center, style: const TextStyle(color: Color(0xDDFFFFFF), fontSize: 13))),
                ]),
              ),
              const SizedBox(height: 10),
              Text('Shown on the launch screen once a day for 7 days, as a Home banner all week, then kept in the Hall of Fame. Final valid votes shown: ${p['valid_votes']}.',
                  style: const TextStyle(fontSize: 12.5)),
              if (p['consent_confirmed'] != true)
                const Text('Consent is not confirmed yet.', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700)),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close'))],
        ),
      );
    } catch (e) {
      if (mounted) _toast(context, friendlyError(e));
    }
  }

  Future<void> _publish() async {
    if (!await _confirm(context, 'Publish the winner?',
        'This announces the winner to all students, starts the 7-day launch spotlight and adds the Hall of Fame entry. You cannot publish your own win.',
        ok: 'Publish')) {
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(starRepositoryProvider).publish(widget.cycleId);
      ref.invalidate(starCyclesProvider);
      ref.invalidate(winnerDraftProvider(widget.cycleId));
      ref.invalidate(starBannerProvider);
      ref.invalidate(hallListProvider);
      if (mounted) {
        _toast(context, 'Published.');
        context.pop();
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(winnerDraftProvider(widget.cycleId));
    return Scaffold(
      appBar: AppBar(title: const Text('Campus Star winner')),
      body: draft.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(winnerDraftProvider(widget.cycleId))),
        data: (d) {
          if (!_seeded) {
            _seeded = true;
            _name.text = '${d['full_name'] ?? ''}';
            _dept.text = '${d['department'] ?? ''}';
            _fac.text = '${d['faculty'] ?? ''}';
            _bio.text = '${d['bio'] ?? ''}';
            _photoPath = d['photo_path'] as String?;
            _consent = d['consent_confirmed'] == true;
          }
          final published = d['status'] == 'published';
          final winnerId = d['winner_id'] as String?;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${d['week_label']}  ·  verified valid votes: ${d['valid_votes']}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              AppCard(
                child: Row(children: [
                  StarPhoto(bucket: 'connect-star-photos', path: d['application_photo_path'] as String?, width: 72, height: 72, radius: 12),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Reason given at nomination:\n${d['reason']}', style: const TextStyle(fontSize: 13, height: 1.35))),
                ]),
              ),
              const SizedBox(height: 14),
              const Text('Winner photograph (public)', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(children: [
                _newLocal != null
                    ? ClipRRect(borderRadius: BorderRadius.circular(16), child: _LocalThumb(path: _newLocal!))
                    : StarPhoto(bucket: 'connect-hall', path: _photoPath, width: 96, height: 96, radius: 16),
                const SizedBox(width: 12),
                Expanded(
                  child: SecondaryButton(
                    label: _photoPath == null && _newLocal == null ? 'Upload photo' : 'Change photo',
                    onPressed: _busy
                        ? null
                        : () async {
                            final f = await StarRepository.pickPhoto(forHall: true);
                            if (f != null) setState(() => _newLocal = f.path);
                          },
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              AppTextField(controller: _name, label: 'Full name', icon: Icons.person_outline_rounded, textCapitalization: TextCapitalization.words),
              const SizedBox(height: 12),
              AppTextField(controller: _fac, label: 'Faculty', icon: Icons.account_balance_outlined, textCapitalization: TextCapitalization.words),
              const SizedBox(height: 12),
              AppTextField(controller: _dept, label: 'Department', icon: Icons.apartment_outlined, textCapitalization: TextCapitalization.words),
              const SizedBox(height: 12),
              TextField(
                controller: _bio,
                minLines: 3,
                maxLines: 6,
                maxLength: 600,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Short biography', alignLabelWithHint: true),
              ),
              if (!published)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: AppColors.primary,
                  value: _consent,
                  onChanged: (v) => setState(() => _consent = v ?? false),
                  title: const Text('I confirm the winner\'s consent to publish their name, photograph and details is on file (given when they applied).',
                      style: TextStyle(fontSize: 13)),
                ),
              if (_error != null) ...[const SizedBox(height: 8), ErrorBanner(message: _error!)],
              const SizedBox(height: 14),
              if (!published) ...[
                SecondaryButton(label: 'Save draft', onPressed: _busy ? null : () => _save(published: false)),
                const SizedBox(height: 8),
                SecondaryButton(label: 'Preview', onPressed: _busy || d['winner_id'] == null ? null : _preview),
                const SizedBox(height: 8),
                PrimaryButton(label: 'Publish winner', loading: _busy, onPressed: d['winner_id'] == null ? null : _publish),
                if (d['winner_id'] == null)
                  const Padding(padding: EdgeInsets.only(top: 6), child: Text('Save the draft first, then preview and publish.', style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary))),
              ] else
                PrimaryButton(label: 'Save changes', loading: _busy, onPressed: () => _save(published: true, winnerId: winnerId)),
            ]),
          );
        },
      ),
    );
  }
}

class _LocalThumb extends StatelessWidget {
  const _LocalThumb({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) => Image(image: ResizeImage(FileImage(File(path)), width: 300), width: 96, height: 96, fit: BoxFit.cover);
}

// ------------------------------------------------------------------ privacy queue + audit

class PrivacyQueueScreen extends ConsumerStatefulWidget {
  const PrivacyQueueScreen({super.key});

  @override
  ConsumerState<PrivacyQueueScreen> createState() => _PrivacyQueueState();
}

class _PrivacyQueueState extends ConsumerState<PrivacyQueueScreen> {
  String _status = 'open';

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(privacyQueueProvider(_status));
    final repo = ref.read(starRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy requests')),
      body: Column(children: [
        SizedBox(
          height: 48,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            for (final s in const ['open', 'done', 'rejected'])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(s[0].toUpperCase() + s.substring(1)),
                  selected: _status == s,
                  showCheckmark: false,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(color: _status == s ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w600),
                  onSelected: (_) => setState(() => _status = s),
                ),
              ),
          ]),
        ),
        Expanded(
          child: q.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(privacyQueueProvider)),
            data: (list) => list.isEmpty
                ? const EmptyState(icon: Icons.privacy_tip_outlined, title: 'Nothing here', message: 'No requests in this list.')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final r = list[i];
                      return AppCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${r['full_name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          Text('${r['kind'] == 'delete_data' ? 'Delete my data' : 'Withdraw consent'} · ${r['subject']}'),
                          if (r['note'] != null) Text('"${r['note']}"', style: const TextStyle(fontStyle: FontStyle.italic)),
                          Text('Due ${_lagos(r['due_at'])}${r['overdue'] == true ? '  OVERDUE' : ''}',
                              style: TextStyle(fontSize: 12.5, color: r['overdue'] == true ? AppColors.error : AppColors.textSecondary, fontWeight: FontWeight.w700)),
                          if (_status == 'open') ...[
                            const SizedBox(height: 10),
                            Row(children: [
                              Expanded(
                                child: SecondaryButton(
                                  label: 'Cannot do',
                                  color: AppColors.error,
                                  onPressed: () async {
                                    final why = await _askText(context, 'Why not?', 'Explain to the student');
                                    if (why == null || !context.mounted) return;
                                    try {
                                      await repo.resolvePrivacy(r['id'] as String, 'reject', why);
                                      ref.invalidate(privacyQueueProvider);
                                    } catch (e) {
                                      if (context.mounted) _toast(context, friendlyError(e));
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: PrimaryButton(
                                  label: 'Carry out',
                                  onPressed: () async {
                                    if (!await _confirm(context, 'Carry out this request?', 'The student\'s photo and details are removed as requested. This cannot be undone.', ok: 'Carry out')) return;
                                    try {
                                      await repo.resolvePrivacy(r['id'] as String, 'done', null);
                                      ref.invalidate(privacyQueueProvider);
                                      ref.invalidate(hallListProvider);
                                      ref.invalidate(starBannerProvider);
                                    } catch (e) {
                                      if (context.mounted) _toast(context, friendlyError(e));
                                    }
                                  },
                                ),
                              ),
                            ]),
                          ],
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

class StarAuditScreen extends ConsumerWidget {
  const StarAuditScreen({super.key, this.cycleId});

  final String? cycleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = cycleId ?? '';
    final audit = ref.watch(starAuditProvider(key));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Audit trail'),
        actions: [
          TextButton(
            onPressed: () async {
              try {
                final r = await ref.read(starRepositoryProvider).auditVerify(cycleId);
                if (!context.mounted) return;
                _toast(context, r['ok'] == true ? 'Chain intact: ${r['rows']} entries verified.' : 'TAMPERING DETECTED near entry ${r['broken_at']}.');
              } catch (e) {
                if (context.mounted) _toast(context, friendlyError(e));
              }
            },
            child: const Text('Verify chain'),
          ),
        ],
      ),
      body: audit.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(starAuditProvider(key))),
        data: (rows) => rows.isEmpty
            ? const EmptyState(icon: Icons.history_rounded, title: 'No entries', message: 'Actions will be recorded here.')
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final r = rows[i];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${r['action']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${r['actor_name'] ?? 'system'} · ${_lagos(r['created_at'])}'),
                  );
                },
              ),
      ),
    );
  }
}
