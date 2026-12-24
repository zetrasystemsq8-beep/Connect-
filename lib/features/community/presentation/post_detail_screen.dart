import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/user_avatar.dart';
import '../data/community_models.dart';
import '../data/community_repository.dart';
import 'post_card.dart';
import 'report_sheet.dart';

class PostDetailScreen extends ConsumerStatefulWidget {
  const PostDetailScreen({super.key, required this.postId});

  final String postId;

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final _comment = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _send() async {
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(communityRepositoryProvider).addComment(widget.postId, text);
      _comment.clear();
      ref.invalidate(commentsProvider(widget.postId));
      ref.invalidate(postProvider(widget.postId));
      ref.invalidate(feedProvider);
    } catch (e) {
      if (mounted) _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _postAction(String action, Post post) async {
    final repo = ref.read(communityRepositoryProvider);
    try {
      switch (action) {
        case 'report':
          await showReportSheet(context, ref, type: 'post', targetId: post.id);
          return;
        case 'delete':
          final ok = await _confirm('Delete this post?');
          if (ok != true) return;
          await repo.deletePost(post.id);
          ref.invalidate(feedProvider);
          if (mounted) context.pop();
          return;
        case 'pin':
        case 'unpin':
          await repo.setPinned(post.id, action == 'pin');
          ref.invalidate(feedProvider);
          ref.invalidate(postProvider(post.id));
          return;
      }
    } catch (e) {
      if (mounted) _toast(friendlyError(e));
    }
  }

  Future<void> _commentAction(String action, PostComment c) async {
    try {
      if (action == 'report') {
        await showReportSheet(context, ref, type: 'comment', targetId: c.id);
      } else if (action == 'delete') {
        await ref.read(communityRepositoryProvider).deleteComment(c.id);
        ref.invalidate(commentsProvider(widget.postId));
        ref.invalidate(postProvider(widget.postId));
        ref.invalidate(feedProvider);
      }
    } catch (e) {
      if (mounted) _toast(friendlyError(e));
    }
  }

  Future<bool?> _confirm(String title) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Delete',
                  style: TextStyle(color: AppColors.error))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = ref.watch(postProvider(widget.postId));
    final comments = ref.watch(commentsProvider(widget.postId));
    final isMod = ref.watch(isModeratorProvider);
    final roles = ref.watch(rolesProvider).valueOrNull ?? const <String>{};
    final canPin = isMod || roles.contains('course_rep');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Post'),
        actions: [
          if (post.valueOrNull != null)
            PopupMenuButton<String>(
              onSelected: (v) => _postAction(v, post.value!),
              itemBuilder: (_) {
                final p = post.value!;
                return [
                  if (!p.isMine)
                    const PopupMenuItem(value: 'report', child: Text('Report')),
                  if (p.isMine || isMod)
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  if (canPin)
                    PopupMenuItem(
                      value: p.isPinned ? 'unpin' : 'pin',
                      child: Text(p.isPinned ? 'Unpin' : 'Pin to top'),
                    ),
                ];
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: post.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorState(
                message: friendlyError(e),
                onRetry: () => ref.invalidate(postProvider(widget.postId)),
              ),
              data: (p) {
                if (p == null) {
                  return const EmptyState(
                    icon: Icons.visibility_off_outlined,
                    title: 'Post not available',
                    message: 'It may have been removed.',
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: [
                    PostCard(post: p),
                    const SizedBox(height: 18),
                    Row(children: [
                      const Icon(Icons.forum_rounded, size: 20, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text('Comments (${p.commentCount})',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 8),
                    comments.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (e, _) => Text(friendlyError(e)),
                      data: (list) => list.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 14),
                              child: Text('No comments yet. Be the first.',
                                  style: TextStyle(color: AppColors.textSecondary)),
                            )
                          : Column(
                              children: [
                                for (final c in list)
                                  _CommentTile(
                                    comment: c,
                                    canDelete: c.isMine || isMod,
                                    onAction: (a) => _commentAction(a, c),
                                  ),
                              ],
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Color(0x14101828), blurRadius: 16, offset: Offset(0, -4))],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _comment,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: 'Write a comment...',
                        counterText: '',
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.surfaceAlt,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: const BorderSide(color: AppColors.primary, width: 1.4)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _sending ? null : _send,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.buttonGradient),
                      child: _sending
                          ? const Padding(padding: EdgeInsets.all(13), child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                          : const Icon(Icons.send_rounded, color: Colors.white, size: 21),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.canDelete,
    required this.onAction,
  });

  final PostComment comment;
  final bool canDelete;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(name: comment.authorName.isEmpty ? '?' : comment.authorName, path: null, radius: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(6),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                ),
                border: Border.all(color: const Color(0x99E4E7EC)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Flexible(
                            child: Text(comment.authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          ),
                          const SizedBox(width: 8),
                          Text(timeAgo(comment.createdAt),
                              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                        ]),
                        const SizedBox(height: 3),
                        Text(comment.body, style: const TextStyle(height: 1.4, fontSize: 14.5)),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    icon: const Icon(Icons.more_horiz_rounded, color: AppColors.textTertiary),
                    onSelected: onAction,
                    itemBuilder: (_) => [
                      if (!comment.isMine) const PopupMenuItem(value: 'report', child: Text('Report')),
                      if (canDelete) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
