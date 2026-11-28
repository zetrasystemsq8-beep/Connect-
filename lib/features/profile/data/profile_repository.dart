import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/supabase_providers.dart';
import '../../auth/data/auth_repository.dart';
import 'student_profile.dart';

class ProfileRepository {
  ProfileRepository(this._client);

  final SupabaseClient _client;

  Future<StudentProfile?> fetchMine() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final row = await _client
        .from('connect_profiles')
        .select('*, connect_faculties(name), connect_departments(name)')
        .eq('id', user.id)
        .maybeSingle();
    if (row == null) return null;
    return StudentProfile.fromMap(row, email: user.email ?? '');
  }

  Future<void> updateMine({
    required String fullName,
    required String phone,
    required int level,
    required String session,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw AuthException('Not signed in');
    await _client.from('connect_profiles').update({
      'full_name': fullName.trim(),
      'phone': phone.trim().isEmpty ? null : phone.trim(),
      'current_level': level,
      'academic_session': session.trim(),
    }).eq('id', user.id);
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(supabaseClientProvider)),
);

final profileProvider = FutureProvider<StudentProfile?>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return null;
  return ref.watch(profileRepositoryProvider).fetchMine();
});
