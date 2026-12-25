import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../auth/data/auth_repository.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.isRead,
    required this.createdAt,
    this.body,
    this.link,
  });

  final String id;
  final String kind;
  final String title;
  final bool isRead;
  final DateTime createdAt;
  final String? body;
  final String? link;

  IconData get icon {
    switch (kind) {
      case 'comment':
        return Icons.chat_bubble_outline_rounded;
      case 'announcement':
        return Icons.campaign_outlined;
      case 'material':
        return Icons.folder_copy_outlined;
      case 'reminder':
        return Icons.alarm_rounded;
      case 'creator':
        return Icons.auto_awesome_rounded;
      case 'election':
        return Icons.how_to_vote_outlined;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  factory AppNotification.fromMap(Map<String, dynamic> m) => AppNotification(
        id: m['id'] as String,
        kind: m['kind'] as String,
        title: m['title'] as String,
        body: m['body'] as String?,
        link: m['link'] as String?,
        isRead: (m['is_read'] as bool?) ?? false,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      );
}

class NotificationsRepository {
  NotificationsRepository(this._c);

  final SupabaseClient _c;

  Future<List<AppNotification>> list() async {
    final uid = _c.auth.currentUser!.id;
    final rows = await _c
        .from('connect_notifications')
        .select()
        .eq('user_id', uid)
        .order('created_at', ascending: false)
        .limit(60);
    return rows.map<AppNotification>(AppNotification.fromMap).toList();
  }

  Future<void> markRead(String id) async {
    await _c.from('connect_notifications').update({'is_read': true}).eq('id', id);
  }

  Future<void> markAllRead() async {
    final uid = _c.auth.currentUser!.id;
    await _c
        .from('connect_notifications')
        .update({'is_read': true})
        .eq('user_id', uid)
        .eq('is_read', false);
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.watch(supabaseClientProvider)),
);

final notificationsProvider = FutureProvider<List<AppNotification>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <AppNotification>[];
  return ref.watch(notificationsRepositoryProvider).list();
});

final unreadNotificationsProvider = Provider<int>((ref) {
  final list = ref.watch(notificationsProvider).valueOrNull ?? const [];
  return list.where((n) => !n.isRead).length;
});

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(notificationsProvider);
    final unread = ref.watch(unreadNotificationsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: () async {
                await ref.read(notificationsRepositoryProvider).markAllRead();
                ref.invalidate(notificationsProvider);
              },
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref.invalidate(notificationsProvider);
          try {
            await ref.read(notificationsProvider.future);
          } catch (_) {}
        },
        child: items.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [
            SizedBox(
              height: 420,
              child: ErrorState(
                message: friendlyError(e),
                onRetry: () => ref.invalidate(notificationsProvider),
              ),
            ),
          ]),
          data: (list) {
            if (list.isEmpty) {
              return ListView(children: const [
                SizedBox(
                  height: 420,
                  child: EmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: 'No notifications yet',
                    message: 'Comments on your posts, announcements and upload reviews will show up here.',
                  ),
                ),
              ]);
            }
            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _NotificationTile(item: list[i]),
            );
          },
        ),
      ),
    );
  }
}

class _NotificationTile extends ConsumerWidget {
  const _NotificationTile({required this.item});

  final AppNotification item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      color: item.isRead ? Colors.white : AppColors.surfaceGreen,
      onTap: () async {
        if (!item.isRead) {
          try {
            await ref.read(notificationsRepositoryProvider).markRead(item.id);
            ref.invalidate(notificationsProvider);
          } catch (_) {}
        }
        final target = item.link ?? (item.kind == 'creator' ? '/creator' : null);
        if (target != null && context.mounted) context.push(target);
//        if (item.link != null && context.mounted) context.push(item.link!);
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(item.icon, size: 20, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title,
                    style: TextStyle(
                        fontWeight:
                            item.isRead ? FontWeight.w600 : FontWeight.w800)),
                if (item.body != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(item.body!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.textSecondary)),
                  ),
                const SizedBox(height: 4),
                Text(timeAgo(item.createdAt),
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          if (!item.isRead)
            Container(
              width: 10,
              height: 10,
              margin: const EdgeInsets.only(top: 6),
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }
}
