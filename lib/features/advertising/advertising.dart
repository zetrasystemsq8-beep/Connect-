// lib/features/advertising/advertising.dart
// CONNECT Batch 8: advertising models, repository, Home banner, launch ad view, campaign analytics widget.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../businesses/businesses_core.dart';

// ───────────────────────── MODELS ─────────────────────────

class AdPick {
  const AdPick({
    required this.campaignId,
    required this.title,
    required this.body,
    required this.ctaLabel,
    required this.ctaLink,
    this.viewId,
    this.imagePath,
  });
  final String campaignId, title, body, ctaLabel, ctaLink;
  final String? viewId, imagePath;

  /// Token-path row (connect_ads_pick_*_v2) or contract row (connect_ads_pick_launch; no view_id).
  factory AdPick.fromRow(Map<String, dynamic> j) => AdPick(
        campaignId: jStr(j['item_id']),
        viewId: j['view_id']?.toString(),
        title: jStr(j['title']),
        body: jStr(j['body']),
        imagePath: j['image_path']?.toString(),
        ctaLabel: jStr(j['cta_label'], 'Learn more'),
        ctaLink: jStr(j['cta_link']),
      );
}

class AdDaily {
  const AdDaily({required this.day, required this.impressions, required this.clicks});
  final String day;
  final int impressions, clicks;
  factory AdDaily.fromJson(Map<String, dynamic> j) =>
      AdDaily(day: jStr(j['day']), impressions: jInt(j['impressions']), clicks: jInt(j['clicks']));
}

class AdCampaign {
  const AdCampaign({
    required this.id,
    required this.businessId,
    required this.businessName,
    required this.title,
    required this.body,
    required this.ctaLabel,
    required this.ctaLink,
    required this.placement,
    required this.status,
    required this.totalLimit,
    required this.dailyLimit,
    required this.lifetimeLimit,
    required this.impressions,
    required this.clicks,
    required this.remaining,
    required this.daysLeft,
    required this.ctr,
    required this.funded,
    required this.daily,
    this.imagePath,
    this.reviewNote,
    this.startsAt,
    this.endsAt,
  });
  final String id, businessId, businessName, title, body, ctaLabel, ctaLink, placement, status;
  final String? imagePath, reviewNote;
  final DateTime? startsAt, endsAt;
  final int totalLimit, dailyLimit, lifetimeLimit, impressions, clicks, remaining, daysLeft;
  final num ctr;
  final bool funded;
  final List<AdDaily> daily;

  String get placementLabel => placement == 'launch' ? 'Launch screen' : 'Home screen';
  bool get editable => status == 'draft' || status == 'rejected';

  factory AdCampaign.fromJson(Map<String, dynamic> j) => AdCampaign(
        id: jStr(j['id']),
        businessId: jStr(j['business_id']),
        businessName: jStr(j['business_name']),
        title: jStr(j['title']),
        body: jStr(j['body']),
        imagePath: j['image_path']?.toString(),
        ctaLabel: jStr(j['cta_label']),
        ctaLink: jStr(j['cta_link']),
        placement: jStr(j['placement'], 'home'),
        status: jStr(j['status'], 'draft'),
        reviewNote: j['review_note']?.toString(),
        startsAt: jDate(j['starts_at']),
        endsAt: jDate(j['ends_at']),
        totalLimit: jInt(j['total_impression_limit']),
        dailyLimit: jInt(j['per_student_daily_limit']),
        lifetimeLimit: jInt(j['per_student_lifetime_limit']),
        impressions: jInt(j['impressions']),
        clicks: jInt(j['clicks']),
        remaining: jInt(j['remaining_impressions']),
        daysLeft: jInt(j['days_left']),
        ctr: jNum(j['ctr']) ?? 0,
        funded: jBool(j['funded']),
        daily: jList(j['daily']).map((e) => AdDaily.fromJson(jMap(e))).toList(),
      );
}

// ───────────────────────── REPOSITORY ─────────────────────────

class AdsRepo {
  AdsRepo(this.db);
  final SupabaseClient db;

  List<AdPick> _rows(dynamic r) => jList(r).map((e) => AdPick.fromRow(jMap(e))).toList();

  /// Home banner (token path: exact attribution).
  Future<AdPick?> pickHome() async {
    final rows = _rows(await db.rpc('connect_ads_pick_home_v2'));
    return rows.isEmpty ? null : rows.first;
  }

  /// Launch screen (token path). Batch 7 may use this or the contract function connect_ads_pick_launch().
  Future<AdPick?> pickLaunch() async {
    final rows = _rows(await db.rpc('connect_ads_pick_launch_v2'));
    return rows.isEmpty ? null : rows.first;
  }

  Future<bool> recordView(String viewId, String event) async {
    final r = await db.rpc('connect_ads_record_view', params: {'p_view': viewId, 'p_event': event});
    return r == true;
  }

  /// Contract path: connect_ads_record(p_campaign, p_event).
  Future<bool> recordCampaign(String campaignId, String event) async {
    final r = await db.rpc('connect_ads_record', params: {'p_campaign': campaignId, 'p_event': event});
    return r == true;
  }

  Future<bool> record(AdPick ad, String event) =>
      ad.viewId != null ? recordView(ad.viewId!, event) : recordCampaign(ad.campaignId, event);

  Future<List<AdCampaign>> myCampaigns({String? businessId}) async {
    final r = await db.rpc('connect_ads_my_campaigns', params: {'p_business': businessId});
    return jList(r).map((e) => AdCampaign.fromJson(jMap(e))).toList();
  }

  Future<String> request({
    String? id,
    required String businessId,
    required String title,
    required String body,
    String? imagePath,
    required String ctaLabel,
    required String ctaLink,
    required String placement,
    required DateTime starts,
    required DateTime ends,
    required int total,
    required int daily,
    required int lifetime,
    required bool submit,
  }) async {
    final r = await db.rpc('connect_ads_request', params: {
      'p_id': id,
      'p_business': businessId,
      'p_title': title,
      'p_body': body,
      'p_image': imagePath,
      'p_cta_label': ctaLabel,
      'p_cta_link': ctaLink,
      'p_placement': placement,
      'p_starts': starts.toUtc().toIso8601String(),
      'p_ends': ends.toUtc().toIso8601String(),
      'p_total': total,
      'p_daily': daily,
      'p_lifetime': lifetime,
      'p_submit': submit,
    });
    return r.toString();
  }

  Future<void> ownerAction(String campaignId, String action) async {
    await db.rpc('connect_ads_owner_action', params: {'p_campaign': campaignId, 'p_action': action});
  }
}

final adsRepoProvider = Provider<AdsRepo>((ref) => AdsRepo(Supabase.instance.client));

// ───────────────────────── HOME BANNER ─────────────────────────

/// Drop into the Home screen (see INTEGRATION_BATCH8.md). Shows nothing when there is no eligible ad.
/// Impression is recorded after the banner has been on screen for ~1.2 s; click is recorded on tap.
class HomeAdBanner extends ConsumerStatefulWidget {
  const HomeAdBanner({super.key, this.margin = const EdgeInsets.fromLTRB(16, 8, 16, 8)});
  final EdgeInsets margin;
  @override
  ConsumerState<HomeAdBanner> createState() => _HomeAdBannerState();
}

class _HomeAdBannerState extends ConsumerState<HomeAdBanner> {
  AdPick? _ad;
  bool _hidden = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ad = await ref.read(adsRepoProvider).pickHome();
      if (!mounted || ad == null) return;
      setState(() => _ad = ad);
      _timer = Timer(const Duration(milliseconds: 1200), () async {
        if (!mounted || _hidden) return;
        try {
          await ref.read(adsRepoProvider).record(ad, 'impression');
        } catch (_) {}
      });
    } catch (_) {
      // Ads never block the Home screen.
    }
  }

  Future<void> _tap(AdPick ad) async {
    try {
      await ref.read(adsRepoProvider).record(ad, 'click');
    } catch (_) {}
    final ok = await bizOpenUrl(ad.ctaLink);
    if (!ok && mounted) bizSnack(context, "Couldn't open the link", error: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null || _hidden) return const SizedBox.shrink();
    return Padding(
      padding: widget.margin,
      child: AdBannerCard(
        title: ad.title,
        body: ad.body,
        ctaLabel: ad.ctaLabel,
        imagePath: ad.imagePath,
        onTap: () => _tap(ad),
        onClose: () => setState(() => _hidden = true),
      ),
    );
  }
}

/// The single visual used for every sponsored placement (Home banner, launch card, owner preview).
class AdBannerCard extends StatelessWidget {
  const AdBannerCard({
    super.key,
    required this.title,
    required this.body,
    required this.ctaLabel,
    this.imagePath,
    this.onTap,
    this.onClose,
  });
  final String title, body, ctaLabel;
  final String? imagePath;
  final VoidCallback? onTap, onClose;

  @override
  Widget build(BuildContext context) {
    final hasImage = imagePath != null && imagePath!.isNotEmpty;
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: BizTheme.shadow),
      child: Material(
        color: BizTheme.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: BizTheme.line),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Stack(children: [
              AspectRatio(
                aspectRatio: 16 / 8,
                child: hasImage
                    ? BizImage(path: imagePath, icon: Icons.campaign_outlined)
                    : Container(
                        decoration: const BoxDecoration(gradient: BizTheme.hero),
                        alignment: Alignment.center,
                        child: const Icon(Icons.campaign_rounded, size: 56, color: Colors.white54),
                      ),
              ),
              if (hasImage)
                const Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x59000000), Colors.transparent],
                          stops: [0.0, 0.4],
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 10,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(color: Colors.black.withOpacity(0.4), borderRadius: BorderRadius.circular(20)),
                  child: const Text(
                    'Sponsored',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: 0.4),
                  ),
                ),
              ),
              if (onClose != null)
                Positioned(
                  right: 8,
                  top: 8,
                  child: GestureDetector(
                    onTap: onClose,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(color: Colors.black.withOpacity(0.4), shape: BoxShape.circle),
                      child: const Icon(Icons.close_rounded, size: 17, color: Colors.white),
                    ),
                  ),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: BizTheme.ink, height: 1.2),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (body.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(body, style: BizTheme.small, maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: bizFilled(),
                    onPressed: onTap,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(child: Text(ctaLabel, overflow: TextOverflow.ellipsis)),
                      const SizedBox(width: 6),
                      const Icon(Icons.arrow_forward_rounded, size: 18),
                    ]),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── LAUNCH AD ─────────────────────────

/// Full-screen sponsored card for the launch flow. Batch 7 owns WHEN to show it; this only renders it.
/// Build the pick from Batch 7's contract row with AdPick.fromRow(row) (row = connect_ads_pick_launch()).
/// Never show more than one launch item per app opening; Batch 7 enforces that.
class LaunchAdView extends ConsumerStatefulWidget {
  const LaunchAdView({super.key, required this.ad, required this.onDone});
  final AdPick ad;
  final VoidCallback onDone;
  @override
  ConsumerState<LaunchAdView> createState() => _LaunchAdViewState();
}

class _LaunchAdViewState extends ConsumerState<LaunchAdView> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 800), () async {
      if (!mounted) return;
      try {
        await ref.read(adsRepoProvider).record(widget.ad, 'impression');
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _cta() async {
    try {
      await ref.read(adsRepoProvider).record(widget.ad, 'click');
    } catch (_) {}
    final ok = await bizOpenUrl(widget.ad.ctaLink);
    if (!ok && mounted) bizSnack(context, "Couldn't open the link", error: true);
    if (ok) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    return Scaffold(
      backgroundColor: BizTheme.primaryDark,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            Row(children: [
              const Spacer(),
              TextButton(
                onPressed: widget.onDone,
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: const Text('Skip', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ]),
            const Spacer(),
            AdBannerCard(
              title: ad.title,
              body: ad.body,
              ctaLabel: ad.ctaLabel,
              imagePath: ad.imagePath,
              onTap: _cta,
            ),
            const Spacer(),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── CAMPAIGN ANALYTICS (owner-private) ─────────────────────────

class CampaignStats extends StatelessWidget {
  const CampaignStats({super.key, required this.c});
  final AdCampaign c;

  Widget _tile(String label, String value, IconData icon) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
          decoration: BoxDecoration(color: BizTheme.surface, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 16, color: BizTheme.primary),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BizTheme.ink)),
            Text(label, style: const TextStyle(fontSize: 11.5, color: BizTheme.muted)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final double used = c.totalLimit == 0 ? 0.0 : (c.impressions / c.totalLimit).clamp(0.0, 1.0).toDouble();
    final maxDay = c.daily.fold<int>(0, (m, d) => d.impressions > m ? d.impressions : m);
    final recent = c.daily.length > 14 ? c.daily.sublist(c.daily.length - 14) : c.daily;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        _tile('Impressions', formatCount(c.impressions), Icons.visibility_outlined),
        const SizedBox(width: 8),
        _tile('Clicks', formatCount(c.clicks), Icons.ads_click_rounded),
        const SizedBox(width: 8),
        _tile('Click rate', '${c.ctr}%', Icons.percent_rounded),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Text('${formatCount(c.remaining)} impressions left', style: BizTheme.small),
        const Spacer(),
        Text(c.status == 'ended' ? 'Ended' : '${c.daysLeft} day${c.daysLeft == 1 ? '' : 's'} left', style: BizTheme.small),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          value: used,
          minHeight: 8,
          backgroundColor: BizTheme.surface,
          color: BizTheme.primary,
        ),
      ),
      if (recent.isNotEmpty && maxDay > 0) ...[
        const SizedBox(height: 14),
        const Text('Daily impressions (last 14 days)', style: BizTheme.small),
        const SizedBox(height: 8),
        SizedBox(
          height: 56,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final d in recent)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.5),
                    child: Tooltip(
                      message: '${d.day}: ${d.impressions} views, ${d.clicks} clicks',
                      child: Container(
                        height: 4 + 52 * (d.impressions / maxDay),
                        decoration: BoxDecoration(
                          color: BizTheme.primary.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 8),
      const Text('Aggregate numbers only. Student activity is never shown to advertisers.', style: BizTheme.small),
    ]);
  }
}
