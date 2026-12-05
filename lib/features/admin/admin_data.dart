import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_providers.dart';

class AdminStats {
  const AdminStats(this.m);

  final Map<String, dynamic> m;

  int get(String k) => (m[k] as num?)?.toInt() ?? 0;

  factory AdminStats.fromMap(Map<String, dynamic> m) => AdminStats(m);
}

class AdminStudent {
  const AdminStudent({
    required this.userId,
    required this.fullName,
    required this.matricNo,
    required this.email,
    required this.level,
    required this.status,
    required this.roles,
    this.department,
  });

  final String userId;
  final String fullName;
  final String matricNo;
  final String email;
  final int level;
  final String status;
  final List<String> roles;
  final String? department;

  bool get suspended => status == 'suspended';

  factory AdminStudent.fromMap(Map<String, dynamic> m) => AdminStudent(
        userId: m['user_id'] as String,
        fullName: m['full_name'] as String,
        matricNo: m['matric_no'] as String,
        email: (m['email'] as String?) ?? '',
        department: m['department'] as String?,
        level: (m['level'] as num).toInt(),
        status: m['status'] as String,
        roles: ((m['roles'] as List?) ?? const []).map((e) => e as String).toList(),
      );
}

class AdminLogEntry {
  const AdminLogEntry({
    required this.action,
    required this.createdAt,
    this.actor,
    this.target,
    this.details,
  });

  final String action;
  final DateTime createdAt;
  final String? actor;
  final String? target;
  final Map<String, dynamic>? details;

  factory AdminLogEntry.fromMap(Map<String, dynamic> m) => AdminLogEntry(
        action: m['action'] as String,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        actor: m['actor_name'] as String?,
        target: m['target_name'] as String?,
        details: m['details'] == null ? null : Map<String, dynamic>.from(m['details'] as Map),
      );
}

class ListRow {
  const ListRow({required this.id, required this.name, required this.active, this.extra});

  final String id;
  final String name;
  final bool active;
  final String? extra;
}

List<Map<String, dynamic>> _rows(dynamic res) =>
    (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

class AdminRepository {
  AdminRepository(this._c);

  final SupabaseClient _c;

  Future<AdminStats> stats() async =>
      AdminStats.fromMap(_rows(await _c.rpc('connect_admin_stats')).first);

  Future<List<AdminStudent>> students(String q) async => _rows(
          await _c.rpc('connect_admin_search_students', params: {'p_query': q}))
      .map(AdminStudent.fromMap)
      .toList();

  Future<void> setSuspended(String user, bool suspended, String? reason) async {
    await _c.rpc('connect_admin_set_suspended',
        params: {'p_user': user, 'p_suspended': suspended, 'p_reason': reason});
  }

  Future<void> setRole(String user, String role, bool grant) async {
    await _c.rpc('connect_admin_set_role',
        params: {'p_user': user, 'p_role': role, 'p_grant': grant});
  }

  Future<List<AdminLogEntry>> log() async =>
      _rows(await _c.rpc('connect_admin_log_list')).map(AdminLogEntry.fromMap).toList();

  // ---- academic lists (admins have table access through row-level security) ----
  Future<List<ListRow>> faculties() async {
    final rows = await _c.from('connect_faculties').select('id,name,kind,is_active').order('name');
    return rows
        .map<ListRow>((r) => ListRow(
            id: r['id'] as String,
            name: r['name'] as String,
            active: r['is_active'] as bool,
            extra: r['kind'] as String))
        .toList();
  }

  Future<void> addFaculty(String name, String kind) async {
    await _c.from('connect_faculties').insert({'name': name.trim(), 'kind': kind});
  }

  Future<void> setFacultyActive(String id, bool active) async {
    await _c.from('connect_faculties').update({'is_active': active}).eq('id', id);
  }

  Future<List<ListRow>> departments(String facultyId) async {
    final rows = await _c
        .from('connect_departments')
        .select('id,name,is_active')
        .eq('faculty_id', facultyId)
        .order('name');
    return rows
        .map<ListRow>((r) => ListRow(
            id: r['id'] as String, name: r['name'] as String, active: r['is_active'] as bool))
        .toList();
  }

  Future<void> addDepartment(String facultyId, String name) async {
    await _c.from('connect_departments').insert({'faculty_id': facultyId, 'name': name.trim()});
  }

  Future<void> setDepartmentActive(String id, bool active) async {
    await _c.from('connect_departments').update({'is_active': active}).eq('id', id);
  }

  Future<List<ListRow>> sessions() async {
    final rows = await _c
        .from('connect_academic_sessions')
        .select('id,name,is_current')
        .order('name', ascending: false);
    return rows
        .map<ListRow>((r) => ListRow(
            id: r['id'] as String, name: r['name'] as String, active: r['is_current'] as bool))
        .toList();
  }

  Future<void> addSession(String name, bool current) async {
    if (current) {
      await _c.from('connect_academic_sessions').update({'is_current': false}).eq('is_current', true);
    }
    await _c.from('connect_academic_sessions').insert({'name': name.trim(), 'is_current': current});
  }

  Future<void> makeSessionCurrent(String id) async {
    await _c.from('connect_academic_sessions').update({'is_current': false}).eq('is_current', true);
    await _c.from('connect_academic_sessions').update({'is_current': true}).eq('id', id);
  }
}

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => AdminRepository(ref.watch(supabaseClientProvider)),
);

final adminStatsProvider = FutureProvider.autoDispose<AdminStats>(
  (ref) => ref.watch(adminRepositoryProvider).stats(),
);

final adminStudentsProvider = FutureProvider.autoDispose.family<List<AdminStudent>, String>(
  (ref, q) => ref.watch(adminRepositoryProvider).students(q),
);

final adminLogProvider = FutureProvider.autoDispose<List<AdminLogEntry>>(
  (ref) => ref.watch(adminRepositoryProvider).log(),
);

final adminFacultiesProvider = FutureProvider.autoDispose<List<ListRow>>(
  (ref) => ref.watch(adminRepositoryProvider).faculties(),
);

final adminDepartmentsProvider = FutureProvider.autoDispose.family<List<ListRow>, String>(
  (ref, id) => ref.watch(adminRepositoryProvider).departments(id),
);

final adminSessionsProvider = FutureProvider.autoDispose<List<ListRow>>(
  (ref) => ref.watch(adminRepositoryProvider).sessions(),
);
