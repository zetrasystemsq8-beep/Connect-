import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../data/creator_providers.dart';
import '../data/creator_repository.dart';
import 'creator_ui.dart';

class CreatorAdminHubScreen extends ConsumerStatefulWidget {
  const CreatorAdminHubScreen({super.key});
  @override
  ConsumerState<CreatorAdminHubScreen> createState() => _CreatorAdminHubScreenState();
}

class _CreatorAdminHubScreenState extends ConsumerState<CreatorAdminHubScreen> {
  int _tab = 0;
  static const _titles = ['Creator management', 'Creators', 'Work', 'Money'];

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(creatorIsAdminProvider);
    final isSuper = ref.watch(creatorIsSuperProvider).valueOrNull == true;
    return isAdmin.when(
      loading: () => Scaffold(appBar: AppBar(title: const Text('Creator management')), body: const SkeletonList()),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Creator management')),
        body: EmptyPanel(icon: Icons.error_outline_rounded, title: 'Could not load', message: creatorErrorMessage(e)),
      ),
      data: (ok) {
        if (!ok) {
          return Scaffold(
            appBar: AppBar(title: const Text('Creator management')),
            body: const EmptyPanel(
              icon: Icons.lock_rounded,
              title: 'Administrators only',
              message: 'You need an administrator role to manage the Creator Programme.',
            ),
          );
        }
        final tabs = <Widget>[
          _OverviewTab(isSuper: isSuper, onJump: (i) => setState(() => _tab = i)),
          const _PeopleTab(),
          const _WorkTab(),
          _MoneyTab(isSuper: isSuper),
        ];
        return Scaffold(
          appBar: AppBar(
            title: Text(_titles[_tab]),
            actions: [
              if (_tab == 1)
                IconButton(
                  tooltip: 'Invite a creator',
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  onPressed: () => context.push('/creator-admin/invite'),
                ),
              if (isSuper)
                IconButton(
                  tooltip: 'Creator levels and pay',
                  icon: const Icon(Icons.tune_rounded),
                  onPressed: () => context.push('/creator-admin/levels'),
                ),
              const SizedBox(width: 4),
            ],
          ),
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            child: KeyedSubtree(key: ValueKey<int>(_tab), child: tabs[_tab]),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard_rounded), label: 'Overview'),
              NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: 'Creators'),
              NavigationDestination(icon: Icon(Icons.assignment_outlined), selectedIcon: Icon(Icons.assignment_rounded), label: 'Work'),
              NavigationDestination(icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments_rounded), label: 'Money'),
            ],
          ),
        );
      },
    );
  }
}

// ================================================================== overview
class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({required this.isSuper, required this.onJump});
  final bool isSuper;
  final ValueChanged<int> onJump;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorAdminOverviewProvider);
    final repo = ref.read(creatorRepositoryProvider);
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async => ref.invalidate(creatorAdminOverviewProvider),
      child: AsyncView<Map<String, dynamic>>(
        value: async,
        onRetry: () => ref.invalidate(creatorAdminOverviewProvider),
        builder: (d) {
          final byStatus = asMap(d['creators_by_status']);
          final pay = asMap(d['payments_awaiting_confirmation']);
          final active = numOf(byStatus['active']).toInt();
          int n(String k) => numOf(d[k]).toInt();

          final attention = <Widget>[
            if (n('open_applications') > 0)
              _Attention(Icons.how_to_reg_rounded, CP.blue, CP.blueSoft, 'Applications to review', n('open_applications'),
                  () => context.push('/creator-admin/applications')),
            if (n('awaiting_review') > 0)
              _Attention(Icons.rate_review_rounded, CP.violet, CP.violetSoft, 'Deliverables awaiting review', n('awaiting_review'),
                  () => onJump(2)),
            if (numOf(pay['count']) > 0)
              _Attention(Icons.pending_actions_rounded, CP.amber, CP.amberSoft, 'Payments to confirm', numOf(pay['count']).toInt(),
                  () => context.push('/creator-admin/payments')),
            if (n('open_flags') > 0)
              _Attention(Icons.flag_rounded, CP.rose, CP.roseSoft, 'Open originality flags', n('open_flags'), null),
            if (n('offers_pending') > 0)
              _Attention(Icons.local_offer_rounded, const Color(0xFF9A6A00), CP.goldSoft, 'Contract offers awaiting reply',
                  n('offers_pending'), null),
            if (n('pending_adjustments') > 0)
              _Attention(Icons.tune_rounded, CP.violet, CP.violetSoft, 'Payroll adjustments pending', n('pending_adjustments'),
                  () => context.push('/creator-admin/payroll')),
            if (n('pending_bonuses') > 0)
              _Attention(Icons.celebration_rounded, const Color(0xFF9A6A00), CP.goldSoft, 'Bonuses awaiting action',
                  n('pending_bonuses'), () => context.push('/creator-admin/bonuses')),
          ];

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              FadeSlide(
                child: GradientHero(
                  gradient: CP.nightGradient,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Creator programme', style: TextStyle(color: white(0.8), fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      CountUp(
                        value: active.toDouble(),
                        builder: (v) => Text(v.round().toString(),
                            style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w800, height: 1)),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text('active creators', style: TextStyle(color: white(0.85), fontWeight: FontWeight.w600)),
                      ),
                    ]),
                    const SizedBox(height: 18),
                    Row(children: [
                      _Mini('In review', '${n('awaiting_review')}'),
                      _Mini('To confirm', '${numOf(pay['count']).toInt()}'),
                      _Mini('Owed', kobo(d['outstanding_kobo'])),
                    ]),
                  ]),
                ),
              ),
              const SectionTitle('Needs your attention'),
              if (attention.isEmpty)
                const SoftCard(
                  child: EmptyPanel(
                    icon: Icons.task_alt_rounded,
                    title: 'All clear',
                    message: 'No reviews, payments or decisions are waiting right now.',
                  ),
                )
              else
                for (var i = 0; i < attention.length; i++)
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: FadeSlide(delay: 40 * i, child: attention[i])),
              const SectionTitle('Quick actions'),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 2.3,
                children: [
                  _Quick(Icons.person_add_alt_1_rounded, 'Invite creator', () => context.push('/creator-admin/invite')),
                  _Quick(Icons.how_to_reg_rounded, 'Applications', () => context.push('/creator-admin/applications')),
                  _Quick(Icons.add_task_rounded, 'New assignment', () => context.push('/creator-admin/assignment/new')),
                  _Quick(Icons.calculate_rounded, 'Payroll', () => context.push('/creator-admin/payroll')),
                  _Quick(Icons.fact_check_rounded, 'Payments', () => context.push('/creator-admin/payments')),
                  _Quick(Icons.celebration_rounded, 'Bonuses', () => context.push('/creator-admin/bonuses')),
                  if (isSuper) _Quick(Icons.savings_rounded, 'Funding', () => context.push('/creator-admin/funding')),
                  _Quick(Icons.bar_chart_rounded, 'Analytics', () => context.push('/creator-admin/analytics')),
                ],
              ),
              const SectionTitle('Programme controls'),
              SoftCard(
                child: Column(children: [
                  if (isSuper)
                    SwitchListTile(
                      value: d['applications_open'] == true,
                      activeColor: AppColors.primary,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Accept applications', style: TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: const Text('When off, creators join by invitation only.'),
                      onChanged: (v) async {
                        final ok = await runAction(context, () => repo.setApplicationsOpen(v),
                            success: v ? 'Applications are open' : 'Applications are closed');
                        if (ok) ref.invalidate(creatorAdminOverviewProvider);
                      },
                    )
                  else
                    InfoRow('Applications', d['applications_open'] == true ? 'Open' : 'Closed (invitation only)'),
                  const Divider(height: 20),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(color: AppColors.surfaceGreen, borderRadius: BorderRadius.circular(13)),
                      child: const Icon(Icons.update_rounded, color: AppColors.primary),
                    ),
                    title: const Text('Run contract maintenance', style: TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: const Text('Expires old offers, completes ended contracts and syncs levels.'),
                    onTap: () async {
                      try {
                        final r = await repo.runMaintenance();
                        if (context.mounted) {
                          toast(
                              context,
                              'Done: ${numOf(r['contracts_completed']).toInt()} contracts completed, '
                              '${numOf(r['creators_expired']).toInt()} creators expired, '
                              '${numOf(r['offers_expired']).toInt()} offers expired.');
                        }
                        ref.invalidate(creatorAdminOverviewProvider);
                      } catch (e) {
                        if (context.mounted) toast(context, creatorErrorMessage(e), error: true);
                      }
                    },
                  ),
                ]),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
          ),
          Text(label, style: TextStyle(color: white(0.75), fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _Attention extends StatelessWidget {
  const _Attention(this.icon, this.color, this.soft, this.title, this.count, this.onTap);
  final IconData icon;
  final Color color;
  final Color soft;
  final String title;
  final int count;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => SoftCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(13)),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(30)),
            child: Text('$count', style: TextStyle(color: color, fontWeight: FontWeight.w800)),
          ),
          if (onTap != null) const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
        ]),
      );
}

class _Quick extends StatelessWidget {
  const _Quick(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => SoftCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: AppColors.surfaceGreen, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))),
        ]),
      );
}

// ==================================================================== people
class _PeopleTab extends ConsumerStatefulWidget {
  const _PeopleTab();
  @override
  ConsumerState<_PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends ConsumerState<_PeopleTab> {
  String _status = '';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(creatorAdminListProvider(_status));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: TextField(
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          decoration: const InputDecoration(
            hintText: 'Search by name or CONNECT ID',
            prefixIcon: Icon(Icons.search_rounded),
            contentPadding: EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
      ChipRow(
        options: const {
          '': 'All',
          'active': 'Active',
          'approved': 'Awaiting contract',
          'suspended': 'Suspended',
          'expired': 'Expired',
          'terminated': 'Terminated',
        },
        selected: _status,
        onSelected: (v) => setState(() => _status = v),
      ),
      const SizedBox(height: 10),
      Expanded(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async => ref.invalidate(creatorAdminListProvider(_status)),
          child: AsyncView<List<Map<String, dynamic>>>(
            value: async,
            skeleton: const SkeletonList(hero: false),
            onRetry: () => ref.invalidate(creatorAdminListProvider(_status)),
            builder: (all) {
              final list = _query.isEmpty
                  ? all
                  : all
                      .where((c) => str(c['name']).toLowerCase().contains(_query) || str(c['connect_id']).toLowerCase().contains(_query))
                      .toList();
              if (list.isEmpty) {
                return ListView(children: [
                  EmptyPanel(
                    icon: Icons.groups_rounded,
                    title: 'No creators found',
                    message: 'Invite students to the programme or change the filter.',
                    action: BigButton(label: 'Invite a creator', icon: Icons.person_add_alt_1_rounded, onPressed: () => context.push('/creator-admin/invite')),
                  ),
                ]);
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final c = list[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: FadeSlide(
                      delay: i < 8 ? 30 * i : 0,
                      child: SoftCard(
                        onTap: () => context.push('/creator-admin/people/${str(c['id'])}'),
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          InitialsAvatar(str(c['name'], '?'), size: 48),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(str(c['name'], 'Student'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                              const SizedBox(height: 2),
                              Text('${str(c['connect_id'])} · ${str(c['level'])}',
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                              if (c['contract_end'] != null)
                                Text('Contract ends ${fmtDate(c['contract_end'])}',
                                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5)),
                            ]),
                          ),
                          StatusPill(str(c['status']), dense: true),
                        ]),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    ]);
  }
}

// ===================================================================== work
class _WorkTab extends ConsumerWidget {
  const _WorkTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(creatorReviewQueueProvider);
    final assignments = ref.watch(creatorAdminAssignmentsProvider);
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async {
        ref.invalidate(creatorReviewQueueProvider);
        ref.invalidate(creatorAdminAssignmentsProvider);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          BigButton(
            label: 'New assignment',
            icon: Icons.add_task_rounded,
            onPressed: () => context.push('/creator-admin/assignment/new'),
          ),
          const SectionTitle('Awaiting review'),
          queue.when(
            loading: () => const Skeleton(height: 90, radius: 20),
            error: (e, _) => EmptyPanel(icon: Icons.error_outline_rounded, title: 'Could not load', message: creatorErrorMessage(e)),
            data: (list) {
              if (list.isEmpty) {
                return const SoftCard(
                  child: EmptyPanel(
                      icon: Icons.done_all_rounded, title: 'Review queue is empty', message: 'Submitted work will appear here.'),
                );
              }
              return Column(children: [
                for (var i = 0; i < list.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: FadeSlide(
                      delay: i < 6 ? 30 * i : 0,
                      child: SoftCard(
                        onTap: () => context.push('/creator-admin/review/${str(list[i]['deliverable_id'])}', extra: list[i]),
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(color: tint(categoryColor(str(list[i]['category'])), 0.12), borderRadius: BorderRadius.circular(14)),
                            child: Icon(categoryIcon(str(list[i]['category'])), color: categoryColor(str(list[i]['category']))),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(str(list[i]['title']), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('${str(list[i]['creator'])} · submitted ${fmtDate(list[i]['submitted_at'])}',
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                            ]),
                          ),
                          StatusPill(str(list[i]['status']), dense: true),
                        ]),
                      ),
                    ),
                  ),
              ]);
            },
          ),
          const SectionTitle('Assignments'),
          assignments.when(
            loading: () => const Skeleton(height: 90, radius: 20),
            error: (e, _) => EmptyPanel(icon: Icons.error_outline_rounded, title: 'Could not load', message: creatorErrorMessage(e)),
            data: (list) {
              if (list.isEmpty) {
                return const SoftCard(
                  child: EmptyPanel(
                      icon: Icons.assignment_rounded, title: 'No assignments yet', message: 'Create an assignment and assign it to your creators.'),
                );
              }
              return Column(children: [
                for (final a in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftCard(
                      onTap: () => context.push('/creator-admin/assignment/${str(a['id'])}'),
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(color: tint(categoryColor(str(a['category'])), 0.12), borderRadius: BorderRadius.circular(14)),
                          child: Icon(categoryIcon(str(a['category'])), color: categoryColor(str(a['category']))),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(str(a['title']), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text('Due ${fmtDate(a['deadline'])} · ${titleCase(str(a['priority']))} priority',
                                style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                          ]),
                        ),
                        StatusPill(str(a['status']), dense: true),
                      ]),
                    ),
                  ),
              ]);
            },
          ),
        ],
      ),
    );
  }
}

// ==================================================================== money
class _MoneyTab extends ConsumerWidget {
  const _MoneyTab({required this.isSuper});
  final bool isSuper;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = firstOfMonth(DateTime.now());
    final payroll = ref.watch(creatorPayrollProvider(month));
    final queue = ref.watch(creatorPaymentsQueueProvider);
    final funding = isSuper ? ref.watch(creatorFundingProvider(month)) : null;
    final period = asMap(asMap(payroll.valueOrNull)['period']);
    final lines = asList(asMap(payroll.valueOrNull)['lines']);
    final totalDue = lines.fold<num>(0, (s, l) => s + numOf(l['total_due_kobo']));
    final totalPaid = lines.fold<num>(0, (s, l) => s + numOf(l['paid_kobo']));
    final pending = queue.valueOrNull ?? <Map<String, dynamic>>[];
    final pendingSum = pending.fold<num>(0, (s, p) => s + numOf(p['amount_kobo']));
    final fundingRows = funding?.valueOrNull ?? <Map<String, dynamic>>[];
    final payrollFunding = fundingRows.where((f) => str(f['pool']) == 'payroll').toList();

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async {
        ref.invalidate(creatorPayrollProvider(month));
        ref.invalidate(creatorPaymentsQueueProvider);
        if (isSuper) ref.invalidate(creatorFundingProvider(month));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          FadeSlide(
            child: GradientHero(
              gradient: CP.goldGradient,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(fmtMonth(month), style: TextStyle(color: white(0.85), fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                const Text('Creator payroll', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                Row(children: [
                  _Mini('Due so far', kobo(totalDue)),
                  _Mini('Paid', kobo(totalPaid)),
                  _Mini('Status', period.isEmpty ? 'Not opened' : statusStyle(str(period['status'])).label),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          _MoneyLink(
            icon: Icons.calculate_rounded,
            color: CP.blue,
            soft: CP.blueSoft,
            title: 'Payroll',
            subtitle: 'Open, calculate and approve a month. Adjust lines and record payments.',
            onTap: () => context.push('/creator-admin/payroll'),
          ),
          const SizedBox(height: 10),
          _MoneyLink(
            icon: Icons.fact_check_rounded,
            color: CP.amber,
            soft: CP.amberSoft,
            title: 'Payments to confirm',
            subtitle: pending.isEmpty ? 'Nothing waiting' : '${pending.length} waiting · ${kobo(pendingSum)}',
            onTap: () => context.push('/creator-admin/payments'),
          ),
          const SizedBox(height: 10),
          _MoneyLink(
            icon: Icons.celebration_rounded,
            color: const Color(0xFF9A6A00),
            soft: CP.goldSoft,
            title: 'Bonuses',
            subtitle: 'Propose, approve and fund creator bonuses.',
            onTap: () => context.push('/creator-admin/bonuses'),
          ),
          if (isSuper) ...[
            const SizedBox(height: 10),
            _MoneyLink(
              icon: Icons.savings_rounded,
              color: AppColors.primary,
              soft: AppColors.surfaceGreen,
              title: 'Funding',
              subtitle: payrollFunding.isEmpty
                  ? 'Approve funding before payroll is committed.'
                  : 'Payroll available this month: ${kobo(payrollFunding.first['available_kobo'])}',
              onTap: () => context.push('/creator-admin/funding'),
            ),
          ],
          const SizedBox(height: 10),
          _MoneyLink(
            icon: Icons.bar_chart_rounded,
            color: CP.violet,
            soft: CP.violetSoft,
            title: 'Analytics',
            subtitle: 'Spend, deliverables, quality and campaign results.',
            onTap: () => context.push('/creator-admin/analytics'),
          ),
        ],
      ),
    );
  }
}

class _MoneyLink extends StatelessWidget {
  const _MoneyLink({required this.icon, required this.color, required this.soft, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final Color color;
  final Color soft;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => SoftCard(
        onTap: onTap,
        child: Row(children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(16)),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.3)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
        ]),
      );
}
