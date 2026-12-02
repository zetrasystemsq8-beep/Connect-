import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/supabase_providers.dart';
import '../../auth/data/auth_repository.dart';
import '../../notifications/notifications.dart';
import 'messaging_models.dart';

const chatBucket = 'connect-chat';

List<Map<String, dynamic>> _rows(dynamic res) =>
    (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

class MessagingRepository {
  MessagingRepository(this._c);

  final SupabaseClient _c;

  String get myId => _c.auth.currentUser!.id;

  Future<List<ConversationSummary>> conversations() async {
    final res = await _c.rpc('connect_my_conversations');
    return _rows(res).map(ConversationSummary.fromMap).toList();
  }

  Future<List<ChatMessage>> messages(String cid,
      {int limit = 50, DateTime? before}) async {
    var q = _c.from('connect_messages').select().eq('conversation_id', cid);
    if (before != null) q = q.lt('created_at', before.toUtc().toIso8601String());
    final rows = await q.order('created_at', ascending: false).limit(limit);
    return rows.map<ChatMessage>(ChatMessage.fromMap).toList().reversed.toList();
  }

  Future<ChatMessage> sendMessage(
    String cid, {
    String? body,
    String? attachmentPath,
    String? attachmentName,
    String? attachmentType,
    int? attachmentSize,
  }) async {
    final row = await _c
        .from('connect_messages')
        .insert({
          'conversation_id': cid,
          'sender_id': myId,
          'body': (body == null || body.trim().isEmpty) ? null : body.trim(),
          'attachment_path': attachmentPath,
          'attachment_name': attachmentName,
          'attachment_type': attachmentType,
          'attachment_size': attachmentSize,
        })
        .select()
        .single();
    return ChatMessage.fromMap(row);
  }

  Future<String> uploadAttachment(String cid, String localPath, String name) async {
    final bytes = await File(localPath).readAsBytes();
    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = '$cid/${myId}_${DateTime.now().millisecondsSinceEpoch}_$safe';
    await _c.storage.from(chatBucket).uploadBinary(path, bytes);
    return path;
  }

  Future<String> signedUrl(String path) =>
      _c.storage.from(chatBucket).createSignedUrl(path, 3600);

  Future<void> markRead(String cid) async {
    await _c.rpc('connect_mark_read', params: {'p_conversation': cid});
  }

  Future<String> startDirect(String userId) async {
    final res = await _c.rpc('connect_start_direct', params: {'p_other': userId});
    return res as String;
  }

  Future<String> createGroup(String title, List<String> memberIds) async {
    final res = await _c.rpc('connect_create_group',
        params: {'p_title': title, 'p_members': memberIds});
    return res as String;
  }

  Future<List<Person>> searchPeople(String q) async {
    final res = await _c.rpc('connect_search_people', params: {'p_query': q});
    return _rows(res).map(Person.fromMap).toList();
  }

  Future<List<ChatMember>> members(String cid) async {
    final res = await _c.rpc('connect_conversation_members',
        params: {'p_conversation': cid});
    return _rows(res).map(ChatMember.fromMap).toList();
  }

  Future<void> leave(String cid) async {
    await _c.rpc('connect_leave_conversation', params: {'p_conversation': cid});
  }

  Future<void> setBlocked(String userId, bool blocked) async {
    await _c.rpc('connect_block_user',
        params: {'p_user': userId, 'p_block': blocked});
  }
}

final messagingRepositoryProvider = Provider<MessagingRepository>(
  (ref) => MessagingRepository(ref.watch(supabaseClientProvider)),
);

final conversationsProvider = FutureProvider<List<ConversationSummary>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <ConversationSummary>[];
  return ref.watch(messagingRepositoryProvider).conversations();
});

final unreadMessagesProvider = Provider<int>((ref) {
  final list = ref.watch(conversationsProvider).valueOrNull ?? const [];
  return list.fold<int>(0, (sum, c) => sum + c.unread);
});

final chatMembersProvider =
    FutureProvider.autoDispose.family<List<ChatMember>, String>(
  (ref, cid) => ref.watch(messagingRepositoryProvider).members(cid),
);

final attachmentUrlProvider = FutureProvider.family<String, String>(
  (ref, path) => ref.watch(messagingRepositoryProvider).signedUrl(path),
);

/// Keeps the app live: new messages refresh the inbox, new notifications
/// refresh the bell. Watched once from the main shell.
final realtimeProvider = Provider<void>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return;
  final client = ref.watch(supabaseClientProvider);
  final channel = client
      .channel('connect-live-$uid')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'connect_messages',
        callback: (_) => ref.invalidate(conversationsProvider),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'connect_notifications',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: uid,
        ),
        callback: (_) => ref.invalidate(notificationsProvider),
      )
      .subscribe();
  ref.onDispose(() => client.removeChannel(channel));
});
