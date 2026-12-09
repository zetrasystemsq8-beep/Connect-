import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/supabase_providers.dart';
import '../../academics/data/academics_models.dart';
import '../../academics/data/academics_repository.dart';
import '../../auth/data/auth_repository.dart';
import 'community_models.dart';

List<Map<String, dynamic>> _rows(dynamic res) => (res as List)
    .map((e) => Map<String, dynamic>.from(e as Map))
    .toList();

class CommunityRepository {
  CommunityRepository(this._c);

  final SupabaseClient _c;

  Future<List<Community>> myCommunities() async {
    final res = await _c.rpc('connect_my_communities');
    return _rows(res).map(Community.fromMap).toList();
  }

  Future<List<Post>> feed(String communityId, String search) async {
    final res = await _c.rpc('connect_feed', params: {
      'p_community': communityId,
      'p_search': search.trim().isEmpty ? null : search.trim(),
      'p_limit': 50,
    });
    return _rows(res).map(Post.fromMap).toList();
  }

  Future<Post?> post(String postId) async {
    final res = await _c.rpc('connect_feed', params: {'p_post': postId});
    final list = _rows(res);
    return list.isEmpty ? null : Post.fromMap(list.first);
  }

  Future<void> createPost({
    required String communityId,
    required String kind,
    required String body,
    required bool anonymous,
    String? imagePath,
    List<String>? pollOptions,
  }) async {
    await _c.rpc('connect_create_post', params: {
      'p_community': communityId,
      'p_kind': kind,
      'p_body': body,
      'p_anonymous': anonymous,
      'p_image_path': imagePath,
      'p_poll_options': pollOptions,
    });
  }

  String postImageUrl(String path) => _c.storage.from('connect-posts').getPublicUrl(path);

  Future<String> uploadPostImage(String localPath) async {
    final uid = _c.auth.currentUser!.id;
    final bytes = await File(localPath).readAsBytes();
    final ext = localPath.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _c.storage.from('connect-posts').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: ext == 'png' ? 'image/png' : 'image/jpeg'),
        );
    return path;
  }

  Future<List<PollOption>> poll(String postId) async {
    final res = await _c.rpc('connect_poll_get', params: {'p_post': postId});
    return _rows(res).map(PollOption.fromMap).toList();
  }

  Future<void> pollVote(String optionId) async {
    await _c.rpc('connect_poll_vote', params: {'p_option': optionId});
  }

  Future<List<Post>> trending() async {
    final res = await _c.rpc('connect_trending', params: {'p_limit': 5});
    return _rows(res).map(Post.fromMap).toList();
  }

  Future<void> deletePost(String id) async {
    await _c.rpc('connect_delete_post', params: {'p_post': id});
  }

  Future<void> setPinned(String id, bool pinned) async {
    await _c.rpc('connect_set_pinned', params: {'p_post': id, 'p_pinned': pinned});
  }

  Future<bool> toggleLike(String id) async {
    final res = await _c.rpc('connect_toggle_like', params: {'p_post': id});
    return res == true;
  }

  Future<List<PostComment>> comments(String postId) async {
    final res = await _c.rpc('connect_post_comments', params: {'p_post': postId});
    return _rows(res).map(PostComment.fromMap).toList();
  }

  Future<void> addComment(String postId, String body) async {
    await _c.rpc('connect_add_comment', params: {'p_post': postId, 'p_body': body});
  }

  Future<void> deleteComment(String id) async {
    await _c.rpc('connect_delete_comment', params: {'p_comment': id});
  }

  Future<void> report({
    required String type,
    required String targetId,
    required String reason,
    String? details,
  }) async {
    await _c.rpc('connect_submit_report', params: {
      'p_type': type,
      'p_target': targetId,
      'p_reason': reason,
      'p_details': details,
    });
  }

  // ---- moderation ----
  Future<Set<String>> myRoles() async {
    final uid = _c.auth.currentUser?.id;
    if (uid == null) return <String>{};
    final rows =
        await _c.from('connect_user_roles').select('role').eq('user_id', uid);
    return rows.map<String>((r) => r['role'] as String).toSet();
  }

  Future<List<ReportItem>> openReports() async {
    final res = await _c.rpc('connect_open_reports');
    return _rows(res).map(ReportItem.fromMap).toList();
  }

  Future<void> resolveReport(String id, String action) async {
    await _c.rpc('connect_resolve_report', params: {'p_report': id, 'p_action': action});
  }

  Future<List<StudyMaterial>> pendingMaterials() async {
    final res = await _c.rpc('connect_pending_materials');
    return _rows(res).map(StudyMaterial.fromMap).toList();
  }

  Future<void> reviewMaterial(String id, bool approve) async {
    await _c.rpc('connect_review_material', params: {'p_material': id, 'p_approve': approve});
  }
}

final communityRepositoryProvider = Provider<CommunityRepository>(
  (ref) => CommunityRepository(ref.watch(supabaseClientProvider)),
);

/// Joins and returns the communities the student belongs to. Re-runs when
/// the student's courses change.
final myCommunitiesProvider = FutureProvider<List<Community>>((ref) async {
  if (ref.watch(currentUserIdProvider) == null) return <Community>[];
  try {
    await ref.watch(myCoursesProvider.future);
  } catch (_) {}
  return ref.watch(communityRepositoryProvider).myCommunities();
});

final feedProvider =
    FutureProvider.autoDispose.family<List<Post>, FeedQuery>(
  (ref, q) =>
      ref.watch(communityRepositoryProvider).feed(q.communityId, q.search),
);

final pollProvider = FutureProvider.autoDispose.family<List<PollOption>, String>(
  (ref, postId) => ref.watch(communityRepositoryProvider).poll(postId),
);

final trendingProvider = FutureProvider.autoDispose<List<Post>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <Post>[];
  return ref.watch(communityRepositoryProvider).trending();
});

final postProvider = FutureProvider.autoDispose.family<Post?, String>(
  (ref, id) => ref.watch(communityRepositoryProvider).post(id),
);

final commentsProvider =
    FutureProvider.autoDispose.family<List<PostComment>, String>(
  (ref, postId) => ref.watch(communityRepositoryProvider).comments(postId),
);

final rolesProvider = FutureProvider<Set<String>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <String>{};
  return ref.watch(communityRepositoryProvider).myRoles();
});

final isModeratorProvider = Provider<bool>((ref) {
  final roles = ref.watch(rolesProvider).valueOrNull ?? const <String>{};
  return roles.contains('moderator') ||
      roles.contains('admin') ||
      roles.contains('super_admin');
});

final openReportsProvider = FutureProvider.autoDispose<List<ReportItem>>(
  (ref) => ref.watch(communityRepositoryProvider).openReports(),
);

final pendingMaterialsProvider =
    FutureProvider.autoDispose<List<StudyMaterial>>(
  (ref) => ref.watch(communityRepositoryProvider).pendingMaterials(),
);
