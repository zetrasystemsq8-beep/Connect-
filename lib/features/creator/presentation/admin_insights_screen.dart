import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../data/creator_providers.dart';
import '../data/creator_repository.dart';
import 'creator_ui.dart';

class AdminAnalyticsScreen extends ConsumerWidget {
  const AdminAnalyticsScreen({super.key});

  String _short(double v) => v >= 1000000 ? '${(v / 1000000).toStringAsFixed(1)}m' : (v >= 1000 ? '${(v / 1000).toStringAsFixed(0)}k' : v.toStringAsFixed(0));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorAnalyticsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Programme analytics')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(creatorAnalyticsProvider),
        child: AsyncView<Map<String, dynamic>>(
          value: async,
          onRetry: () => ref.invalidate(creatorAnalyticsProvider),
          builder: (d) {
            final months = asList(d['months']);
            final top = asList(d['top_quality']);
            final incomplete = asList(d['incomplete_assignments']);
            final results = asList(d['campaign_results']);
            final spend = months.fold<num>(0, (s, m) => s + numOf(m['spend_kobo']));
            final approved = months.fold<num>(0, (s, m) => s + numOf(m['approved']));
            final received = months.fold<num>(0, (s, m) => s + numOf(m['received']));
            final published = months.fold<num>(0, (s, m) => s + numOf(m['published']));
            final latest = months.isEmpty ? <String, dynamic>{} : months.last;
            final labels = [for (final m in months) fmtShortMonth(m['month'])];

            final byCampaign = <String, List<Map<String, dynamic>>>{};
            for (final r in results) {
              byCampaign.putIfAbsent(str(r['campaign'], 'Campaign'), () => <Map<String, dynamic>>[]).add(r);
            }

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                FadeSlide(
                  child: GradientHero(
                    gradient: CP.nightGradient,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Spent on creators (${months.length} months)', style: TextStyle(color: white(0.8), fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      CountUp(
                        value: spend.toDouble(),
                        builder: (v) => FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(formatKobo(v), style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(children: [
                        _Hm('Received', '${received.toInt()}'),
                        _Hm('Approved', '${approved.toInt()}'),
                        _Hm('Published', '${published.toInt()}'),
                        _Hm('Owed now', kobo(d['outstanding_kobo'])),
                      ]),
                    ]),
                  ),
                ),
                if (approved > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SoftCard(
                      color: AppColors.surfaceGreen,
                      border: false,
                      child: Row(children: [
                        const Icon(Icons.lightbulb_rounded, color: AppColors.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text('Average cost per approved deliverable: ${formatKobo(spend / approved)}',
                              style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ]),
                    ),
                  ),
                const SectionTitle('Spend per month'),
                SoftCard(
                  child: months.isEmpty
                      ? const Text('No data yet.')
                      : BarChartView(
                          values: [for (final m in months) numOf(m['spend_kobo']).toDouble() / 100],
                          labels: labels,
                          color: CP.gold,
                          valueLabel: _short,
                        ),
                ),
                const SectionTitle('Deliverables approved'),
                SoftCard(
                  child: months.isEmpty
                      ? const Text('No data yet.')
                      : BarChartView(
                          values: [for (final m in months) numOf(m['approved']).toDouble()],
                          labels: labels,
                          valueLabel: (v) => v.toStringAsFixed(0),
                        ),
                ),
                const SectionTitle('Submissions received'),
                SoftCard(
                  child: months.isEmpty
                      ? const Text('No data yet.')
                      : BarChartView(
                          values: [for (final m in months) numOf(m['received']).toDouble()],
                          labels: labels,
                          color: CP.blue,
                          valueLabel: (v) => v.toStringAsFixed(0),
                        ),
                ),
                if (latest.isNotEmpty) ...[
                  SectionTitle('This month at a glance (${fmtMonth(latest['month'])})'),
                  Row(children: [
                    Expanded(child: StatTile(icon: Icons.assignment_rounded, label: 'Assigned', value: '${numOf(latest['assigned']).toInt()}', color: CP.slate, soft: CP.slateSoft)),
                    const SizedBox(width: 12),
                    Expanded(child: StatTile(icon: Icons.inbox_rounded, label: 'Received', value: '${numOf(latest['received']).toInt()}', color: CP.blue, soft: CP.blueSoft)),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: StatTile(icon: Icons.check_circle_rounded, label: 'Approved', value: '${numOf(latest['approved']).toInt()}')),
                    const SizedBox(width: 12),
                    Expanded(child: StatTile(icon: Icons.public_rounded, label: 'Published', value: '${numOf(latest['published']).toInt()}', color: CP.violet, soft: CP.violetSoft)),
                  ]),
                ],
                const SectionTitle('Who delivers quality'),
                if (top.isEmpty)
                  const SoftCard(child: Text('Quality rankings appear once monthly reviews are finalised.'))
                else
                  SoftCard(
                    child: Column(children: [
                      for (var i = 0; i < top.length; i++)
                        Padding(
                          padding: EdgeInsets.only(bottom: i == top.length - 1 ? 0 : 14),
                          child: Row(children: [
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: i < 3 ? CP.goldSoft : CP.slateSoft, shape: BoxShape.circle),
                              child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, color: i < 3 ? const Color(0xFF9A6A00) : CP.slate)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(str(top[i]['creator']), style: const TextStyle(fontWeight: FontWeight.w800)),
                                const SizedBox(height: 4),
                                ProgressBar(value: numOf(top[i]['avg_score']).toDouble() / 100, height: 6),
                              ]),
                            ),
                            const SizedBox(width: 12),
                            Text('${numOf(top[i]['avg_score']).toStringAsFixed(1)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          ]),
                        ),
                    ]),
                  ),
                const SectionTitle('Assignments with unfinished work'),
                if (incomplete.isEmpty)
                  const SoftCard(child: Text('Every open assignment is on track.'))
                else
                  for (final a in incomplete)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SoftCard(
                        onTap: () => context.push('/creator-admin/assignment/${str(a['assignment_id'])}'),
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(str(a['title']), style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('Due ${fmtDate(a['deadline'])} · ${timeLeft(a['deadline'])}',
                                  style: TextStyle(fontSize: 12.5, color: isOverdue(a['deadline']) ? CP.rose : AppColors.textSecondary)),
                            ]),
                          ),
                          InfoPill(icon: Icons.pending_rounded, text: '${numOf(a['unfinished']).toInt()} open', color: CP.amber, soft: CP.amberSoft),
                        ]),
                      ),
                    ),
                const SectionTitle('Campaign results'),
                const Padding(
                  padding: EdgeInsets.only(bottom: 10, left: 4, right: 4),
                  child: Text('Measured figures come from real analytics. Estimated figures are labelled guesses. They are never added together.',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4)),
                ),
                if (byCampaign.isEmpty)
                  const SoftCard(child: Text('No campaign results recorded yet.'))
                else
                  for (final e in byCampaign.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SoftCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(e.key, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          const SizedBox(height: 8),
                          for (final r in e.value)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(children: [
                                Expanded(child: Text(titleCase(str(r['metric'])))),
                                Text(numOf(r['total']).toStringAsFixed(0), style: const TextStyle(fontWeight: FontWeight.w800)),
                                const SizedBox(width: 8),
                                str(r['basis']) == 'measured'
                                    ? const InfoPill(icon: Icons.verified_rounded, text: 'Measured', color: AppColors.primary, soft: AppColors.surfaceGreen)
                                    : const InfoPill(icon: Icons.help_outline_rounded, text: 'Estimated', color: CP.amber, soft: CP.amberSoft),
                              ]),
                            ),
                        ]),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Hm extends StatelessWidget {
  const _Hm(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
          ),
          Text(label, style: TextStyle(color: white(0.75), fontSize: 11.5)),
        ]),
      );
}
