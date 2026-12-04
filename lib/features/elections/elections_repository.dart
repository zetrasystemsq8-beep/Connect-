import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_providers.dart';
import '../auth/data/auth_repository.dart';
import '../community/data/community_repository.dart';
import 'elections_models.dart';

const candidatesBucket = 'connect-candidates';
const evidenceBucket = 'connect-evidence';

List<Map<String, dynamic>> _rows(dynamic res) =>
    (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

class ElectionsRepository {
  ElectionsRepository(this._c);

  final SupabaseClient _c;

  String get myId => _c.auth.currentUser!.id;

  String photoUrl(String path) => _c.storage.from(candidatesBucket).getPublicUrl(path);

  // ---- committees ----
  Future<List<Committee>> committees() async =>
      _rows(await _c.rpc('connect_committees_list')).map(Committee.fromMap).toList();

  Future<List<Committee>> myCommittees() async {
    final rows = _rows(await _c.rpc('connect_my_committees'));
    return rows
        .map((m) => Committee.fromMap({...m, 'member_count': 0}))
        .toList();
  }

  Future<List<CommitteeMember>> committeeMembers(String id) async => _rows(
          await _c.rpc('connect_committee_members', params: {'p_committee': id}))
      .map(CommitteeMember.fromMap)
      .toList();

  Future<void> saveCommittee({String? id, required String name, required String level, String? scope}) async {
    await _c.rpc('connect_committee_save', params: {
      'p_id': id,
      'p_name': name.trim(),
      'p_level': level,
      'p_scope_label': scope,
    });
  }

  Future<void> setMember(String committee, String user, String? role) async {
    await _c.rpc('connect_committee_set_member',
        params: {'p_committee': committee, 'p_user': user, 'p_role': role});
  }

  // ---- elections ----
  Future<List<Election>> elections() async =>
      _rows(await _c.rpc('connect_elections_list')).map(Election.fromMap).toList();

  Future<Election?> election(String id) async {
    final rows = _rows(await _c.rpc('connect_elections_list', params: {'p_id': id}));
    return rows.isEmpty ? null : Election.fromMap(rows.first);
  }

  Future<List<ElectionPosition>> positions(String id) async => _rows(
          await _c.rpc('connect_election_positions', params: {'p_election': id}))
      .map(ElectionPosition.fromMap)
      .toList();

  Future<String> saveElection({
    String? id,
    required String committee,
    required String title,
    String? scope,
    String? description,
    required DateTime appsClose,
    required DateTime voteOpen,
    required DateTime voteClose,
  }) async {
    final res = await _c.rpc('connect_election_save', params: {
      'p_id': id,
      'p_committee': committee,
      'p_title': title.trim(),
      'p_scope_label': scope,
      'p_description': description,
      'p_apps_close': appsClose.toUtc().toIso8601String(),
      'p_vote_open': voteOpen.toUtc().toIso8601String(),
      'p_vote_close': voteClose.toUtc().toIso8601String(),
    });
    return res as String;
  }

  Future<void> addPosition(String election, String title) async {
    await _c.rpc('connect_position_add', params: {'p_election': election, 'p_title': title});
  }

  Future<void> removePosition(String id) async {
    await _c.rpc('connect_position_remove', params: {'p_position': id});
  }

  Future<void> action(String election, String action) async {
    await _c.rpc('connect_election_action', params: {'p_election': election, 'p_action': action});
  }

  Future<ElectionStats> stats(String election) async {
    final rows = _rows(await _c.rpc('connect_election_stats', params: {'p_election': election}));
    return ElectionStats.fromMap(rows.first);
  }

  // ---- register ----
  Future<int> addRegister(String election, List<String> matrics, List<String?> names, String source) async {
    final res = await _c.rpc('connect_register_add', params: {
      'p_election': election,
      'p_matrics': matrics,
      'p_names': names,
      'p_source': source,
    });
    return (res as num).toInt();
  }

  Future<List<RegisterEntry>> register(String election) async => _rows(
          await _c.rpc('connect_register_list', params: {'p_election': election}))
      .map(RegisterEntry.fromMap)
      .toList();

  Future<void> revoke(String registerId, String reason) async {
    await _c.rpc('connect_register_revoke', params: {'p_register': registerId, 'p_reason': reason});
  }

  // ---- candidates ----
  Future<List<Candidate>> candidates(String election) async => _rows(
          await _c.rpc('connect_election_candidates', params: {'p_election': election}))
      .map(Candidate.fromMap)
      .toList();

  Future<String> uploadPhoto(String localPath) async {
    final bytes = await File(localPath).readAsBytes();
    final ext = localPath.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final path = '$myId/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _c.storage.from(candidatesBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: ext == 'png' ? 'image/png' : 'image/jpeg'),
        );
    return path;
  }

  Future<void> apply({
    required String election,
    required String position,
    required String manifesto,
    String? eligibility,
    required String photoPath,
  }) async {
    await _c.rpc('connect_apply_candidate', params: {
      'p_election': election,
      'p_position': position,
      'p_manifesto': manifesto,
      'p_eligibility': eligibility,
      'p_photo_path': photoPath,
    });
  }

  Future<void> withdraw(String candidate) async {
    await _c.rpc('connect_withdraw_candidacy', params: {'p_candidate': candidate});
  }

  Future<void> review(String candidate, bool approve, String? note) async {
    await _c.rpc('connect_review_candidate',
        params: {'p_candidate': candidate, 'p_approve': approve, 'p_note': note});
  }

  // ---- voting and results ----
  Future<void> castVote(String election, List<Map<String, String?>> choices) async {
    await _c.rpc('connect_cast_vote', params: {'p_election': election, 'p_choices': choices});
  }

  Future<List<ResultRow>> tally(String election) async => _rows(
          await _c.rpc('connect_tally', params: {'p_election': election}))
      .map((m) => ResultRow.fromMap({...m, 'is_winner': false, 'is_tie': false}))
      .toList();

  Future<List<ResultRow>> publicResults(String election) async => _rows(
          await _c.rpc('connect_public_results', params: {'p_election': election}))
      .map(ResultRow.fromMap)
      .toList();

  Future<void> publish(String election, String? note) async {
    await _c.rpc('connect_publish_results', params: {'p_election': election, 'p_note': note});
  }

  Future<void> withdrawResults(String election, String reason) async {
    await _c.rpc('connect_withdraw_results', params: {'p_election': election, 'p_reason': reason});
  }

  Future<bool> recount(String election, String reason) async {
    final res = await _c.rpc('connect_recount', params: {'p_election': election, 'p_reason': reason});
    return res == true;
  }

  Future<void> finalize(String election) async {
    await _c.rpc('connect_finalize_results', params: {'p_election': election});
  }

  // ---- complaints ----
  Future<String> uploadEvidence(String election, String localPath, String name) async {
    final bytes = await File(localPath).readAsBytes();
    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '$myId/$election/${DateTime.now().millisecondsSinceEpoch}_$safe';
    await _c.storage.from(evidenceBucket).uploadBinary(path, bytes);
    return path;
  }

  Future<String> evidenceUrl(String path) =>
      _c.storage.from(evidenceBucket).createSignedUrl(path, 3600);

  Future<void> submitComplaint(String election, String subject, String description, String? evidence) async {
    await _c.rpc('connect_complaint_submit', params: {
      'p_election': election,
      'p_subject': subject,
      'p_description': description,
      'p_evidence_path': evidence,
    });
  }

  Future<List<Complaint>> myComplaints(String election) async => _rows(
          await _c.rpc('connect_my_complaints', params: {'p_election': election}))
      .map(Complaint.fromMap)
      .toList();

  Future<List<Complaint>> complaints(String election) async => _rows(
          await _c.rpc('connect_complaints_list', params: {'p_election': election}))
      .map(Complaint.fromMap)
      .toList();

  Future<void> updateComplaint(String id, String status, String? note) async {
    await _c.rpc('connect_complaint_update',
        params: {'p_complaint': id, 'p_status': status, 'p_note': note});
  }

  // ---- audit ----
  Future<List<AuditEntry>> audit(String election) async => _rows(
          await _c.rpc('connect_audit_list', params: {'p_election': election}))
      .map(AuditEntry.fromMap)
      .toList();

  Future<bool> verifyAudit(String election) async {
    final res = await _c.rpc('connect_verify_audit', params: {'p_election': election});
    return res == true;
  }

  // ---- representatives ----
  Future<List<Representative>> reps() async =>
      _rows(await _c.rpc('connect_reps_list')).map(Representative.fromMap).toList();

  Future<List<RepUpdate>> repUpdates(String rep) async => _rows(
          await _c.rpc('connect_rep_updates_list', params: {'p_rep': rep}))
      .map(RepUpdate.fromMap)
      .toList();

  Future<void> postRepUpdate(String rep, String body) async {
    await _c.rpc('connect_rep_post_update', params: {'p_rep': rep, 'p_body': body});
  }

  Future<void> removeRepUpdate(String id) async {
    await _c.rpc('connect_rep_update_remove', params: {'p_update': id});
  }
}

final electionsRepositoryProvider = Provider<ElectionsRepository>(
  (ref) => ElectionsRepository(ref.watch(supabaseClientProvider)),
);

bool _signedIn(Ref ref) => ref.watch(currentUserIdProvider) != null;

final electionsProvider = FutureProvider.autoDispose<List<Election>>((ref) {
  if (!_signedIn(ref)) return <Election>[];
  return ref.watch(electionsRepositoryProvider).elections();
});

final electionProvider = FutureProvider.autoDispose.family<Election?, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).election(id),
);

final positionsProvider = FutureProvider.autoDispose.family<List<ElectionPosition>, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).positions(id),
);

final candidatesProvider = FutureProvider.autoDispose.family<List<Candidate>, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).candidates(id),
);

final publicResultsProvider = FutureProvider.autoDispose.family<List<ResultRow>, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).publicResults(id),
);

final tallyProvider = FutureProvider.autoDispose.family<List<ResultRow>, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).tally(id),
);

final myComplaintsProvider = FutureProvider.autoDispose.family<List<Complaint>, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).myComplaints(id),
);

final complaintsProvider = FutureProvider.autoDispose.family<List<Complaint>, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).complaints(id),
);

final statsProvider = FutureProvider.autoDispose.family<ElectionStats, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).stats(id),
);

final registerProvider = FutureProvider.autoDispose.family<List<RegisterEntry>, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).register(id),
);

final auditProvider = FutureProvider.autoDispose.family<List<AuditEntry>, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).audit(id),
);

final myCommitteesProvider = FutureProvider.autoDispose<List<Committee>>((ref) {
  if (!_signedIn(ref)) return <Committee>[];
  return ref.watch(electionsRepositoryProvider).myCommittees();
});

final allCommitteesProvider = FutureProvider.autoDispose<List<Committee>>(
  (ref) => ref.watch(electionsRepositoryProvider).committees(),
);

final committeeMembersProvider = FutureProvider.autoDispose.family<List<CommitteeMember>, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).committeeMembers(id),
);

final repsProvider = FutureProvider.autoDispose<List<Representative>>((ref) {
  if (!_signedIn(ref)) return <Representative>[];
  return ref.watch(electionsRepositoryProvider).reps();
});

final repUpdatesProvider = FutureProvider.autoDispose.family<List<RepUpdate>, String>(
  (ref, id) => ref.watch(electionsRepositoryProvider).repUpdates(id),
);

final isSuperAdminProvider = Provider<bool>(
  (ref) => (ref.watch(rolesProvider).valueOrNull ?? const <String>{}).contains('super_admin'),
);

final isAdminProvider = Provider<bool>((ref) {
  final r = ref.watch(rolesProvider).valueOrNull ?? const <String>{};
  return r.contains('admin') || r.contains('super_admin');
});
