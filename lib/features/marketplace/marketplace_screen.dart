import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import 'marketplace_data.dart';

class MarketplaceScreen extends ConsumerStatefulWidget {
  const MarketplaceScreen({
    super.key,
    this.title = 'Marketplace',
    this.lockedCategory,
  });

  final String title;
  final String? lockedCategory;

  @override
  ConsumerState<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends ConsumerState<MarketplaceScreen> {
  final _search = TextEditingController();
  String _q = '';
  String? _category;
  bool _mine = false;

  @override
  void initState() {
    super.initState();
    _category = widget.lockedCategory;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  MarketQuery get _query => MarketQuery(category: _category, search: _q, mine: _mine);

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(marketListProvider(_query));
    return Scaffold(
      appBar: AppBar(
        title: Text(_mine ? 'My listings' : widget.title),
        actions: [
          IconButton(
            tooltip: _mine ? 'Show all listings' : 'My listings',
            icon: Icon(_mine ? Icons.storefront_rounded : Icons.person_outline_rounded),
            onPressed: () => setState(() => _mine = !_mine),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () async {
          await context.push('/explore/marketplace/new', extra: widget.lockedCategory);
          ref.invalidate(marketListProvider);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Sell'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: 'Search listings',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _q.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          setState(() => _q = '');
                        },
                      ),
              ),
            ),
          ),
          if (widget.lockedCategory == null)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _chip('All', _category == null, () => setState(() => _category = null)),
                  for (final e in marketCategories.entries)
                    _chip(e.value, _category == e.key, () => setState(() => _category = e.key)),
                ],
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              'Stay safe: meet in public campus areas and never pay before you see the item.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                ref.invalidate(marketListProvider(_query));
                try {
                  await ref.read(marketListProvider(_query).future);
                } catch (_) {}
              },
              child: items.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ListView(children: [
                  SizedBox(
                    height: 360,
                    child: ErrorState(
                      message: friendlyError(e),
                      onRetry: () => ref.invalidate(marketListProvider(_query)),
                    ),
                  ),
                ]),
                data: (list) {
                  if (list.isEmpty) {
                    return ListView(children: [
                      SizedBox(
                        height: 380,
                        child: EmptyState(
                          icon: Icons.storefront_outlined,
                          title: _mine ? 'You have no listings' : 'No listings yet',
                          message: _mine
                              ? 'Tap Sell to list something.'
                              : 'Be the first to list something for sale.',
                        ),
                      ),
                    ]);
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => ListingTile(listing: list[i]),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          selectedColor: AppColors.primary,
          labelStyle: TextStyle(
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textPrimary,
          ),
          onSelected: (_) => onTap(),
        ),
      );
}

class ListingThumb extends ConsumerWidget {
  const ListingThumb({super.key, required this.listing, this.size = 84});

  final Listing listing;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final box = BorderRadius.circular(12);
    if (listing.imagePaths.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: AppColors.surfaceGreen, borderRadius: box),
        child: const Icon(Icons.image_outlined, color: AppColors.primary),
      );
    }
    final url = ref.read(marketRepositoryProvider).imageUrl(listing.imagePaths.first);
    return ClipRRect(
      borderRadius: box,
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        errorBuilder: (_, __, ___) => Container(
          width: size,
          height: size,
          color: AppColors.surfaceGreen,
          child: const Icon(Icons.broken_image_outlined, color: AppColors.primary),
        ),
      ),
    );
  }
}

class ListingTile extends StatelessWidget {
  const ListingTile({super.key, required this.listing});

  final Listing listing;

  @override
  Widget build(BuildContext context) {
    final sold = listing.status == 'sold';
    return AppCard(
      padding: const EdgeInsets.all(10),
      onTap: () => context.push('/explore/marketplace/item/${listing.id}'),
      child: Row(
        children: [
          ListingThumb(listing: listing),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(listing.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 3),
                Text(listing.priceLabel,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                        fontSize: 15)),
                const SizedBox(height: 3),
                Text(
                  [
                    listing.categoryLabel,
                    if (listing.location != null) listing.location!,
                    if (sold) 'SOLD',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: sold ? AppColors.error : AppColors.textSecondary,
                    fontWeight: sold ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SellerScreen extends ConsumerWidget {
  const SellerScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seller = ref.watch(sellerProvider(userId));
    final items = ref.watch(marketListProvider(MarketQuery(seller: userId)));
    return Scaffold(
      appBar: AppBar(title: const Text('Seller')),
      body: seller.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(sellerProvider(userId)),
        ),
        data: (s) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            AppCard(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.primary,
                    child: Text(s.name[0].toUpperCase(),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.name,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800)),
                        Text(
                          [
                            if (s.department != null) s.department!,
                            if (s.level != null) '${s.level} Level',
                          ].join(' · '),
                          style: const TextStyle(color: AppColors.textSecondary),
                        ),
                        Text('${s.activeListings} active listing${s.activeListings == 1 ? '' : 's'}',
                            style: const TextStyle(
                                fontSize: 12.5, color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text('Listings',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            items.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text(friendlyError(e)),
              data: (list) => list.isEmpty
                  ? const Text('No active listings.',
                      style: TextStyle(color: AppColors.textSecondary))
                  : Column(
                      children: [
                        for (final l in list) ...[
                          ListingTile(listing: l),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
