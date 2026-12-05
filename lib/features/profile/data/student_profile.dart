class StudentProfile {
  const StudentProfile({
    required this.id,
    required this.connectId,
    required this.fullName,
    required this.matricNo,
    required this.email,
    required this.currentLevel,
    required this.academicSession,
    this.phone,
    this.facultyName,
    this.departmentName,
    this.avatarUrl,
    this.accountStatus = 'active',
  });

  final String id;
  final String connectId;
  final String fullName;
  final String matricNo;
  final String email;
  final int currentLevel;
  final String academicSession;
  final String? phone;
  final String? facultyName;
  final String? departmentName;
  final String? avatarUrl;
  final String accountStatus;

  String get firstName {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.isEmpty ? fullName : parts.first;
  }

  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  String get levelLabel => '$currentLevel Level';

  factory StudentProfile.fromMap(Map<String, dynamic> map,
      {required String email}) {
    final faculty = map['connect_faculties'] as Map<String, dynamic>?;
    final department = map['connect_departments'] as Map<String, dynamic>?;
    return StudentProfile(
      id: map['id'] as String,
      connectId: map['connect_id'] as String,
      fullName: map['full_name'] as String,
      matricNo: map['matric_no'] as String,
      email: email,
      phone: map['phone'] as String?,
      currentLevel: (map['current_level'] as num).toInt(),
      academicSession: map['academic_session'] as String,
      avatarUrl: map['avatar_url'] as String?,
      accountStatus: (map['account_status'] as String?) ?? 'active',
      facultyName:
          (faculty?['name'] as String?) ?? (map['faculty_other'] as String?),
      departmentName: (department?['name'] as String?) ??
          (map['department_other'] as String?),
    );
  }
}
