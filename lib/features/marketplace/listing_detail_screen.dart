import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../auth/data/auth_repository.dart';
import '../community/presentation/report_sheet.dart';
import '../messaging/data/messaging_repository.dart';
import 'marketplace_data.dart';

class ListingDetailScreen extends ConsumerStatefulWidget {
  const ListingDetailScreen({super.key, required this.listingId});

  final String listingId;

  @override
  ConsumerState<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends ConsumerState<ListingDetailScreen> {
  int _page = 0;
  bool _busy = false;

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _message(Listing l) async {
    setState(() => _busy = true);
    try {
      final cid = await ref.read(messagingRepositoryProvider).startDirect(l.sellerId);
      ref.invalidate(conversationsProvider);
      if (mounted) context.push('/chat/$cid');
    } catch (e) {
      if (mounted) _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _status(Listing l, String status) async {
    try {
      await ref.read(marketRepositoryProvider).setStatus(l.id, status);
      ref.invalidate(listingProvider(l.id));
      ref.invalidate(marketListProvider);
      if (status == 'removed' && mounted) context.pop();
    } catch (e) {
      if (mounted) _toast(friendlyError(e));
    }
  }

  Future<void> _delete(Listing l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this listing?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Delete', style: TextStyle(color: AppColors.error))),
        ],
      ),
    );
    if (ok == true) await _status(l, 'removed');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(listingProvider(widget.listingId));
    final me = ref.watch(currentUserIdProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Listing'),
        actions: [
          if (async.valueOrNull != null && async.value!.sellerId != me)
            PopupMenuButton<String>(
              onSelected: (_) => showReportSheet(context, ref,
                  type: 'listing', targetId: widget.listingId),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'report', child: Text('Report this listing')),
              ],
            ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(listingProvider(widget.listingId)),
        ),
        data: (l) {
          if (l == null) {
            return const EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Listing not available',
              message: 'It may have been removed.',
            );
          }
          final mine = l.sellerId == me;
          final repo = ref.read(marketRepositoryProvider);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            children: [
              if (l.imagePaths.isNotEmpty) ...[
                SizedBox(
                  height: 260,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: PageView.builder(
                      itemCount: l.imagePaths.length,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemBuilder: (_, i) => Image.network(
                        repo.imageUrl(l.imagePaths[i]),
                        fit: BoxFit.cover,
                        cacheWidth: 1000,
                        errorBuilder: (_, __, ___) => Container(
                          color: AppColors.surfaceGreen,
                          child: const Icon(Icons.broken_image_outlined,
                              color: AppColors.primary, size: 40),
                        ),
                      ),
                    ),
                  ),
                ),
                if (l.imagePaths.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < l.imagePaths.length; i++)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i == _page ? AppColors.primary : AppColors.border,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 14),
              Text(l.title,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(l.priceLabel,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _Pill(l.categoryLabel),
                  if (l.condition != null) _Pill(l.condition == 'new' ? 'Brand new' : 'Used'),
                  if (l.location != null) _Pill(l.location!),
                  if (l.status == 'sold') const _Pill('SOLD', danger: true),
                ],
              ),
              if (l.description != null) ...[
                const SizedBox(height: 14),
                Text(l.description!, style: const TextStyle(fontSize: 15, height: 1.45)),
              ],
              const SizedBox(height: 6),
              Text('Listed ${timeAgo(l.createdAt)}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              AppCard(
                onTap: () => context.push('/explore/marketplace/seller/${l.sellerId}'),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppColors.surfaceGreen,
                      child: Text(l.sellerName[0].toUpperCase(),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDark)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(mine ? 'You' : l.sellerName,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const Text('View seller',
                        style: TextStyle(
                            color: AppColors.primary, fontWeight: FontWeight.w700)),
                    const Icon(Icons.chevron_right_rounded, color: AppColors.primary),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (!mine && l.status == 'active')
                PrimaryButton(
                  label: 'Message seller',
                  icon: Icons.chat_bubble_outline_rounded,
                  loading: _busy,
                  onPressed: () => _message(l),
                ),
              if (mine) ...[
                PrimaryButton(
                  label: l.status == 'sold' ? 'Mark as available' : 'Mark as sold',
                  onPressed: () => _status(l, l.status == 'sold' ? 'active' : 'sold'),
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Edit listing',
                  onPressed: () async {
                    await context.push('/explore/marketplace/edit', extra: l);
                    ref.invalidate(listingProvider(l.id));
                  },
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Delete listing',
                  color: AppColors.error,
                  onPressed: () => _delete(l),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.danger = false});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: danger ? const Color(0xFFFEF3F2) : AppColors.surfaceGreen,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: danger ? AppColors.error : AppColors.primaryDark)),
    );
  }
}
