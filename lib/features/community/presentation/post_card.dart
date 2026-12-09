import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/user_avatar.dart';
import '../data/community_models.dart';
import '../data/community_repository.dart';

class PostCard extends ConsumerWidget {
  const PostCard({super.key, required this.post, this.onTap});

  final Post post;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              post.isAnonymous
                  ? const CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.border,
                      child: Icon(Icons.visibility_off_rounded,
                          size: 18, color: AppColors.textSecondary),
                    )
                  : UserAvatar(
                      name: post.displayAuthor, path: post.authorAvatar, radius: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(post.displayAuthor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(timeAgo(post.createdAt),
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              if (post.isPinned) ...[
                const Icon(Icons.push_pin_rounded, size: 18, color: AppColors.primary),
                const SizedBox(width: 6),
              ],
              if (post.kind != 'discussion') _KindChip(kind: post.kind),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            post.body,
            maxLines: onTap == null ? null : 6,
            overflow: onTap == null ? TextOverflow.visible : TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, height: 1.4),
          ),
          if (post.imagePath != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                ref.read(communityRepositoryProvider).postImageUrl(post.imagePath!),
                width: double.infinity,
                height: 200,
                fit: BoxFit.cover,
                cacheWidth: 900,
                errorBuilder: (_, __, ___) => Container(
                  height: 80,
                  color: AppColors.surfaceGreen,
                  child: const Center(child: Icon(Icons.broken_image_outlined, color: AppColors.primary)),
                ),
              ),
            ),
          ],
          if (post.isPoll) ...[
            const SizedBox(height: 10),
            _PollView(postId: post.id),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () async {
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
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        post.likedByMe ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        size: 20,
                        color: post.likedByMe ? AppColors.error : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 5),
                      Text('${post.likeCount}',
                          style: const TextStyle(
                              color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              const Icon(Icons.chat_bubble_outline_rounded,
                  size: 19, color: AppColors.textSecondary),
              const SizedBox(width: 5),
              Text('${post.commentCount}',
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final o in opts)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: voted
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            await ref.read(communityRepositoryProvider).pollVote(o.id);
                            ref.invalidate(pollProvider(postId));
                          } catch (e) {
                            messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
                          }
                        },
                  child: Stack(
                    children: [
                      Container(
                        height: 44,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: o.myVote ? AppColors.primary : AppColors.border,
                              width: o.myVote ? 1.6 : 1),
                        ),
                      ),
                      if (voted)
                        FractionallySizedBox(
                          widthFactor: total == 0 ? 0 : o.votes / total,
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceGreen,
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      SizedBox(
                        height: 44,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              if (o.myVote)
                                const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: Icon(Icons.check_circle_rounded,
                                      size: 18, color: AppColors.primary),
                                ),
                              Expanded(
                                child: Text(o.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600)),
                              ),
                              if (voted)
                                Text(
                                  total == 0 ? '0%' : '${(o.votes * 100 / total).round()}%',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Text(
              voted ? '$total vote${total == 1 ? '' : 's'}' : 'Tap an option to vote ($total votes so far)',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
          ],
        );
      },
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context) {
    final isAnnouncement = kind == 'announcement';
    final label = {
      'announcement': 'Announcement',
      'question': 'Question',
      'poll': 'Poll',
    }[kind] ?? kind;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isAnnouncement ? AppColors.primary : AppColors.surfaceGreen,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: isAnnouncement ? Colors.white : AppColors.primaryDark,
        ),
      ),
    );
  }
}
