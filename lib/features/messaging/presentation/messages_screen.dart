import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/design_kit.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/user_avatar.dart';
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
    final all = convs.valueOrNull ?? const <ConversationSummary>[];
    final unread = all.fold<int>(0, (a, c) => a + c.unread);
    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/home/messages/new'),
        icon: const Icon(Icons.edit_rounded),
        label: const Text('New chat'),
      ),
      body: Column(
        children: [
          ScreenHero(
            compact: true,
            leading: HeroAction(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => context.pop()),
            title: 'Messages',
            subtitle: all.isEmpty
                ? 'Chat with course mates and groups'
                : '${all.length} conversation${all.length == 1 ? '' : 's'}${unread > 0 ? '  ·  $unread unread' : ''}',
            bottom: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search conversations',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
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
                loading: () => const ListSkeleton(count: 6),
                error: (e, _) => ListView(children: [
                  SizedBox(
                    height: 380,
                    child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(conversationsProvider)),
                  ),
                ]),
                data: (all) {
                  final list = _q.isEmpty ? all : all.where((c) => c.title.toLowerCase().contains(_q)).toList();
                  if (list.isEmpty) {
                    return ListView(children: [
                      SizedBox(
                        height: 380,
                        child: EmptyState(
                          icon: Icons.chat_bubble_rounded,
                          title: all.isEmpty ? 'No conversations yet' : 'No matches',
                          message: all.isEmpty
                              ? 'Start a chat with a course mate or create a group.'
                              : 'Try a different name.',
                          actionLabel: all.isEmpty ? 'Start a chat' : null,
                          onAction: all.isEmpty ? () => context.push('/home/messages/new') : null,
                        ),
                      ),
                    ]);
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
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
    return Container(
      decoration: BoxDecoration(
        color: unread ? const Color(0xFFF3FBF7) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: unread ? const Color(0x4D008751) : const Color(0x99E4E7EC)),
        boxShadow: AppShadows.soft,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => context.push('/chat/${item.id}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              item.isGroup
                  ? Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(gradient: Accent.purple.gradient, borderRadius: BorderRadius.circular(18)),
                      child: const Icon(Icons.groups_rounded, color: Colors.white, size: 28),
                    )
                  : Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(shape: BoxShape.circle, gradient: unread ? AppColors.heroGradient : null),
                      child: Container(
                        padding: const EdgeInsets.all(unread ? 2 : 0),
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                        child: UserAvatar(name: item.title, path: item.otherAvatar, radius: 25),
                      ),
                    ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 15.5, fontWeight: unread ? FontWeight.w800 : FontWeight.w700)),
                    ),
                    if (item.lastAt != null)
                      Text(timeAgo(item.lastAt!),
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: unread ? FontWeight.w800 : FontWeight.w500,
                              color: unread ? AppColors.primary : AppColors.textSecondary)),
                  ]),
                  const SizedBox(height: 4),
                  Row(children: [
                    Expanded(
                      child: Text(
                        item.lastBody ?? 'No messages yet',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: unread ? AppColors.textPrimary : AppColors.textSecondary,
                          fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (unread)
                      Container(
                        margin: const EdgeInsets.only(left: 8),
                        constraints: const BoxConstraints(minWidth: 22),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(gradient: AppColors.buttonGradient, borderRadius: BorderRadius.circular(12)),
                        child: Text('${item.unread}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
                      ),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
