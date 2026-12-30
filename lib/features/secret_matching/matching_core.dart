// lib/features/secret_matching/matching_core.dart
// CONNECT Secret Matching: models, repository (RPC wrappers) and shared widgets.
// Built only from the CONNECT design kit (AppColors, AppRadius, AppShadows, Accent and kit widgets).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/design_kit.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/skeleton.dart';

/// Secret Matching's colour family (Events = pink, Businesses = amber, Campus Star = indigo are taken).
const Accent kSmAccent = Accent.orange;

// ───────────────────────── HELPERS ─────────────────────────

String smStr(dynamic v, [String d = '']) => v == null ? d : v.toString();
bool smBool(dynamic v) => v == true;
int smInt(dynamic v, [int d = 0]) => v is num ? v.toInt() : (int.tryParse('$v') ?? d);
DateTime? smDate(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
List<dynamic> smList(dynamic v) => v is List ? v : const [];
Map<String, dynamic> smMap(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

String smError(Object e) {
  if (e is PostgrestException) {
    final m = e.message.trim();
    if (m.isNotEmpty) return m;
  }
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) {
    return 'No internet connection. Check your network and try again.';
  }
  return 'Something went wrong. Please try again.';
}

void smSnack(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? AppColors.error : AppColors.primaryDark,
    behavior: SnackBarBehavior.floating,
    duration: Duration(seconds: error ? 4 : 2),
  ));
}

Future<T?> smPush<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

Future<bool> smConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool danger = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
      title: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
      content: Text(message, style: const TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirmLabel,
              style: TextStyle(fontWeight: FontWeight.w800, color: danger ? AppColors.error : AppColors.primary)),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<void> smInfo(BuildContext context, String title, String message) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
        title: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
        content: Text(message, style: const TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('OK', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
          ),
        ],
      ),
    );

// Interest tag labels (slug -> label), filled once when tags are loaded.
final Map<String, String> _tagLabels = {};
String smTagLabel(String slug) {
  final l = _tagLabels[slug];
  if (l != null) return l;
  if (slug.isEmpty) return slug;
  return slug[0].toUpperCase() + slug.substring(1);
}

// ───────────────────────── MODELS ─────────────────────────

class SmTag {
  const SmTag(this.slug, this.label);
  final String slug, label;
}

class SmCard {
  const SmCard({
    required this.userId,
    required this.name,
    this.avatar,
    this.faculty,
    this.department,
    this.level,
    this.headline,
    this.interests = const [],
    this.shared = 0,
    this.sparked = false,
    this.pairId,
    this.pairState,
    this.sentOn,
    this.expiresOn,
  });
  final String userId, name;
  final String? avatar, faculty, department, headline, pairId, pairState;
  final int? level;
  final List<String> interests;
  final int shared;
  final bool sparked;
  final DateTime? sentOn, expiresOn;

  String get subtitle {
    final parts = <String>[
      if ((faculty ?? '').trim().isNotEmpty) faculty!.trim(),
      if ((department ?? '').trim().isNotEmpty) department!.trim(),
      if (level != null) '$level level',
    ];
    return parts.join(' · ');
  }

  factory SmCard.fromJson(Map<String, dynamic> j) => SmCard(
        userId: smStr(j['user_id']),
        name: smStr(j['display_name'], 'Student'),
        avatar: j['avatar_url']?.toString(),
        faculty: j['faculty']?.toString(),
        department: j['department']?.toString(),
        level: j['level'] == null ? null : smInt(j['level']),
        headline: j['headline']?.toString(),
        interests: smList(j['interests']).map((e) => e.toString()).toList(),
        shared: smInt(j['shared_interests']),
        sparked: smBool(j['sparked']),
        pairId: j['pair_id']?.toString(),
        pairState: j['pair_state']?.toString(),
        sentOn: smDate(j['sent_on']),
        expiresOn: smDate(j['expires_on']),
      );
}

class SmSettings {
  const SmSettings({
    this.displayName,
    this.headline,
    this.interests = const [],
    this.sameFaculty = false,
    this.levelMin,
    this.levelMax,
    this.sharedInterests = false,
  });
  final String? displayName, headline;
  final List<String> interests;
  final bool sameFaculty, sharedInterests;
  final int? levelMin, levelMax;

  factory SmSettings.fromJson(Map<String, dynamic> j) => SmSettings(
        displayName: j['display_name']?.toString(),
        headline: j['headline']?.toString(),
        interests: smList(j['interests']).map((e) => e.toString()).toList(),
        sameFaculty: smBool(j['pref_same_faculty']),
        levelMin: j['pref_level_min'] == null ? null : smInt(j['pref_level_min']),
        levelMax: j['pref_level_max'] == null ? null : smInt(j['pref_level_max']),
        sharedInterests: smBool(j['pref_shared_interests']),
      );
}

class SmState {
  const SmState({
    required this.eligible,
    required this.optedIn,
    required this.paused,
    required this.restricted,
    required this.hasPhoto,
    required this.sparksLeft,
    required this.dailyLimit,
    required this.outstanding,
    required this.outstandingLimit,
    required this.matches,
    required this.newMatches,
    required this.settings,
    this.reason,
  });
  final bool eligible, optedIn, paused, restricted, hasPhoto;
  final String? reason;
  final int sparksLeft, dailyLimit, outstanding, outstandingLimit, matches, newMatches;
  final SmSettings settings;

  String get reasonText {
    switch (reason) {
      case 'needs_adult_verification':
        return 'Secret Matching is for verified adults (18+). Complete your age verification to join.';
      case 'needs_student_verification':
        return 'Secret Matching is for verified students. Complete your student verification to join.';
      case 'account_suspended':
        return 'Your account is suspended, so Secret Matching is not available right now.';
      case 'no_profile':
        return 'Finish setting up your CONNECT profile to join.';
      default:
        return 'Secret Matching is not available for your account right now.';
    }
  }

  factory SmState.fromJson(Map<String, dynamic> j) => SmState(
        eligible: smBool(j['eligible']),
        reason: j['reason']?.toString(),
        optedIn: smBool(j['opted_in']),
        paused: smBool(j['paused']),
        restricted: smBool(j['restricted']),
        hasPhoto: smBool(j['has_photo']),
        sparksLeft: smInt(j['sparks_left_today']),
        dailyLimit: smInt(j['daily_limit'], 10),
        outstanding: smInt(j['outstanding']),
        outstandingLimit: smInt(j['outstanding_limit'], 30),
        matches: smInt(j['matches']),
        newMatches: smInt(j['new_matches']),
        settings: SmSettings.fromJson(smMap(j['settings'])),
      );
}

class SmSendResult {
  const SmSendResult(this.status, {this.pairId, this.other});
  final String status;
  final String? pairId;
  final SmCard? other;
  factory SmSendResult.fromJson(Map<String, dynamic> j) => SmSendResult(
        smStr(j['status'], 'sent'),
        pairId: j['pair_id']?.toString(),
        other: j['other'] == null ? null : SmCard.fromJson(smMap(j['other'])),
      );
}

class SmMatch {
  const SmMatch({required this.pairId, required this.matchedAt, required this.celebrate, required this.other, this.conversationId});
  final String pairId;
  final DateTime? matchedAt;
  final bool celebrate;
  final SmCard other;
  final String? conversationId;
  factory SmMatch.fromJson(Map<String, dynamic> j) => SmMatch(
        pairId: smStr(j['pair_id']),
        matchedAt: smDate(j['matched_at']),
        celebrate: smBool(j['celebrate']),
        conversationId: j['conversation_id']?.toString(),
        other: SmCard.fromJson(smMap(j['other'])),
      );
}

class SmHistoryItem {
  const SmHistoryItem({
    required this.pairId,
    required this.state,
    required this.matchedAt,
    required this.endedAt,
    required this.endedByMe,
    required this.reconnectFromMe,
    required this.reconnectForMe,
    required this.canRequestReconnect,
    required this.other,
  });
  final String pairId, state;
  final DateTime? matchedAt, endedAt;
  final bool endedByMe, reconnectFromMe, reconnectForMe, canRequestReconnect;
  final SmCard other;
  factory SmHistoryItem.fromJson(Map<String, dynamic> j) => SmHistoryItem(
        pairId: smStr(j['pair_id']),
        state: smStr(j['state'], 'ended'),
        matchedAt: smDate(j['matched_at']),
        endedAt: smDate(j['ended_at']),
        endedByMe: smBool(j['ended_by_me']),
        reconnectFromMe: smBool(j['reconnect_from_me']),
        reconnectForMe: smBool(j['reconnect_for_me']),
        canRequestReconnect: smBool(j['can_request_reconnect']),
        other: SmCard.fromJson(smMap(j['other'])),
      );
}

// ───────────────────────── REPOSITORY ─────────────────────────

class SmRepo {
  SmRepo(this.db);
  final SupabaseClient db;

  Future<dynamic> _rpc(String fn, [Map<String, dynamic>? p]) async => await db.rpc(fn, params: p);
  List<Map<String, dynamic>> _rows(dynamic r) => smList(r).map((e) => smMap(e)).toList();

  String? get myId => db.auth.currentUser?.id;

  Future<SmState> state() async => SmState.fromJson(smMap(await _rpc('connect_match_my_state')));

  Future<List<SmTag>> loadTags() async {
    final rows = _rows(await _rpc('connect_match_tags_list'));
    final tags = rows.map((r) => SmTag(smStr(r['slug']), smStr(r['label']))).toList();
    for (final t in tags) {
      _tagLabels[t.slug] = t.label;
    }
    return tags;
  }

  Future<void> saveSettings({
    required String? displayName,
    required String? headline,
    required List<String> interests,
    required bool sameFaculty,
    required int? levelMin,
    required int? levelMax,
    required bool sharedInterests,
  }) async {
    await _rpc('connect_match_settings_save', {
      'p_display_name': displayName,
      'p_headline': headline,
      'p_interests': interests,
      'p_same_faculty': sameFaculty,
      'p_level_min': levelMin,
      'p_level_max': levelMax,
      'p_shared_interests': sharedInterests,
    });
  }

  Future<void> optIn() async {
    await _rpc('connect_match_opt_in', {'p_accept_terms': true});
  }

  Future<void> optOut() async {
    await _rpc('connect_match_opt_out');
  }

  Future<void> setPaused(bool paused) async {
    await _rpc('connect_match_set_paused', {'p_paused': paused});
  }

  Future<List<SmCard>> discover({int limit = 12, int offset = 0}) async {
    final r = await _rpc('connect_match_discover', {'p_limit': limit, 'p_offset': offset});
    return _rows(r).map(SmCard.fromJson).toList();
  }

  Future<void> pass(String userId) async {
    await _rpc('connect_match_pass', {'p_user': userId});
  }

  Future<void> resetPasses() async {
    await _rpc('connect_match_reset_passes');
  }

  Future<SmCard> preview(String userId) async =>
      SmCard.fromJson(smMap(await _rpc('connect_match_profile_preview', {'p_user': userId})));

  Future<SmSendResult> sendSpark(String target) async =>
      SmSendResult.fromJson(smMap(await _rpc('connect_match_send_spark', {'p_target': target})));

  Future<bool> withdraw(String target) async =>
      (await _rpc('connect_match_withdraw_spark', {'p_target': target})) == true;

  Future<List<SmCard>> sentSparks() async => _rows(await _rpc('connect_match_my_sparks')).map(SmCard.fromJson).toList();

  Future<int> receivedCount() async => smInt(smMap(await _rpc('connect_match_received_summary'))['count']);

  Future<List<SmMatch>> matches() async => _rows(await _rpc('connect_match_my_matches')).map(SmMatch.fromJson).toList();

  Future<void> ackCelebration(String pairId) async {
    await _rpc('connect_match_ack_celebration', {'p_pair': pairId});
  }

  Future<List<SmHistoryItem>> history() async =>
      _rows(await _rpc('connect_match_history')).map(SmHistoryItem.fromJson).toList();

  Future<void> disconnect(String pairId) async {
    await _rpc('connect_match_disconnect', {'p_pair': pairId});
  }

  Future<void> requestReconnect(String pairId) async {
    await _rpc('connect_match_request_reconnect', {'p_pair': pairId});
  }

  Future<void> respondReconnect(String pairId, bool accept) async {
    await _rpc('connect_match_respond_reconnect', {'p_pair': pairId, 'p_accept': accept});
  }

  Future<void> block(String userId) async {
    await _rpc('connect_match_block_user', {'p_user': userId});
  }

  /// Uses CONNECT's existing messaging: returns the direct conversation id (opened at /chat/:id).
  Future<String> startChat(String userId) async {
    final res = await _rpc('connect_start_direct', {'p_other': userId});
    if (res is String) return res;
    if (res is Map) return smStr(res['id'] ?? res['conversation_id']);
    if (res is List && res.isNotEmpty) {
      final first = res.first;
      if (first is Map) return smStr(first['id'] ?? first['conversation_id']);
      return first.toString();
    }
    return res.toString();
  }
}

final smRepoProvider = Provider<SmRepo>((ref) => SmRepo(Supabase.instance.client));

// ───────────────────────── SHARED WIDGETS ─────────────────────────

/// Loads a future with the kit's skeleton while waiting and the kit's ErrorState on failure.
class SmAsync<T> extends StatefulWidget {
  const SmAsync({super.key, required this.load, required this.builder, this.skeletonCount = 3});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;
  final int skeletonCount;
  @override
  State<SmAsync<T>> createState() => _SmAsyncState<T>();
}

class _SmAsyncState<T> extends State<SmAsync<T>> {
  late Future<T> _f;

  @override
  void initState() {
    super.initState();
    _f = widget.load();
  }

  Future<void> _reload() async {
    final f = widget.load();
    setState(() => _f = f);
    try {
      await f;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return ListSkeleton(count: widget.skeletonCount);
          if (snap.hasError) return ErrorState(message: smError(snap.error!), onRetry: _reload);
          return widget.builder(context, snap.data as T, _reload);
        },
      );
}

class SmChip extends StatelessWidget {
  const SmChip(this.label, {super.key, this.highlight = false, this.icon});
  final String label;
  final bool highlight;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: highlight ? kSmAccent.soft : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: highlight ? kSmAccent.end : AppColors.textSecondary), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: highlight ? kSmAccent.end : AppColors.textSecondary,
              ),
            ),
          ),
        ]),
      );
}

/// Selectable interest chip used in the opt-in and settings screens.
class SmChoiceChip extends StatelessWidget {
  const SmChoiceChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: selected ? kSmAccent.gradient : null,
            color: selected ? null : AppColors.white,
            border: Border.all(color: selected ? kSmAccent.end : AppColors.border),
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.white : AppColors.textPrimary,
            ),
          ),
        ),
      );
}

/// Three-way tab switcher in the accent colour.
class SmSegmented extends StatelessWidget {
  const SmSegmented({super.key, required this.labels, required this.index, required this.onChanged, this.badges = const {}});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final Map<int, int> badges;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          boxShadow: AppShadows.soft,
        ),
        child: Row(children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => onChanged(i),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: i == index ? kSmAccent.gradient : null,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Flexible(
                      child: Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: i == index ? AppColors.white : AppColors.textSecondary,
                        ),
                      ),
                    ),
                    if ((badges[i] ?? 0) > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: i == index ? AppColors.white : kSmAccent.end,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          '${badges[i]}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: i == index ? kSmAccent.end : AppColors.white,
                          ),
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
        ]),
      );
}

/// Small coloured notice (info / warning).
class SmNotice extends StatelessWidget {
  const SmNotice({super.key, required this.message, this.icon = Icons.info_outline_rounded, this.color = AppColors.primaryDark, this.background = AppColors.surfaceGreen});
  final String message;
  final IconData icon;
  final Color color, background;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(AppRadius.field)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: TextStyle(fontSize: 13.5, height: 1.4, color: color))),
        ]),
      );
}
