const electionLevels = {
  'course': 'Course',
  'department': 'Departmental',
  'faculty': 'Faculty',
  'association': 'Association',
  'sug': 'SUG',
};

const electionStatusLabels = {
  'draft': 'Draft',
  'announced': 'Applications open',
  'voting': 'Voting open',
  'closed': 'Counting',
  'provisional': 'Provisional results',
  'final': 'Final results',
  'cancelled': 'Cancelled',
};

DateTime? _dt(dynamic v) => v == null ? null : DateTime.parse(v as String).toLocal();

class Election {
  const Election({
    required this.id,
    required this.committeeId,
    required this.title,
    required this.level,
    required this.status,
    required this.applicationsCloseAt,
    required this.votingOpensAt,
    required this.votingClosesAt,
    required this.iAmEligible,
    required this.iHaveVoted,
    required this.canManage,
    required this.isChair,
    required this.canMonitor,
    this.scopeLabel,
    this.description,
    this.resultsPublishedAt,
    this.disputeEndsAt,
    this.finalizedAt,
    this.eligibleCount,
    this.turnout,
    this.validVotes,
    this.abstentions,
  });

  final String id;
  final String committeeId;
  final String title;
  final String level;
  final String status;
  final DateTime applicationsCloseAt;
  final DateTime votingOpensAt;
  final DateTime votingClosesAt;
  final bool iAmEligible;
  final bool iHaveVoted;
  final bool canManage;
  final bool isChair;
  final bool canMonitor;
  final String? scopeLabel;
  final String? description;
  final DateTime? resultsPublishedAt;
  final DateTime? disputeEndsAt;
  final DateTime? finalizedAt;
  final int? eligibleCount;
  final int? turnout;
  final int? validVotes;
  final int? abstentions;

  String get levelLabel => electionLevels[level] ?? level;
  String get statusLabel => electionStatusLabels[status] ?? status;
  bool get resultsPublished => status == 'provisional' || status == 'final';
  bool get votingWindowOpen {
    final n = DateTime.now();
    return status == 'voting' && n.isAfter(votingOpensAt) && n.isBefore(votingClosesAt);
  }

  bool get disputeOpen =>
      status == 'provisional' &&
      disputeEndsAt != null &&
      DateTime.now().isBefore(disputeEndsAt!);

  factory Election.fromMap(Map<String, dynamic> m) => Election(
        id: m['id'] as String,
        committeeId: m['committee_id'] as String,
        title: m['title'] as String,
        level: m['level'] as String,
        scopeLabel: m['scope_label'] as String?,
        description: m['description'] as String?,
        status: m['status'] as String,
        applicationsCloseAt: _dt(m['applications_close_at'])!,
        votingOpensAt: _dt(m['voting_opens_at'])!,
        votingClosesAt: _dt(m['voting_closes_at'])!,
        resultsPublishedAt: _dt(m['results_published_at']),
        disputeEndsAt: _dt(m['dispute_ends_at']),
        finalizedAt: _dt(m['finalized_at']),
        eligibleCount: (m['eligible_count'] as num?)?.toInt(),
        turnout: (m['turnout'] as num?)?.toInt(),
        validVotes: (m['valid_votes'] as num?)?.toInt(),
        abstentions: (m['abstentions'] as num?)?.toInt(),
        iAmEligible: (m['i_am_eligible'] as bool?) ?? false,
        iHaveVoted: (m['i_have_voted'] as bool?) ?? false,
        canManage: (m['can_manage'] as bool?) ?? false,
        isChair: (m['is_chair'] as bool?) ?? false,
        canMonitor: (m['can_monitor'] as bool?) ?? false,
      );
}

class ElectionPosition {
  const ElectionPosition({required this.id, required this.title});

  final String id;
  final String title;

  factory ElectionPosition.fromMap(Map<String, dynamic> m) =>
      ElectionPosition(id: m['id'] as String, title: m['title'] as String);
}

class Candidate {
  const Candidate({
    required this.id,
    required this.positionId,
    required this.applicantId,
    required this.fullName,
    required this.photoPath,
    required this.manifesto,
    required this.status,
    required this.isMine,
    this.matricNo,
    this.department,
    this.faculty,
    this.eligibilityInfo,
    this.reviewNote,
    this.inRegister,
  });

  final String id;
  final String positionId;
  final String applicantId;
  final String fullName;
  final String photoPath;
  final String manifesto;
  final String status;
  final bool isMine;
  final String? matricNo;
  final String? department;
  final String? faculty;
  final String? eligibilityInfo;
  final String? reviewNote;
  final bool? inRegister;

  factory Candidate.fromMap(Map<String, dynamic> m) => Candidate(
        id: m['id'] as String,
        positionId: m['position_id'] as String,
        applicantId: m['applicant_id'] as String,
        fullName: m['full_name'] as String,
        matricNo: m['matric_no'] as String?,
        department: m['department'] as String?,
        faculty: m['faculty'] as String?,
        photoPath: m['photo_path'] as String,
        manifesto: m['manifesto'] as String,
        eligibilityInfo: m['eligibility_info'] as String?,
        status: m['status'] as String,
        reviewNote: m['review_note'] as String?,
        isMine: (m['is_mine'] as bool?) ?? false,
        inRegister: m['in_register'] as bool?,
      );
}

class ResultRow {
  const ResultRow({
    required this.positionId,
    required this.positionTitle,
    required this.candidateName,
    required this.votes,
    this.candidateId,
    this.photoPath,
    this.isWinner = false,
    this.isTie = false,
  });

  final String positionId;
  final String positionTitle;
  final String candidateName;
  final int votes;
  final String? candidateId;
  final String? photoPath;
  final bool isWinner;
  final bool isTie;

  factory ResultRow.fromMap(Map<String, dynamic> m) => ResultRow(
        positionId: m['position_id'] as String,
        positionTitle: m['position_title'] as String,
        candidateId: m['candidate_id'] as String?,
        candidateName: m['candidate_name'] as String,
        photoPath: m['photo_path'] as String?,
        votes: (m['votes'] as num).toInt(),
        isWinner: (m['is_winner'] as bool?) ?? false,
        isTie: (m['is_tie'] as bool?) ?? false,
      );
}

class Complaint {
  const Complaint({
    required this.id,
    required this.subject,
    required this.description,
    required this.status,
    required this.createdAt,
    this.complainantName,
    this.evidencePath,
    this.resolutionNote,
  });

  final String id;
  final String subject;
  final String description;
  final String status;
  final DateTime createdAt;
  final String? complainantName;
  final String? evidencePath;
  final String? resolutionNote;

  bool get unresolved => status == 'open' || status == 'investigating';

  factory Complaint.fromMap(Map<String, dynamic> m) => Complaint(
        id: m['id'] as String,
        complainantName: m['complainant_name'] as String?,
        subject: m['subject'] as String,
        description: m['description'] as String,
        evidencePath: m['evidence_path'] as String?,
        status: m['status'] as String,
        resolutionNote: m['resolution_note'] as String?,
        createdAt: _dt(m['created_at'])!,
      );
}

class Committee {
  const Committee({
    required this.id,
    required this.name,
    required this.level,
    this.scopeLabel,
    this.memberCount = 0,
    this.myRole,
  });

  final String id;
  final String name;
  final String level;
  final String? scopeLabel;
  final int memberCount;
  final String? myRole;

  String get levelLabel => electionLevels[level] ?? level;

  factory Committee.fromMap(Map<String, dynamic> m) => Committee(
        id: m['committee_id'] as String,
        name: m['name'] as String,
        level: m['level'] as String,
        scopeLabel: m['scope_label'] as String?,
        memberCount: (m['member_count'] as num?)?.toInt() ?? 0,
        myRole: m['my_role'] as String?,
      );
}

class CommitteeMember {
  const CommitteeMember({required this.userId, required this.name, required this.role});

  final String userId;
  final String name;
  final String role;

  factory CommitteeMember.fromMap(Map<String, dynamic> m) => CommitteeMember(
        userId: m['user_id'] as String,
        name: m['full_name'] as String,
        role: m['role'] as String,
      );
}

class RegisterEntry {
  const RegisterEntry({
    required this.id,
    required this.matric,
    required this.source,
    required this.status,
    required this.hasAccount,
    this.fullName,
    this.accountName,
  });

  final String id;
  final String matric;
  final String source;
  final String status;
  final bool hasAccount;
  final String? fullName;
  final String? accountName;

  factory RegisterEntry.fromMap(Map<String, dynamic> m) => RegisterEntry(
        id: m['id'] as String,
        matric: m['matric_display'] as String,
        fullName: m['full_name'] as String?,
        source: m['source'] as String,
        status: m['status'] as String,
        accountName: m['account_name'] as String?,
        hasAccount: (m['has_account'] as bool?) ?? false,
      );
}

class ElectionStats {
  const ElectionStats({
    required this.eligible,
    required this.voters,
    required this.pending,
    required this.approved,
    required this.openComplaints,
  });

  final int eligible;
  final int voters;
  final int pending;
  final int approved;
  final int openComplaints;

  factory ElectionStats.fromMap(Map<String, dynamic> m) => ElectionStats(
        eligible: (m['eligible_count'] as num).toInt(),
        voters: (m['voters_count'] as num).toInt(),
        pending: (m['pending_candidates'] as num).toInt(),
        approved: (m['approved_candidates'] as num).toInt(),
        openComplaints: (m['open_complaints'] as num).toInt(),
      );
}

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.createdAt,
    required this.hash,
    this.actorName,
    this.details,
  });

  final int id;
  final String action;
  final DateTime createdAt;
  final String hash;
  final String? actorName;
  final Map<String, dynamic>? details;

  factory AuditEntry.fromMap(Map<String, dynamic> m) => AuditEntry(
        id: (m['id'] as num).toInt(),
        action: m['action'] as String,
        createdAt: _dt(m['created_at'])!,
        hash: m['hash'] as String,
        actorName: m['actor_name'] as String?,
        details: m['details'] == null ? null : Map<String, dynamic>.from(m['details'] as Map),
      );
}

class Representative {
  const Representative({
    required this.id,
    required this.userId,
    required this.fullName,
    required this.positionTitle,
    required this.level,
    required this.termStart,
    this.scopeLabel,
    this.photoPath,
    this.manifesto,
  });

  final String id;
  final String userId;
  final String fullName;
  final String positionTitle;
  final String level;
  final DateTime termStart;
  final String? scopeLabel;
  final String? photoPath;
  final String? manifesto;

  factory Representative.fromMap(Map<String, dynamic> m) => Representative(
        id: m['id'] as String,
        userId: m['user_id'] as String,
        fullName: m['full_name'] as String,
        positionTitle: m['position_title'] as String,
        level: m['level'] as String,
        scopeLabel: m['scope_label'] as String?,
        photoPath: m['photo_path'] as String?,
        manifesto: m['manifesto'] as String?,
        termStart: _dt(m['term_start'])!,
      );
}

class RepUpdate {
  const RepUpdate({required this.id, required this.body, required this.createdAt});

  final String id;
  final String body;
  final DateTime createdAt;

  factory RepUpdate.fromMap(Map<String, dynamic> m) => RepUpdate(
        id: m['id'] as String,
        body: m['body'] as String,
        createdAt: _dt(m['created_at'])!,
      );
}
