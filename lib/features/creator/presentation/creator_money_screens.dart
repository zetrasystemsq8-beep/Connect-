import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../data/creator_providers.dart';
import '../data/creator_repository.dart';
import 'creator_ui.dart';

// ================================================================ earnings tab
class CreatorEarningsTab extends ConsumerWidget {
  const CreatorEarningsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorEarningsProvider);
    final dash = ref.watch(creatorDashboardProvider).valueOrNull;
    final monthly = asMap(asMap(dash)['contract'])['monthly_compensation_kobo'];

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async {
        ref.invalidate(creatorEarningsProvider);
        ref.invalidate(creatorDashboardProvider);
      },
      child: AsyncView<Map<String, dynamic>>(
        value: async,
        onRetry: () => ref.invalidate(creatorEarningsProvider),
        builder: (d) {
          final totals = asMap(d['totals']);
          final lines = asList(d['lines']);
          final due = numOf(totals['due_kobo']).toDouble();
          final paid = numOf(totals['paid_kobo']).toDouble();
          final out = numOf(totals['outstanding_kobo']).toDouble();

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              FadeSlide(
                child: GradientHero(
                  gradient: CP.goldGradient,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: white(0.2), borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Text('Still to receive', style: TextStyle(color: white(0.9), fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 12),
                    CountUp(
                      value: out,
                      builder: (v) => FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(formatNaira(v),
                            style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    ProgressBar(value: due <= 0 ? 0 : paid / due, color: Colors.white, track: white(0.25), height: 9),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(child: _GoldStat('Paid', formatNaira(paid))),
                      Expanded(child: _GoldStat('Approved so far', formatNaira(due))),
                      if (monthly != null) Expanded(child: _GoldStat('Monthly rate', kobo(monthly))),
                    ]),
                  ]),
                ),
              ),
              const SizedBox(height: 10),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text('Only you and CONNECT administrators can see your earnings.',
                    style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
              ),
              const SectionTitle('Payroll history'),
              if (lines.isEmpty)
                const SoftCard(
                  child: EmptyPanel(
                    icon: Icons.receipt_long_rounded,
                    title: 'No payroll yet',
                    message: 'Your first monthly payroll appears here after the month ends and an administrator approves it.',
                  ),
                )
              else
                for (var i = 0; i < lines.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: FadeSlide(delay: i < 5 ? 40 * i : 0, child: _LineCard(line: lines[i])),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _GoldStat extends StatelessWidget {
  const _GoldStat(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
        ),
        Text(label, style: TextStyle(color: white(0.8), fontSize: 11.5)),
      ]);
}

class _LineCard extends StatelessWidget {
  const _LineCard({required this.line});
  final Map<String, dynamic> line;

  @override
  Widget build(BuildContext context) {
    final isBonus = str(line['type']) == 'bonus';
    final due = numOf(line['total_due_kobo']).toDouble();
    final paid = numOf(line['paid_kobo']).toDouble();
    final out = numOf(line['outstanding_kobo']).toDouble();
    final payments = asList(line['payments']);
    return SoftCard(
      onTap: isBonus ? null : () => _showCalculation(context, line),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(isBonus ? 'Bonus' : fmtMonth(line['month']),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
              if (isBonus) Text(fmtMonth(line['month']), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            ]),
          ),
          if (isBonus)
            const InfoPill(icon: Icons.celebration_rounded, text: 'Bonus', color: Color(0xFF9A6A00), soft: CP.goldSoft),
          if (!isBonus && out <= 0)
            const InfoPill(icon: Icons.check_circle_rounded, text: 'Fully paid', color: AppColors.primary, soft: AppColors.surfaceGreen),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Amount due', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              Text(formatNaira(due), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            ]),
          ),
          if (out > 0)
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Text('Outstanding', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              Text(formatNaira(out), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: CP.amber)),
            ]),
        ]),
        const SizedBox(height: 10),
        ProgressBar(value: due <= 0 ? 1 : paid / due, color: out <= 0 ? AppColors.primary : CP.gold),
        if (payments.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final p in payments)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
                Icon(p['reversed'] == true ? Icons.undo_rounded : Icons.south_west_rounded,
                    size: 16, color: p['reversed'] == true ? CP.rose : AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${kobo(p['amount_kobo'])} · ${fmtDate(p['paid_on'])} · ref ${str(p['reference'])}',
                      overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
                StatusPill(p['reversed'] == true ? 'voided' : str(p['status']),
                    dense: true,
                    label: p['reversed'] == true
                        ? 'Reversed'
                        : str(p['status']) == 'recorded'
                            ? 'Processing'
                            : null),
              ]),
            ),
        ],
        if (!isBonus)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Row(children: [
              Icon(Icons.calculate_rounded, size: 16, color: AppColors.primary),
              SizedBox(width: 6),
              Text('See how this was calculated',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.primary)),
            ]),
          ),
      ]),
    );
  }
}

void _showCalculation(BuildContext context, Map<String, dynamic> line) {
  final c = asMap(line['calculation']);
  final flags = (c['flags'] as List?)?.map((e) => e.toString()).toList() ?? <String>[];
  final adjustments = asList(line['adjustments']);
  final ratio = numOf(c['completion_ratio']).toDouble();
  showFormSheet<void>(context, title: 'How ${fmtMonth(line['month'])} was calculated', builder: (ctx) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Your pay follows your contract and the work CONNECT assigned to you. Performance scores never reduce it.',
          style: TextStyle(color: AppColors.textSecondary, height: 1.4, fontSize: 13)),
      const SizedBox(height: 12),
      InfoRow('Monthly contract rate', kobo(c['contract_monthly_kobo'])),
      InfoRow('Days under contract', '${numOf(c['payable_days']).toInt()} of ${numOf(c['period_days']).toInt()}'),
      InfoRow('Contract expects', '${numOf(c['expected']).toInt()} a month'),
      InfoRow('Assigned to you', '${numOf(c['assigned']).toInt()}'),
      InfoRow('Approved', '${numOf(c['credited']).toInt()}'),
      InfoRow('Completion', '${(ratio * 100).toStringAsFixed(ratio * 100 == (ratio * 100).roundToDouble() ? 0 : 1)}%'),
      InfoRow('Calculated amount', kobo(line['base_kobo']), bold: true),
      if (adjustments.isNotEmpty) ...[
        const Divider(height: 22),
        const Text('Approved adjustments', style: TextStyle(fontWeight: FontWeight.w800)),
        for (final a in adjustments)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(str(a['reason']), style: const TextStyle(fontSize: 13))),
              const SizedBox(width: 8),
              Text(kobo(a['amount_kobo']), style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
          ),
      ],
      const Divider(height: 22),
      InfoRow('Total due', kobo(line['total_due_kobo']), bold: true),
      if (flags.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final f in flags)
            InfoPill(
              icon: Icons.info_outline_rounded,
              text: f == 'prorated'
                  ? 'Part of the month'
                  : f == 'no_assigned_deliverables'
                      ? 'Nothing was assigned'
                      : f == 'fewer_assigned_than_expected'
                          ? 'Fewer assigned than expected'
                          : titleCase(f),
              color: CP.blue,
              soft: CP.blueSoft,
            ),
        ]),
      ],
    ]);
  });
}

// ============================================================= performance tab
class CreatorPerformanceTab extends ConsumerWidget {
  const CreatorPerformanceTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorPerformanceProvider);
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async => ref.invalidate(creatorPerformanceProvider),
      child: AsyncView<List<Map<String, dynamic>>>(
        value: async,
        onRetry: () => ref.invalidate(creatorPerformanceProvider),
        builder: (list) {
          if (list.isEmpty) {
            return ListView(children: const [
              SizedBox(height: 40),
              EmptyPanel(
                icon: Icons.insights_rounded,
                title: 'No review yet',
                message: 'Your first monthly performance review appears here after your first full month as a creator.',
              ),
            ]);
          }
          final latest = list.first;
          final cls = str(latest['classification']);
          final style = statusStyle(cls);
          final total = numOf(latest['total']).toDouble();
          final trend = list.take(6).toList().reversed.toList();

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              FadeSlide(
                child: SoftCard(
                  child: Row(children: [
                    RingGauge(
                      value: total,
                      size: 128,
                      stroke: 13,
                      color: style.fg,
                      center: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(total.toStringAsFixed(total == total.roundToDouble() ? 0 : 1),
                            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                        const Text('out of 100', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                      ]),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(fmtMonth(latest['month']), style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        StatusPill(cls),
                        const SizedBox(height: 10),
                        Text(
                            cls == 'excellent'
                                ? 'Outstanding month. Keep it up!'
                                : cls == 'good'
                                    ? 'Strong work. A little more polish and you are there.'
                                    : cls == 'needs_improvement'
                                        ? 'Some areas need attention. See the notes below.'
                                        : 'A review conversation will follow. Your accepted work stays payable.',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.4)),
                      ]),
                    ),
                  ]),
                ),
              ),
              const SectionTitle('Score breakdown'),
              FadeSlide(
                delay: 80,
                child: SoftCard(
                  child: Column(children: [
                    _Criterion('Quality of work', numOf(latest['quality']).toDouble(), 30, CP.violet),
                    _Criterion('Completion of deliverables', numOf(latest['completion']).toDouble(), 25, AppColors.primary),
                    _Criterion('Originality', numOf(latest['originality']).toDouble(), 15, CP.blue),
                    _Criterion('Accuracy', numOf(latest['accuracy']).toDouble(), 15, CP.amber),
                    _Criterion('Reliability and deadlines', numOf(latest['reliability']).toDouble(), 15, CP.gold, last: true),
                  ]),
                ),
              ),
              if (trend.length > 1) ...[
                const SectionTitle('Your trend'),
                SoftCard(
                  child: BarChartView(
                    values: [for (final t in trend) numOf(t['total']).toDouble()],
                    labels: [for (final t in trend) fmtShortMonth(t['month'])],
                    valueLabel: (v) => v.toStringAsFixed(0),
                  ),
                ),
              ],
              if (str(latest['feedback']).isNotEmpty || str(latest['improvement_notes']).isNotEmpty) ...[
                const SectionTitle('Feedback'),
                SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (str(latest['feedback']).isNotEmpty) Text(str(latest['feedback']), style: const TextStyle(height: 1.5)),
                    if (str(latest['improvement_notes']).isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Row(children: const [
                        Icon(Icons.tips_and_updates_rounded, color: CP.amber, size: 18),
                        SizedBox(width: 6),
                        Text('How to improve', style: TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                      const SizedBox(height: 4),
                      Text(str(latest['improvement_notes']), style: const TextStyle(height: 1.5, color: AppColors.textSecondary)),
                    ],
                  ]),
                ),
              ],
              if (list.length > 1) ...[
                const SectionTitle('Earlier months'),
                for (final m in list.skip(1))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftCard(
                      onTap: () => _showMonth(context, m),
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Expanded(child: Text(fmtMonth(m['month']), style: const TextStyle(fontWeight: FontWeight.w800))),
                        Text('${numOf(m['total']).toStringAsFixed(0)}/100', style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(width: 10),
                        StatusPill(str(m['classification']), dense: true),
                      ]),
                    ),
                  ),
              ],
              const SizedBox(height: 14),
              const Text('Scores guide recognition, future assignments, promotions and renewals. They never reduce pay for work already accepted.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary, height: 1.4)),
            ],
          );
        },
      ),
    );
  }
}

void _showMonth(BuildContext context, Map<String, dynamic> m) {
  showFormSheet<void>(context, title: fmtMonth(m['month']), builder: (ctx) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('${numOf(m['total']).toStringAsFixed(0)}/100', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(width: 12),
        StatusPill(str(m['classification'])),
      ]),
      const SizedBox(height: 12),
      InfoRow('Quality', '${numOf(m['quality'])}/30'),
      InfoRow('Completion', '${numOf(m['completion'])}/25'),
      InfoRow('Originality', '${numOf(m['originality'])}/15'),
      InfoRow('Accuracy', '${numOf(m['accuracy'])}/15'),
      InfoRow('Reliability', '${numOf(m['reliability'])}/15'),
      if (str(m['feedback']).isNotEmpty) ...[
        const Divider(height: 22),
        Text(str(m['feedback']), style: const TextStyle(height: 1.5)),
      ],
      if (str(m['improvement_notes']).isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(str(m['improvement_notes']), style: const TextStyle(height: 1.5, color: AppColors.textSecondary)),
      ],
    ]);
  });
}

class _Criterion extends StatelessWidget {
  const _Criterion(this.label, this.value, this.max, this.color, {this.last = false});
  final String label;
  final double value;
  final double max;
  final Color color;
  final bool last;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 14),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
            Text('${value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1)} / ${max.toInt()}',
                style: TextStyle(fontWeight: FontWeight.w800, color: color)),
          ]),
          const SizedBox(height: 6),
          ProgressBar(value: max <= 0 ? 0 : value / max, color: color),
        ]),
      );
}
