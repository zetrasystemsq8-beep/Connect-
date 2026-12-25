import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../data/creator_providers.dart';
import '../data/creator_repository.dart';
import 'creator_ui.dart';

void _refreshPeople(WidgetRef ref, [String? id]) {
  if (id != null) ref.invalidate(creatorAdminDetailProvider(id));
  ref.invalidate(creatorAdminListProvider(''));
  ref.invalidate(creatorAdminListProvider('active'));
  ref.invalidate(creatorAdminOverviewProvider);
}

const _bonusKinds = <String, String>{
  'exceptional_creative': 'Exceptional creative work',
  'campaign_contribution': 'Outstanding campaign contribution',
  'consistent_excellence': 'Consistent excellence',
  'measurable_results': 'Measurable campaign results',
  'exceptional_educational': 'Exceptional educational content',
  'other': 'Other',
};

// =========================================================== creator detail
class AdminCreatorDetailScreen extends ConsumerWidget {
  const AdminCreatorDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorAdminDetailProvider(id));
    final isSuper = ref.watch(creatorIsSuperProvider).valueOrNull == true;
    final repo = ref.read(creatorRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Creator')),
      body: AsyncView<Map<String, dynamic>>(
        value: async,
        onRetry: () => ref.invalidate(creatorAdminDetailProvider(id)),
        builder: (d) {
          final c = asMap(d['creator']);
          final contracts = asList(d['contracts']);
          final pipeline = asMap(d['deliverables_by_status']);
          final assessments = asList(d['assessments']);
          final payroll = asList(d['payroll']);
          final history = asList(d['history']);
          final status = str(c['status']);
          final spec = (c['specialties'] as List?)?.map((e) => e.toString()).toList() ?? <String>[];

          Future<void> act(Future<dynamic> Function() f, String ok) async {
            final done = await runAction(context, f, success: ok);
            if (done) _refreshPeople(ref, id);
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              FadeSlide(
                child: GradientHero(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      InitialsAvatar(str(c['name'], '?'), size: 58),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(str(c['name'], 'Student'),
                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('${str(c['connect_id'])} · ${str(c['level'])}', style: TextStyle(color: white(0.85), fontSize: 12.5)),
                          const SizedBox(height: 8),
                          Wrap(spacing: 6, children: [
                            StatusPill(status, dense: true),
                            InfoPill(icon: Icons.login_rounded, text: 'Via ${str(c['source'])}', color: Colors.white, soft: white(0.18)),
                          ]),
                        ]),
                      ),
                    ]),
                    if (str(c['status_reason']).isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: white(0.14), borderRadius: BorderRadius.circular(12)),
                        child: Text(str(c['status_reason']), style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                      ),
                    ],
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              if (status != 'terminated')
                Wrap(spacing: 10, runSpacing: 10, children: [
                  _ActionChip(Icons.description_rounded, 'Offer contract', () => context.push('/creator-admin/offer/$id')),
                  _ActionChip(Icons.rate_review_rounded, 'Assess month', () => context.push('/creator-admin/assess/$id')),
                  _ActionChip(Icons.celebration_rounded, 'Propose bonus', () => _bonusSheet(context, ref, id)),
                  _ActionChip(Icons.trending_up_rounded, 'Recommend', () => _recommendSheet(context, ref, id)),
                  if (isSuper && status == 'active')
                    _ActionChip(Icons.pause_circle_rounded, 'Suspend', () async {
                      final r = await showReasonSheet(context,
                          title: 'Suspend creator',
                          message: 'Their contracts are paused. Days under suspension are not payable; accepted work stays payable.',
                          confirmLabel: 'Suspend',
                          danger: true);
                      if (r != null) await act(() => repo.suspend(id, r), 'Creator suspended');
                    }, color: CP.amber),
                  if (isSuper && status == 'suspended')
                    _ActionChip(Icons.play_circle_rounded, 'Reinstate', () async {
                      final r = await showReasonSheet(context, title: 'Reinstate creator', confirmLabel: 'Reinstate');
                      if (r != null) await act(() => repo.reinstate(id, r), 'Creator reinstated');
                    }),
                  if (isSuper)
                    _ActionChip(Icons.do_not_disturb_on_rounded, 'Terminate', () async {
                      final r = await showReasonSheet(context,
                          title: 'Terminate creator',
                          message: 'This ends their agreement and cannot be undone. Accepted work remains payable.',
                          confirmLabel: 'Terminate',
                          danger: true);
                      if (r != null) await act(() => repo.terminate(id, r), 'Creator terminated');
                    }, color: CP.rose),
                ]),
              if (str(c['bio']).isNotEmpty || spec.isNotEmpty || str(c['portfolio_url']).isNotEmpty) ...[
                const SectionTitle('Profile'),
                SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (str(c['bio']).isNotEmpty) Text(str(c['bio']), style: const TextStyle(height: 1.45)),
                    if (spec.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 6, children: [
                        for (final s in spec)
                          InfoPill(icon: categoryIcon(s), text: categoryLabel(s), color: categoryColor(s), soft: tint(categoryColor(s), 0.12)),
                      ]),
                    ],
                    if (str(c['portfolio_url']).isNotEmpty) ...[
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: () => launchUrl(Uri.parse(str(c['portfolio_url'])), mode: LaunchMode.externalApplication),
                        child: Text(str(c['portfolio_url']),
                            style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ]),
                ),
              ],
              const SectionTitle('Contracts'),
              if (contracts.isEmpty)
                const SoftCard(child: Text('No contracts yet. Offer one to activate this creator.'))
              else
                for (final k in contracts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(
                            child: Text('${str(k['level'])} · ${kobo(k['monthly_compensation_kobo'])}/month',
                                style: const TextStyle(fontWeight: FontWeight.w800)),
                          ),
                          StatusPill(str(k['status']), dense: true),
                        ]),
                        const SizedBox(height: 4),
                        Text('${str(k['contract_no'])} · ${fmtDate(k['start_date'])} to ${fmtDate(k['ended_on'] ?? k['end_date'])}',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        if (str(k['status_reason']).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(str(k['status_reason']), style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic)),
                          ),
                        if (str(k['status']) == 'offered' && isSuper)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: OutlinedButton(
                              onPressed: () async {
                                final r = await showReasonSheet(context, title: 'Withdraw offer', confirmLabel: 'Withdraw', danger: true);
                                if (r != null) await act(() => repo.withdrawOffer(str(k['id']), r), 'Offer withdrawn');
                              },
                              child: const Text('Withdraw offer'),
                            ),
                          ),
                      ]),
                    ),
                  ),
              if (pipeline.isNotEmpty) ...[
                const SectionTitle('Deliverables'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in pipeline.entries)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: statusStyle(e.key).bg, borderRadius: BorderRadius.circular(14)),
                      child: Text('${numOf(e.value).toInt()} ${statusStyle(e.key).label}',
                          style: TextStyle(color: statusStyle(e.key).fg, fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ),
                ]),
              ],
              if (assessments.isNotEmpty) ...[
                const SectionTitle('Performance reviews'),
                SoftCard(
                  child: Column(children: [
                    for (final a in assessments)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Expanded(child: Text('${fmtMonth(a['month'])} · v${numOf(a['version']).toInt()}', style: const TextStyle(fontWeight: FontWeight.w700))),
                          Text('${numOf(a['total']).toStringAsFixed(0)}/100', style: const TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(width: 8),
                          StatusPill(str(a['state']) == 'draft' ? 'draft' : str(a['classification']), dense: true),
                        ]),
                      ),
                  ]),
                ),
              ],
              if (payroll.isNotEmpty) ...[
                const SectionTitle('Payroll'),
                SoftCard(
                  child: Column(children: [
                    for (final l in payroll)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Expanded(
                            child: Text('${fmtMonth(l['month'])}${str(l['type']) == 'bonus' ? ' · bonus' : ''}',
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          Text('${kobo(l['paid_kobo'])} / ${kobo(l['total_due_kobo'])}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          const SizedBox(width: 8),
                          StatusPill(str(l['status']), dense: true),
                        ]),
                      ),
                  ]),
                ),
              ],
              if (history.isNotEmpty) ...[
                const SectionTitle('Status history'),
                SoftCard(
                  child: Column(children: [
                    for (final h in history)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Padding(padding: EdgeInsets.only(top: 6), child: Icon(Icons.circle, size: 8, color: AppColors.primary)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${h['from'] == null ? 'Created' : titleCase(str(h['from']))} → ${titleCase(str(h['to']))}',
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text('${titleCase(str(h['actor_kind']))} · ${fmtDateTime(h['at'])}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                              if (str(h['reason']).isNotEmpty) Text(str(h['reason']), style: const TextStyle(fontSize: 12.5)),
                            ]),
                          ),
                        ]),
                      ),
                  ]),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip(this.icon, this.label, this.onTap, {this.color = AppColors.primary});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  @override
  Widget build(BuildContext context) => Material(
        color: tint(color, 0.10),
        borderRadius: BorderRadius.circular(30),
        child: InkWell(
          borderRadius: BorderRadius.circular(30),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: color)),
            ]),
          ),
        ),
      );
}

void _bonusSheet(BuildContext context, WidgetRef ref, String creatorId) {
  final repo = ref.read(creatorRepositoryProvider);
  final amount = TextEditingController();
  final reason = TextEditingController();
  var kind = 'exceptional_creative';
  var busy = false;
  showFormSheet<void>(context, title: 'Propose a bonus', builder: (ctx) {
    return StatefulBuilder(builder: (ctx, setState) {
      final kobo = nairaToKobo(amount.text);
      final ok = kobo != null && kobo > 0 && reason.text.trim().length >= 10;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('A bonus must be approved and funded by the Super Admin before it can be paid.',
            style: TextStyle(color: AppColors.textSecondary, height: 1.4, fontSize: 13)),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: kind,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Reason category'),
          items: [for (final e in _bonusKinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() => kind = v ?? kind),
        ),
        const SizedBox(height: 14),
        CField(controller: amount, label: 'Amount (₦)', keyboard: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {})),
        CField(controller: reason, label: 'Why does this deserve a bonus?', minLines: 3, maxLines: 5, onChanged: (_) => setState(() {})),
        BigButton(
          label: 'Submit proposal',
          loading: busy,
          onPressed: ok
              ? () async {
                  setState(() => busy = true);
                  final done = await runAction(
                      ctx, () => repo.proposeBonus(creatorId: creatorId, amountKobo: kobo!, kind: kind, reason: reason.text.trim()),
                      success: 'Bonus proposed');
                  if (ctx.mounted) setState(() => busy = false);
                  if (done) {
                    ref.invalidate(creatorBonusesProvider);
                    ref.invalidate(creatorAdminOverviewProvider);
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                }
              : null,
        ),
      ]);
    });
  });
}

void _recommendSheet(BuildContext context, WidgetRef ref, String creatorId) {
  final repo = ref.read(creatorRepositoryProvider);
  final note = TextEditingController();
  var kind = 'renewal';
  var busy = false;
  showFormSheet<void>(context, title: 'Recommend an action', builder: (ctx) {
    return StatefulBuilder(builder: (ctx, setState) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Recommendations go to the Super Admin, who decides.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: kind,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Recommendation'),
          items: [
            for (final e in const {
              'promotion': 'Promotion',
              'demotion': 'Demotion',
              'renewal': 'Renew contract',
              'non_renewal': 'Do not renew',
              'suspension': 'Suspension',
              'termination': 'Termination',
              'bonus': 'Bonus',
            }.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value))
          ],
          onChanged: (v) => setState(() => kind = v ?? kind),
        ),
        const SizedBox(height: 14),
        CField(controller: note, label: 'Your reasoning', minLines: 3, maxLines: 5, onChanged: (_) => setState(() {})),
        BigButton(
          label: 'Send recommendation',
          loading: busy,
          onPressed: note.text.trim().length >= 10
              ? () async {
                  setState(() => busy = true);
                  final done = await runAction(ctx, () => repo.recommend(creatorId: creatorId, kind: kind, note: note.text.trim()),
                      success: 'Recommendation sent');
                  if (ctx.mounted) setState(() => busy = false);
                  if (done && ctx.mounted) Navigator.pop(ctx);
                }
              : null,
        ),
      ]);
    });
  });
}

// ================================================================== invite
class AdminInviteScreen extends ConsumerStatefulWidget {
  const AdminInviteScreen({super.key});
  @override
  ConsumerState<AdminInviteScreen> createState() => _AdminInviteScreenState();
}

class _AdminInviteScreenState extends ConsumerState<AdminInviteScreen> {
  final _id = TextEditingController();
  final _msg = TextEditingController();
  String? _level;
  bool _busy = false;

  @override
  void dispose() {
    _id.dispose();
    _msg.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final levels = ref.watch(creatorLevelsProvider).valueOrNull ?? <Map<String, dynamic>>[];
    final active = levels.where((l) => l['is_active'] == true).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Invite a creator')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        FadeSlide(
          child: SoftCard(
            color: AppColors.surfaceGreen,
            border: false,
            child: Row(children: const [
              Icon(Icons.mark_email_read_rounded, color: AppColors.primary),
              SizedBox(width: 12),
              Expanded(
                child: Text('Invite an existing student by their CONNECT ID. The invitation is traceable and expires after 14 days.',
                    style: TextStyle(height: 1.4, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        CField(controller: _id, label: 'CONNECT ID', hint: 'CNT-XXXXXXXX', onChanged: (_) => setState(() {})),
        DropdownButtonFormField<String?>(
          value: _level,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Proposed level (optional)'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Junior (default)')),
            for (final l in active) DropdownMenuItem<String?>(value: str(l['id']), child: Text(str(l['name']))),
          ],
          onChanged: (v) => setState(() => _level = v),
        ),
        const SizedBox(height: 14),
        CField(controller: _msg, label: 'Personal message (optional)', minLines: 3, maxLines: 5, maxLength: 500),
        BigButton(
          label: 'Send invitation',
          icon: Icons.send_rounded,
          loading: _busy,
          onPressed: _id.text.trim().length < 4
              ? null
              : () async {
                  setState(() => _busy = true);
                  final repo = ref.read(creatorRepositoryProvider);
                  final ok = await runAction(
                      context, () => repo.invite(connectId: _id.text.trim(), levelId: _level, message: _msg.text.trim().isEmpty ? null : _msg.text.trim()),
                      success: 'Invitation sent');
                  if (mounted) setState(() => _busy = false);
                  if (ok) {
                    ref.invalidate(creatorAdminOverviewProvider);
                    if (mounted) context.pop();
                  }
                },
        ),
      ]),
    );
  }
}

// ============================================================= applications
class AdminApplicationsScreen extends ConsumerWidget {
  const AdminApplicationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorApplicationsProvider);
    final repo = ref.read(creatorRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Applications')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(creatorApplicationsProvider),
        child: AsyncView<List<Map<String, dynamic>>>(
          value: async,
          skeleton: const SkeletonList(hero: false),
          onRetry: () => ref.invalidate(creatorApplicationsProvider),
          builder: (list) {
            if (list.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 40),
                EmptyPanel(icon: Icons.how_to_reg_rounded, title: 'No applications', message: 'Applications appear here when the programme is open.'),
              ]);
            }
            final sorted = [...list]..sort((a, b) {
                int rank(Map<String, dynamic> m) => ['applied', 'under_review'].contains(str(m['status'])) ? 0 : 1;
                return rank(a).compareTo(rank(b));
              });
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              itemCount: sorted.length,
              itemBuilder: (_, i) {
                final a = sorted[i];
                final who = asMap(a['applicant']);
                final status = str(a['status']);
                final open = status == 'applied' || status == 'under_review';
                final spec = (a['specialties'] as List?)?.map((e) => e.toString()).toList() ?? <String>[];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FadeSlide(
                    delay: i < 6 ? 30 * i : 0,
                    child: SoftCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          InitialsAvatar(str(who['full_name'], 'Applicant'), size: 44),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(str(who['full_name'], 'Applicant'), style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('${str(who['connect_id'])} · ${fmtDate(a['created_at'])}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                            ]),
                          ),
                          StatusPill(status, dense: true),
                        ]),
                        const SizedBox(height: 10),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final s in spec)
                            InfoPill(icon: categoryIcon(s), text: categoryLabel(s), color: categoryColor(s), soft: tint(categoryColor(s), 0.12)),
                        ]),
                        const SizedBox(height: 10),
                        Text(str(a['motivation']), style: const TextStyle(height: 1.45)),
                        if (str(a['portfolio_url']).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: GestureDetector(
                              onTap: () => launchUrl(Uri.parse(str(a['portfolio_url'])), mode: LaunchMode.externalApplication),
                              child: Text(str(a['portfolio_url']), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        if (str(a['review_note']).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text('Decision note: ${str(a['review_note'])}', style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 12.5)),
                          ),
                        if (open) ...[
                          const SizedBox(height: 14),
                          Row(children: [
                            if (status == 'applied')
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () async {
                                    final ok = await runAction(context, () => repo.reviewApplication(str(a['id']), decision: 'under_review'),
                                        success: 'Marked as under review');
                                    if (ok) ref.invalidate(creatorApplicationsProvider);
                                  },
                                  child: const Text('Start review'),
                                ),
                              ),
                            if (status == 'applied') const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () async {
                                  final note = await showReasonSheet(context,
                                      title: 'Reject application', message: 'The applicant is notified. Add a short note.', confirmLabel: 'Reject', minLength: 3, danger: true);
                                  if (note == null || !context.mounted) return;
                                  final ok = await runAction(context, () => repo.reviewApplication(str(a['id']), decision: 'rejected', note: note),
                                      success: 'Application rejected');
                                  if (ok) {
                                    ref.invalidate(creatorApplicationsProvider);
                                    ref.invalidate(creatorAdminOverviewProvider);
                                  }
                                },
                                style: OutlinedButton.styleFrom(foregroundColor: CP.rose),
                                child: const Text('Reject'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: FilledButton(
                                onPressed: () => _approveSheet(context, ref, a),
                                style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                                child: const Text('Approve'),
                              ),
                            ),
                          ]),
                        ],
                      ]),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

void _approveSheet(BuildContext context, WidgetRef ref, Map<String, dynamic> a) {
  final repo = ref.read(creatorRepositoryProvider);
  final note = TextEditingController();
  String? level;
  var busy = false;
  showFormSheet<void>(context, title: 'Approve application', builder: (ctx) {
    return Consumer(builder: (ctx, ref2, _) {
      final levels = (ref2.watch(creatorLevelsProvider).valueOrNull ?? <Map<String, dynamic>>[])
          .where((l) => l['is_active'] == true)
          .toList();
      return StatefulBuilder(builder: (ctx, setState) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Approval creates the creator profile. A contract offer then activates them.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4)),
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            value: level,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Starting level'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Junior (default)')),
              for (final l in levels) DropdownMenuItem<String?>(value: str(l['id']), child: Text(str(l['name']))),
            ],
            onChanged: (v) => setState(() => level = v),
          ),
          const SizedBox(height: 14),
          CField(controller: note, label: 'Approval note', hint: 'Why this applicant stood out', minLines: 2, maxLines: 4, onChanged: (_) => setState(() {})),
          BigButton(
            label: 'Approve applicant',
            icon: Icons.check_rounded,
            loading: busy,
            onPressed: note.text.trim().length >= 3
                ? () async {
                    setState(() => busy = true);
                    final done = await runAction(
                        ctx, () => repo.reviewApplication(str(a['id']), decision: 'approved', note: note.text.trim(), levelId: level),
                        success: 'Applicant approved');
                    if (ctx.mounted) setState(() => busy = false);
                    if (done) {
                      ref.invalidate(creatorApplicationsProvider);
                      ref.invalidate(creatorAdminOverviewProvider);
                      _refreshPeople(ref);
                      if (ctx.mounted) Navigator.pop(ctx);
                    }
                  }
                : null,
          ),
        ]);
      });
    });
  });
}

Map<String, dynamic>? _findPrevious(List<Map<String, dynamic>> contracts, String kind) {
  for (final c in contracts) {
    final st = str(c['status']);
    if (kind == 'replacement' && st == 'active') return c;
    if (kind == 'renewal' && ['active', 'suspended', 'completed'].contains(st)) return c;
  }
  return null;
}

// ============================================================ offer contract
class AdminOfferContractScreen extends ConsumerStatefulWidget {
  const AdminOfferContractScreen({super.key, required this.creatorId});
  final String creatorId;
  @override
  ConsumerState<AdminOfferContractScreen> createState() => _AdminOfferContractScreenState();
}

class _AdminOfferContractScreenState extends ConsumerState<AdminOfferContractScreen> {
  final _amount = TextEditingController();
  final _expected = TextEditingController();
  final _resp = TextEditingController();
  final _perf = TextEditingController();
  String _kind = 'new';
  String? _levelId;
  DateTime _start = DateTime.now();
  int _months = 3;
  int _validDays = 14;
  bool _busy = false;
  bool _initialised = false;

  @override
  void dispose() {
    _amount.dispose();
    _expected.dispose();
    _resp.dispose();
    _perf.dispose();
    super.dispose();
  }

  void _applyLevel(Map<String, dynamic> l) {
    _levelId = str(l['id']);
    _amount.text = (numOf(l['monthly_rate_kobo']) / 100).toStringAsFixed(0);
    _expected.text = '${numOf(l['expected_deliverables']).toInt()}';
    _months = numOf(l['default_contract_months']).toInt().clamp(1, 24).toInt();
  }

  @override
  Widget build(BuildContext context) {
    final levelsAsync = ref.watch(creatorLevelsProvider);
    final detail = ref.watch(creatorAdminDetailProvider(widget.creatorId));
    final repo = ref.read(creatorRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Offer a contract')),
      body: AsyncView<List<Map<String, dynamic>>>(
        value: levelsAsync,
        onRetry: () => ref.invalidate(creatorLevelsProvider),
        builder: (allLevels) {
          final levels = allLevels.where((l) => l['is_active'] == true).toList();
          final d = detail.valueOrNull ?? <String, dynamic>{};
          final creator = asMap(d['creator']);
          final contracts = asList(d['contracts']);
          if (!_initialised && levels.isNotEmpty) {
            _initialised = true;
            final current = levels.where((l) => str(l['name']) == str(creator['level'])).toList();
            _applyLevel(current.isNotEmpty ? current.first : levels.first);
          }
          final Map<String, dynamic>? previous = _findPrevious(contracts, _kind);
          final hasLive = contracts.any((c) => ['active', 'suspended'].contains(str(c['status'])));
          final level = levels.where((l) => str(l['id']) == _levelId).toList();
          final lv = level.isEmpty ? <String, dynamic>{} : level.first;
          final end = DateTime(_start.year, _start.month + _months, _start.day).subtract(const Duration(days: 1));
          final amountKobo = nairaToKobo(_amount.text);
          final inRange = amountKobo != null &&
              amountKobo >= numOf(lv['rate_min_kobo']) &&
              amountKobo <= numOf(lv['rate_max_kobo']);
          final needsPrev = _kind != 'new';
          final valid = _levelId != null && amountKobo != null && inRange && (!needsPrev || previous != null);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              FadeSlide(
                child: SoftCard(
                  child: Row(children: [
                    InitialsAvatar(str(creator['name'], '?'), size: 46),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(str(creator['name'], 'Creator'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text('Currently ${str(creator['level'])} · ${titleCase(str(creator['status']))}',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                      ]),
                    ),
                  ]),
                ),
              ),
              const SectionTitle('Type of contract'),
              ChipRow(
                options: {
                  'new': 'First contract',
                  if (hasLive || contracts.any((c) => str(c['status']) == 'completed')) 'renewal': 'Renewal',
                  if (hasLive) 'replacement': 'Promotion / change of level',
                },
                selected: _kind,
                onSelected: (v) => setState(() {
                  _kind = v;
                  final p = _findPrevious(contracts, v);
                  if (v == 'renewal' && p != null) {
                    final e = parseDate(p['ended_on'] ?? p['end_date']);
                    if (e != null) _start = e.add(const Duration(days: 1));
                  }
                  if (v == 'replacement') _start = DateTime.now();
                }),
              ),
              if (needsPrev && previous == null)
                const Padding(
                  padding: EdgeInsets.only(top: 8, left: 4),
                  child: Text('No suitable previous contract was found for this type.', style: TextStyle(color: CP.rose, fontSize: 12.5)),
                ),
              const SectionTitle('Terms'),
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  DropdownButtonFormField<String>(
                    value: _levelId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Creator level'),
                    items: [for (final l in levels) DropdownMenuItem(value: str(l['id']), child: Text(str(l['name'])))],
                    onChanged: (v) {
                      final m = levels.where((l) => str(l['id']) == v).toList();
                      if (m.isNotEmpty) setState(() => _applyLevel(m.first));
                    },
                  ),
                  const SizedBox(height: 14),
                  CField(
                    controller: _amount,
                    label: 'Monthly compensation (₦)',
                    keyboard: const TextInputType.numberWithOptions(decimal: true),
                    helper: lv.isEmpty ? null : 'Allowed for this level: ${kobo(lv['rate_min_kobo'])} to ${kobo(lv['rate_max_kobo'])}',
                    onChanged: (_) => setState(() {}),
                  ),
                  CField(controller: _expected, label: 'Deliverables expected per month', keyboard: TextInputType.number),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_rounded, color: AppColors.primary),
                    title: const Text('Start date', style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(fmtDate(_start.toIso8601String())),
                    trailing: const Icon(Icons.edit_calendar_rounded),
                    onTap: () async {
                      final p = await showDatePicker(
                          context: context, initialDate: _start, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 365)));
                      if (p != null) setState(() => _start = p);
                    },
                  ),
                  Row(children: [
                    const Expanded(child: Text('Duration', style: TextStyle(fontWeight: FontWeight.w700))),
                    IconButton(onPressed: _months > 1 ? () => setState(() => _months--) : null, icon: const Icon(Icons.remove_circle_outline_rounded)),
                    Text('$_months month${_months == 1 ? '' : 's'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    IconButton(onPressed: _months < 24 ? () => setState(() => _months++) : null, icon: const Icon(Icons.add_circle_outline_rounded)),
                  ]),
                  Row(children: [
                    const Expanded(child: Text('Offer stays open', style: TextStyle(fontWeight: FontWeight.w700))),
                    IconButton(onPressed: _validDays > 1 ? () => setState(() => _validDays--) : null, icon: const Icon(Icons.remove_circle_outline_rounded)),
                    Text('$_validDays days', style: const TextStyle(fontWeight: FontWeight.w800)),
                    IconButton(onPressed: _validDays < 60 ? () => setState(() => _validDays++) : null, icon: const Icon(Icons.add_circle_outline_rounded)),
                  ]),
                  const SizedBox(height: 8),
                  CField(controller: _resp, label: 'Responsibilities (optional, defaults to the level)', minLines: 2, maxLines: 5),
                  CField(controller: _perf, label: 'Performance requirements (optional)', minLines: 2, maxLines: 4),
                ]),
              ),
              const SectionTitle('Summary'),
              SoftCard(
                color: AppColors.surfaceGreen,
                border: false,
                child: Column(children: [
                  InfoRow('Level', str(lv['name'], '—')),
                  InfoRow('Monthly pay', amountKobo == null ? '—' : formatNaira(amountKobo), bold: true),
                  InfoRow('Runs', '${fmtDate(_start.toIso8601String())} to ${fmtDate(end.toIso8601String())}'),
                  const SizedBox(height: 6),
                  const Text('Terms are locked once offered. A level change takes effect when the creator accepts and the contract starts.',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4)),
                ]),
              ),
              const SizedBox(height: 16),
              BigButton(
                label: 'Send offer',
                icon: Icons.send_rounded,
                loading: _busy,
                onPressed: !valid
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        final ok = await runAction(
                            context,
                            () => repo.offerContract(
                                  creatorId: widget.creatorId,
                                  levelId: _levelId!,
                                  start: _start,
                                  months: _months,
                                  monthlyKobo: amountKobo,
                                  expected: int.tryParse(_expected.text.trim()),
                                  responsibilities: _resp.text.trim().isEmpty ? null : _resp.text.trim(),
                                  performance: _perf.text.trim().isEmpty ? null : _perf.text.trim(),
                                  previousId: needsPrev ? str(previous?['id']) : null,
                                  changeKind: needsPrev ? _kind : null,
                                  validDays: _validDays,
                                ),
                            success: 'Offer sent');
                        if (mounted) setState(() => _busy = false);
                        if (ok) {
                          _refreshPeople(ref, widget.creatorId);
                          if (mounted) context.pop();
                        }
                      },
              ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================== assessment
class AdminAssessmentScreen extends ConsumerStatefulWidget {
  const AdminAssessmentScreen({super.key, required this.creatorId});
  final String creatorId;
  @override
  ConsumerState<AdminAssessmentScreen> createState() => _AdminAssessmentScreenState();
}

class _AdminAssessmentScreenState extends ConsumerState<AdminAssessmentScreen> {
  DateTime _month = addMonths(firstOfMonth(DateTime.now()), -1);
  double _quality = 20;
  double _originality = 12;
  double _accuracy = 12;
  double _reliability = 12;
  final _feedback = TextEditingController();
  final _improve = TextEditingController();
  final _amend = TextEditingController();
  String _recommendation = 'none';
  String? _savedId;
  bool _busy = false;

  @override
  void dispose() {
    _feedback.dispose();
    _improve.dispose();
    _amend.dispose();
    super.dispose();
  }

  Future<String?> _save() async {
    final repo = ref.read(creatorRepositoryProvider);
    try {
      final id = await repo.saveAssessment(
        creatorId: widget.creatorId,
        month: _month,
        quality: _quality,
        originality: _originality,
        accuracy: _accuracy,
        reliability: _reliability,
        feedback: _feedback.text.trim().isEmpty ? null : _feedback.text.trim(),
        improvement: _improve.text.trim().isEmpty ? null : _improve.text.trim(),
        recommendation: _recommendation,
        amendReason: _amend.text.trim().isEmpty ? null : _amend.text.trim(),
      );
      if (mounted) setState(() => _savedId = id);
      return id;
    } catch (e) {
      if (mounted) toast(context, creatorErrorMessage(e), error: true);
      return null;
    }
  }

  Widget _slider(String label, double value, double max, ValueChanged<double> onChanged, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
          Text('${value.toStringAsFixed(1)} / ${max.toInt()}', style: TextStyle(fontWeight: FontWeight.w800, color: color)),
        ]),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(activeTrackColor: color, thumbColor: color, inactiveTrackColor: tint(color, 0.18)),
          child: Slider(value: value, min: 0, max: max, divisions: (max * 2).toInt(), onChanged: onChanged),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(creatorAdminDetailProvider(widget.creatorId)).valueOrNull;
    final name = str(asMap(asMap(detail)['creator'])['name'], 'Creator');
    final sub = _quality + _originality + _accuracy + _reliability;
    return Scaffold(
      appBar: AppBar(title: const Text('Monthly assessment')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        SoftCard(
          child: Row(children: [
            IconButton(onPressed: () => setState(() => _month = addMonths(_month, -1)), icon: const Icon(Icons.chevron_left_rounded)),
            Expanded(
              child: Column(children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(fmtMonth(_month.toIso8601String()), style: const TextStyle(color: AppColors.textSecondary)),
              ]),
            ),
            IconButton(
              onPressed: _month.isBefore(firstOfMonth(DateTime.now())) ? () => setState(() => _month = addMonths(_month, 1)) : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ]),
        ),
        const SectionTitle('Scores'),
        SoftCard(
          child: Column(children: [
            _slider('Quality of work', _quality, 30, (v) => setState(() => _quality = v), CP.violet),
            _slider('Originality', _originality, 15, (v) => setState(() => _originality = v), CP.blue),
            _slider('Accuracy', _accuracy, 15, (v) => setState(() => _accuracy = v), CP.amber),
            _slider('Reliability and deadlines', _reliability, 15, (v) => setState(() => _reliability = v), CP.gold),
            const Divider(height: 20),
            Row(children: [
              const Icon(Icons.auto_graph_rounded, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Completion (25 points) is calculated by the system from approved deliverables.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.35)),
              ),
            ]),
            const SizedBox(height: 8),
            InfoRow('Your scores so far', '${sub.toStringAsFixed(1)} / 75', bold: true),
          ]),
        ),
        const SectionTitle('Feedback'),
        SoftCard(
          child: Column(children: [
            CField(controller: _feedback, label: 'Feedback for the creator', minLines: 3, maxLines: 6, maxLength: 2000),
            CField(controller: _improve, label: 'How they can improve', minLines: 2, maxLines: 5, maxLength: 2000),
            DropdownButtonFormField<String>(
              value: _recommendation,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Recommendation'),
              items: [
                for (final e in const {
                  'none': 'No recommendation',
                  'recognition': 'Recognition',
                  'improvement_plan': 'Improvement plan',
                  'promotion': 'Promotion',
                  'renewal': 'Renewal',
                  'non_renewal': 'Non-renewal',
                  'bonus': 'Bonus',
                  'performance_review': 'Serious performance review',
                }.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value))
              ],
              onChanged: (v) => setState(() => _recommendation = v ?? 'none'),
            ),
            const SizedBox(height: 14),
            CField(controller: _amend, label: 'Amendment reason (only if changing a finalised review)'),
          ]),
        ),
        const SizedBox(height: 8),
        const Text('A low score never cancels payment for work that has already been accepted.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: BigButton(
              label: 'Save draft',
              tonal: true,
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      final id = await _save();
                      if (mounted) {
                        setState(() => _busy = false);
                        if (id != null) toast(context, 'Draft saved');
                      }
                    },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: BigButton(
              label: 'Finalise',
              icon: Icons.verified_rounded,
              loading: _busy,
              onPressed: _busy
                  ? null
                  : () async {
                      final yes = await confirmDialog(context,
                          title: 'Finalise this review?',
                          message: 'The creator is notified and the review can no longer be edited, only amended.',
                          confirmLabel: 'Finalise');
                      if (!yes) return;
                      setState(() => _busy = true);
                      final id = await _save();
                      if (id != null && mounted) {
                        final repo = ref.read(creatorRepositoryProvider);
                        final ok = await runAction(context, () => repo.finalizeAssessment(id), success: 'Review finalised');
                        if (ok) {
                          _refreshPeople(ref, widget.creatorId);
                          if (mounted) context.pop();
                        }
                      }
                      if (mounted) setState(() => _busy = false);
                    },
            ),
          ),
        ]),
      ]),
    );
  }
}
