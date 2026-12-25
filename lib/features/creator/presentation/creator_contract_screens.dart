import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../data/creator_providers.dart';
import '../data/creator_repository.dart';
import 'creator_ui.dart';

void _refreshAll(WidgetRef ref) {
  ref.invalidate(creatorContractsProvider);
  ref.invalidate(creatorDashboardProvider);
  ref.invalidate(creatorProgrammeProvider);
  ref.invalidate(creatorEarningsProvider);
}

// ================================================================ contract tab
class CreatorContractTab extends ConsumerWidget {
  const CreatorContractTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorContractsProvider);
    final dash = ref.watch(creatorDashboardProvider).valueOrNull;
    final creator = asMap(asMap(dash)['creator']);

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async => _refreshAll(ref),
      child: AsyncView<List<Map<String, dynamic>>>(
        value: async,
        onRetry: () => ref.invalidate(creatorContractsProvider),
        builder: (list) {
          final offers = list.where((c) => str(c['status']) == 'offered').toList();
          final live = list.where((c) => ['active', 'suspended'].contains(str(c['status']))).toList();
          final current = live.isEmpty ? null : live.first;
          final history = list.where((c) => !['offered'].contains(str(c['status'])) && c != current).toList();

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              FadeSlide(child: _ProfileCard(creator: creator)),
              for (final o in offers)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: FadeSlide(
                    delay: 60,
                    child: SoftCard(
                      gradient: CP.goldGradient,
                      onTap: () => context.push('/creator/contract/${str(o['id'])}'),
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
                            const Text('Contract offer waiting',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                            Text('${str(o['level'])} · ${kobo(o['monthly_compensation_kobo'])}/month',
                                style: TextStyle(color: white(0.92), fontSize: 12.5)),
                            Text('Respond by ${fmtDate(o['offer_expires_at'])}',
                                style: TextStyle(color: white(0.8), fontSize: 11.5)),
                          ]),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Colors.white),
                      ]),
                    ),
                  ),
                ),
              const SectionTitle('Current contract'),
              if (current == null)
                const SoftCard(
                  child: EmptyPanel(
                    icon: Icons.description_outlined,
                    title: 'No active contract',
                    message: 'When CONNECT offers you a contract it will appear here for you to review and accept.',
                  ),
                )
              else
                FadeSlide(delay: 100, child: _CurrentContract(contract: current)),
              if (history.isNotEmpty) ...[
                const SectionTitle('Contract history'),
                for (final c in history)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftCard(
                      onTap: () => context.push('/creator/contract/${str(c['id'])}'),
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${str(c['level'])} · ${kobo(c['monthly_compensation_kobo'])}/month',
                                style: const TextStyle(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 3),
                            Text('${fmtDate(c['start_date'])} to ${fmtDate(c['ended_on'] ?? c['end_date'])}',
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                          ]),
                        ),
                        StatusPill(str(c['status']), dense: true),
                      ]),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ProfileCard extends ConsumerWidget {
  const _ProfileCard({required this.creator});
  final Map<String, dynamic> creator;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spec = (creator['specialties'] as List?)?.map((e) => e.toString()).toList() ?? <String>[];
    final link = str(creator['portfolio_url']);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          InitialsAvatar(str(creator['name'], 'Creator'), size: 56),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(creator['name'], 'Creator'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('${str(creator['connect_id'])} · ${str(creator['level'])}',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            ]),
          ),
          IconButton.filledTonal(
            onPressed: () => _editProfile(context, ref, creator),
            icon: const Icon(Icons.edit_rounded, size: 18),
            style: IconButton.styleFrom(backgroundColor: AppColors.surfaceGreen, foregroundColor: AppColors.primaryDark),
          ),
        ]),
        if (str(creator['bio']).isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(str(creator['bio']), style: const TextStyle(height: 1.45)),
        ],
        if (spec.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final s in spec)
              InfoPill(icon: categoryIcon(s), text: categoryLabel(s), color: categoryColor(s), soft: tint(categoryColor(s), 0.12)),
          ]),
        ],
        if (link.isNotEmpty) ...[
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication),
            child: Row(children: [
              const Icon(Icons.link_rounded, size: 18, color: AppColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(link,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}

void _editProfile(BuildContext context, WidgetRef ref, Map<String, dynamic> creator) {
  final repo = ref.read(creatorRepositoryProvider);
  final bio = TextEditingController(text: str(creator['bio']));
  final link = TextEditingController(text: str(creator['portfolio_url']));
  final picked = <String>{...((creator['specialties'] as List?)?.map((e) => e.toString()) ?? <String>[])};
  var busy = false;
  showFormSheet<void>(context, title: 'Your creator profile', builder: (ctx) {
    return StatefulBuilder(builder: (ctx, setState) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CField(controller: bio, label: 'Short bio', minLines: 3, maxLines: 5, maxLength: 600),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in const {'graphic': 'Graphic design', 'written': 'Written content', 'infographic': 'Infographics'}.entries)
            FilterChip(
              label: Text(e.value),
              selected: picked.contains(e.key),
              showCheckmark: false,
              selectedColor: AppColors.primary,
              labelStyle: TextStyle(fontWeight: FontWeight.w700, color: picked.contains(e.key) ? Colors.white : AppColors.textPrimary),
              onSelected: (v) => setState(() => v ? picked.add(e.key) : picked.remove(e.key)),
            ),
        ]),
        const SizedBox(height: 14),
        CField(controller: link, label: 'Portfolio link', hint: 'https://…', keyboard: TextInputType.url),
        BigButton(
          label: 'Save profile',
          icon: Icons.check_rounded,
          loading: busy,
          onPressed: () async {
            setState(() => busy = true);
            final ok = await runAction(
                ctx,
                () => repo.updateProfile(
                    bio: bio.text.trim(), specialties: picked.toList(), portfolio: link.text.trim()),
                success: 'Profile updated');
            if (ctx.mounted) setState(() => busy = false);
            if (ok) {
              _refreshAll(ref);
              if (ctx.mounted) Navigator.pop(ctx);
            }
          },
        ),
      ]);
    });
  });
}

class _CurrentContract extends StatelessWidget {
  const _CurrentContract({required this.contract});
  final Map<String, dynamic> contract;

  @override
  Widget build(BuildContext context) {
    final start = parseDate(contract['start_date']);
    final end = parseDate(contract['ended_on'] ?? contract['end_date']);
    double progress = 0;
    if (start != null && end != null && end.isAfter(start)) {
      progress = DateTime.now().difference(start).inHours / end.difference(start).inHours;
    }
    final events = asList(contract['events']);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(contract['level']), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              Text(str(contract['contract_no']), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ]),
          ),
          StatusPill(str(contract['status'])),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(kobo(contract['monthly_compensation_kobo']),
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
          const Padding(
            padding: EdgeInsets.only(bottom: 5, left: 4),
            child: Text('per month', style: TextStyle(color: AppColors.textSecondary)),
          ),
        ]),
        const SizedBox(height: 14),
        ProgressBar(value: progress),
        const SizedBox(height: 6),
        Row(children: [
          Text(fmtDate(contract['start_date']), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const Spacer(),
          Text(fmtDate(contract['end_date']), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ]),
        const Divider(height: 26),
        InfoRow('Monthly deliverables', '${numOf(contract['expected_deliverables']).toInt()}'),
        const SizedBox(height: 4),
        const Text('Responsibilities', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(str(contract['responsibilities']), style: const TextStyle(height: 1.45, color: AppColors.textSecondary)),
        const SizedBox(height: 12),
        const Text('Performance requirements', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(str(contract['performance_requirements']), style: const TextStyle(height: 1.45, color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        BigButton(
          label: 'Read my agreement',
          tonal: true,
          icon: Icons.menu_book_rounded,
          onPressed: () => _showAgreement(context, asMap(contract['agreement'])),
        ),
        if (events.isNotEmpty) ...[
          const Divider(height: 26),
          const Text('Timeline', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final e in events)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                const Icon(Icons.circle, size: 8, color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(child: Text(titleCase(str(e['type'])), style: const TextStyle(fontWeight: FontWeight.w600))),
                Text(fmtDate(e['at']), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ]),
            ),
        ],
      ]),
    );
  }
}

void _showAgreement(BuildContext context, Map<String, dynamic> a) {
  showFormSheet<void>(context, title: str(a['title'], 'Creator agreement'), builder: (ctx) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Version ${numOf(a['version']).toInt()} · up to ${numOf(a['revision_rounds']).toInt()} revision rounds per deliverable',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
      const SizedBox(height: 12),
      Text(str(a['body']), style: const TextStyle(height: 1.55)),
      const SizedBox(height: 16),
      const Text('Licence', style: TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(str(a['licence_terms']), style: const TextStyle(height: 1.55)),
    ]);
  });
}

// ============================================================ offer / detail screen
class CreatorContractScreen extends ConsumerStatefulWidget {
  const CreatorContractScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<CreatorContractScreen> createState() => _CreatorContractScreenState();
}

class _CreatorContractScreenState extends ConsumerState<CreatorContractScreen> {
  bool _read = false;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(creatorContractsProvider);
    final repo = ref.read(creatorRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Contract')),
      body: AsyncView<List<Map<String, dynamic>>>(
        value: async,
        onRetry: () => ref.invalidate(creatorContractsProvider),
        builder: (list) {
          final matches = list.where((c) => str(c['id']) == widget.id).toList();
          if (matches.isEmpty) {
            return const EmptyPanel(
                icon: Icons.search_off_rounded, title: 'Not found', message: 'This contract is no longer available.');
          }
          final c = matches.first;
          final offered = str(c['status']) == 'offered';
          final agreement = asMap(c['agreement']);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              FadeSlide(
                child: GradientHero(
                  gradient: offered ? CP.goldGradient : CP.heroGradient,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(offered ? 'Contract offer' : 'Contract',
                          style: TextStyle(color: white(0.9), fontWeight: FontWeight.w700)),
                      const Spacer(),
                      StatusPill(str(c['status']), dense: true),
                    ]),
                    const SizedBox(height: 10),
                    Text(str(c['level']), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${kobo(c['monthly_compensation_kobo'])} per month',
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text('${fmtDate(c['start_date'])} to ${fmtDate(c['end_date'])}', style: TextStyle(color: white(0.85))),
                  ]),
                ),
              ),
              const SectionTitle('What is expected'),
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  InfoRow('Deliverables per month', '${numOf(c['expected_deliverables']).toInt()}'),
                  const SizedBox(height: 8),
                  const Text('Responsibilities', style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(str(c['responsibilities']), style: const TextStyle(height: 1.5, color: AppColors.textSecondary)),
                  const SizedBox(height: 12),
                  const Text('Performance requirements', style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(str(c['performance_requirements']), style: const TextStyle(height: 1.5, color: AppColors.textSecondary)),
                ]),
              ),
              const SectionTitle('How you are paid'),
              const SoftCard(
                color: AppColors.surfaceGreen,
                border: false,
                child: Text(
                    'Pay is monthly by bank transfer. It follows the share of the month you are under contract and the work CONNECT assigns you. '
                    'Work that has been accepted is always payable, and your performance score never reduces it.',
                    style: TextStyle(height: 1.5, fontWeight: FontWeight.w600)),
              ),
              if (agreement.isNotEmpty) ...[
                const SectionTitle('Agreement and licence'),
                SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(agreement['title']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 8),
                    Text(str(agreement['body']), style: const TextStyle(height: 1.55)),
                    const Divider(height: 24),
                    const Text('Licence', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(str(agreement['licence_terms']), style: const TextStyle(height: 1.55)),
                  ]),
                ),
              ],
              if (offered) ...[
                const SizedBox(height: 16),
                CheckboxListTile(
                  value: _read,
                  onChanged: (v) => setState(() => _read = v == true),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: AppColors.primary,
                  title: const Text('I have read and accept this contract and the creator agreement.',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                ),
                const SizedBox(height: 8),
                BigButton(
                  label: 'Accept contract',
                  icon: Icons.draw_rounded,
                  loading: _busy,
                  onPressed: _read
                      ? () async {
                          setState(() => _busy = true);
                          final ok = await runAction(context, () => repo.respondContract(widget.id, accept: true),
                              success: 'Contract accepted. Welcome aboard!');
                          if (mounted) setState(() => _busy = false);
                          if (ok) {
                            _refreshAll(ref);
                            if (mounted) context.pop();
                          }
                        }
                      : null,
                ),
                const SizedBox(height: 10),
                BigButton(
                  label: 'Decline offer',
                  tonal: true,
                  onPressed: _busy
                      ? null
                      : () async {
                          final reason = await showReasonSheet(context,
                              title: 'Decline this offer?',
                              message: 'You can leave a short note for the team (optional).',
                              confirmLabel: 'Decline offer',
                              danger: true,
                              allowEmpty: true);
                          if (reason == null || !context.mounted) return;
                          final ok = await runAction(
                              context, () => repo.respondContract(widget.id, accept: false, reason: reason.isEmpty ? null : reason),
                              success: 'Offer declined');
                          if (ok) {
                            _refreshAll(ref);
                            if (context.mounted) context.pop();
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
