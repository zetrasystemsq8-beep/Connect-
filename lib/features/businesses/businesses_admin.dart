// lib/features/businesses/businesses_admin.dart
// CONNECT Batch 8: admin screens. Mount BizAdminHub inside the existing admin dashboard
// (see INTEGRATION_BATCH8.md). All permissions are enforced by the database functions;
// the UI only hides actions the signed-in admin cannot perform.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'businesses_core.dart';
import 'businesses_directory.dart';

// ───────────────────────── REPOSITORY ─────────────────────────

class BizAdminRepo {
  BizAdminRepo(this.db);
  final SupabaseClient db;

  Future<dynamic> _rpc(String fn, [Map<String, dynamic>? p]) async => await db.rpc(fn, params: p);
  List<Map<String, dynamic>> _rows(dynamic r) => jList(r).map((e) => jMap(e)).toList();

  String? get myId => db.auth.currentUser?.id;

  Future<bool> isSuper() async {
    try {
      return (await _rpc('connect_is_super')) == true;
    } catch (_) {
      return false;
    }
  }

  // Businesses
  Future<List<Map<String, dynamic>>> businesses(String status) async =>
      _rows(await _rpc('connect_biz_admin_list', {'p_status': status, 'p_limit': 100, 'p_offset': 0}));
  Future<void> decideBusiness(String id, bool approve, String? note) async {
    await _rpc('connect_biz_admin_decide', {'p_business': id, 'p_approve': approve, 'p_note': note});
  }

  Future<void> suspend(String id, String reason) async {
    await _rpc('connect_biz_admin_suspend', {'p_business': id, 'p_reason': reason});
  }

  Future<void> reinstate(String id, String? note) async {
    await _rpc('connect_biz_admin_reinstate', {'p_business': id, 'p_note': note});
  }

  // Verification
  Future<List<Map<String, dynamic>>> verifQueue() async => _rows(await _rpc('connect_biz_admin_verif_queue'));
  Future<void> verifDecide(String id, bool approve, String? note) async {
    await _rpc('connect_biz_admin_verif_decide', {'p_verification': id, 'p_approve': approve, 'p_note': note});
  }

  Future<void> verifRevoke(String businessId, String reason) async {
    await _rpc('connect_biz_admin_verif_revoke', {'p_business': businessId, 'p_reason': reason});
  }

  /// Short-lived signed URL for private evidence, issued by the Edge Function after an admin check.
  Future<String> evidenceUrl(String fileId) async {
    final res = await db.functions.invoke('connect-biz-admin', body: {'action': 'evidence_url', 'file_id': fileId});
    final d = res.data;
    if (d is Map && d['url'] is String) return d['url'] as String;
    throw BizException(d is Map && d['error'] != null ? d['error'].toString() : 'Could not open the document.');
  }

  // Reports
  Future<List<Map<String, dynamic>>> reportsOpen() async => _rows(await _rpc('connect_biz_reports_open'));
  Future<void> resolveReport(String id, String action, String? note) async {
    await _rpc('connect_biz_report_resolve', {'p_report': id, 'p_action': action, 'p_note': note});
  }

  // Featured
  Future<List<Map<String, dynamic>>> featuredList() async => _rows(await _rpc('connect_biz_admin_featured_list'));
  Future<void> feature(String businessId, String paymentId) async {
    await _rpc('connect_biz_admin_feature', {'p_business': businessId, 'p_payment': paymentId});
  }

  Future<void> unfeature(String id, String reason) async {
    await _rpc('connect_biz_admin_unfeature', {'p_featured': id, 'p_reason': reason});
  }

  // Payments
  Future<List<Map<String, dynamic>>> payments({String? status}) async =>
      _rows(await _rpc('connect_pay_list', {'p_status': status, 'p_business': null, 'p_limit': 100, 'p_offset': 0}));
  Future<void> recordPayment({
    required String businessId,
    String? campaignId,
    required String purpose,
    required num amount,
    required String reference,
    required DateTime date,
  }) async {
    await _rpc('connect_pay_record', {
      'p_business': businessId,
      'p_campaign': campaignId,
      'p_purpose': purpose,
      'p_amount': amount,
      'p_reference': reference,
      'p_date': date.toIso8601String().substring(0, 10),
    });
  }

  Future<void> confirmPayment(String id) async {
    await _rpc('connect_pay_confirm', {'p_payment': id});
  }

  Future<void> waivePayment(String id, String reason) async {
    await _rpc('connect_pay_waive_confirm', {'p_payment': id, 'p_reason': reason});
  }

  Future<void> rejectPayment(String id, String reason) async {
    await _rpc('connect_pay_reject', {'p_payment': id, 'p_reason': reason});
  }

  Future<void> voidPayment(String id, String reason) async {
    await _rpc('connect_pay_void', {'p_payment': id, 'p_reason': reason});
  }

  // Campaigns
  Future<List<Map<String, dynamic>>> adsQueue(String status) async =>
      _rows(await _rpc('connect_ads_admin_queue', {'p_status': status}));
  Future<void> decideAd(String id, bool approve, {String? note, String? payment, bool waive = false}) async {
    await _rpc('connect_ads_admin_decide', {
      'p_campaign': id,
      'p_approve': approve,
      'p_note': note,
      'p_payment': payment,
      'p_waive': waive,
    });
  }

  Future<void> setAdStatus(String id, String action, String note) async {
    await _rpc('connect_ads_admin_set_status', {'p_campaign': id, 'p_action': action, 'p_note': note});
  }

  Future<Map<String, dynamic>> analytics(int days) async => jMap(await _rpc('connect_ads_admin_analytics', {'p_days': days}));

  // Prices
  Future<void> setPrice(String key, num? amount, int? days, bool active) async {
    await _rpc('connect_biz_admin_price_set', {
      'p_key': key,
      'p_amount': amount,
      'p_duration': days,
      'p_active': active,
    });
  }
}

final bizAdminRepoProvider = Provider<BizAdminRepo>((ref) => BizAdminRepo(Supabase.instance.client));

// ───────────────────────── SHARED ADMIN WIDGETS ─────────────────────────

class _Filters extends StatelessWidget {
  const _Filters({required this.options, required this.value, required this.onChanged});
  final List<List<String>> options; // [value, label]
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 52,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          itemCount: options.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final sel = options[i][0] == value;
            return ChoiceChip(
              label: Text(options[i][1]),
              selected: sel,
              showCheckmark: false,
              selectedColor: BizTheme.primary,
              backgroundColor: Colors.white,
              side: BorderSide(color: sel ? BizTheme.primary : BizTheme.line),
              labelStyle: TextStyle(
                color: sel ? Colors.white : BizTheme.ink,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              onSelected: (_) => onChanged(options[i][0]),
            );
          },
        ),
      );
}

Widget _kv(String k, String v) => Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 92, child: Text(k, style: BizTheme.small)),
        Expanded(child: Text(v, style: const TextStyle(fontSize: 13, color: BizTheme.ink, height: 1.35))),
      ]),
    );

Widget _smallBtn(String label, VoidCallback? onTap, {Color? color, bool filled = false}) => filled
    ? FilledButton(
        style: bizFilled(color: color).copyWith(visualDensity: VisualDensity.compact),
        onPressed: onTap,
        child: Text(label),
      )
    : OutlinedButton(
        style: bizOutlined(color: color, height: 40),
        onPressed: onTap,
        child: Text(label),
      );

String _purposeLabel(String p) => p == 'campaign' ? 'Ad campaign' : (p == 'featured' ? 'Featured Business' : 'Verification');

// ───────────────────────── HUB ─────────────────────────

class BizAdminHub extends ConsumerStatefulWidget {
  const BizAdminHub({super.key});
  @override
  ConsumerState<BizAdminHub> createState() => _BizAdminHubState();
}

class _BizAdminHubState extends ConsumerState<BizAdminHub> {
  bool _super = false;
  Map<String, int?> _counts = {};

  @override
  void initState() {
    super.initState();
    ref.read(bizAdminRepoProvider).isSuper().then((v) {
      if (mounted) setState(() => _super = v);
    });
    _loadCounts();
  }

  Future<void> _loadCounts() async {
    final repo = ref.read(bizAdminRepoProvider);
    Future<int?> n(Future<List<Map<String, dynamic>>> f) async {
      try {
        return (await f).length;
      } catch (_) {
        return null; // not permitted for this role, or offline: simply no badge
      }
    }

    final r = await Future.wait<int?>([
      n(repo.businesses('pending')),
      n(repo.verifQueue()),
      n(repo.reportsOpen()),
      n(repo.payments(status: 'recorded')),
      n(repo.adsQueue('pending')),
    ]);
    if (!mounted) return;
    setState(() => _counts = {'biz': r[0], 'ver': r[1], 'rep': r[2], 'pay': r[3], 'ads': r[4]});
  }

  int get _attention => _counts.values.fold<int>(0, (a, b) => a + (b ?? 0));

  Widget _tile(IconData icon, String title, String sub, Widget page, {int? badge}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(BizTheme.radius), boxShadow: BizTheme.shadow),
          child: Material(
            color: BizTheme.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(BizTheme.radius),
              side: const BorderSide(color: BizTheme.line),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(BizTheme.radius),
              onTap: () async {
                await bizPush<void>(context, page);
                _loadCounts();
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: BizTheme.surface, borderRadius: BorderRadius.circular(14)),
                    child: Icon(icon, color: BizTheme.primary),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: BizTheme.h2),
                      const SizedBox(height: 2),
                      Text(sub, style: BizTheme.small),
                    ]),
                  ),
                  if (badge != null && badge > 0) ...[
                    BizBadge(label: badge > 99 ? '99+' : '$badge', color: BizTheme.warning, solid: true),
                    const SizedBox(width: 6),
                  ],
                  const Icon(Icons.chevron_right_rounded, color: BizTheme.muted),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Businesses & Ads'),
      body: RefreshIndicator(
        color: BizTheme.primary,
        onRefresh: _loadCounts,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(gradient: BizTheme.hero, borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(
                'ZETRA  ·  CONNECT',
                style: TextStyle(fontSize: 11, letterSpacing: 1.8, fontWeight: FontWeight.w700, color: Color(0xCCFFFFFF)),
              ),
              const SizedBox(height: 8),
              Text(
                _attention == 0 ? 'All caught up' : '$_attention item${_attention == 1 ? '' : 's'} need attention',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
              ),
              const SizedBox(height: 4),
              const Text(
                'Approvals, verification, payments and campaigns',
                style: TextStyle(fontSize: 13, color: Color(0xE6FFFFFF)),
              ),
            ]),
          ),
          const BizSectionTitle('Businesses'),
          _tile(Icons.fact_check_outlined, 'Business approvals', 'Approve, reject, suspend or reinstate',
              AdminBusinessesScreen(isSuper: _super), badge: _counts['biz']),
          _tile(Icons.verified_user_outlined, 'Verification queue', 'Review identity and business proof',
              const AdminVerificationScreen(), badge: _counts['ver']),
          _tile(Icons.flag_outlined, 'Reports & moderation', 'Businesses, listings and adverts',
              const AdminReportsScreen(), badge: _counts['rep']),
          _tile(Icons.star_outline_rounded, 'Featured businesses', 'Activate and end paid visibility',
              const AdminFeaturedScreen()),
          const BizSectionTitle('Money'),
          _tile(Icons.receipt_long_outlined, 'Payments ledger', 'Record and confirm bank transfers',
              AdminPaymentsScreen(isSuper: _super), badge: _counts['pay']),
          _tile(Icons.sell_outlined, 'Commercial prices', _super ? 'Set featured and campaign prices' : 'View current prices',
              AdminPricesScreen(isSuper: _super)),
          const BizSectionTitle('Advertising'),
          _tile(Icons.campaign_outlined, 'Ad campaigns', 'Approve, pause or end campaigns',
              AdminCampaignsScreen(isSuper: _super), badge: _counts['ads']),
          _tile(Icons.insights_outlined, 'Ad analytics', 'Impressions, clicks and limits', const AdminAnalyticsScreen()),
          const SizedBox(height: 8),
          const Text(
            'CONNECT records payments only. No money moves through the app. Every action here is written to the admin audit log.',
            style: BizTheme.small,
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── BUSINESS APPROVALS ─────────────────────────

class AdminBusinessesScreen extends ConsumerStatefulWidget {
  const AdminBusinessesScreen({super.key, required this.isSuper});
  final bool isSuper;
  @override
  ConsumerState<AdminBusinessesScreen> createState() => _AdminBusinessesScreenState();
}

class _AdminBusinessesScreenState extends ConsumerState<AdminBusinessesScreen> {
  String _status = 'pending';
  int _v = 0;

  Future<void> _act(Future<void> Function() f, String ok) async {
    if (await bizRun(context, f, ok: ok) && mounted) setState(() => _v++);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(bizAdminRepoProvider);
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Business approvals'),
      body: Column(children: [
        _Filters(
          value: _status,
          options: const [
            ['pending', 'Pending'],
            ['approved', 'Approved'],
            ['suspended', 'Suspended'],
            ['rejected', 'Rejected'],
          ],
          onChanged: (v) => setState(() {
            _status = v;
            _v++;
          }),
        ),
        Expanded(
          child: BizAsync<List<Map<String, dynamic>>>(
            skeleton: const BizListSkeleton(card: false),
            key: ValueKey('$_status-$_v'),
            load: () => repo.businesses(_status),
            builder: (context, list, reload) {
              if (list.isEmpty) {
                return BizEmptyState(
                  icon: Icons.inbox_outlined,
                  title: 'Nothing here',
                  message: 'No ${_status} businesses right now.',
                );
              }
              return RefreshIndicator(
                color: BizTheme.primary,
                onRefresh: reload,
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final m = list[i];
                    final id = jStr(m['id']);
                    final name = jStr(m['name']);
                    final verified = jBool(m['verified']);
                    return BizPanel(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SizedBox(
                            width: 64,
                            height: 64,
                            child: BizImage(path: m['cover']?.toString(), cacheWidth: 200, borderRadius: BorderRadius.circular(12)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(child: Text(name, style: BizTheme.h2, maxLines: 1, overflow: TextOverflow.ellipsis)),
                                if (verified) ...[const SizedBox(width: 6), const VerifiedMark()],
                              ]),
                              Text('${jStr(m['category'])} · ${jStr(m['location'])}', style: BizTheme.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text('${jStr(m['owner_name'])} · ${jStr(m['phone'])}', style: BizTheme.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                              if (jDate(m['submitted_at']) != null)
                                Text('Submitted ${formatDate(jDate(m['submitted_at']))}', style: BizTheme.small),
                            ]),
                          ),
                        ]),
                        if (jStr(m['description']).isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(jStr(m['description']), style: BizTheme.body, maxLines: 4, overflow: TextOverflow.ellipsis),
                        ],
                        if (jStr(m['review_note']).isNotEmpty) _kv('Review note', jStr(m['review_note'])),
                        if (jStr(m['suspended_reason']).isNotEmpty) _kv('Suspended', jStr(m['suspended_reason'])),
                        const SizedBox(height: 12),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          _smallBtn('View', () => bizPush<void>(context, BusinessProfileScreen(businessId: id))),
                          if (_status == 'pending') ...[
                            _smallBtn('Approve', () async {
                              final ok = await bizConfirm(context,
                                  title: 'Approve "$name"?', message: 'It will appear in the public directory.', confirmLabel: 'Approve');
                              if (ok) _act(() => repo.decideBusiness(id, true, null), 'Approved.');
                            }, filled: true),
                            _smallBtn('Reject', () async {
                              final note = await bizAskText(context,
                                  title: 'Reject "$name"',
                                  message: 'The owner will see this reason.',
                                  hint: 'Reason',
                                  minLen: 3,
                                  confirmLabel: 'Reject',
                                  danger: true);
                              if (note != null) _act(() => repo.decideBusiness(id, false, note), 'Rejected.');
                            }, color: BizTheme.danger),
                          ],
                          if (_status == 'approved') ...[
                            _smallBtn('Suspend', () async {
                              final note = await bizAskText(context,
                                  title: 'Suspend "$name"',
                                  message: 'Hidden from the directory. Its ads stop serving.',
                                  hint: 'Reason',
                                  minLen: 5,
                                  confirmLabel: 'Suspend',
                                  danger: true);
                              if (note != null) _act(() => repo.suspend(id, note), 'Suspended.');
                            }, color: BizTheme.danger),
                            if (verified)
                              _smallBtn('Revoke verification', () async {
                                final note = await bizAskText(context,
                                    title: 'Revoke verification',
                                    hint: 'Reason',
                                    minLen: 5,
                                    confirmLabel: 'Revoke',
                                    danger: true);
                                if (note != null) _act(() => repo.verifRevoke(id, note), 'Verification revoked.');
                              }, color: BizTheme.danger),
                          ],
                          if (_status == 'suspended')
                            _smallBtn('Reinstate', () async {
                              final ok = await bizConfirm(context,
                                  title: 'Reinstate "$name"?', message: 'It becomes visible in the directory again.', confirmLabel: 'Reinstate');
                              if (ok) _act(() => repo.reinstate(id, null), 'Reinstated.');
                            }, filled: true),
                        ]),
                      ]),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── VERIFICATION QUEUE ─────────────────────────

class AdminVerificationScreen extends ConsumerStatefulWidget {
  const AdminVerificationScreen({super.key});
  @override
  ConsumerState<AdminVerificationScreen> createState() => _AdminVerificationScreenState();
}

class _AdminVerificationScreenState extends ConsumerState<AdminVerificationScreen> {
  int _v = 0;

  Future<void> _view(String fileId) async {
    try {
      final url = await ref.read(bizAdminRepoProvider).evidenceUrl(fileId);
      final ok = await bizOpenUrl(url);
      if (!ok && mounted) bizSnack(context, "Couldn't open the document", error: true);
    } catch (e) {
      if (mounted) bizSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(bizAdminRepoProvider);
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Verification queue'),
      body: BizAsync<List<Map<String, dynamic>>>(
        skeleton: const BizListSkeleton(card: false),
        key: ValueKey(_v),
        load: repo.verifQueue,
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return const BizEmptyState(
              icon: Icons.verified_user_outlined,
              title: 'Queue is empty',
              message: 'No verification requests are waiting.',
            );
          }
          return RefreshIndicator(
            color: BizTheme.primary,
            onRefresh: reload,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final m = list[i];
                final biz = jMap(m['business']);
                final files = jList(m['files']).map((e) => jMap(e)).toList();
                final id = jStr(m['id']);
                final name = jStr(biz['name']);
                return BizPanel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(name, style: BizTheme.h2)),
                      BizBadge(
                        label: jBool(m['fee_paid']) ? 'Fee paid' : 'No fee',
                        color: jBool(m['fee_paid']) ? BizTheme.primary : BizTheme.muted,
                      ),
                    ]),
                    const SizedBox(height: 6),
                    _kv('Owner', jStr(m['owner_name'])),
                    _kv('Phone', jStr(m['phone'])),
                    _kv('Submitted', formatDate(jDate(m['submitted_at']))),
                    const SizedBox(height: 12),
                    const Text('Evidence (opens privately, link expires in 2 minutes)', style: BizTheme.small),
                    const SizedBox(height: 6),
                    for (final f in files)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: OutlinedButton.icon(
                          style: bizOutlined(height: 42),
                          onPressed: () => _view(jStr(f['id'])),
                          icon: Icon(jStr(f['kind']) == 'identity' ? Icons.badge_outlined : Icons.receipt_long_outlined, size: 18),
                          label: Text(jStr(f['kind']) == 'identity' ? 'View identity evidence' : 'View proof of business'),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                        child: _smallBtn('Approve', () async {
                          final ok = await bizConfirm(context,
                              title: 'Verify "$name"?',
                              message: 'The Verified badge is shown. Evidence is deleted 30 days after this decision.',
                              confirmLabel: 'Verify');
                          if (!ok || !context.mounted) return;
                          if (await bizRun(context, () => repo.verifDecide(id, true, null), ok: 'Verified.') && mounted) {
                            setState(() => _v++);
                          }
                        }, filled: true),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _smallBtn('Reject', () async {
                          final note = await bizAskText(context,
                              title: 'Reject verification',
                              message: 'The owner will see this reason.',
                              hint: 'Reason',
                              minLen: 3,
                              confirmLabel: 'Reject',
                              danger: true);
                          if (note == null || !context.mounted) return;
                          if (await bizRun(context, () => repo.verifDecide(id, false, note), ok: 'Rejected.') && mounted) {
                            setState(() => _v++);
                          }
                        }, color: BizTheme.danger),
                      ),
                    ]),
                  ]),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ───────────────────────── REPORTS & MODERATION ─────────────────────────

class AdminReportsScreen extends ConsumerStatefulWidget {
  const AdminReportsScreen({super.key});
  @override
  ConsumerState<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends ConsumerState<AdminReportsScreen> {
  int _v = 0;

  Future<void> _resolve(String id, String action, String title, {bool needNote = true, String ok = 'Done.'}) async {
    final note = await bizAskText(
      context,
      title: title,
      hint: needNote ? 'Note (recorded in the audit log)' : 'Note (optional)',
      minLen: needNote ? 5 : 0,
      confirmLabel: 'Confirm',
      danger: action != 'dismiss',
    );
    if (note == null || !mounted) return;
    final repo = ref.read(bizAdminRepoProvider);
    final done = await bizRun(context, () => repo.resolveReport(id, action, note.isEmpty ? null : note), ok: ok);
    if (done && mounted) setState(() => _v++);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(bizAdminRepoProvider);
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Reports & moderation'),
      body: BizAsync<List<Map<String, dynamic>>>(
        skeleton: const BizListSkeleton(card: false),
        key: ValueKey(_v),
        load: repo.reportsOpen,
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return const BizEmptyState(
              icon: Icons.shield_outlined,
              title: 'No open reports',
              message: 'Reports against businesses, listings and adverts appear here.',
            );
          }
          return RefreshIndicator(
            color: BizTheme.primary,
            onRefresh: reload,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final r = list[i];
                final type = jStr(r['target_type']);
                final t = jMap(r['target']);
                final id = jStr(r['id']);
                final missing = t.isEmpty;
                final bizId = jStr(t['business_id']);
                final typeLabel = type == 'business' ? 'Business' : (type == 'business_item' ? 'Listing' : 'Advert');
                return BizPanel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      BizBadge(label: typeLabel, color: BizTheme.primaryDark),
                      const SizedBox(width: 8),
                      if (jInt(r['open_count']) > 1) BizBadge(label: '${jInt(r['open_count'])} reports', color: BizTheme.danger),
                      const Spacer(),
                      Text(formatDate(jDate(r['created_at'])), style: BizTheme.small),
                    ]),
                    const SizedBox(height: 8),
                    Text(missing ? 'Target no longer exists' : jStr(t['name']), style: BizTheme.h2),
                    if (!missing) Text('Current status: ${statusLabel(jStr(t['status']))}', style: BizTheme.small),
                    const SizedBox(height: 8),
                    _kv('Reason', jStr(r['reason'])),
                    if (jStr(r['details']).isNotEmpty) _kv('Details', jStr(r['details'])),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (!missing && bizId.isNotEmpty)
                        _smallBtn('View', () => bizPush<void>(context, BusinessProfileScreen(businessId: bizId))),
                      _smallBtn('Dismiss', () => _resolve(id, 'dismiss', 'Dismiss report', needNote: false, ok: 'Dismissed.')),
                      if (!missing && type == 'business')
                        _smallBtn('Suspend business', () => _resolve(id, 'suspend_business', 'Suspend business', ok: 'Business suspended.'),
                            color: BizTheme.danger),
                      if (!missing && type == 'business_item')
                        _smallBtn('Hide listing', () => _resolve(id, 'hide_item', 'Hide listing', ok: 'Listing hidden.'),
                            color: BizTheme.danger),
                      if (!missing && type == 'ad') ...[
                        _smallBtn('Pause ad', () => _resolve(id, 'pause_campaign', 'Pause campaign', ok: 'Campaign paused.'),
                            color: BizTheme.warning),
                        _smallBtn('End ad', () => _resolve(id, 'end_campaign', 'End campaign', ok: 'Campaign ended.'),
                            color: BizTheme.danger),
                      ],
                    ]),
                  ]),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

// ───────────────────────── FEATURED ─────────────────────────

class AdminFeaturedScreen extends ConsumerStatefulWidget {
  const AdminFeaturedScreen({super.key});
  @override
  ConsumerState<AdminFeaturedScreen> createState() => _AdminFeaturedScreenState();
}

class _AdminFeaturedScreenState extends ConsumerState<AdminFeaturedScreen> {
  int _v = 0;

  Future<void> _add() async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BizTheme.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => const _EligibleSheet(),
    );
    if (done == true && mounted) setState(() => _v++);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(bizAdminRepoProvider);
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Featured businesses'),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: BizTheme.primary,
        foregroundColor: Colors.white,
        onPressed: _add,
        icon: const Icon(Icons.star_rounded),
        label: const Text('Feature a business'),
      ),
      body: BizAsync<List<Map<String, dynamic>>>(
        skeleton: const BizListSkeleton(card: false),
        key: ValueKey(_v),
        load: repo.featuredList,
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return const BizEmptyState(
              icon: Icons.star_outline_rounded,
              title: 'No featured businesses',
              message: 'Record and confirm a Featured Business payment, then activate it here.',
            );
          }
          return RefreshIndicator(
            color: BizTheme.primary,
            onRefresh: reload,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) {
                final f = list[i];
                final biz = jMap(f['business']);
                final live = jBool(f['live']);
                final status = live ? 'active' : (jStr(f['status']) == 'active' ? 'ended' : jStr(f['status']));
                return BizPanel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(jStr(biz['name']), style: BizTheme.h2)),
                      BizBadge(label: live ? 'Live' : statusLabel(status), color: statusColor(status)),
                    ]),
                    const SizedBox(height: 6),
                    Text('${formatDate(jDate(f['starts_at']))}  to  ${formatDate(jDate(f['ends_at']))}', style: BizTheme.small),
                    if (jStr(f['status']) == 'active') ...[
                      const SizedBox(height: 10),
                      _smallBtn('End now', () async {
                        final note = await bizAskText(context,
                            title: 'End featured period',
                            hint: 'Reason',
                            minLen: 5,
                            confirmLabel: 'End',
                            danger: true);
                        if (note == null || !context.mounted) return;
                        if (await bizRun(context, () => repo.unfeature(jStr(f['id']), note), ok: 'Featured period ended.')) reload();
                      }, color: BizTheme.danger),
                    ],
                  ]),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _EligibleSheet extends ConsumerWidget {
  const _EligibleSheet();

  Future<List<Map<String, dynamic>>> _load(BizAdminRepo repo) async {
    final pays = await repo.payments(status: 'confirmed');
    final feats = await repo.featuredList();
    final used = feats.map((f) => jStr(f['payment_id'])).toSet();
    return pays.where((p) => jStr(p['purpose']) == 'featured' && !used.contains(jStr(p['id']))).toList();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(bizAdminRepoProvider);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: Text('Confirmed payments ready to use', style: BizTheme.h1),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'A business can only be featured with a confirmed Featured Business payment. The period comes from the configured price.',
              style: BizTheme.small,
            ),
          ),
          Expanded(
            child: BizAsync<List<Map<String, dynamic>>>(
              load: () => _load(repo),
              builder: (context, list, _) {
                if (list.isEmpty) {
                  return const BizEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No eligible payments',
                    message: 'Record a Featured Business payment in the ledger and have it confirmed first.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final p = list[i];
                    return BizPanel(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(jStr(p['business_name']), style: BizTheme.h2),
                        _kv('Amount', formatNaira(jNum(p['amount_ngn']) ?? 0)),
                        _kv('Reference', jStr(p['reference'])),
                        _kv('Received', formatDate(jDate(p['date_received']))),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: bizFilled(),
                            onPressed: () async {
                              final ok = await bizConfirm(context,
                                  title: 'Feature "${jStr(p['business_name'])}"?',
                                  message: 'Starts now for the configured duration. It ends automatically.',
                                  confirmLabel: 'Activate');
                              if (!ok || !context.mounted) return;
                              final done = await bizRun(
                                context,
                                () => repo.feature(jStr(p['business_id']), jStr(p['id'])),
                                ok: 'Business is now featured.',
                              );
                              if (done && context.mounted) Navigator.pop(context, true);
                            },
                            child: const Text('Activate featured period'),
                          ),
                        ),
                      ]),
                    );
                  },
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── PAYMENTS LEDGER ─────────────────────────

class AdminPaymentsScreen extends ConsumerStatefulWidget {
  const AdminPaymentsScreen({super.key, required this.isSuper});
  final bool isSuper;
  @override
  ConsumerState<AdminPaymentsScreen> createState() => _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends ConsumerState<AdminPaymentsScreen> {
  String _status = 'recorded';
  int _v = 0;

  Future<void> _record() async {
    final ok = await bizPush<bool>(context, const RecordPaymentScreen());
    if (ok == true && mounted) setState(() => _v++);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(bizAdminRepoProvider);
    final me = repo.myId;
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Payments ledger'),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: BizTheme.primary,
        foregroundColor: Colors.white,
        onPressed: _record,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Record payment'),
      ),
      body: Column(children: [
        _Filters(
          value: _status,
          options: const [
            ['recorded', 'To confirm'],
            ['confirmed', 'Confirmed'],
            ['rejected', 'Rejected'],
            ['voided', 'Voided'],
          ],
          onChanged: (v) => setState(() {
            _status = v;
            _v++;
          }),
        ),
        Expanded(
          child: BizAsync<List<Map<String, dynamic>>>(
            skeleton: const BizListSkeleton(card: false),
            key: ValueKey('$_status-$_v'),
            load: () => repo.payments(status: _status),
            builder: (context, list, reload) {
              if (list.isEmpty) {
                return BizEmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No payments here',
                  message: _status == 'recorded'
                      ? 'Payments waiting for a second admin to confirm appear here.'
                      : 'Nothing with this status yet.',
                );
              }
              return RefreshIndicator(
                color: BizTheme.primary,
                onRefresh: reload,
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final p = list[i];
                    final id = jStr(p['id']);
                    final mine = jStr(p['recorded_by']) == me;
                    final status = jStr(p['status']);
                    Future<void> act(Future<void> Function() f, String ok) async {
                      if (await bizRun(context, f, ok: ok) && mounted) setState(() => _v++);
                    }

                    return BizPanel(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(formatNaira(jNum(p['amount_ngn']) ?? 0), style: BizTheme.h1)),
                          if (jBool(p['self_confirmed'])) ...[
                            const BizBadge(label: 'Waiver', color: BizTheme.warning),
                            const SizedBox(width: 6),
                          ],
                          BizStatusChip(status),
                        ]),
                        const SizedBox(height: 6),
                        _kv('Business', jStr(p['business_name'])),
                        _kv('Purpose', _purposeLabel(jStr(p['purpose']))),
                        _kv('Reference', jStr(p['reference'])),
                        _kv('Received', formatDate(jDate(p['date_received']))),
                        if (jDate(p['confirmed_at']) != null) _kv('Confirmed', formatDate(jDate(p['confirmed_at']))),
                        const SizedBox(height: 12),
                        if (status == 'recorded')
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            if (!mine)
                              _smallBtn('Confirm payment', () async {
                                final ok = await bizConfirm(context,
                                    title: 'Confirm this payment?',
                                    message:
                                        'Only confirm if you have verified the transfer (${formatNaira(jNum(p['amount_ngn']) ?? 0)}, ref ${jStr(p['reference'])}) in the bank account.',
                                    confirmLabel: 'Confirm');
                                if (ok) act(() => repo.confirmPayment(id), 'Payment confirmed.');
                              }, filled: true)
                            else if (widget.isSuper)
                              _smallBtn('Confirm (waiver)', () async {
                                final reason = await bizAskText(context,
                                    title: 'Confirm your own entry',
                                    message: 'Super Admin waiver. The reason is written to the audit log.',
                                    hint: 'Reason (at least 20 characters)',
                                    minLen: 20,
                                    confirmLabel: 'Confirm with waiver');
                                if (reason != null) act(() => repo.waivePayment(id, reason), 'Confirmed with waiver.');
                              }, filled: true)
                            else
                              const BizBadge(label: 'Another admin must confirm', color: BizTheme.muted),
                            _smallBtn('Reject', () async {
                              final reason = await bizAskText(context,
                                  title: 'Reject payment', hint: 'Reason', minLen: 5, confirmLabel: 'Reject', danger: true);
                              if (reason != null) act(() => repo.rejectPayment(id, reason), 'Payment rejected.');
                            }, color: BizTheme.danger),
                          ]),
                        if (status == 'confirmed' && widget.isSuper)
                          _smallBtn('Void payment', () async {
                            final reason = await bizAskText(context,
                                title: 'Void payment',
                                message: 'Ends any featured period or campaign funded by this payment.',
                                hint: 'Reason',
                                minLen: 5,
                                confirmLabel: 'Void',
                                danger: true);
                            if (reason != null) act(() => repo.voidPayment(id, reason), 'Payment voided.');
                          }, color: BizTheme.danger),
                      ]),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class RecordPaymentScreen extends ConsumerStatefulWidget {
  const RecordPaymentScreen({super.key});
  @override
  ConsumerState<RecordPaymentScreen> createState() => _RecordPaymentScreenState();
}

class _RecordPaymentScreenState extends ConsumerState<RecordPaymentScreen> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _ref = TextEditingController();
  Map<String, dynamic>? _biz;
  String _purpose = 'featured';
  String? _campaign;
  DateTime _date = DateTime.now();
  List<Map<String, dynamic>> _campaigns = [];
  bool _loadingCampaigns = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _ref.dispose();
    super.dispose();
  }

  Future<void> _pickBusiness() async {
    final m = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BizTheme.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => const _BusinessPicker(),
    );
    if (m == null || !mounted) return;
    setState(() {
      _biz = m;
      _campaign = null;
      _campaigns = [];
    });
    if (_purpose == 'campaign') _loadCampaigns();
  }

  Future<void> _loadCampaigns() async {
    final b = _biz;
    if (b == null) return;
    setState(() => _loadingCampaigns = true);
    try {
      final all = await ref.read(bizAdminRepoProvider).adsQueue('pending');
      if (mounted) {
        setState(() => _campaigns = all.where((c) => jStr(c['business_id']) == jStr(b['id'])).toList());
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loadingCampaigns = false);
    }
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (_biz == null) {
      setState(() => _error = 'Choose the business.');
      return;
    }
    if (_purpose == 'campaign' && _campaign == null) {
      setState(() => _error = 'Choose the campaign this payment is for.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(bizAdminRepoProvider).recordPayment(
            businessId: jStr(_biz!['id']),
            campaignId: _purpose == 'campaign' ? _campaign : null,
            purpose: _purpose,
            amount: num.parse(_amount.text.trim()),
            reference: _ref.text.trim(),
            date: _date,
          );
      if (!mounted) return;
      bizSnack(context, 'Recorded. Another admin must now confirm it.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Record payment'),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          const BizNotice(
            message:
                'Record a bank transfer that has already arrived. Recording does not confirm it: a different admin (or a Super Admin waiver) confirms it later.',
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: _busy ? null : _pickBusiness,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: BizTheme.line),
              ),
              child: Row(children: [
                const Icon(Icons.storefront_outlined, color: BizTheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _biz == null ? 'Choose business' : jStr(_biz!['name']),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: _biz == null ? BizTheme.muted : BizTheme.ink),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: BizTheme.muted),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            value: _purpose,
            decoration: BizTheme.input('Purpose', icon: Icons.label_outline_rounded),
            items: const [
              DropdownMenuItem(value: 'featured', child: Text('Featured Business')),
              DropdownMenuItem(value: 'campaign', child: Text('Advertising campaign')),
              DropdownMenuItem(value: 'verification', child: Text('Business verification fee')),
            ],
            onChanged: (v) {
              setState(() {
                _purpose = v ?? 'featured';
                _campaign = null;
              });
              if (_purpose == 'campaign') _loadCampaigns();
            },
          ),
          if (_purpose == 'campaign') ...[
            const SizedBox(height: 14),
            if (_biz == null)
              const BizNotice(message: 'Choose the business first to see its pending campaigns.')
            else if (_loadingCampaigns)
              const Padding(padding: EdgeInsets.all(12), child: BizLoading())
            else if (_campaigns.isEmpty)
              const BizNotice(
                icon: Icons.info_outline_rounded,
                color: BizTheme.warning,
                message: 'This business has no pending campaigns. The owner must submit one first.',
              )
            else
              DropdownButtonFormField<String>(
                value: _campaign,
                isExpanded: true,
                decoration: BizTheme.input('Campaign', icon: Icons.campaign_outlined),
                items: [
                  for (final c in _campaigns)
                    DropdownMenuItem(value: jStr(c['id']), child: Text(jStr(c['title']), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _campaign = v),
              ),
          ],
          const SizedBox(height: 14),
          TextFormField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            decoration: BizTheme.input('Amount (NGN)', icon: Icons.payments_outlined),
            validator: (v) {
              final n = num.tryParse((v ?? '').trim());
              return (n == null || n <= 0) ? 'Enter the amount received' : null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _ref,
            textCapitalization: TextCapitalization.characters,
            decoration: BizTheme.input('Payment reference', icon: Icons.tag_rounded, helper: 'Bank transfer reference. Must be unique.'),
            validator: (v) => (v ?? '').trim().length < 4 ? 'Enter the bank reference (at least 4 characters)' : null,
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: _busy
                ? null
                : () async {
                    final now = DateTime.now();
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: now.subtract(const Duration(days: 365)),
                      lastDate: now,
                    );
                    if (d != null && mounted) setState(() => _date = d);
                  },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: BizTheme.line),
              ),
              child: Row(children: [
                const Icon(Icons.event_rounded, color: BizTheme.primary),
                const SizedBox(width: 12),
                Text('Received on ${formatDate(_date)}', style: BizTheme.label),
              ]),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: BizTheme.danger, fontSize: 13.5)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            style: bizFilled(),
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                  )
                : const Text('Record payment'),
          ),
        ]),
      ),
    );
  }
}

class _BusinessPicker extends ConsumerStatefulWidget {
  const _BusinessPicker();
  @override
  ConsumerState<_BusinessPicker> createState() => _BusinessPickerState();
}

class _BusinessPickerState extends ConsumerState<_BusinessPicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final repo = ref.read(bizAdminRepoProvider);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Align(alignment: Alignment.centerLeft, child: Text('Choose business', style: BizTheme.h1)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                decoration: BizTheme.input('Search approved businesses', icon: Icons.search_rounded),
                onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: BizAsync<List<Map<String, dynamic>>>(
                load: () => repo.businesses('approved'),
                builder: (context, list, _) {
                  final f = list.where((m) => _q.isEmpty || jStr(m['name']).toLowerCase().contains(_q)).toList();
                  if (f.isEmpty) {
                    return const BizEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No approved business found',
                      message: 'Only approved businesses can have payments recorded.',
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
                    itemCount: f.length,
                    itemBuilder: (_, i) => ListTile(
                      leading: SizedBox(
                        width: 44,
                        height: 44,
                        child: BizImage(path: f[i]['cover']?.toString(), cacheWidth: 120, borderRadius: BorderRadius.circular(10)),
                      ),
                      title: Text(jStr(f[i]['name']), style: BizTheme.label),
                      subtitle: Text('${jStr(f[i]['owner_name'])} · ${jStr(f[i]['category'])}', style: BizTheme.small),
                      onTap: () => Navigator.pop(context, f[i]),
                    ),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── AD CAMPAIGNS ─────────────────────────

class AdminCampaignsScreen extends ConsumerStatefulWidget {
  const AdminCampaignsScreen({super.key, required this.isSuper});
  final bool isSuper;
  @override
  ConsumerState<AdminCampaignsScreen> createState() => _AdminCampaignsScreenState();
}

class _AdminCampaignsScreenState extends ConsumerState<AdminCampaignsScreen> {
  String _status = 'pending';
  int _v = 0;

  Future<void> _act(Future<void> Function() f, String ok) async {
    if (await bizRun(context, f, ok: ok) && mounted) setState(() => _v++);
  }

  Future<void> _approve(Map<String, dynamic> c) async {
    final repo = ref.read(bizAdminRepoProvider);
    final id = jStr(c['id']);
    final pays = jList(c['payments']).map((e) => jMap(e)).toList();
    final fee = jNum(c['fee_required_ngn']);

    if (pays.isNotEmpty) {
      String selected = jStr(pays.first['id']);
      final noteCtrl = TextEditingController();
      final go = await showDialog<bool>(
        context: context,
        builder: (dc) => StatefulBuilder(
          builder: (dc, setS) => AlertDialog(
            title: const Text('Approve campaign'),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Funded by this confirmed payment:', style: BizTheme.small),
                for (final p in pays)
                  RadioListTile<String>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    activeColor: BizTheme.primary,
                    value: jStr(p['id']),
                    groupValue: selected,
                    onChanged: (v) => setS(() => selected = v ?? selected),
                    title: Text('${formatNaira(jNum(p['amount_ngn']) ?? 0)}  ·  ${jStr(p['reference'])}', style: BizTheme.body),
                  ),
                const SizedBox(height: 8),
                TextField(controller: noteCtrl, decoration: BizTheme.input('Note (optional)')),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('Cancel')),
              FilledButton(style: bizFilled(), onPressed: () => Navigator.pop(dc, true), child: const Text('Approve')),
            ],
          ),
        ),
      );
      if (go == true && mounted) {
        final note = noteCtrl.text.trim();
        _act(() => repo.decideAd(id, true, payment: selected, note: note.isEmpty ? null : note), 'Campaign approved.');
      }
      return;
    }

    if (fee == null) {
      final ok = await bizConfirm(context,
          title: 'Approve campaign?',
          message: 'No campaign price is configured, so no payment is required.',
          confirmLabel: 'Approve');
      if (ok) _act(() => repo.decideAd(id, true), 'Campaign approved.');
      return;
    }

    if (!widget.isSuper) {
      if (mounted) {
        bizSnack(context, 'A confirmed campaign payment is required. Record and confirm the payment first.', error: true);
      }
      return;
    }
    final reason = await bizAskText(context,
        title: 'Approve without payment',
        message: 'Super Admin waiver. The reason is written to the audit log.',
        hint: 'Reason (at least 20 characters)',
        minLen: 20,
        maxLen: 300,
        confirmLabel: 'Approve with waiver');
    if (reason != null) _act(() => repo.decideAd(id, true, note: reason, waive: true), 'Approved with waiver.');
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(bizAdminRepoProvider);
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Ad campaigns'),
      body: Column(children: [
        _Filters(
          value: _status,
          options: const [
            ['pending', 'Pending'],
            ['approved', 'Running'],
            ['paused', 'Paused'],
            ['ended', 'Ended'],
            ['rejected', 'Rejected'],
          ],
          onChanged: (v) => setState(() {
            _status = v;
            _v++;
          }),
        ),
        Expanded(
          child: BizAsync<List<Map<String, dynamic>>>(
            skeleton: const BizListSkeleton(card: false),
            key: ValueKey('$_status-$_v'),
            load: () => repo.adsQueue(_status),
            builder: (context, list, reload) {
              if (list.isEmpty) {
                return const BizEmptyState(
                  icon: Icons.campaign_outlined,
                  title: 'No campaigns here',
                  message: 'Nothing with this status right now.',
                );
              }
              return RefreshIndicator(
                color: BizTheme.primary,
                onRefresh: reload,
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final c = list[i];
                    final id = jStr(c['id']);
                    final img = c['image_path']?.toString();
                    return BizPanel(
                      padding: EdgeInsets.zero,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (img != null && img.isNotEmpty)
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(BizTheme.radius)),
                            child: AspectRatio(aspectRatio: 16 / 7, child: BizImage(path: img, icon: Icons.campaign_outlined)),
                          ),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text(jStr(c['title']), style: BizTheme.h2)),
                              BizStatusChip(jStr(c['status'])),
                            ]),
                            const SizedBox(height: 2),
                            Text(jStr(c['business_name']), style: BizTheme.small),
                            if (jStr(c['body']).isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(jStr(c['body']), style: BizTheme.body),
                            ],
                            const SizedBox(height: 8),
                            _kv('Button', '${jStr(c['cta_label'])}  →  ${jStr(c['cta_link'])}'),
                            _kv('Placement', jStr(c['placement']) == 'launch' ? 'Launch screen' : 'Home screen'),
                            _kv('Dates', '${formatDate(jDate(c['starts_at']))} to ${formatDate(jDate(c['ends_at']))}'),
                            _kv('Limits',
                                '${formatCount(jInt(c['total_impression_limit']))} total · ${jInt(c['per_student_daily_limit'])}/day · ${jInt(c['per_student_lifetime_limit'])} per student'),
                            _kv('Delivered', '${formatCount(jInt(c['impressions']))} views · ${formatCount(jInt(c['clicks']))} clicks'),
                            if (_status == 'pending')
                              _kv(
                                'Payment',
                                jList(c['payments']).isNotEmpty
                                    ? 'Confirmed payment available'
                                    : (jNum(c['fee_required_ngn']) == null
                                        ? 'No campaign price configured'
                                        : 'Required: ${formatNaira(jNum(c['fee_required_ngn'])!)}. None confirmed yet'),
                              ),
                            const SizedBox(height: 12),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              _smallBtn('Open link', () async {
                                final ok = await bizOpenUrl(jStr(c['cta_link']));
                                if (!ok && context.mounted) bizSnack(context, "Couldn't open the link", error: true);
                              }),
                              if (_status == 'pending') ...[
                                _smallBtn('Approve', () => _approve(c), filled: true),
                                _smallBtn('Reject', () async {
                                  final note = await bizAskText(context,
                                      title: 'Reject campaign',
                                      message: 'The owner will see this reason.',
                                      hint: 'Reason',
                                      minLen: 3,
                                      confirmLabel: 'Reject',
                                      danger: true);
                                  if (note != null) _act(() => repo.decideAd(id, false, note: note), 'Rejected.');
                                }, color: BizTheme.danger),
                              ],
                              if (_status == 'approved') ...[
                                _smallBtn('Pause', () async {
                                  final note = await bizAskText(context,
                                      title: 'Pause campaign', hint: 'Reason', minLen: 3, confirmLabel: 'Pause');
                                  if (note != null) _act(() => repo.setAdStatus(id, 'pause', note), 'Paused.');
                                }, color: BizTheme.warning),
                                _smallBtn('End', () async {
                                  final note = await bizAskText(context,
                                      title: 'End campaign',
                                      message: 'This cannot be undone.',
                                      hint: 'Reason',
                                      minLen: 3,
                                      confirmLabel: 'End',
                                      danger: true);
                                  if (note != null) _act(() => repo.setAdStatus(id, 'end', note), 'Ended.');
                                }, color: BizTheme.danger),
                              ],
                              if (_status == 'paused') ...[
                                _smallBtn('Resume', () => _act(() => repo.setAdStatus(id, 'resume', ''), 'Resumed.'), filled: true),
                                _smallBtn('End', () async {
                                  final note = await bizAskText(context,
                                      title: 'End campaign',
                                      message: 'This cannot be undone.',
                                      hint: 'Reason',
                                      minLen: 3,
                                      confirmLabel: 'End',
                                      danger: true);
                                  if (note != null) _act(() => repo.setAdStatus(id, 'end', note), 'Ended.');
                                }, color: BizTheme.danger),
                              ],
                            ]),
                          ]),
                        ),
                      ]),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── ANALYTICS ─────────────────────────

class AdminAnalyticsScreen extends ConsumerStatefulWidget {
  const AdminAnalyticsScreen({super.key});
  @override
  ConsumerState<AdminAnalyticsScreen> createState() => _AdminAnalyticsScreenState();
}

class _AdminAnalyticsScreenState extends ConsumerState<AdminAnalyticsScreen> {
  String _days = '30';

  Widget _stat(String label, String value, IconData icon) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: BizTheme.surface, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: BizTheme.primary),
            const SizedBox(height: 8),
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: BizTheme.ink)),
            Text(label, style: BizTheme.small),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(bizAdminRepoProvider);
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Ad analytics'),
      body: Column(children: [
        _Filters(
          value: _days,
          options: const [
            ['7', '7 days'],
            ['30', '30 days'],
            ['90', '90 days'],
          ],
          onChanged: (v) => setState(() => _days = v),
        ),
        Expanded(
          child: BizAsync<Map<String, dynamic>>(
            key: ValueKey(_days),
            load: () => repo.analytics(int.parse(_days)),
            builder: (context, a, reload) {
              final imps = jInt(a['impressions']);
              final clicks = jInt(a['clicks']);
              final camps = jList(a['campaigns']).map((e) => jMap(e)).toList();
              final ctr = imps == 0 ? 0.0 : clicks * 100 / imps;
              return RefreshIndicator(
                color: BizTheme.primary,
                onRefresh: reload,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    Row(children: [
                      _stat('Impressions', formatCount(imps), Icons.visibility_outlined),
                      const SizedBox(width: 10),
                      _stat('Clicks', formatCount(clicks), Icons.ads_click_rounded),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      _stat('Click rate', '${ctr.toStringAsFixed(2)}%', Icons.percent_rounded),
                      const SizedBox(width: 10),
                      _stat('Running now', '${jInt(a['active_campaigns'])}', Icons.play_circle_outline_rounded),
                    ]),
                    const BizSectionTitle('Campaigns'),
                    if (camps.isEmpty)
                      const BizPanel(child: Text('No campaigns have run yet.', style: BizTheme.small))
                    else
                      for (final c in camps)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: BizPanel(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(child: Text(jStr(c['title']), style: BizTheme.h2, maxLines: 1, overflow: TextOverflow.ellipsis)),
                                BizStatusChip(jStr(c['status'])),
                              ]),
                              Text(jStr(c['business_name']), style: BizTheme.small),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: jInt(c['total_impression_limit']) == 0
                                      ? 0.0
                                      : (jInt(c['impressions_total']) / jInt(c['total_impression_limit'])).clamp(0.0, 1.0).toDouble(),
                                  minHeight: 7,
                                  backgroundColor: BizTheme.surface,
                                  color: BizTheme.primary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${formatCount(jInt(c['impressions_total']))} / ${formatCount(jInt(c['total_impression_limit']))} impressions · ${formatCount(jInt(c['clicks_total']))} clicks',
                                style: BizTheme.small,
                              ),
                              Text(
                                'Last $_days days: ${formatCount(jInt(c['period_impressions']))} views · ${formatCount(jInt(c['period_clicks']))} clicks',
                                style: BizTheme.small,
                              ),
                            ]),
                          ),
                        ),
                    const SizedBox(height: 8),
                    const Text('Days follow the Africa/Lagos calendar. Only aggregate numbers are stored for reporting.', style: BizTheme.small),
                  ],
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── PRICES ─────────────────────────

class AdminPricesScreen extends ConsumerStatefulWidget {
  const AdminPricesScreen({super.key, required this.isSuper});
  final bool isSuper;
  @override
  ConsumerState<AdminPricesScreen> createState() => _AdminPricesScreenState();
}

class _AdminPricesScreenState extends ConsumerState<AdminPricesScreen> {
  int _v = 0;

  Future<void> _edit(BizPrice p) async {
    final amount = TextEditingController(text: p.amount == null ? '' : p.amount.toString());
    final days = TextEditingController(text: p.durationDays?.toString() ?? '');
    bool active = p.isActive;
    String? err;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dc) => StatefulBuilder(
        builder: (dc, setS) => AlertDialog(
          title: Text(p.label),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: BizTheme.input('Amount (NGN)', helper: 'Leave empty to unset'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: days,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: BizTheme.input('Duration (days)', helper: p.key == 'featured_period' ? 'Required for featured' : 'Optional'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: BizTheme.primary,
                title: const Text('Active'),
                value: active,
                onChanged: (v) => setS(() => active = v),
              ),
              if (err != null) Text(err!, style: const TextStyle(color: BizTheme.danger, fontSize: 13)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dc, false), child: const Text('Cancel')),
            FilledButton(
              style: bizFilled(),
              onPressed: () {
                final a = amount.text.trim();
                if (a.isNotEmpty && num.tryParse(a) == null) {
                  setS(() => err = 'Enter a valid amount');
                  return;
                }
                Navigator.pop(dc, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final a = amount.text.trim();
    final d = days.text.trim();
    final ok = await bizRun(
      context,
      () => ref.read(bizAdminRepoProvider).setPrice(p.key, a.isEmpty ? null : num.parse(a), d.isEmpty ? null : int.parse(d), active),
      ok: 'Price saved.',
    );
    if (ok && mounted) setState(() => _v++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Commercial prices'),
      body: BizAsync<List<BizPrice>>(
        key: ValueKey(_v),
        load: () => ref.read(bizRepoProvider).prices(),
        builder: (context, list, reload) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          BizNotice(
            message: widget.isSuper
                ? 'No prices are hard-coded. Nothing paid can be activated until you set and activate a price.'
                : 'Only a Super Admin can change prices.',
          ),
          const SizedBox(height: 14),
          for (final p in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: BizPanel(
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.label, style: BizTheme.h2),
                      const SizedBox(height: 4),
                      Text(
                        p.amount == null ? 'Not set' : '${formatNaira(p.amount!)}${p.durationDays == null ? '' : ' · ${p.durationDays} days'}',
                        style: BizTheme.body,
                      ),
                      const SizedBox(height: 6),
                      BizBadge(label: p.isActive ? 'Active' : 'Inactive', color: p.isActive ? BizTheme.primary : BizTheme.muted),
                    ]),
                  ),
                  if (widget.isSuper)
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined, color: BizTheme.primaryDark),
                      onPressed: () => _edit(p),
                    ),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}
