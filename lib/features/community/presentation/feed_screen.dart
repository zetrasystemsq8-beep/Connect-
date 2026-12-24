import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/widgets/design_kit.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/community_models.dart';
import '../data/community_repository.dart';
import 'post_card.dart';

class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key, required this.communityId});

  final String communityId;

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final _ctrl = TextEditingController();
  bool _searching = false;
  String _search = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  FeedQuery get _query => FeedQuery(widget.communityId, _search);

  @override
  Widget build(BuildContext context) {
    final community = ref
        .watch(myCommunitiesProvider)
        .valueOrNull
        ?.where((c) => c.id == widget.communityId)
        .firstOrNull;
    final feed = ref.watch(feedProvider(_query));

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/community/c/${widget.communityId}/new'),
        icon: const Icon(Icons.edit_rounded),
        label: const Text('New post'),
      ),
      body: Column(children: [
        ScreenHero(
          compact: true,
          leading: HeroAction(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => context.pop()),
          title: community?.name ?? 'Community',
          subtitle: community == null ? null : '${community.memberCount} member${community.memberCount == 1 ? '' : 's'} · ${community.kindLabel}',
          actions: [
            HeroAction(
              icon: _searching ? Icons.close_rounded : Icons.search_rounded,
              tooltip: _searching ? 'Close search' : 'Search',
              onTap: () => setState(() {
                if (_searching) {
                  _ctrl.clear();
                  _search = '';
                }
                _searching = !_searching;
              }),
            ),
          ],
          bottom: _searching
              ? TextField(
                  controller: _ctrl,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: 'Search this community',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                  ),
                )
              : null,
        ),
        Expanded(
          child: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref.invalidate(feedProvider(_query));
          try {
            await ref.read(feedProvider(_query).future);
          } catch (_) {}
        },
        child: feed.when(
          loading: () => const ListSkeleton(),
          error: (e, _) => ListView(children: [
            SizedBox(
              height: 420,
              child: ErrorState(
                message: friendlyError(e),
                onRetry: () => ref.invalidate(feedProvider(_query)),
              ),
            ),
          ]),
          data: (posts) {
            if (posts.isEmpty) {
              return ListView(children: [
                SizedBox(
                  height: 420,
                  child: EmptyState(
                    icon: _search.isEmpty
                        ? Icons.forum_outlined
                        : Icons.search_off_rounded,
                    title: _search.isEmpty ? 'No posts yet' : 'No results',
                    message: _search.isEmpty
                        ? 'Start the conversation. Ask a question or share something useful.'
                        : 'Nothing matched "$_search".',
                  ),
                ),
              ]);
            }
            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              itemCount: posts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => PostCard(
                post: posts[i],
                onTap: () => context.push('/community/post/${posts[i].id}'),
              ),
            );
          },
        ),
          ),
        ),
      ]),
    );
  }
}
