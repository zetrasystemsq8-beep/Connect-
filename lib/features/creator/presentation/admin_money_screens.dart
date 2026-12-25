import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../data/creator_providers.dart';
import '../data/creator_repository.dart';
import 'creator_ui.dart';

/// "-5000" -> -500000 kobo, "12,500" -> 1250000 kobo.
int? signedKobo(String input) {
  final t = input.trim();
  final neg = t.startsWith('-');
  final v = nairaToKobo(neg ? t.substring(1) : t);
  if (v == null || v == 0) return null;
  return neg ? -v : v;
}

/// Runs [call]. If the database says a written override reason is needed
/// (you are deciding your own proposal), asks for it and retries.
Future<bool> _withOverride(BuildContext context, Future<void> Function(String? override) call, String success) async {
  try {
    await call(null);
    if (context.mounted) toast(context, success);
    return true;
  } catch (e) {
    final msg = creatorErrorMessage(e);
    if (msg.toLowerCase().contains('override') && context.mounted) {
      final r = await showReasonSheet(context,
          title: 'Written reason required', message: msg, minLength: 10, confirmLabel: 'Confirm with reason');
      if (r == null || !context.mounted) return false;
      return runAction(context, () => call(r), success: success);
    }
    if (context.mounted) toast(context, msg, error: true);
    return false;
  }
}

class _MonthBar extends StatelessWidget {
  const _MonthBar({required this.month, required this.onChange});
  final DateTime month;
  final ValueChanged<DateTime> onChange;
  @override
  Widget build(BuildContext context) {
    final canNext = month.isBefore(firstOfMonth(DateTime.now()));
    return SoftCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(children: [
        IconButton(onPressed: () => onChange(addMonths(month, -1)), icon: const Icon(Icons.chevron_left_rounded)),
        Expanded(
          child: Text(fmtMonth(month.toIso8601String()),
              textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        IconButton(onPressed: canNext ? () => onChange(addMonths(month, 1)) : null, icon: const Icon(Icons.chevron_right_rounded)),
      ]),
    );
  }
}

// ================================================================== payroll
class AdminPayrollScreen extends ConsumerStatefulWidget {
  const AdminPayrollScreen({super.key});
  @override
  ConsumerState<AdminPayrollScreen> createState() => _AdminPayrollScreenState();
}

class _AdminPayrollScreenState extends ConsumerState<AdminPayrollScreen> {
  late DateTime _month = addMonths(firstOfMonth(DateTime.now()), -1);
  bool _busy = false;

  void _refresh() {
    ref.invalidate(creatorPayrollProvider(_month));
    ref.invalidate(creatorPendingAdjustmentsProvider);
    ref.invalidate(creatorPaymentsQueueProvider);
    ref.invalidate(creatorAdminOverviewProvider);
  }

  Future<void> _do(Future<dynamic> Function() f, String ok) async {
    setState(() => _busy = true);
    final done = await runAction(context, f, success: ok);
    if (mounted) setState(() => _busy = false);
    if (done) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(creatorPayrollProvider(_month));
    final isSuper = ref.watch(creatorIsSuperProvider).valueOrNull == true;
    final pending = isSuper ? (ref.watch(creatorPendingAdjustmentsProvider).valueOrNull ?? <Map<String, dynamic>>[]) : <Map<String, dynamic>>[];
    final repo = ref.read(creatorRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Payroll')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => _refresh(),
        child: AsyncView<Map<String, dynamic>>(
          value: async,
          onRetry: _refresh,
          builder: (d) {
            final period = asMap(d['period']);
            final lines = asList(d['lines']);
            final funding = asMap(d['funding']);
            final blockers = numOf(d['review_blockers']).toInt();
            final status = str(period['status']);
            final totalDue = lines.fold<num>(0, (s, l) => s + numOf(l['total_due_kobo']));
            final totalPaid = lines.fold<num>(0, (s, l) => s + numOf(l['paid_kobo']));
            final step = status.isEmpty ? -1 : ['open', 'calculated', 'approved', 'closed'].indexOf(status);

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
              children: [
                _MonthBar(month: _month, onChange: (m) => setState(() => _month = m)),
                const SizedBox(height: 14),
                FadeSlide(
                  child: SoftCard(
                    child: Column(children: [
                      Row(children: [
                        for (var i = 0; i < 4; i++) ...[
                          Expanded(child: _Step(['Open', 'Calculated', 'Approved', 'Closed'][i], i <= step, i == step)),
                          if (i < 3) Container(width: 18, height: 2, color: i < step ? AppColors.primary : AppColors.border),
                        ],
                      ]),
                      const SizedBox(height: 14),
                      Row(children: [
                        Expanded(child: _Num('Due', kobo(totalDue))),
                        Expanded(child: _Num('Paid', kobo(totalPaid))),
                        Expanded(child: _Num('Creators', '${lines.length}')),
                      ]),
                    ]),
                  ),
                ),
                if (blockers > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SoftCard(
                      color: CP.amberSoft,
                      border: false,
                      child: Row(children: [
                        const Icon(Icons.hourglass_top_rounded, color: CP.amber),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text('$blockers deliverable${blockers == 1 ? ' is' : 's are'} still waiting for review. Payroll waits for reviews, so creators are never penalised for CONNECT delays.',
                              style: const TextStyle(fontWeight: FontWeight.w600, height: 1.4, fontSize: 13)),
                        ),
                      ]),
                    ),
                  ),
                if (funding.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SoftCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Payroll funding', style: TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        ProgressBar(
                            value: numOf(funding['payroll_funded_kobo']) <= 0
                                ? 0
                                : numOf(funding['payroll_committed_kobo']) / numOf(funding['payroll_funded_kobo']),
                            color: CP.gold),
                        const SizedBox(height: 10),
                        Row(children: [
                          Expanded(child: _Num('Funded', kobo(funding['payroll_funded_kobo']))),
                          Expanded(child: _Num('Committed', kobo(funding['payroll_committed_kobo']))),
                          Expanded(
                              child: _Num('Available',
                                  kobo(numOf(funding['payroll_funded_kobo']) - numOf(funding['payroll_committed_kobo'])))),
                        ]),
                      ]),
                    ),
                  ),
                const SizedBox(height: 14),
                if (period.isEmpty)
                  BigButton(
                    label: 'Open ${fmtMonth(_month.toIso8601String())}',
                    icon: Icons.play_arrow_rounded,
                    loading: _busy,
                    onPressed: () => _do(() => repo.openPeriod(_month), 'Payroll month opened'),
                  ),
                if (status == 'open' || status == 'calculated')
                  BigButton(
                    label: status == 'open' ? 'Calculate payroll' : 'Recalculate',
                    icon: Icons.calculate_rounded,
                    tonal: status == 'calculated',
                    loading: _busy,
                    onPressed: () => _do(() => repo.calculatePeriod(str(period['id'])), 'Payroll calculated'),
                  ),
                if (status == 'calculated' && isSuper) ...[
                  const SizedBox(height: 10),
                  BigButton(
                    label: 'Approve payroll',
                    icon: Icons.verified_rounded,
                    loading: _busy,
                    onPressed: () async {
                      final yes = await confirmDialog(context,
                          title: 'Approve payroll?',
                          message: 'This commits ${kobo(totalDue)} against approved funding. Approved lines can no longer be changed.',
                          confirmLabel: 'Approve');
                      if (yes) await _do(() => repo.approvePeriod(str(period['id'])), 'Payroll approved');
                    },
                  ),
                ],
                if (status == 'approved' && isSuper) ...[
                  const SizedBox(height: 10),
                  BigButton(
                    label: 'Close this month',
                    tonal: true,
                    icon: Icons.lock_rounded,
                    loading: _busy,
                    onPressed: () => _do(() => repo.closePeriod(str(period['id'])), 'Month closed'),
                  ),
                ],
                if (status == 'calculated' && !isSuper)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text('The Super Admin approves payroll once adjustments are decided.',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  ),
                if (pending.isNotEmpty) ...[
                  const SectionTitle('Adjustments awaiting decision'),
                  for (final a in pending)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SoftCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text(kobo(a['amount_kobo']),
                                style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: numOf(a['amount_kobo']) < 0 ? CP.rose : AppColors.primary)),
                            const Spacer(),
                            Text(fmtDate(a['created_at']), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                          ]),
                          const SizedBox(height: 6),
                          Text(str(a['reason']), style: const TextStyle(height: 1.4)),
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () async {
                                  final ok = await _withOverride(
                                      context, (o) => repo.decideAdjustment(str(a['id']), approve: false, overrideReason: o), 'Adjustment rejected');
                                  if (ok) _refresh();
                                },
                                child: const Text('Reject'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: () async {
                                  final ok = await _withOverride(
                                      context, (o) => repo.decideAdjustment(str(a['id']), approve: true, overrideReason: o), 'Adjustment approved');
                                  if (ok) _refresh();
                                },
                                child: const Text('Approve'),
                              ),
                            ),
                          ]),
                        ]),
                      ),
                    ),
                ],
                SectionTitle('Lines (${lines.length})'),
                if (lines.isEmpty)
                  const SoftCard(
                    child: EmptyPanel(
                        icon: Icons.receipt_long_rounded, title: 'No lines yet', message: 'Open the month and calculate to generate payroll lines.'),
                  )
                else
                  for (var i = 0; i < lines.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: FadeSlide(delay: i < 6 ? 30 * i : 0, child: _PayLine(line: lines[i], periodStatus: status, onChanged: _refresh)),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.label, this.done, this.current);
  final String label;
  final bool done;
  final bool current;
  @override
  Widget build(BuildContext context) => Column(children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? AppColors.primary : Colors.white,
            border: Border.all(color: done ? AppColors.primary : AppColors.border, width: 2),
          ),
          child: done ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
        ),
        const SizedBox(height: 4),
        Text(label,
            style: TextStyle(fontSize: 10.5, fontWeight: current ? FontWeight.w800 : FontWeight.w600, color: current ? AppColors.primaryDark : AppColors.textSecondary)),
      ]);
}

class _Num extends StatelessWidget {
  const _Num(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
        Text(label, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
      ]);
}

class _PayLine extends ConsumerWidget {
  const _PayLine({required this.line, required this.periodStatus, required this.onChanged});
  final Map<String, dynamic> line;
  final String periodStatus;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBonus = str(line['type']) == 'bonus';
    final status = str(line['status']);
    final due = numOf(line['total_due_kobo']);
    final paid = numOf(line['paid_kobo']);
    final inFlight = numOf(line['in_flight_kobo']);
    final remaining = due - paid - inFlight;
    final ratio = numOf(line['completion_ratio']).toDouble();
    final flags = (line['flags'] as List?)?.map((e) => e.toString()).toList() ?? <String>[];
    final canAdjust = status == 'draft' && (periodStatus == 'open' || periodStatus == 'calculated') && !isBonus;
    final canPay = status == 'approved' && remaining > 0;

    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          InitialsAvatar(str(line['name'], '?'), size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(line['name'], 'Creator'), style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(isBonus ? 'Bonus' : str(line['contract_no']), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
          StatusPill(status, dense: true),
        ]),
        if (!isBonus) ...[
          const SizedBox(height: 10),
          Text(
              '${numOf(line['payable_days']).toInt()}/${numOf(line['period_days']).toInt()} days · '
              '${numOf(line['credited']).toInt()} approved of ${numOf(line['assigned']).toInt()} assigned '
              '(contract expects ${numOf(line['expected']).toInt()}) · ${(ratio * 100).toStringAsFixed(0)}%',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.35)),
        ],
        if (flags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final f in flags)
                InfoPill(
                  icon: Icons.info_outline_rounded,
                  text: f == 'no_assigned_deliverables'
                      ? 'Nothing assigned: check'
                      : f == 'fewer_assigned_than_expected'
                          ? 'Fewer assigned than expected'
                          : f == 'prorated'
                              ? 'Part month'
                              : titleCase(f),
                  color: f == 'no_assigned_deliverables' ? CP.amber : CP.blue,
                  soft: f == 'no_assigned_deliverables' ? CP.amberSoft : CP.blueSoft,
                ),
            ]),
          ),
        const Divider(height: 22),
        Row(children: [
          Expanded(child: _Num('Base', kobo(line['base_kobo']))),
          Expanded(child: _Num('Adjust.', kobo(line['adjustments_kobo']))),
          Expanded(child: _Num('Total due', kobo(due))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _Num('Paid', kobo(paid))),
          Expanded(child: _Num('Awaiting confirm', kobo(inFlight))),
          Expanded(child: _Num('Left to pay', kobo(remaining < 0 ? 0 : remaining))),
        ]),
        if (canAdjust || canPay) ...[
          const SizedBox(height: 12),
          Row(children: [
            if (canAdjust)
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _adjustSheet(context, ref, str(line['line_id']), onChanged),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Adjust'),
                ),
              ),
            if (canPay)
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _recordSheet(context, ref, line, remaining, onChanged),
                  icon: const Icon(Icons.payments_rounded, size: 18),
                  label: const Text('Record payment'),
                ),
              ),
          ]),
        ],
      ]),
    );
  }
}

void _adjustSheet(BuildContext context, WidgetRef ref, String lineId, VoidCallback done) {
  final repo = ref.read(creatorRepositoryProvider);
  final amount = TextEditingController();
  final reason = TextEditingController();
  var busy = false;
  showFormSheet<void>(context, title: 'Propose an adjustment', builder: (ctx) {
    return StatefulBuilder(builder: (ctx, setState) {
      final k = signedKobo(amount.text);
      final ok = k != null && reason.text.trim().length >= 10;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Use a minus sign to deduct, e.g. -2,000. The Super Admin must approve every adjustment and the reason is shown to the creator.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4)),
        const SizedBox(height: 14),
        CField(controller: amount, label: 'Amount (₦)', keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true), onChanged: (_) => setState(() {})),
        CField(controller: reason, label: 'Reason (at least 10 characters)', minLines: 2, maxLines: 4, onChanged: (_) => setState(() {})),
        BigButton(
          label: 'Submit for approval',
          loading: busy,
          onPressed: ok
              ? () async {
                  setState(() => busy = true);
                  final r = await runAction(ctx, () => repo.proposeAdjustment(lineId, k, reason.text.trim()), success: 'Adjustment proposed');
                  if (ctx.mounted) setState(() => busy = false);
                  if (r) {
                    done();
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                }
              : null,
        ),
      ]);
    });
  });
}

void _recordSheet(BuildContext context, WidgetRef ref, Map<String, dynamic> line, num remaining, VoidCallback done) {
  final repo = ref.read(creatorRepositoryProvider);
  final amount = TextEditingController(text: (remaining / 100).toStringAsFixed(2));
  final reference = TextEditingController();
  final note = TextEditingController();
  var paidOn = DateTime.now();
  var busy = false;
  showFormSheet<void>(context, title: 'Record a bank transfer', builder: (ctx) {
    return StatefulBuilder(builder: (ctx, setState) {
      final k = nairaToKobo(amount.text);
      final ok = k != null && k > 0 && k <= remaining && reference.text.trim().length >= 4;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('For ${str(line['name'])}. A different administrator must confirm this payment before it counts as paid.',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4)),
        const SizedBox(height: 14),
        CField(
          controller: amount,
          label: 'Amount (₦)',
          keyboard: const TextInputType.numberWithOptions(decimal: true),
          helper: 'Left to pay: ${kobo(remaining)}',
          onChanged: (_) => setState(() {}),
        ),
        CField(controller: reference, label: 'Bank transfer reference', hint: 'Must be unique to this transfer', onChanged: (_) => setState(() {})),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_rounded, color: AppColors.primary),
          title: const Text('Payment date', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(fmtDate(paidOn.toIso8601String())),
          onTap: () async {
            final p = await showDatePicker(
                context: ctx, initialDate: paidOn, firstDate: DateTime.now().subtract(const Duration(days: 120)), lastDate: DateTime.now());
            if (p != null) setState(() => paidOn = p);
          },
        ),
        CField(controller: note, label: 'Note (optional)', maxLength: 300),
        BigButton(
          label: 'Record payment',
          loading: busy,
          onPressed: ok
              ? () async {
                  setState(() => busy = true);
                  final r = await runAction(
                      ctx,
                      () => repo.recordPayment(
                          lineId: str(line['line_id']),
                          amountKobo: k,
                          bankReference: reference.text.trim(),
                          paidOn: paidOn,
                          note: note.text.trim().isEmpty ? null : note.text.trim()),
                      success: 'Payment recorded. Waiting for confirmation.');
                  if (ctx.mounted) setState(() => busy = false);
                  if (r) {
                    done();
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                }
              : null,
        ),
      ]);
    });
  });
}

// ================================================================== payments
class AdminPaymentsScreen extends ConsumerWidget {
  const AdminPaymentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorPaymentsQueueProvider);
    final repo = ref.read(creatorRepositoryProvider);
    void refresh() {
      ref.invalidate(creatorPaymentsQueueProvider);
      ref.invalidate(creatorAdminOverviewProvider);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Payments to confirm')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => refresh(),
        child: AsyncView<List<Map<String, dynamic>>>(
          value: async,
          skeleton: const SkeletonList(hero: false),
          onRetry: refresh,
          builder: (list) {
            if (list.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 40),
                EmptyPanel(icon: Icons.verified_rounded, title: 'Nothing to confirm', message: 'Recorded payments waiting for a second administrator appear here.'),
              ]);
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final p = list[i];
                final mine = p['recorded_by_me'] == true;
                final can = p['can_confirm'] == true;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FadeSlide(
                    delay: i < 6 ? 30 * i : 0,
                    child: SoftCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          InitialsAvatar(str(p['creator'], '?'), size: 42),
                          const SizedBox(width: 12),
                          Expanded(child: Text(str(p['creator'], 'Creator'), style: const TextStyle(fontWeight: FontWeight.w800))),
                          if (mine) const InfoPill(icon: Icons.edit_rounded, text: 'You recorded this', color: CP.blue, soft: CP.blueSoft),
                        ]),
                        const SizedBox(height: 12),
                        Text(kobo(p['amount_kobo']), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text('Ref ${str(p['reference'])} · paid ${fmtDate(p['paid_on'])}',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                        const SizedBox(height: 14),
                        Row(children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final r = await showReasonSheet(context,
                                    title: 'Void this payment record?', message: 'Use this if it was recorded by mistake.', confirmLabel: 'Void', danger: true);
                                if (r == null || !context.mounted) return;
                                final ok = await runAction(context, () => repo.voidPayment(str(p['payment_id']), r), success: 'Payment voided');
                                if (ok) refresh();
                              },
                              child: const Text('Void'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              onPressed: !can
                                  ? null
                                  : () async {
                                      if (mine) {
                                        final r = await showReasonSheet(context,
                                            title: 'Confirm your own recording',
                                            message: 'Only a Super Admin may do this, with a written reason. It is flagged in the audit trail.',
                                            minLength: 10,
                                            confirmLabel: 'Confirm with override');
                                        if (r == null || !context.mounted) return;
                                        final ok = await runAction(context, () => repo.confirmPayment(str(p['payment_id']), overrideReason: r),
                                            success: 'Payment confirmed (override recorded)');
                                        if (ok) refresh();
                                      } else {
                                        final yes = await confirmDialog(context,
                                            title: 'Confirm this transfer?',
                                            message: 'Confirm that ${kobo(p['amount_kobo'])} reached the creator with reference ${str(p['reference'])}. Confirmed payments cannot be edited.',
                                            confirmLabel: 'Confirm payment');
                                        if (!yes || !context.mounted) return;
                                        final ok = await runAction(context, () => repo.confirmPayment(str(p['payment_id'])), success: 'Payment confirmed');
                                        if (ok) refresh();
                                      }
                                    },
                              icon: const Icon(Icons.verified_rounded, size: 18),
                              label: Text(mine ? 'Confirm (override)' : 'Confirm payment'),
                            ),
                          ),
                        ]),
                        if (!can)
                          const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text('Another administrator must confirm this payment.',
                                style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                          ),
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

// ================================================================== funding
class AdminFundingScreen extends ConsumerStatefulWidget {
  const AdminFundingScreen({super.key});
  @override
  ConsumerState<AdminFundingScreen> createState() => _AdminFundingScreenState();
}

class _AdminFundingScreenState extends ConsumerState<AdminFundingScreen> {
  DateTime _month = firstOfMonth(DateTime.now());

  void _refresh() {
    ref.invalidate(creatorFundingProvider(_month));
    ref.invalidate(creatorPayrollProvider(_month));
  }

  @override
  Widget build(BuildContext context) {
    final isSuper = ref.watch(creatorIsSuperProvider);
    final async = ref.watch(creatorFundingProvider(_month));
    return Scaffold(
      appBar: AppBar(title: const Text('Funding')),
      body: isSuper.valueOrNull != true
          ? const EmptyPanel(icon: Icons.lock_rounded, title: 'Super Admin only', message: 'Only the Super Admin approves programme funding.')
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async => _refresh(),
              child: AsyncView<List<Map<String, dynamic>>>(
                value: async,
                onRetry: _refresh,
                builder: (rows) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    children: [
                      SoftCard(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(children: [
                          IconButton(onPressed: () => setState(() => _month = addMonths(_month, -1)), icon: const Icon(Icons.chevron_left_rounded)),
                          Expanded(child: Text(fmtMonth(_month.toIso8601String()), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                          IconButton(onPressed: () => setState(() => _month = addMonths(_month, 1)), icon: const Icon(Icons.chevron_right_rounded)),
                        ]),
                      ),
                      const SizedBox(height: 6),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                        child: Text('Money is only committed against funding you have approved. Reductions cannot go below what is already committed.',
                            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4)),
                      ),
                      for (final pool in const ['payroll', 'bonus'])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _PoolCard(
                            pool: pool,
                            row: rows.firstWhere((r) => str(r['pool']) == pool, orElse: () => <String, dynamic>{}),
                            month: _month,
                            onChanged: _refresh,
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

class _PoolCard extends ConsumerWidget {
  const _PoolCard({required this.pool, required this.row, required this.month, required this.onChanged});
  final String pool;
  final Map<String, dynamic> row;
  final DateTime month;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final funded = numOf(row['funded_kobo']);
    final committed = numOf(row['committed_kobo']);
    final available = funded - committed;
    final isPayroll = pool == 'payroll';
    final color = isPayroll ? AppColors.primary : const Color(0xFF9A6A00);
    return SoftCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: isPayroll ? AppColors.surfaceGreen : CP.goldSoft, borderRadius: BorderRadius.circular(14)),
            child: Icon(isPayroll ? Icons.payments_rounded : Icons.celebration_rounded, color: color),
          ),
          const SizedBox(width: 12),
          Text(isPayroll ? 'Payroll pool' : 'Bonus pool', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        ]),
        const SizedBox(height: 14),
        Text(formatNaira(available), style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: color)),
        const Text('available to commit', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
        const SizedBox(height: 12),
        ProgressBar(value: funded <= 0 ? 0 : (committed / funded).toDouble(), color: color),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _Num('Funded', formatNaira(funded))),
          Expanded(child: _Num('Committed', formatNaira(committed))),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => _fundSheet(context, ref, pool, month, 'reduction', onChanged),
              child: const Text('Reduce'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton.icon(
              onPressed: () => _fundSheet(context, ref, pool, month, 'grant', onChanged),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Approve funding'),
            ),
          ),
        ]),
      ]),
    );
  }
}

void _fundSheet(BuildContext context, WidgetRef ref, String pool, DateTime month, String kind, VoidCallback done) {
  final repo = ref.read(creatorRepositoryProvider);
  final amount = TextEditingController();
  final reason = TextEditingController();
  var busy = false;
  showFormSheet<void>(context, title: kind == 'grant' ? 'Approve funding' : 'Reduce funding', builder: (ctx) {
    return StatefulBuilder(builder: (ctx, setState) {
      final k = nairaToKobo(amount.text);
      final ok = k != null && k > 0 && reason.text.trim().length >= 5;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${pool == 'payroll' ? 'Payroll' : 'Bonus'} pool for ${fmtMonth(month.toIso8601String())}',
            style: const TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        CField(controller: amount, label: 'Amount (₦)', keyboard: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {})),
        CField(controller: reason, label: 'Reason', onChanged: (_) => setState(() {})),
        BigButton(
          label: kind == 'grant' ? 'Approve' : 'Reduce funding',
          danger: kind != 'grant',
          loading: busy,
          onPressed: ok
              ? () async {
                  setState(() => busy = true);
                  final r = await runAction(ctx, () => repo.addFunding(pool: pool, month: month, kind: kind, amountKobo: k, reason: reason.text.trim()),
                      success: kind == 'grant' ? 'Funding approved' : 'Funding reduced');
                  if (ctx.mounted) setState(() => busy = false);
                  if (r) {
                    done();
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                }
              : null,
        ),
      ]);
    });
  });
}

// ================================================================== bonuses
class AdminBonusesScreen extends ConsumerWidget {
  const AdminBonusesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorBonusesProvider);
    final isSuper = ref.watch(creatorIsSuperProvider).valueOrNull == true;
    final repo = ref.read(creatorRepositoryProvider);
    void refresh() {
      ref.invalidate(creatorBonusesProvider);
      ref.invalidate(creatorAdminOverviewProvider);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Bonuses')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => refresh(),
        child: AsyncView<List<Map<String, dynamic>>>(
          value: async,
          skeleton: const SkeletonList(hero: false),
          onRetry: refresh,
          builder: (list) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                const SoftCard(
                  color: CP.goldSoft,
                  border: false,
                  child: Row(children: [
                    Icon(Icons.info_outline_rounded, color: Color(0xFF9A6A00)),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text('A bonus is proposed by an administrator, approved by the Super Admin and funded from the bonus pool before it can be paid. Open a creator to propose one.',
                          style: TextStyle(height: 1.4, fontWeight: FontWeight.w600, fontSize: 13)),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                BigButton(label: 'Choose a creator', tonal: true, icon: Icons.groups_rounded, onPressed: () => context.push('/creator-admin')),
                if (list.isEmpty)
                  const EmptyPanel(icon: Icons.celebration_rounded, title: 'No bonuses yet', message: 'Proposed bonuses appear here.')
                else
                  for (final b in list)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: SoftCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(
                              child: Text(
                                  str(asMap(asMap(b['creator'])['connect_profiles'])['full_name'], 'Creator'),
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                            ),
                            StatusPill(str(b['status']), dense: true),
                          ]),
                          const SizedBox(height: 6),
                          Text(kobo(b['amount_kobo']), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(titleCase(str(b['kind'])), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                          const SizedBox(height: 8),
                          Text(str(b['reason']), style: const TextStyle(height: 1.4)),
                          if (str(b['funding_month']).isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text('Funded from ${fmtMonth(b['funding_month'])}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                            ),
                          if (isSuper && (str(b['status']) == 'proposed' || str(b['status']) == 'approved')) ...[
                            const SizedBox(height: 12),
                            Row(children: [
                              if (str(b['status']) == 'proposed') ...[
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () async {
                                      final ok = await _withOverride(
                                          context, (o) => repo.decideBonus(str(b['id']), approve: false, overrideReason: o), 'Bonus rejected');
                                      if (ok) refresh();
                                    },
                                    child: const Text('Reject'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: () async {
                                      final ok = await _withOverride(
                                          context, (o) => repo.decideBonus(str(b['id']), approve: true, overrideReason: o), 'Bonus approved');
                                      if (ok) refresh();
                                    },
                                    child: const Text('Approve'),
                                  ),
                                ),
                              ] else
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () async {
                                      final yes = await confirmDialog(context,
                                          title: 'Fund this bonus?',
                                          message: '${kobo(b['amount_kobo'])} is taken from this month\'s bonus pool and added to the creator\'s payroll.',
                                          confirmLabel: 'Fund bonus');
                                      if (!yes || !context.mounted) return;
                                      final ok = await runAction(context, () => repo.fundBonus(str(b['id'])), success: 'Bonus funded');
                                      if (ok) refresh();
                                    },
                                    icon: const Icon(Icons.savings_rounded, size: 18),
                                    label: const Text('Fund from this month'),
                                  ),
                                ),
                            ]),
                          ],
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

// ================================================================== levels
class AdminLevelsScreen extends ConsumerWidget {
  const AdminLevelsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorLevelsProvider);
    final isSuper = ref.watch(creatorIsSuperProvider).valueOrNull == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Levels and pay')),
      floatingActionButton: isSuper
          ? FloatingActionButton.extended(
              onPressed: () => _levelSheet(context, ref, null),
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New level'),
            )
          : null,
      body: !isSuper
          ? const EmptyPanel(icon: Icons.lock_rounded, title: 'Super Admin only', message: 'Only the Super Admin manages levels and compensation.')
          : AsyncView<List<Map<String, dynamic>>>(
              value: async,
              skeleton: const SkeletonList(hero: false),
              onRetry: () => ref.invalidate(creatorLevelsProvider),
              builder: (list) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
                    child: Text('Changing a rate here affects new contracts only. Existing contracts keep their original terms.',
                        style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4)),
                  ),
                  for (final l in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SoftCard(
                        onTap: () => _levelSheet(context, ref, l),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(str(l['name']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
                            InfoPill(
                                icon: l['is_active'] == true ? Icons.check_circle_rounded : Icons.pause_circle_rounded,
                                text: l['is_active'] == true ? 'Active' : 'Inactive',
                                color: l['is_active'] == true ? AppColors.primary : CP.slate,
                                soft: l['is_active'] == true ? AppColors.surfaceGreen : CP.slateSoft),
                          ]),
                          const SizedBox(height: 8),
                          Text(kobo(l['monthly_rate_kobo']), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
                          Text('Range ${kobo(l['rate_min_kobo'])} to ${kobo(l['rate_max_kobo'])} · ${numOf(l['expected_deliverables']).toInt()} deliverables a month',
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

void _levelSheet(BuildContext context, WidgetRef ref, Map<String, dynamic>? level) {
  final repo = ref.read(creatorRepositoryProvider);
  final isNew = level == null;
  final code = TextEditingController(text: str(level?['code']));
  final name = TextEditingController(text: str(level?['name']));
  final desc = TextEditingController(text: str(level?['description']));
  final rate = TextEditingController(text: level == null ? '' : (numOf(level['monthly_rate_kobo']) / 100).toStringAsFixed(0));
  final min = TextEditingController(text: level == null ? '' : (numOf(level['rate_min_kobo']) / 100).toStringAsFixed(0));
  final max = TextEditingController(text: level == null ? '' : (numOf(level['rate_max_kobo']) / 100).toStringAsFixed(0));
  final expected = TextEditingController(text: level == null ? '' : '${numOf(level['expected_deliverables']).toInt()}');
  final months = TextEditingController(text: level == null ? '3' : '${numOf(level['default_contract_months']).toInt()}');
  final resp = TextEditingController(text: str(level?['responsibilities']));
  var active = level == null ? true : level['is_active'] == true;
  var busy = false;
  showFormSheet<void>(context, title: isNew ? 'New level' : 'Edit ${str(level['name'])}', builder: (ctx) {
    return StatefulBuilder(builder: (ctx, setState) {
      final r = nairaToKobo(rate.text);
      final lo = nairaToKobo(min.text);
      final hi = nairaToKobo(max.text);
      final e = int.tryParse(expected.text.trim());
      final m = int.tryParse(months.text.trim());
      final ok = name.text.trim().length >= 2 &&
          (!isNew || code.text.trim().length >= 2) &&
          r != null && lo != null && hi != null && e != null && m != null &&
          lo <= r && r <= hi;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (isNew) CField(controller: code, label: 'Code (lowercase, e.g. senior)', onChanged: (_) => setState(() {})),
        CField(controller: name, label: 'Name', onChanged: (_) => setState(() {})),
        CField(controller: desc, label: 'Description', minLines: 2, maxLines: 3),
        Row(children: [
          Expanded(child: CField(controller: min, label: 'Minimum (₦)', keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
          const SizedBox(width: 10),
          Expanded(child: CField(controller: rate, label: 'Default (₦)', keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
          const SizedBox(width: 10),
          Expanded(child: CField(controller: max, label: 'Maximum (₦)', keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
        ]),
        Row(children: [
          Expanded(child: CField(controller: expected, label: 'Deliverables / month', keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
          const SizedBox(width: 10),
          Expanded(child: CField(controller: months, label: 'Default months', keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
        ]),
        CField(controller: resp, label: 'Responsibilities', minLines: 3, maxLines: 6),
        SwitchListTile(
          value: active,
          contentPadding: EdgeInsets.zero,
          activeColor: AppColors.primary,
          title: const Text('Active (can receive new contracts)', style: TextStyle(fontWeight: FontWeight.w700)),
          onChanged: (v) => setState(() => active = v),
        ),
        BigButton(
          label: isNew ? 'Create level' : 'Save changes',
          loading: busy,
          onPressed: ok
              ? () async {
                  setState(() => busy = true);
                  final done = await runAction(
                      ctx,
                      () => repo.saveLevel(
                            id: isNew ? null : str(level['id']),
                            code: isNew ? code.text.trim() : str(level['code']),
                            name: name.text.trim(),
                            description: desc.text.trim().isEmpty ? null : desc.text.trim(),
                            rateKobo: r,
                            minKobo: lo,
                            maxKobo: hi,
                            expected: e,
                            responsibilities: resp.text.trim().isEmpty ? null : resp.text.trim(),
                            months: m,
                            sort: numOf(level?['sort_order']).toInt(),
                            active: active,
                          ),
                      success: 'Level saved');
                  if (ctx.mounted) setState(() => busy = false);
                  if (done) {
                    ref.invalidate(creatorLevelsProvider);
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                }
              : null,
        ),
      ]);
    });
  });
}
