import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/error_state.dart';
import '../data/creator_providers.dart';
import '../data/creator_repository.dart';
import 'creator_contract_screens.dart';
import 'creator_money_screens.dart';
import 'creator_ui.dart';
import 'creator_work_screens.dart';

/// Entry point of the creator area. Decides between the programme landing page
/// (not a creator yet) and the Creator Studio (approved creators).
class CreatorHubScreen extends ConsumerWidget {
  const CreatorHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(creatorProgrammeProvider);
    return info.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Creator Studio')),
        body: const SkeletonList(),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Creator Studio')),
        body: ErrorState(
          message: creatorErrorMessage(e),
          onRetry: () => ref.invalidate(creatorProgrammeProvider),
        ),
      ),
      data: (d) => d['is_creator'] == true ? const CreatorShell() : CreatorLanding(info: d),
    );
  }
}

// ============================================================ landing (joiners)
class CreatorLanding extends ConsumerWidget {
  const CreatorLanding({super.key, required this.info});
  final Map<String, dynamic> info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invitation = asMap(info['open_invitation']);
    final application = asMap(info['open_application']);
    final applicationsOpen = info['applications_open'] == true;
    final lastRejection = parseDate(info['last_rejection']);
    final cooling = lastRejection != null && DateTime.now().difference(lastRejection).inDays < 30;

    return Scaffold(
      appBar: AppBar(title: const Text('Creator Studio')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(creatorProgrammeProvider),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            FadeSlide(
              child: GradientHero(
                gradient: CP.nightGradient,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: white(0.14), borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.auto_awesome_rounded, color: CP.gold, size: 26),
                  ),
                  const SizedBox(height: 16),
                  const Text('Create for CONNECT.\nGet paid every month.',
                      style: TextStyle(color: Colors.white, fontSize: 27, height: 1.15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Text('Join the student creator team. Design, write and teach for your campus, '
                      'build a real portfolio and earn a monthly creator income.',
                      style: TextStyle(color: white(0.82), height: 1.45, fontSize: 14)),
                  const SizedBox(height: 16),
                  Wrap(spacing: 8, runSpacing: 8, children: const [
                    _HeroChip(Icons.payments_rounded, 'Monthly pay'),
                    _HeroChip(Icons.image_rounded, 'Images & articles'),
                    _HeroChip(Icons.workspace_premium_rounded, 'Build your portfolio'),
                  ]),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            if (invitation.isNotEmpty) FadeSlide(delay: 80, child: _InvitationCard(invitation: invitation)),
            if (application.isNotEmpty) FadeSlide(delay: 80, child: _ApplicationStatusCard(application: application)),
            if (invitation.isEmpty && application.isEmpty)
              FadeSlide(
                delay: 80,
                child: applicationsOpen && !cooling
                    ? SoftCard(
                        gradient: CP.goldGradient,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Applications are open',
                              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text('Tell us what you can create. An administrator reviews every application.',
                              style: TextStyle(color: white(0.9), height: 1.4)),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: () => showApplySheet(context, ref),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF8A5A00),
                              minimumSize: const Size.fromHeight(50),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                            ),
                            child: const Text('Apply to become a creator'),
                          ),
                        ]),
                      )
                    : SoftCard(
                        child: Row(children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(color: CP.goldSoft, borderRadius: BorderRadius.circular(14)),
                            child: const Icon(Icons.mail_lock_rounded, color: CP.gold),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(cooling ? 'You can apply again soon' : 'Applications are closed',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                              const SizedBox(height: 3),
                              Text(
                                  cooling
                                      ? 'You can reapply 30 days after a previous application was reviewed.'
                                      : 'New creators currently join by invitation. If you are invited, the invitation will appear here.',
                                  style: const TextStyle(color: AppColors.textSecondary, height: 1.35, fontSize: 13)),
                            ]),
                          ),
                        ]),
                      ),
              ),
            const SectionTitle('What you can create'),
            const FadeSlide(
              delay: 120,
              child: _ValueTile(Icons.palette_rounded, CP.violet, CP.violetSoft, 'Graphic design',
                  'Announcement graphics, event flyers, campaign posters and opportunity banners.'),
            ),
            const SizedBox(height: 10),
            const FadeSlide(
              delay: 180,
              child: _ValueTile(Icons.auto_stories_rounded, AppColors.primary, AppColors.surfaceGreen, 'Written content',
                  'Campus articles, student guides, news updates and useful explainers.'),
            ),
            const SizedBox(height: 10),
            const FadeSlide(
              delay: 240,
              child: _ValueTile(Icons.insights_rounded, CP.blue, CP.blueSoft, 'Educational infographics',
                  'Study guides, academic tips, diagrams and survival guides for students.'),
            ),
            const SectionTitle('How it works'),
            const FadeSlide(
              delay: 300,
              child: SoftCard(
                child: Column(children: [
                  _Step(1, 'Get invited or apply', 'Administrators review every creator.'),
                  _Step(2, 'Sign your contract', 'Your level, monthly pay and duties are written down clearly.'),
                  _Step(3, 'Take assignments', 'Create images, PDFs or articles. Revisions are built in.'),
                  _Step(4, 'Get reviewed and paid', 'Approved work earns your monthly pay by bank transfer.', last: true),
                ]),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: Text('No video uploads: Creator Studio is built for images, PDFs and written content.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tint(AppColors.textSecondary, 0.9), fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(color: white(0.14), borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );
}

class _ValueTile extends StatelessWidget {
  const _ValueTile(this.icon, this.color, this.soft, this.title, this.text);
  final IconData icon;
  final Color color;
  final Color soft;
  final String title;
  final String text;
  @override
  Widget build(BuildContext context) => SoftCard(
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
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 3),
              Text(text, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.35)),
            ]),
          ),
        ]),
      );
}

class _Step extends StatelessWidget {
  const _Step(this.n, this.title, this.text, {this.last = false});
  final int n;
  final String title;
  final String text;
  final bool last;
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: CP.heroGradient),
              child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
            if (!last) Expanded(child: Container(width: 2, color: AppColors.border)),
          ]),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(text, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.35)),
              ]),
            ),
          ),
        ]),
      );
}

class _InvitationCard extends ConsumerWidget {
  const _InvitationCard({required this.invitation});
  final Map<String, dynamic> invitation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(creatorRepositoryProvider);
    final id = str(invitation['id']);
    return SoftCard(
      gradient: CP.heroGradient,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.mark_email_unread_rounded, color: Colors.white),
          const SizedBox(width: 8),
          const Text('You are invited!',
              style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 8),
        Text(
            str(invitation['message']).isEmpty
                ? 'An administrator invited you to join the CONNECT Creator Programme.'
                : str(invitation['message']),
            style: TextStyle(color: white(0.9), height: 1.4)),
        if (str(invitation['level']).isNotEmpty) ...[
          const SizedBox(height: 10),
          InfoPill(icon: Icons.layers_rounded, text: str(invitation['level']), color: Colors.white, soft: white(0.18)),
        ],
        const SizedBox(height: 6),
        Text('Open until ${fmtDate(invitation['expires_at'])}',
            style: TextStyle(color: white(0.75), fontSize: 12)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                final ok = await confirmDialog(context,
                    title: 'Decline invitation?', message: 'You will not join the Creator Programme now.', confirmLabel: 'Decline');
                if (!ok || !context.mounted) return;
                final done = await runAction(context, () => repo.respondInvitation(id, accept: false));
                if (done) ref.invalidate(creatorProgrammeProvider);
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: white(0.5)),
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text('Decline'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton(
              onPressed: () async {
                final done = await runAction(context, () => repo.respondInvitation(id, accept: true),
                    success: 'Welcome to the Creator Programme!');
                if (done) {
                  ref.invalidate(creatorProgrammeProvider);
                  ref.invalidate(creatorDashboardProvider);
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primaryDark,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontWeight: FontWeight.w800),
              ),
              child: const Text('Accept invitation'),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _ApplicationStatusCard extends ConsumerWidget {
  const _ApplicationStatusCard({required this.application});
  final Map<String, dynamic> application;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(creatorRepositoryProvider);
    final status = str(application['status']);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(
              child: Text('Your application', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          StatusPill(status),
        ]),
        const SizedBox(height: 8),
        Text('Submitted ${fmtDate(application['created_at'])}. An administrator will review it and you will be notified.',
            style: const TextStyle(color: AppColors.textSecondary, height: 1.4)),
        const SizedBox(height: 14),
        BigButton(
          label: 'Withdraw application',
          tonal: true,
          icon: Icons.undo_rounded,
          onPressed: () async {
            final ok = await confirmDialog(context,
                title: 'Withdraw application?', message: 'You can apply again later while applications are open.', confirmLabel: 'Withdraw');
            if (!ok || !context.mounted) return;
            final done = await runAction(context, () => repo.withdrawApplication(str(application['id'])),
                success: 'Application withdrawn');
            if (done) ref.invalidate(creatorProgrammeProvider);
          },
        ),
      ]),
    );
  }
}

Future<void> showApplySheet(BuildContext context, WidgetRef ref) {
  final repo = ref.read(creatorRepositoryProvider);
  final motivation = TextEditingController();
  final portfolio = TextEditingController();
  final picked = <String>{};
  var busy = false;
  return showFormSheet<void>(context, title: 'Apply to become a creator', builder: (ctx) {
    return StatefulBuilder(builder: (ctx, setState) {
      final ok = picked.isNotEmpty && motivation.text.trim().length >= 20;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('What can you create? (pick up to 3)',
            style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in const {
            'graphic': 'Graphic design',
            'written': 'Written content',
            'infographic': 'Infographics',
          }.entries)
            FilterChip(
              label: Text(e.value),
              selected: picked.contains(e.key),
              showCheckmark: false,
              selectedColor: AppColors.primary,
              labelStyle: TextStyle(
                  fontWeight: FontWeight.w700, color: picked.contains(e.key) ? Colors.white : AppColors.textPrimary),
              onSelected: (v) => setState(() {
                if (v && picked.length < 3) picked.add(e.key);
                if (!v) picked.remove(e.key);
              }),
            ),
        ]),
        const SizedBox(height: 16),
        CField(
          controller: motivation,
          label: 'Why do you want to join?',
          hint: 'Tell us about your skills and what you would like to make (at least 20 characters)',
          minLines: 4,
          maxLines: 7,
          maxLength: 1500,
          onChanged: (_) => setState(() {}),
        ),
        CField(
          controller: portfolio,
          label: 'Portfolio link (optional)',
          hint: 'https://…',
          keyboard: TextInputType.url,
        ),
        BigButton(
          label: 'Submit application',
          icon: Icons.send_rounded,
          loading: busy,
          onPressed: ok
              ? () async {
                  setState(() => busy = true);
                  final done = await runAction(
                      ctx,
                      () => repo.apply(
                          specialties: picked.toList(),
                          motivation: motivation.text.trim(),
                          portfolio: portfolio.text.trim().isEmpty ? null : portfolio.text.trim()),
                      success: 'Application submitted');
                  if (ctx.mounted) setState(() => busy = false);
                  if (done) {
                    ref.invalidate(creatorProgrammeProvider);
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                }
              : null,
        ),
      ]);
    });
  });
}

// ================================================================ studio shell
class CreatorShell extends ConsumerStatefulWidget {
  const CreatorShell({super.key});
  @override
  ConsumerState<CreatorShell> createState() => _CreatorShellState();
}

class _CreatorShellState extends ConsumerState<CreatorShell> {
  int _tab = 0;

  static const _titles = ['Creator Studio', 'My work', 'Earnings', 'Performance', 'Contract'];

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(creatorIsAdminProvider).valueOrNull == true;
    final tabs = <Widget>[
      CreatorOverviewTab(onJump: (i) => setState(() => _tab = i)),
      const CreatorWorkTab(),
      const CreatorEarningsTab(),
      const CreatorPerformanceTab(),
      const CreatorContractTab(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          if (isAdmin)
            IconButton(
              tooltip: 'Creator management',
              icon: const Icon(Icons.admin_panel_settings_rounded),
              onPressed: () => context.push('/creator-admin'),
            ),
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () => context.push('/home/notifications'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOut,
        child: KeyedSubtree(key: ValueKey<int>(_tab), child: tabs[_tab]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.brush_outlined), selectedIcon: Icon(Icons.brush_rounded), label: 'Work'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet_rounded), label: 'Earnings'),
          NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights_rounded), label: 'Score'),
          NavigationDestination(icon: Icon(Icons.description_outlined), selectedIcon: Icon(Icons.description_rounded), label: 'Contract'),
        ],
      ),
    );
  }
}

// ================================================================= overview tab
class CreatorOverviewTab extends ConsumerWidget {
  const CreatorOverviewTab({super.key, required this.onJump});
  final ValueChanged<int> onJump;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dash = ref.watch(creatorDashboardProvider);
    final work = ref.watch(creatorAssignmentsProvider);
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async {
        ref.invalidate(creatorDashboardProvider);
        ref.invalidate(creatorAssignmentsProvider);
      },
      child: AsyncView<Map<String, dynamic>>(
        value: dash,
        onRetry: () => ref.invalidate(creatorDashboardProvider),
        builder: (d) {
          final creator = asMap(d['creator']);
          final contract = asMap(d['contract']);
          final offer = asMap(d['offer']);
          final month = asMap(d['this_month']);
          final earnings = asMap(d['earnings']);
          final pipeline = asMap(d['deliverables_by_status']);
          final assessment = asMap(d['latest_assessment']);
          final name = str(creator['name'], 'Creator');
          final first = name.split(' ').first;
          final credited = numOf(month['credited']).toInt();
          final assigned = numOf(month['assigned']).toInt();
          final expected = numOf(month['expected']).toInt();
          final target = assigned < expected ? assigned : expected;
          final hasTarget = target > 0;

          final upcoming = (work.valueOrNull ?? <Map<String, dynamic>>[])
              .where((e) => str(e['status']) == 'draft' || str(e['status']) == 'revision_requested')
              .toList()
            ..sort((a, b) => str(a['deadline']).compareTo(str(b['deadline'])));

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              FadeSlide(
                child: GradientHero(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      InitialsAvatar(name, size: 54),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Welcome back, $first',
                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Wrap(spacing: 6, runSpacing: 6, children: [
                            InfoPill(
                                icon: Icons.layers_rounded,
                                text: str(creator['level'], 'Creator'),
                                color: Colors.white,
                                soft: white(0.18)),
                            StatusPill(str(creator['status']), dense: true),
                          ]),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 18),
                    if (contract.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: white(0.12), borderRadius: BorderRadius.circular(16)),
                        child: Row(children: [
                          const Icon(Icons.event_available_rounded, color: Colors.white, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                                '${str(contract['level'])} contract · ends ${fmtDate(contract['end_date'])}'
                                '${numOf(contract['days_left']) > 0 ? ' · ${numOf(contract['days_left']).toInt()} days left' : ''}',
                                style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                          ),
                        ]),
                      )
                    else
                      Text('No active contract yet. Check the Contract tab for offers.',
                          style: TextStyle(color: white(0.85))),
                    const SizedBox(height: 14),
                    Row(children: [
                      _HeroStat('Approved', '$credited', 'this month'),
                      _HeroStat('Outstanding', kobo(earnings['outstanding_kobo']), 'to receive'),
                      _HeroStat('Score', assessment.isEmpty ? '—' : numOf(assessment['total']).toStringAsFixed(0), 'latest'),
                    ]),
                  ]),
                ),
              ),
              if (offer.isNotEmpty) ...[
                const SizedBox(height: 14),
                FadeSlide(
                  delay: 60,
                  child: SoftCard(
                    gradient: CP.goldGradient,
                    onTap: () => context.push('/creator/contract/${str(offer['id'])}'),
                    child: Row(children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: white(0.2), borderRadius: BorderRadius.circular(14)),
                        child: const Icon(Icons.local_offer_rounded, color: Colors.white),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('New contract offer',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                          const SizedBox(height: 2),
                          Text('${str(offer['level'])} · ${kobo(offer['monthly_compensation_kobo'])}/month · '
                              'respond by ${fmtDate(offer['expires_at'])}',
                              style: TextStyle(color: white(0.9), fontSize: 12.5)),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: Colors.white),
                    ]),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FadeSlide(
                delay: 100,
                child: SoftCard(
                  child: Row(children: [
                    RingGauge(
                      value: credited.toDouble(),
                      max: hasTarget ? target.toDouble() : 1,
                      size: 108,
                      stroke: 11,
                      center: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(hasTarget ? '$credited/$target' : '$credited',
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                        const Text('approved', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                      ]),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(fmtMonth(month['month']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 6),
                        Text(
                            hasTarget
                                ? '$assigned assigned · contract expects $expected a month'
                                : 'Nothing assigned yet this month',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.35)),
                        const SizedBox(height: 8),
                        const Text('Your target counts only work CONNECT has assigned to you.',
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.35)),
                      ]),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              FadeSlide(
                delay: 140,
                child: Row(children: [
                  Expanded(
                    child: StatTile(
                      icon: Icons.hourglass_top_rounded,
                      label: 'In review',
                      value: '${numOf(d['pending_reviews']).toInt()}',
                      color: CP.violet,
                      soft: CP.violetSoft,
                      onTap: () => onJump(1),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatTile(
                      icon: Icons.published_with_changes_rounded,
                      label: 'Revisions to do',
                      value: '${numOf(d['open_revisions']).toInt()}',
                      color: CP.amber,
                      soft: CP.amberSoft,
                      onTap: () => onJump(1),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              FadeSlide(
                delay: 180,
                child: Row(children: [
                  Expanded(
                    child: StatTile(
                      icon: Icons.account_balance_wallet_rounded,
                      label: 'Paid so far',
                      value: kobo(earnings['paid_kobo']),
                      color: const Color(0xFF9A6A00),
                      soft: CP.goldSoft,
                      onTap: () => onJump(2),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatTile(
                      icon: Icons.workspace_premium_rounded,
                      label: assessment.isEmpty ? 'Performance' : titleCase(str(assessment['classification'])),
                      value: assessment.isEmpty ? 'No score yet' : '${numOf(assessment['total']).toStringAsFixed(0)}/100',
                      color: AppColors.primary,
                      soft: AppColors.surfaceGreen,
                      onTap: () => onJump(3),
                    ),
                  ),
                ]),
              ),
              if (pipeline.isNotEmpty) ...[
                const SectionTitle('Your pipeline'),
                SizedBox(
                  height: 44,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final e in pipeline.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                              color: statusStyle(e.key).bg, borderRadius: BorderRadius.circular(14)),
                          child: Row(children: [
                            Text('${numOf(e.value).toInt()}',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: statusStyle(e.key).fg)),
                            const SizedBox(width: 6),
                            Text(statusStyle(e.key).label,
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: statusStyle(e.key).fg)),
                          ]),
                        ),
                      ),
                  ]),
                ),
              ],
              SectionTitle('Up next', action: upcoming.isEmpty ? null : 'See all', onAction: () => onJump(1)),
              if (upcoming.isEmpty)
                const SoftCard(
                  child: EmptyPanel(
                    icon: Icons.task_alt_rounded,
                    title: 'You are all caught up',
                    message: 'New assignments from CONNECT will appear here with their deadlines.',
                  ),
                )
              else
                for (var i = 0; i < upcoming.length && i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: FadeSlide(
                      delay: 40 * i,
                      child: DeliverableCard(item: upcoming[i], onTap: () => context.push('/creator/work/${str(upcoming[i]['deliverable_id'])}')),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat(this.label, this.value, this.caption);
  final String label;
  final String value;
  final String caption;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
          ),
          Text(label, style: TextStyle(color: white(0.85), fontSize: 12, fontWeight: FontWeight.w700)),
          Text(caption, style: TextStyle(color: white(0.6), fontSize: 11)),
        ]),
      );
}
