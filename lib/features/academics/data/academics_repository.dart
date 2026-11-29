import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/supabase_providers.dart';
import '../../../core/utils/format.dart';
import '../../auth/data/auth_repository.dart';
import 'academics_models.dart';

const materialsBucket = 'connect-materials';

class AcademicsRepository {
  AcademicsRepository(this._c);

  final SupabaseClient _c;

  String get _uid => _c.auth.currentUser!.id;

  // ---- courses ----
  Future<List<Course>> courses() async {
    final rows = await _c
        .from('connect_student_courses')
        .select()
        .eq('user_id', _uid)
        .order('session', ascending: false)
        .order('semester')
        .order('code');
    return rows.map<Course>(Course.fromMap).toList();
  }

  Future<void> saveCourse(Course c) async {
    if (c.id == null) {
      await _c.from('connect_student_courses').insert({
        ...c.toMap(),
        'user_id': _uid,
      });
    } else {
      await _c
          .from('connect_student_courses')
          .update(c.toMap())
          .eq('id', c.id!)
          .eq('user_id', _uid);
    }
  }

  Future<void> deleteCourse(String id) async {
    await _c
        .from('connect_student_courses')
        .delete()
        .eq('id', id)
        .eq('user_id', _uid);
  }

  // ---- timetable ----
  Future<List<TimetableEntry>> timetable() async {
    final rows = await _c
        .from('connect_timetable_entries')
        .select()
        .eq('user_id', _uid)
        .order('day_of_week')
        .order('start_time');
    return rows.map<TimetableEntry>(TimetableEntry.fromMap).toList();
  }

  Future<void> saveTimetableEntry(TimetableEntry e) async {
    if (e.id == null) {
      await _c
          .from('connect_timetable_entries')
          .insert({...e.toMap(), 'user_id': _uid});
    } else {
      await _c
          .from('connect_timetable_entries')
          .update(e.toMap())
          .eq('id', e.id!)
          .eq('user_id', _uid);
    }
  }

  Future<void> deleteTimetableEntry(String id) async {
    await _c
        .from('connect_timetable_entries')
        .delete()
        .eq('id', id)
        .eq('user_id', _uid);
  }

  // ---- assignments ----
  Future<List<Assignment>> assignments() async {
    final rows = await _c
        .from('connect_assignments')
        .select()
        .eq('user_id', _uid)
        .order('due_at');
    return rows.map<Assignment>(Assignment.fromMap).toList();
  }

  Future<void> saveAssignment(Assignment a) async {
    if (a.id == null) {
      await _c.from('connect_assignments').insert({...a.toMap(), 'user_id': _uid});
    } else {
      await _c
          .from('connect_assignments')
          .update(a.toMap())
          .eq('id', a.id!)
          .eq('user_id', _uid);
    }
  }

  Future<void> setAssignmentDone(String id, bool done) async {
    await _c
        .from('connect_assignments')
        .update({'is_done': done})
        .eq('id', id)
        .eq('user_id', _uid);
  }

  Future<void> deleteAssignment(String id) async {
    await _c
        .from('connect_assignments')
        .delete()
        .eq('id', id)
        .eq('user_id', _uid);
  }

  // ---- library ----
  Future<Set<String>> savedIds() async {
    final rows = await _c
        .from('connect_saved_materials')
        .select('material_id')
        .eq('user_id', _uid);
    return rows.map<String>((r) => r['material_id'] as String).toSet();
  }

  Future<List<StudyMaterial>> materials(LibraryQuery q) async {
    var query = _c.from('connect_materials').select().eq('status', 'approved');
    if (q.kind != null) query = query.eq('kind', q.kind!);
    if (q.level != null) query = query.eq('level', q.level!);
    if (q.semester != null) query = query.eq('semester', q.semester!);
    final s = q.search.trim().replaceAll(RegExp(r'[,()%*\\]'), ' ');
    if (s.isNotEmpty) {
      query = query.or('title.ilike.%$s%,course_code.ilike.%$s%');
    }
    if (q.savedOnly) {
      final ids = (await savedIds()).toList();
      if (ids.isEmpty) return [];
      query = query.inFilter('id', ids);
    }
    final rows = await query.order('created_at', ascending: false).limit(100);
    return rows.map<StudyMaterial>(StudyMaterial.fromMap).toList();
  }

  Future<void> setSaved(String materialId, bool saved) async {
    if (saved) {
      await _c.from('connect_saved_materials').upsert(
        {'user_id': _uid, 'material_id': materialId},
        onConflict: 'user_id,material_id',
      );
    } else {
      await _c
          .from('connect_saved_materials')
          .delete()
          .eq('user_id', _uid)
          .eq('material_id', materialId);
    }
  }

  Future<int> myPendingUploads() async {
    final rows = await _c
        .from('connect_materials')
        .select('id')
        .eq('uploader_id', _uid)
        .eq('status', 'pending');
    return rows.length;
  }

  Future<String> signedUrl(String path) =>
      _c.storage.from(materialsBucket).createSignedUrl(path, 3600);

  Future<void> uploadMaterial({
    required String kind,
    required String title,
    required String courseCode,
    required String localPath,
    required String fileName,
    required int fileSize,
    required String mimeType,
    int? level,
    String? semester,
    int? examYear,
    String? department,
  }) async {
    final bytes = await File(localPath).readAsBytes();
    final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final storagePath = '$_uid/${DateTime.now().millisecondsSinceEpoch}_$safe';

    await _c.storage.from(materialsBucket).uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: mimeType),
        );
    try {
      await _c.from('connect_materials').insert({
        'uploader_id': _uid,
        'kind': kind,
        'title': title.trim(),
        'course_code': normalizeCode(courseCode),
        'department': (department == null || department.trim().isEmpty)
            ? null
            : department.trim(),
        'level': level,
        'semester': semester,
        'exam_year': examYear,
        'file_path': storagePath,
        'file_name': fileName,
        'file_size': fileSize,
        'mime_type': mimeType,
      });
    } catch (e) {
      await _c.storage.from(materialsBucket).remove([storagePath]);
      rethrow;
    }
  }
}

final academicsRepositoryProvider = Provider<AcademicsRepository>(
  (ref) => AcademicsRepository(ref.watch(supabaseClientProvider)),
);

final myCoursesProvider = FutureProvider<List<Course>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <Course>[];
  return ref.watch(academicsRepositoryProvider).courses();
});

final timetableProvider = FutureProvider<List<TimetableEntry>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <TimetableEntry>[];
  return ref.watch(academicsRepositoryProvider).timetable();
});

final assignmentsProvider = FutureProvider<List<Assignment>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <Assignment>[];
  return ref.watch(academicsRepositoryProvider).assignments();
});

final libraryProvider = FutureProvider.autoDispose
    .family<List<StudyMaterial>, LibraryQuery>(
  (ref, q) => ref.watch(academicsRepositoryProvider).materials(q),
);

final savedIdsProvider = FutureProvider<Set<String>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <String>{};
  return ref.watch(academicsRepositoryProvider).savedIds();
});

final pendingUploadsProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(academicsRepositoryProvider).myPendingUploads(),
);
