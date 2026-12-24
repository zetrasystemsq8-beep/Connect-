import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/design_kit.dart';
import '../../../core/widgets/user_avatar.dart';
import '../data/community_models.dart';
import '../data/community_repository.dart';

Accent _kindAccent(String kind) {
  switch (kind) {
    case 'announcement':
      return Accent.amber;
    case 'question':
      return Accent.blue;
    case 'poll':
      return Accent.purple;
    default:
      return Accent.green;
  }
}

class PostCard extends ConsumerWidget {
  const PostCard({super.key, required this.post, this.onTap});

  final Post post;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accent = _kindAccent(post.kind);
    final radius = BorderRadius.circular(22);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: radius,
        border: Border.all(color: const Color(0x99E4E7EC)),
        boxShadow: AppShadows.soft,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Stack(children: [
              if (post.kind == 'announcement')
                Positioned(left: 0, top: 0, bottom: 0, child: Container(width: 5, color: accent.start)),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    post.isAnonymous
                        ? Container(
                            width: 42,
                            height: 42,
                            decoration: const BoxDecoration(color: AppColors.surfaceAlt, shape: BoxShape.circle),
                            child: const Icon(Icons.visibility_off_rounded, size: 20, color: AppColors.textSecondary),
                          )
                        : Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.heroGradient),
                            child: Container(
                              padding: const EdgeInsets.all(1.5),
                              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                              child: UserAvatar(name: post.displayAuthor, path: post.authorAvatar, radius: 18),
                            ),
                          ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(post.displayAuthor,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        Text(timeAgo(post.createdAt),
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                      ]),
                    ),
                    if (post.isPinned) ...[
                      const Icon(Icons.push_pin_rounded, size: 18, color: AppColors.primary),
                      const SizedBox(width: 6),
                    ],
                    if (post.kind != 'discussion') _KindChip(kind: post.kind, accent: accent),
                  ]),
                  const SizedBox(height: 12),
                  Text(
                    post.body,
                    maxLines: onTap == null ? null : 6,
                    overflow: onTap == null ? TextOverflow.visible : TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15.5, height: 1.45),
                  ),
                  if (post.imagePath != null) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.network(
                        ref.read(communityRepositoryProvider).postImageUrl(post.imagePath!),
                        width: double.infinity,
                        height: 210,
                        fit: BoxFit.cover,
                        cacheWidth: 900,
                        errorBuilder: (_, __, ___) => Container(
                          height: 90,
                          color: AppColors.surfaceGreen,
                          child: const Center(child: Icon(Icons.broken_image_outlined, color: AppColors.primary)),
                        ),
                      ),
                    ),
                  ],
                  if (post.isPoll) ...[
                    const SizedBox(height: 12),
                    _PollView(postId: post.id),
                  ],
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: Color(0xFFF0F2F5)),
                  const SizedBox(height: 10),
                  Row(children: [
                    _LikePill(post: post),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: AppColors.textSecondary),
                        const SizedBox(width: 6),
                        Text('${post.commentCount}',
                            style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w700)),
                      ]),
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

class _LikePill extends ConsumerWidget {
  const _LikePill({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liked = post.likedByMe;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () async {
        HapticFeedback.lightImpact();
        final messenger = ScaffoldMessenger.of(context);
        try {
          await ref.read(communityRepositoryProvider).toggleLike(post.id);
          ref.invalidate(feedProvider);
          ref.invalidate(trendingProvider);
          ref.invalidate(postProvider(post.id));
        } catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: liked ? const Color(0xFFFEECEA) : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              size: 19, color: liked ? AppColors.error : AppColors.textSecondary),
          const SizedBox(width: 6),
          Text('${post.likeCount}',
              style: TextStyle(color: liked ? AppColors.error : AppColors.textSecondary, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

class _PollView extends ConsumerWidget {
  const _PollView({required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final poll = ref.watch(pollProvider(postId));
    return poll.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(8),
        child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
      ),
      error: (e, _) => Text(friendlyError(e)),
      data: (opts) {
        if (opts.isEmpty) return const SizedBox.shrink();
        final total = opts.first.total;
        final voted = opts.any((o) => o.myVote);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final o in opts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: voted
                    ? null
                    : () async {
                        HapticFeedback.selectionClick();
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          await ref.read(communityRepositoryProvider).pollVote(o.id);
                          ref.invalidate(pollProvider(postId));
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
                        }
                      },
                child: Stack(children: [
                  Container(
                    height: 46,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: o.myVote ? AppColors.primary : AppColors.border, width: o.myVote ? 1.6 : 1),
                    ),
                  ),
                  if (voted)
                    FractionallySizedBox(
                      widthFactor: total == 0 ? 0 : (o.votes / total).clamp(0.0, 1.0),
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [AppColors.surfaceGreen, AppColors.surfaceGreen.withOpacity(0.5)]),
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  SizedBox(
                    height: 46,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(children: [
                        if (o.myVote)
                          const Padding(
                            padding: EdgeInsets.only(right: 6),
                            child: Icon(Icons.check_circle_rounded, size: 19, color: AppColors.primary),
                          ),
                        Expanded(
                          child: Text(o.label,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        if (voted)
                          Text(total == 0 ? '0%' : '${(o.votes * 100 / total).round()}%',
                              style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          Text(
            voted ? '$total vote${total == 1 ? '' : 's'}' : 'Tap an option to vote ($total votes so far)',
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ]);
      },
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({required this.kind, required this.accent});

  final String kind;
  final Accent accent;

  @override
  Widget build(BuildContext context) {
    final label = {'announcement': 'Announcement', 'question': 'Question', 'poll': 'Poll'}[kind] ?? kind;
    final icon = {'announcement': Icons.campaign_rounded, 'question': Icons.help_rounded, 'poll': Icons.poll_rounded}[kind];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: accent.soft, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) Icon(icon, size: 13, color: accent.end),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: accent.end)),
      ]),
    );
  }
}
