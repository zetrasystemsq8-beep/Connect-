import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_card.dart';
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
              CircleAvatar(
                radius: 18,
                backgroundColor: post.isAnonymous
                    ? AppColors.border
                    : AppColors.surfaceGreen,
                child: post.isAnonymous
                    ? const Icon(Icons.visibility_off_rounded,
                        size: 18, color: AppColors.textSecondary)
                    : Text(
                        post.displayAuthor.isEmpty
                            ? '?'
                            : post.displayAuthor[0].toUpperCase(),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark),
                      ),
              ),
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
                const Icon(Icons.push_pin_rounded,
                    size: 18, color: AppColors.primary),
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
                        post.likedByMe
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 20,
                        color: post.likedByMe
                            ? AppColors.error
                            : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 5),
                      Text('${post.likeCount}',
                          style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600)),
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
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context) {
    final isAnnouncement = kind == 'announcement';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isAnnouncement ? AppColors.primary : AppColors.surfaceGreen,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isAnnouncement ? 'Announcement' : 'Question',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: isAnnouncement ? Colors.white : AppColors.primaryDark,
        ),
      ),
    );
  }
}
