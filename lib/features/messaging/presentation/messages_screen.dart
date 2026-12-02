import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../data/messaging_models.dart';
import '../data/messaging_repository.dart';

class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final convs = ref.watch(conversationsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/home/messages/new'),
        icon: const Icon(Icons.edit_rounded),
        label: const Text('New chat'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Search conversations',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                ref.invalidate(conversationsProvider);
                try {
                  await ref.read(conversationsProvider.future);
                } catch (_) {}
              },
              child: convs.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ListView(children: [
                  SizedBox(
                    height: 380,
                    child: ErrorState(
                      message: friendlyError(e),
                      onRetry: () => ref.invalidate(conversationsProvider),
                    ),
                  ),
                ]),
                data: (all) {
                  final list = _q.isEmpty
                      ? all
                      : all.where((c) => c.title.toLowerCase().contains(_q)).toList();
                  if (list.isEmpty) {
                    return ListView(children: [
                      SizedBox(
                        height: 380,
                        child: EmptyState(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: all.isEmpty ? 'No conversations yet' : 'No matches',
                          message: all.isEmpty
                              ? 'Start a chat with a course mate or create a group.'
                              : 'Try a different name.',
                          actionLabel: all.isEmpty ? 'Start a chat' : null,
                          onAction: all.isEmpty
                              ? () => context.push('/home/messages/new')
                              : null,
                        ),
                      ),
                    ]);
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: list.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, indent: 80),
                    itemBuilder: (_, i) => _ConversationTile(item: list[i]),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.item});

  final ConversationSummary item;

  @override
  Widget build(BuildContext context) {
    final unread = item.unread > 0;
    return ListTile(
      onTap: () => context.push('/chat/${item.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: CircleAvatar(
        radius: 26,
        backgroundColor: AppColors.surfaceGreen,
        child: item.isGroup
            ? const Icon(Icons.groups_rounded, color: AppColors.primary)
            : Text(
                item.title.isEmpty ? '?' : item.title[0].toUpperCase(),
                style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: AppColors.primaryDark),
              ),
      ),
      title: Text(item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontWeight: unread ? FontWeight.w800 : FontWeight.w600)),
      subtitle: Text(
        item.lastBody ?? 'No messages yet',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: unread ? AppColors.textPrimary : AppColors.textSecondary,
          fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (item.lastAt != null)
            Text(timeAgo(item.lastAt!),
                style: TextStyle(
                    fontSize: 12,
                    color: unread ? AppColors.primary : AppColors.textSecondary)),
          if (unread)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('${item.unread}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }
}
