import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../auth/data/auth_repository.dart';

typedef Json = Map<String, dynamic>;

Json _map(dynamic r) => Map<String, dynamic>.from(r as Map);
List<Json> _rows(dynamic r) => (r as List).map((e) => _map(e)).toList();

/// Nigeria has no daylight saving: Lagos is always UTC+1.
DateTime lagosFromIso(String iso) => DateTime.parse(iso).toUtc().add(const Duration(hours: 1));
DateTime lagosToUtc(DateTime lagosFields) =>
    DateTime.utc(lagosFields.year, lagosFields.month, lagosFields.day, lagosFields.hour, lagosFields.minute)
        .subtract(const Duration(hours: 1));

class StarRepository {
  StarRepository(this._c);

  final SupabaseClient _c;

  // ---- student side
  Future<Json> current() async => _map(await _c.rpc('connect_star_current'));
  Future<Json> myVerification() async => _map(await _c.rpc('connect_my_verification'));
  Future<void> submitVerification(String photoPath, DateTime dob) async {
    final d = '${dob.year}-${dob.month.toString().padLeft(2, '0')}-${dob.day.toString().padLeft(2, '0')}';
    await _c.rpc('connect_verification_submit', params: {'p_id_photo_path': photoPath, 'p_dob': d});
  }

  Future<void> apply(String cycle, String photoPath, String reason) async {
    await _c.rpc('connect_star_apply',
        params: {'p_cycle': cycle, 'p_photo_path': photoPath, 'p_reason': reason, 'p_consent': true});
  }

  Future<void> withdrawApplication(String id) async =>
      _c.rpc('connect_star_withdraw_application', params: {'p_application': id});
  Future<void> popupSeen(String cycle) async => _c.rpc('connect_star_popup_seen', params: {'p_cycle': cycle});
  Future<void> vote(String application) async =>
      _c.rpc('connect_star_cast_vote', params: {'p_application': application});

  Future<List<Json>> hallList() async => _rows(await _c.rpc('connect_hall_list'));
  Future<Json?> hallGet(String id) async {
    final r = await _c.rpc('connect_hall_get', params: {'p_id': id});
    return r == null ? null : _map(r);
  }

  Future<Json?> banner() async {
    final rows = _rows(await _c.rpc('connect_star_banner'));
    return rows.isEmpty ? null : rows.first;
  }

  Future<Json> launch() async => _map(await _c.rpc('connect_star_launch'));
  Future<void> launchSeen(String item) async =>
      _c.rpc('connect_star_launch_seen', params: {'p_kind': 'star_winner', 'p_item': item});
  Future<bool> getSpotlight() async => (await _c.rpc('connect_star_get_spotlight')) as bool;
  Future<void> setSpotlight(bool v) async => _c.rpc('connect_star_set_spotlight', params: {'p_show': v});
  Future<void> withdrawWinnerConsent(String id) async =>
      _c.rpc('connect_star_winner_withdraw_consent', params: {'p_winner': id});
  Future<void> privacyRequest(String kind, String subject, String subjectId, String? note) async =>
      _c.rpc('connect_privacy_request_submit',
          params: {'p_kind': kind, 'p_subject': subject, 'p_subject_id': subjectId, 'p_note': note});

  /// Batch 8 contract: v2 pickers give a view_id (record with connect_ads_record_view);
  /// otherwise record by campaign id with connect_ads_record. Never throws.
  Future<void> adRecord(Json ad, String event) async {
    try {
      final view = ad['view_id'];
      if (view != null) {
        await _c.rpc('connect_ads_record_view', params: {'p_view': view, 'p_event': event});
      } else if (ad['item_id'] != null) {
        await _c.rpc('connect_ads_record', params: {'p_campaign': ad['item_id'], 'p_event': event});
      }
    } catch (_) {}
  }

  // ---- admin side
  Future<List<Json>> verifications(String status) async =>
      _rows(await _c.rpc('connect_admin_verifications', params: {'p_status': status}));
  Future<void> reviewVerification(String id, bool approve, String? note) async =>
      _c.rpc('connect_admin_review_verification', params: {'p_id': id, 'p_approve': approve, 'p_note': note});

  Future<Json> defaultDates() async => _rows(await _c.rpc('connect_star_default_dates')).first;
  Future<void> cycleSave({
    String? id,
    required String week,
    required DateTime appsOpen,
    required DateTime appsClose,
    required DateTime votingOpen,
    required DateTime votingClose,
    required String criteria,
  }) async {
    await _c.rpc('connect_star_cycle_save', params: {
      'p_id': id,
      'p_week_label': week,
      'p_apps_open': lagosToUtc(appsOpen).toIso8601String(),
      'p_apps_close': lagosToUtc(appsClose).toIso8601String(),
      'p_voting_open': lagosToUtc(votingOpen).toIso8601String(),
      'p_voting_close': lagosToUtc(votingClose).toIso8601String(),
      'p_criteria': criteria,
    });
  }

  Future<void> cycleAction(String cycle, String action, {String? note, DateTime? newCloseUtc}) async =>
      _c.rpc('connect_star_cycle_action', params: {
        'p_cycle': cycle,
        'p_action': action,
        'p_note': note,
        'p_new_close': newCloseUtc?.toUtc().toIso8601String(),
      });

  Future<List<Json>> adminCycles() async => _rows(await _c.rpc('connect_star_admin_cycles'));
  Future<List<Json>> adminApplications(String cycle) async =>
      _rows(await _c.rpc('connect_star_admin_applications', params: {'p_cycle': cycle}));
  Future<void> reviewApplication(String id, bool approve, String? note) async =>
      _c.rpc('connect_star_review_application', params: {'p_id': id, 'p_approve': approve, 'p_note': note});

  Future<Json?> prize(String cycle) async {
    final r = await _c.rpc('connect_star_prize_get', params: {'p_cycle': cycle});
    return r == null ? null : _map(r);
  }

  Future<void> prizeFund(String cycle, double amount, String source, String? sponsor, bool sponsorPublic,
          String reference) async =>
      _c.rpc('connect_star_prize_fund', params: {
        'p_cycle': cycle,
        'p_amount': amount,
        'p_source': source,
        'p_sponsor_name': sponsor,
        'p_sponsor_public': sponsorPublic,
        'p_reference': reference,
      });
  Future<void> prizeAnnounce(String cycle) async =>
      _c.rpc('connect_star_prize_announce', params: {'p_cycle': cycle});
  Future<void> prizeApprove(String cycle) async => _c.rpc('connect_star_prize_approve', params: {'p_cycle': cycle});
  Future<void> prizePaid(String cycle, String reference) async => _c.rpc('connect_star_prize_mark_paid',
      params: {'p_cycle': cycle, 'p_reference': reference, 'p_confirmed': true});

  Future<List<Json>> tally(String cycle) async => _rows(await _c.rpc('connect_star_tally', params: {'p_cycle': cycle}));
  Future<Json> fraud(String cycle) async => _map(await _c.rpc('connect_star_fraud_overview', params: {'p_cycle': cycle}));
  Future<Json> verify(String cycle, String? note) async =>
      _map(await _c.rpc('connect_star_verify', params: {'p_cycle': cycle, 'p_note': note}));
  Future<Json> winnerDraft(String cycle) async => _map(await _c.rpc('connect_star_winner_draft', params: {'p_cycle': cycle}));
  Future<void> winnerSave(String cycle, String name, String? dept, String? fac, String? bio, String photo,
          bool consent) async =>
      _c.rpc('connect_star_winner_save', params: {
        'p_cycle': cycle,
        'p_full_name': name,
        'p_department': dept,
        'p_faculty': fac,
        'p_bio': bio,
        'p_photo_path': photo,
        'p_consent': consent,
      });
  Future<Json> winnerPreview(String cycle) async =>
      _map(await _c.rpc('connect_star_winner_preview', params: {'p_cycle': cycle}));
  Future<void> publish(String cycle) async => _c.rpc('connect_star_publish', params: {'p_cycle': cycle});
  Future<void> winnerEdit(String winner, String name, String? dept, String? fac, String? bio, String? photo) async =>
      _c.rpc('connect_star_winner_edit', params: {
        'p_winner': winner,
        'p_full_name': name,
        'p_department': dept,
        'p_faculty': fac,
        'p_bio': bio,
        'p_photo_path': photo,
      });

  Future<List<Json>> privacyQueue(String status) async =>
      _rows(await _c.rpc('connect_admin_privacy_requests', params: {'p_status': status}));
  Future<void> resolvePrivacy(String id, String action, String? note) async =>
      _c.rpc('connect_admin_resolve_privacy_request', params: {'p_id': id, 'p_action': action, 'p_note': note});
  Future<List<Json>> auditList(String? cycle) async =>
      _rows(await _c.rpc('connect_star_audit_list', params: {'p_cycle': cycle}));
  Future<Json> auditVerify(String? cycle) async =>
      _map(await _c.rpc('connect_star_audit_verify', params: {'p_cycle': cycle}));

  // ---- photos
  static Future<XFile?> pickPhoto({bool forHall = false}) => ImagePicker().pickImage(
      source: ImageSource.gallery, maxWidth: forHall ? 900 : 1080, imageQuality: forHall ? 65 : 70);

  Future<String> uploadPhoto(String bucket, String localPath, {String? folder, int maxBytes = 2000000}) async {
    final uid = _c.auth.currentUser!.id;
    final bytes = await File(localPath).readAsBytes();
    if (bytes.length > maxBytes) throw Exception('That photo is too large. Choose a smaller one.');
    final lower = localPath.toLowerCase();
    final ext = lower.endsWith('.png') ? 'png' : (lower.endsWith('.webp') ? 'webp' : 'jpg');
    final path = '${folder ?? uid}/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _c.storage.from(bucket).uploadBinary(path, bytes,
        fileOptions: FileOptions(contentType: ext == 'jpg' ? 'image/jpeg' : 'image/$ext'));
    return path;
  }

  Future<String> signedUrl(String bucket, String path) => _c.storage.from(bucket).createSignedUrl(path, 3600);
  String publicUrl(String path) => _c.storage.from('connect-hall').getPublicUrl(path);
}

final starRepositoryProvider = Provider<StarRepository>((ref) => StarRepository(ref.watch(supabaseClientProvider)));

bool _signedIn(Ref ref) => ref.watch(currentUserIdProvider) != null;

final starCurrentProvider = FutureProvider.autoDispose<Json>((ref) async {
  if (!_signedIn(ref)) return <String, dynamic>{};
  return ref.watch(starRepositoryProvider).current();
});
final myVerificationProvider = FutureProvider.autoDispose<Json>((ref) async {
  if (!_signedIn(ref)) return <String, dynamic>{};
  return ref.watch(starRepositoryProvider).myVerification();
});
final hallListProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  if (!_signedIn(ref)) return <Json>[];
  return ref.watch(starRepositoryProvider).hallList();
});
final hallEntryProvider = FutureProvider.autoDispose.family<Json?, String>(
    (ref, id) => ref.watch(starRepositoryProvider).hallGet(id));
final starBannerProvider = FutureProvider.autoDispose<Json?>((ref) async {
  if (!_signedIn(ref)) return null;
  try {
    return await ref.watch(starRepositoryProvider).banner();
  } catch (_) {
    return null;
  }
});
final spotlightPrefProvider = FutureProvider.autoDispose<bool>((ref) async {
  if (!_signedIn(ref)) return true;
  return ref.watch(starRepositoryProvider).getSpotlight();
});

final starCyclesProvider = FutureProvider.autoDispose<List<Json>>(
    (ref) => ref.watch(starRepositoryProvider).adminCycles());
final starApplicationsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
    (ref, cycle) => ref.watch(starRepositoryProvider).adminApplications(cycle));
final starPrizeProvider = FutureProvider.autoDispose.family<Json?, String>(
    (ref, cycle) => ref.watch(starRepositoryProvider).prize(cycle));
final starTallyProvider = FutureProvider.autoDispose.family<List<Json>, String>(
    (ref, cycle) => ref.watch(starRepositoryProvider).tally(cycle));
final starFraudProvider = FutureProvider.autoDispose.family<Json, String>(
    (ref, cycle) => ref.watch(starRepositoryProvider).fraud(cycle));
final winnerDraftProvider = FutureProvider.autoDispose.family<Json, String>(
    (ref, cycle) => ref.watch(starRepositoryProvider).winnerDraft(cycle));
final verificationQueueProvider = FutureProvider.autoDispose.family<List<Json>, String>(
    (ref, status) => ref.watch(starRepositoryProvider).verifications(status));
final privacyQueueProvider = FutureProvider.autoDispose.family<List<Json>, String>(
    (ref, status) => ref.watch(starRepositoryProvider).privacyQueue(status));
final starAuditProvider = FutureProvider.autoDispose.family<List<Json>, String>(
    (ref, cycle) => ref.watch(starRepositoryProvider).auditList(cycle.isEmpty ? null : cycle));

/// key = "bucket|path"
final signedUrlProvider = FutureProvider.autoDispose.family<String, String>((ref, key) {
  final i = key.indexOf('|');
  return ref.watch(starRepositoryProvider).signedUrl(key.substring(0, i), key.substring(i + 1));
});

/// A photo from a private bucket (signed link) or the public Hall of Fame bucket.
class StarPhoto extends ConsumerWidget {
  const StarPhoto({
    super.key,
    required this.bucket,
    required this.path,
    this.width,
    this.height,
    this.radius = 14,
    this.circle = false,
    this.icon = Icons.person_rounded,
  });

  final String bucket;
  final String? path;
  final double? width;
  final double? height;
  final double radius;
  final bool circle;
  final IconData icon;

  Widget _placeholder() => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.surfaceGreen,
          shape: circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: circle ? null : BorderRadius.circular(radius),
        ),
        child: Center(child: Icon(icon, size: 40, color: AppColors.primary)),
      );

  Widget _image(String url) {
    final img = Image.network(url,
        width: width,
        height: height,
        fit: BoxFit.cover,
        cacheWidth: 900,
        errorBuilder: (_, __, ___) => _placeholder(),
        loadingBuilder: (c, child, p) => p == null ? child : _placeholder());
    return circle ? ClipOval(child: img) : ClipRRect(borderRadius: BorderRadius.circular(radius), child: img);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (path == null || path!.isEmpty) return _placeholder();
    if (bucket == 'connect-hall') return _image(ref.read(starRepositoryProvider).publicUrl(path!));
    final url = ref.watch(signedUrlProvider('$bucket|$path'));
    return url.when(
      data: _image,
      loading: _placeholder,
      error: (_, __) => _placeholder(),
    );
  }
}
