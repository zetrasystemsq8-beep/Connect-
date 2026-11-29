import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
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
                    Text('Comments (${p.commentCount})',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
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
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _comment,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Write a comment...',
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Send',
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.2))
                        : const Icon(Icons.send_rounded, color: AppColors.primary),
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
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.surfaceGreen,
            child: Text(
              comment.authorName.isEmpty ? '?' : comment.authorName[0].toUpperCase(),
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: AppColors.primaryDark),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(TextSpan(children: [
                  TextSpan(
                      text: comment.authorName,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(
                      text: '  ${timeAgo(comment.createdAt)}',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                ])),
                const SizedBox(height: 2),
                Text(comment.body, style: const TextStyle(height: 1.35)),
              ],
            ),
          ),
          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            onSelected: onAction,
            itemBuilder: (_) => [
              if (!comment.isMine)
                const PopupMenuItem(value: 'report', child: Text('Report')),
              if (canDelete)
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}
