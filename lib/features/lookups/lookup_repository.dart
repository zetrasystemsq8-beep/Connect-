import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_providers.dart';
import 'lookup_item.dart';

/// Reads configurable lists (faculties, departments, sessions) from Supabase.
class LookupRepository {
  LookupRepository(this._client);

  final SupabaseClient _client;

  Future<List<LookupItem>> faculties() async {
    final rows = await _client
        .from('connect_faculties')
        .select('id,name')
        .eq('is_active', true)
        .order('name');
    return rows
        .map<LookupItem>(
          (r) => LookupItem(id: r['id'] as String, name: r['name'] as String),
        )
        .toList();
  }

  Future<List<LookupItem>> departments(String facultyId) async {
    final rows = await _client
        .from('connect_departments')
        .select('id,name')
        .eq('faculty_id', facultyId)
        .eq('is_active', true)
        .order('name');
    return rows
        .map<LookupItem>(
          (r) => LookupItem(id: r['id'] as String, name: r['name'] as String),
        )
        .toList();
  }

  Future<List<LookupItem>> sessions() async {
    final rows = await _client
        .from('connect_academic_sessions')
        .select('id,name,is_current')
        .order('name', ascending: false);
    return rows
        .map<LookupItem>(
          (r) => LookupItem(
            id: r['id'] as String,
            name: r['name'] as String,
            isCurrent: (r['is_current'] as bool?) ?? false,
          ),
        )
        .toList();
  }
}

final lookupRepositoryProvider = Provider<LookupRepository>(
  (ref) => LookupRepository(ref.watch(supabaseClientProvider)),
);

final facultiesProvider = FutureProvider<List<LookupItem>>(
  (ref) => ref.watch(lookupRepositoryProvider).faculties(),
);

final departmentsProvider =
    FutureProvider.family<List<LookupItem>, String>(
  (ref, facultyId) =>
      ref.watch(lookupRepositoryProvider).departments(facultyId),
);

final sessionsProvider = FutureProvider<List<LookupItem>>(
  (ref) => ref.watch(lookupRepositoryProvider).sessions(),
);
