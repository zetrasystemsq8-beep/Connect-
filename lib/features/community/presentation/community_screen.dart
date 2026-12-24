import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/design_kit.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/user_avatar.dart';
import '../data/community_models.dart';
import 'post_card.dart';
import '../data/community_repository.dart';

Accent accentForCommunity(String kind) {
  switch (kind) {
    case 'department':
      return Accent.blue;
    case 'level':
      return Accent.purple;
    case 'course':
      return Accent.orange;
    default:
      return Accent.green;
  }
}

class CommunityScreen extends ConsumerWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final communities = ref.watch(myCommunitiesProvider);
    final count = communities.valueOrNull?.length ?? 0;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        edgeOffset: 90,
        onRefresh: () async {
          ref.invalidate(myCommunitiesProvider);
          ref.invalidate(trendingProvider);
          try {
            await ref.read(myCommunitiesProvider.future);
          } catch (_) {}
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            ScreenHero(
              title: 'Community',
              subtitle: count == 0 ? 'Talk, ask and share with your campus' : 'You belong to $count spaces',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              child: communities.when(
                loading: () => const SizedBox(height: 420, child: ListSkeleton(count: 4)),
                error: (e, _) => SizedBox(
                  height: 380,
                  child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(myCommunitiesProvider)),
                ),
                data: (list) {
                  if (list.isEmpty) {
                    return const SizedBox(
                      height: 380,
                      child: EmptyState(
                        icon: Icons.groups_rounded,
                        title: 'No communities yet',
                        message: 'Pull down to refresh. Your spaces are created from your profile and courses.',
                      ),
                    );
                  }
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const _TrendingSection(),
                    const SectionHeader(title: 'Your spaces', icon: Icons.forum_rounded),
                    const SizedBox(height: 12),
                    for (final c in list) ...[
                      _CommunityTile(community: c),
                      const SizedBox(height: 10),
                    ],
                  ]);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommunityTile extends StatelessWidget {
  const _CommunityTile({required this.community});

  final Community community;

  @override
  Widget build(BuildContext context) {
    final a = accentForCommunity(community.kind);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x99E4E7EC)),
        boxShadow: AppShadows.soft,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => context.push('/community/c/${community.id}'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: a.gradient,
                  borderRadius: BorderRadius.circular(17),
                  boxShadow: [BoxShadow(color: a.end.withOpacity(0.25), blurRadius: 12, offset: const Offset(0, 6))],
                ),
                child: Icon(community.icon, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(community.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
                  const SizedBox(height: 5),
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: a.soft, borderRadius: BorderRadius.circular(20)),
                      child: Text(community.kindLabel,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: a.end)),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.people_alt_rounded, size: 14, color: AppColors.textTertiary),
                    const SizedBox(width: 4),
                    Text('${community.memberCount}',
                        style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                  ]),
                ]),
              ),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: a.soft, shape: BoxShape.circle),
                child: Icon(Icons.arrow_forward_rounded, size: 16, color: a.end),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TrendingSection extends ConsumerWidget {
  const _TrendingSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posts = ref.watch(trendingProvider).valueOrNull ?? const <Post>[];
    if (posts.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Trending this week', icon: Icons.local_fire_department_rounded),
        const SizedBox(height: 12),
        SizedBox(
          height: 156,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: posts.take(6).length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final p = posts[i];
              return GestureDetector(
                onTap: () => context.push('/community/post/${p.id}'),
                child: Container(
                  width: 258,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: i % 2 == 0 ? AppColors.heroGradient : Accent.indigo.gradient,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: AppShadows.lifted,
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      p.isAnonymous
                          ? const CircleAvatar(radius: 14, backgroundColor: Color(0x33FFFFFF), child: Icon(Icons.visibility_off_rounded, size: 14, color: Colors.white))
                          : UserAvatar(name: p.displayAuthor, path: p.authorAvatar, radius: 14),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(p.displayAuthor,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                      ),
                      const Icon(Icons.local_fire_department_rounded, color: AppColors.accent, size: 18),
                    ]),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Text(p.body,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.35, fontWeight: FontWeight.w600)),
                    ),
                    Row(children: [
                      const Icon(Icons.favorite_rounded, size: 15, color: Color(0xFFFFD7D7)),
                      const SizedBox(width: 4),
                      Text('${p.likeCount}', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 14),
                      const Icon(Icons.chat_bubble_rounded, size: 14, color: Color(0xCCFFFFFF)),
                      const SizedBox(width: 4),
                      Text('${p.commentCount}', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      Text(timeAgo(p.createdAt), style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 11.5)),
                    ]),
                  ]),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
