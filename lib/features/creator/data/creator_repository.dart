import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Single gateway to the Batch 9 (Creator Partnerships) backend.
/// Every method calls a SECURITY DEFINER RPC; the database enforces all rules,
/// this class only shapes arguments and results. Money is always in kobo.
final creatorRepositoryProvider = Provider<CreatorRepository>(
  (ref) => CreatorRepository(Supabase.instance.client),
);

/// Turns a backend error into a short message that is safe to show a student.
String creatorErrorMessage(Object error) {
  if (error is PostgrestException) {
    final m = error.message.trim();
    return m.isEmpty ? 'Something went wrong. Please try again.' : m;
  }
  if (error is StorageException) return error.message;
  return 'Something went wrong. Please try again.';
}

/// Formats kobo as naira, e.g. 1250000 -> ₦12,500.00 (kobo in, unlike the app's formatNaira which takes naira)
String formatKobo(num kobo) {
  final negative = kobo < 0;
  final abs = kobo.abs();
  final whole = (abs ~/ 100).toString();
  final cents = (abs % 100).toInt().toString().padLeft(2, '0');
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  return '${negative ? '-' : ''}₦$buf.$cents';
}

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class CreatorRepository {
  CreatorRepository(this._c);
  final SupabaseClient _c;

  static const bucket = 'connect-creator-files';
  static const maxFileBytes = 5 * 1024 * 1024;
  static const allowedMimeTypes = {
    'image/jpeg',
    'image/png',
    'image/webp',
    'application/pdf',
  };

  Future<Map<String, dynamic>> _map(String fn, [Map<String, dynamic>? params]) async {
    final r = await _c.rpc(fn, params: params);
    if (r == null) return <String, dynamic>{};
    return Map<String, dynamic>.from(r as Map);
  }

  Future<List<Map<String, dynamic>>> _list(String fn, [Map<String, dynamic>? params]) async {
    final r = await _c.rpc(fn, params: params);
    if (r == null) return <Map<String, dynamic>>[];
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<dynamic> _call(String fn, [Map<String, dynamic>? params]) => _c.rpc(fn, params: params);

  // ---------------------------------------------------------------- programme
  Future<Map<String, dynamic>> programmeInfo() => _map('connect_creator_programme_info');

  Future<String> apply({
    required List<String> specialties,
    required String motivation,
    String? portfolio,
  }) async =>
      (await _call('connect_creator_apply', {
        'p_specialties': specialties,
        'p_motivation': motivation,
        'p_portfolio': portfolio,
      })) as String;

  Future<void> withdrawApplication(String id) =>
      _call('connect_creator_withdraw_application', {'p_application_id': id});

  Future<void> respondInvitation(String id, {required bool accept}) =>
      _call('connect_creator_respond_invitation', {'p_invitation_id': id, 'p_accept': accept});

  Future<void> updateProfile({String? bio, List<String>? specialties, String? portfolio}) =>
      _call('connect_creator_update_profile', {
        'p_bio': bio,
        'p_specialties': specialties,
        'p_portfolio': portfolio,
      });

  // ------------------------------------------------------ creator dashboard
  Future<Map<String, dynamic>> dashboard() => _map('connect_creator_dashboard');

  Future<List<Map<String, dynamic>>> myAssignments({String? status, int limit = 50}) =>
      _list('connect_creator_my_assignments', {'p_status': status, 'p_limit': limit});

  Future<Map<String, dynamic>> myEarnings({int limit = 12}) =>
      _map('connect_creator_my_earnings', {'p_limit': limit});

  Future<List<Map<String, dynamic>>> myPerformance() => _list('connect_creator_my_performance');

  Future<List<Map<String, dynamic>>> myContracts() => _list('connect_creator_my_contracts');

  Future<void> respondContract(String contractId, {required bool accept, String? reason}) =>
      _call('connect_creator_respond_contract', {
        'p_contract_id': contractId,
        'p_accept': accept,
        'p_reason': reason,
      });

  // --------------------------------------------------- assignments & drafts
  Future<void> respondAssignment(String assigneeId, {required bool accept, String? reason}) =>
      _call('connect_creator_respond_assignment', {
        'p_assignee_id': assigneeId,
        'p_accept': accept,
        'p_reason': reason,
      });

  /// Returns the draft submission id. The latest draft is updated in place.
  Future<String> saveDraft({
    required String deliverableId,
    String? title,
    String? body,
    String? notes,
    String? sources,
    required bool originalityDeclared,
    String? originalityStatement,
    required bool licenceConfirmed,
  }) async =>
      (await _call('connect_creator_save_draft', {
        'p_deliverable_id': deliverableId,
        'p_title': title,
        'p_body': body,
        'p_notes': notes,
        'p_sources': sources,
        'p_originality_declared': originalityDeclared,
        'p_originality_statement': originalityStatement,
        'p_licence_confirmed': licenceConfirmed,
      })) as String;

  Future<void> submit(String deliverableId) =>
      _call('connect_creator_submit', {'p_deliverable_id': deliverableId});

  /// Uploads an image or PDF (max 5 MB, no video) and registers it on the draft.
  /// The path follows the storage rule <creatorId>/<deliverableId>/<file>.
  Future<String> uploadAndRegisterFile({
    required String creatorId,
    required String deliverableId,
    required String submissionId,
    required Uint8List bytes,
    required String mimeType,
    required String originalName,
  }) async {
    if (!allowedMimeTypes.contains(mimeType)) {
      throw const FormatException('Only JPEG, PNG, WebP and PDF files are allowed. Video is not supported.');
    }
    if (bytes.lengthInBytes > maxFileBytes) {
      throw const FormatException('Files must be 5 MB or smaller.');
    }
    final ext = switch (mimeType) {
      'image/jpeg' => 'jpg',
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => 'pdf',
    };
    final stamp = '${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(1 << 31)}';
    final path = '$creatorId/$deliverableId/$stamp.$ext';
    await _c.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
    return (await _call('connect_creator_register_file', {
      'p_submission_id': submissionId,
      'p_path': path,
      'p_original_name': originalName,
    })) as String;
  }

  Future<void> removeFile(String fileId) => _call('connect_creator_remove_file', {'p_file_id': fileId});

  /// Files and versions are readable through row level security.
  Future<List<Map<String, dynamic>>> submissionVersions(String deliverableId) async {
    final r = await _c
        .from('connect_creator_submissions')
        .select()
        .eq('deliverable_id', deliverableId)
        .order('version', ascending: false);
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> submissionFiles(String submissionId) async {
    final r = await _c
        .from('connect_creator_files')
        .select()
        .eq('submission_id', submissionId)
        .eq('status', 'active');
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> deliverableReviews(String deliverableId) async {
    final r = await _c
        .from('connect_creator_reviews')
        .select()
        .eq('deliverable_id', deliverableId)
        .order('created_at', ascending: false);
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<String> signedFileUrl(String path, {int seconds = 3600}) =>
      _c.storage.from(bucket).createSignedUrl(path, seconds);

  // ------------------------------------------------------------------ review
  Future<List<Map<String, dynamic>>> reviewQueue({int limit = 30}) =>
      _list('connect_creator_review_queue', {'p_limit': limit});

  Future<void> startReview(String deliverableId) =>
      _call('connect_creator_start_review', {'p_deliverable_id': deliverableId});

  /// decision: approve | request_revision | reject
  /// originality: original | minor_concerns | major_concerns | not_assessed
  Future<String> reviewDeliverable({
    required String deliverableId,
    required String decision,
    String? reason,
    String originality = 'not_assessed',
    String? originalityNote,
    bool plagiarismFlag = false,
  }) async =>
      (await _call('connect_creator_review_deliverable', {
        'p_deliverable_id': deliverableId,
        'p_decision': decision,
        'p_reason': reason,
        'p_originality': originality,
        'p_originality_note': originalityNote,
        'p_plagiarism_flag': plagiarismFlag,
      })) as String;

  Future<void> publish(String deliverableId, {required String channel, String? reference, String? note}) =>
      _call('connect_admin_creator_publish', {
        'p_deliverable_id': deliverableId,
        'p_channel': channel,
        'p_reference': reference,
        'p_note': note,
      });

  // ------------------------------------------------------------- admin: people
  Future<Map<String, dynamic>> adminOverview() => _map('connect_admin_creator_overview');

  Future<List<Map<String, dynamic>>> adminList({String? status, String? search, int limit = 30, int offset = 0}) =>
      _list('connect_admin_creator_list', {
        'p_status': status,
        'p_search': search,
        'p_limit': limit,
        'p_offset': offset,
      });

  Future<Map<String, dynamic>> adminDetail(String creatorId) =>
      _map('connect_admin_creator_detail', {'p_creator_id': creatorId});

  Future<String> invite({required String connectId, String? levelId, String? message}) async =>
      (await _call('connect_admin_creator_invite', {
        'p_connect_id': connectId,
        'p_level_id': levelId,
        'p_message': message,
      })) as String;

  /// decision: under_review | approved | rejected
  Future<String?> reviewApplication(String id, {required String decision, String? note, String? levelId}) async =>
      (await _call('connect_admin_creator_review_application', {
        'p_application_id': id,
        'p_decision': decision,
        'p_note': note,
        'p_level_id': levelId,
      })) as String?;

  Future<List<Map<String, dynamic>>> levels() async {
    final r = await _c.from('connect_creator_levels').select().order('sort_order');
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  // --------------------------------------------------------- admin: contracts
  Future<String> offerContract({
    required String creatorId,
    required String levelId,
    required DateTime start,
    required int months,
    int? monthlyKobo,
    int? expected,
    String? responsibilities,
    String? performance,
    String? previousId,
    String? changeKind,
    int validDays = 14,
  }) async =>
      (await _call('connect_admin_creator_offer_contract', {
        'p_creator_id': creatorId,
        'p_level_id': levelId,
        'p_start': _date(start),
        'p_months': months,
        'p_monthly_kobo': monthlyKobo,
        'p_expected': expected,
        'p_responsibilities': responsibilities,
        'p_performance': performance,
        'p_previous_id': previousId,
        'p_change_kind': changeKind,
        'p_valid_days': validDays,
      })) as String;

  Future<void> suspend(String creatorId, String reason) =>
      _call('connect_admin_creator_suspend', {'p_creator_id': creatorId, 'p_reason': reason});

  Future<void> reinstate(String creatorId, String reason) =>
      _call('connect_admin_creator_reinstate', {'p_creator_id': creatorId, 'p_reason': reason});

  Future<void> terminate(String creatorId, String reason) =>
      _call('connect_admin_creator_terminate', {'p_creator_id': creatorId, 'p_reason': reason});

  Future<Map<String, dynamic>> runMaintenance() => _map('connect_admin_creator_expire_due');

  // ------------------------------------------------------ admin: assignments
  Future<String> createAssignment({
    required String title,
    required String description,
    required String category,
    String? subtype,
    String? instructions,
    String? referenceNotes,
    String priority = 'normal',
    required DateTime deadline,
    int perCreator = 1,
    int revisionRounds = 2,
    String? campaign,
  }) async =>
      (await _call('connect_admin_creator_create_assignment', {
        'p_title': title,
        'p_description': description,
        'p_category': category,
        'p_subtype': subtype,
        'p_instructions': instructions,
        'p_reference_notes': referenceNotes,
        'p_priority': priority,
        'p_deadline': deadline.toUtc().toIso8601String(),
        'p_per_creator': perCreator,
        'p_revision_rounds': revisionRounds,
        'p_campaign': campaign,
      })) as String;

  Future<String> addAssignee(String assignmentId, String creatorId) async =>
      (await _call('connect_admin_creator_add_assignee', {
        'p_assignment_id': assignmentId,
        'p_creator_id': creatorId,
      })) as String;

  Future<int> openAssignment(String id) async =>
      (await _call('connect_admin_creator_open_assignment', {'p_id': id})) as int;

  // ------------------------------------------------- admin: payroll & payments
  Future<Map<String, dynamic>> payrollSummary(DateTime month) =>
      _map('connect_admin_creator_payroll_summary', {'p_month': _date(month)});

  Future<String> openPeriod(DateTime month) async =>
      (await _call('connect_admin_creator_open_period', {'p_month': _date(month)})) as String;

  Future<Map<String, dynamic>> calculatePeriod(String periodId) =>
      _map('connect_admin_creator_calculate_period', {'p_period_id': periodId});

  Future<Map<String, dynamic>> approvePeriod(String periodId) =>
      _map('connect_admin_creator_approve_period', {'p_period_id': periodId});

  Future<List<Map<String, dynamic>>> paymentsQueue() => _list('connect_admin_creator_payments_queue');

  Future<String> recordPayment({
    required String lineId,
    required int amountKobo,
    required String bankReference,
    required DateTime paidOn,
    String? note,
  }) async =>
      (await _call('connect_admin_creator_record_payment', {
        'p_line_id': lineId,
        'p_amount_kobo': amountKobo,
        'p_bank_reference': bankReference,
        'p_paid_on': _date(paidOn),
        'p_note': note,
      })) as String;

  /// [overrideReason] is only for a Super Admin confirming their own recording.
  Future<void> confirmPayment(String paymentId, {String? overrideReason}) =>
      _call('connect_admin_creator_confirm_payment', {
        'p_payment_id': paymentId,
        'p_override_reason': overrideReason,
      });

  Future<void> voidPayment(String paymentId, String reason) =>
      _call('connect_admin_creator_void_payment', {'p_payment_id': paymentId, 'p_reason': reason});

  Future<String> proposeAdjustment(String lineId, int amountKobo, String reason) async =>
      (await _call('connect_admin_creator_propose_adjustment', {
        'p_line_id': lineId,
        'p_amount_kobo': amountKobo,
        'p_reason': reason,
      })) as String;

  Future<void> decideAdjustment(String id, {required bool approve, String? note, String? overrideReason}) =>
      _call('connect_admin_creator_decide_adjustment', {
        'p_adjustment_id': id,
        'p_approve': approve,
        'p_note': note,
        'p_override_reason': overrideReason,
      });

  Future<String> proposeBonus({
    required String creatorId,
    required int amountKobo,
    required String kind,
    required String reason,
  }) async =>
      (await _call('connect_admin_creator_propose_bonus', {
        'p_creator_id': creatorId,
        'p_amount_kobo': amountKobo,
        'p_kind': kind,
        'p_reason': reason,
      })) as String;

  Future<void> decideBonus(String id, {required bool approve, String? note, String? overrideReason}) =>
      _call('connect_admin_creator_decide_bonus', {
        'p_bonus_id': id,
        'p_approve': approve,
        'p_note': note,
        'p_override_reason': overrideReason,
      });

  Future<String> fundBonus(String id, {DateTime? month}) async =>
      (await _call('connect_admin_creator_fund_bonus', {
        'p_bonus_id': id,
        'p_month': month == null ? null : _date(month),
      })) as String;

  // ------------------------------------------------------ super admin: funding
  Future<List<Map<String, dynamic>>> fundingSummary(DateTime month) =>
      _list('connect_admin_creator_funding_summary', {'p_month': _date(month)});

  /// pool: payroll | bonus   kind: grant | reduction
  Future<String> addFunding({
    required String pool,
    required DateTime month,
    required String kind,
    required int amountKobo,
    required String reason,
  }) async =>
      (await _call('connect_admin_creator_add_funding', {
        'p_pool': pool,
        'p_month': _date(month),
        'p_kind': kind,
        'p_amount_kobo': amountKobo,
        'p_reason': reason,
      })) as String;

  // ------------------------------------------------- performance & analytics
  Future<String> saveAssessment({
    required String creatorId,
    required DateTime month,
    required num quality,
    required num originality,
    required num accuracy,
    required num reliability,
    String? feedback,
    String? improvement,
    String? recommendation,
    String? amendReason,
  }) async =>
      (await _call('connect_admin_creator_save_assessment', {
        'p_creator_id': creatorId,
        'p_month': _date(month),
        'p_quality': quality,
        'p_originality': originality,
        'p_accuracy': accuracy,
        'p_reliability': reliability,
        'p_feedback': feedback,
        'p_improvement': improvement,
        'p_recommendation': recommendation,
        'p_amend_reason': amendReason,
      })) as String;

  Future<void> finalizeAssessment(String id) =>
      _call('connect_admin_creator_finalize_assessment', {'p_assessment_id': id});

  Future<Map<String, dynamic>> analytics({int months = 6}) =>
      _map('connect_admin_creator_analytics', {'p_months': months});

  // ------------------------------------------------------------- extra reads
  Future<bool> isAdmin() async {
    try {
      return (await _c.rpc('connect_is_admin')) == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isSuper() async {
    try {
      return (await _c.rpc('connect_is_super')) == true;
    } catch (_) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> _rows(Future<dynamic> q) async {
    final r = await q;
    return (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  /// Deliverable + assignment + assignee + versions + files + reviews, all via row level security.
  Future<Map<String, dynamic>> deliverableBundle(String id) async {
    final d = await _c.from('connect_creator_deliverables').select().eq('id', id).maybeSingle();
    if (d == null) return <String, dynamic>{};
    final deliverable = Map<String, dynamic>.from(d);
    final assignment = await _c
        .from('connect_creator_assignments')
        .select()
        .eq('id', deliverable['assignment_id'])
        .maybeSingle();
    final assignee = await _c
        .from('connect_creator_assignment_assignees')
        .select()
        .eq('id', deliverable['assignee_id'])
        .maybeSingle();
    final versions = await submissionVersions(id);
    final files = <String, dynamic>{};
    for (final v in versions) {
      files[v['id'] as String] = await submissionFiles(v['id'] as String);
    }
    final refs = await _rows(_c
        .from('connect_creator_files')
        .select()
        .eq('assignment_id', deliverable['assignment_id'])
        .eq('purpose', 'reference')
        .eq('status', 'active'));
    return {
      'deliverable': deliverable,
      'assignment': assignment == null ? <String, dynamic>{} : Map<String, dynamic>.from(assignment),
      'assignee': assignee == null ? <String, dynamic>{} : Map<String, dynamic>.from(assignee),
      'versions': versions,
      'files': files,
      'references': refs,
      'reviews': await deliverableReviews(id),
    };
  }

  Future<List<Map<String, dynamic>>> adminApplications() async {
    try {
      return await _rows(_c
          .from('connect_creator_applications')
          .select('*, applicant:connect_profiles!applicant_id(full_name, connect_id)')
          .order('created_at', ascending: false)
          .limit(60));
    } catch (_) {
      return _rows(_c
          .from('connect_creator_applications')
          .select()
          .order('created_at', ascending: false)
          .limit(60));
    }
  }

  Future<List<Map<String, dynamic>>> adminAssignments() =>
      _rows(_c.from('connect_creator_assignments').select().order('created_at', ascending: false).limit(80));

  Future<Map<String, dynamic>> assignmentDetail(String id) async {
    final a = await _c.from('connect_creator_assignments').select().eq('id', id).maybeSingle();
    List<Map<String, dynamic>> assignees;
    try {
      assignees = await _rows(_c
          .from('connect_creator_assignment_assignees')
          .select('*, creator:connect_creators!creator_id(id, connect_profiles(full_name))')
          .eq('assignment_id', id));
    } catch (_) {
      assignees = await _rows(
          _c.from('connect_creator_assignment_assignees').select().eq('assignment_id', id));
    }
    final deliverables = await _rows(_c
        .from('connect_creator_deliverables')
        .select()
        .eq('assignment_id', id)
        .order('created_at'));
    return {
      'assignment': a == null ? <String, dynamic>{} : Map<String, dynamic>.from(a),
      'assignees': assignees,
      'deliverables': deliverables,
    };
  }

  Future<List<Map<String, dynamic>>> adminBonuses() async {
    try {
      return await _rows(_c
          .from('connect_creator_bonuses')
          .select('*, creator:connect_creators!creator_id(connect_profiles(full_name))')
          .order('created_at', ascending: false)
          .limit(60));
    } catch (_) {
      return _rows(_c.from('connect_creator_bonuses').select().order('created_at', ascending: false).limit(60));
    }
  }

  Future<List<Map<String, dynamic>>> pendingAdjustments() => _rows(_c
      .from('connect_creator_payroll_adjustments')
      .select()
      .eq('status', 'proposed')
      .order('created_at', ascending: false)
      .limit(60));

  Future<List<Map<String, dynamic>>> recentCredits({int limit = 30}) => _rows(_c
      .from('connect_creator_deliverable_credits')
      .select()
      .order('created_at', ascending: false)
      .limit(limit));

  // ------------------------------------------------------------ extra writes
  Future<void> setApplicationsOpen(bool open) => _call('connect_admin_set_flag', {
        'p_key': 'creator_applications_open',
        'p_value': open,
      });

  Future<void> closeAssignment(String id) => _call('connect_admin_creator_close_assignment', {'p_id': id});

  Future<void> cancelAssignment(String id, String reason) =>
      _call('connect_admin_creator_cancel_assignment', {'p_id': id, 'p_reason': reason});

  Future<void> archiveDeliverable(String id) =>
      _call('connect_admin_creator_archive', {'p_deliverable_id': id});

  Future<void> withdrawOffer(String contractId, String reason) =>
      _call('connect_admin_creator_withdraw_offer', {'p_contract_id': contractId, 'p_reason': reason});

  Future<String> saveLevel({
    String? id,
    required String code,
    required String name,
    String? description,
    required int rateKobo,
    required int minKobo,
    required int maxKobo,
    required int expected,
    String? responsibilities,
    int months = 3,
    int sort = 0,
    bool active = true,
  }) async =>
      (await _call('connect_admin_creator_save_level', {
        'p_id': id,
        'p_code': code,
        'p_name': name,
        'p_description': description,
        'p_rate_kobo': rateKobo,
        'p_min_kobo': minKobo,
        'p_max_kobo': maxKobo,
        'p_expected': expected,
        'p_responsibilities': responsibilities,
        'p_months': months,
        'p_sort': sort,
        'p_active': active,
      })) as String;

  Future<String> recommend({
    required String creatorId,
    required String kind,
    required String note,
    String? levelId,
  }) async =>
      (await _call('connect_admin_creator_recommend', {
        'p_creator_id': creatorId,
        'p_kind': kind,
        'p_note': note,
        'p_level_id': levelId,
        'p_assessment_id': null,
      })) as String;

  Future<void> closePeriod(String periodId) =>
      _call('connect_admin_creator_close_period', {'p_period_id': periodId});

  Future<void> reversePayment(String paymentId, String reason) =>
      _call('connect_admin_creator_reverse_payment', {'p_payment_id': paymentId, 'p_reason': reason});

  Future<void> removeAssignee(String assigneeId, String reason) =>
      _call('connect_admin_creator_remove_assignee', {'p_assignee_id': assigneeId, 'p_reason': reason});
}
