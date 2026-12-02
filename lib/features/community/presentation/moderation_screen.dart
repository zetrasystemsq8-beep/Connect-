import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../academics/data/academics_models.dart';
import '../../academics/data/academics_repository.dart';
import '../data/community_models.dart';
import '../data/community_repository.dart';

class ModerationScreen extends ConsumerWidget {
  const ModerationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMod = ref.watch(isModeratorProvider);
    if (!isMod) {
      return Scaffold(
        appBar: AppBar(title: const Text('Moderation')),
        body: const EmptyState(
          icon: Icons.lock_outline_rounded,
          title: 'Not available',
          message: 'Moderation tools are only for approved moderators and administrators.',
        ),
      );
    }
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Moderation'),
          bottom: const TabBar(
            labelColor: AppColors.primaryDark,
            indicatorColor: AppColors.primary,
            tabs: [Tab(text: 'Reports'), Tab(text: 'Uploads')],
          ),
        ),
        body: const TabBarView(children: [_ReportsTab(), _UploadsTab()]),
      ),
    );
  }
}

void _toast(BuildContext context, String m) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

class _ReportsTab extends ConsumerWidget {
  const _ReportsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(openReportsProvider);
    return reports.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        message: friendlyError(e),
        onRetry: () => ref.invalidate(openReportsProvider),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.verified_outlined,
            title: 'No open reports',
            message: 'Reported posts, comments and files will appear here.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(openReportsProvider),
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) => _ReportCard(item: list[i]),
          ),
        );
      },
    );
  }
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard({required this.item});

  final ReportItem item;

  Future<void> _resolve(BuildContext context, WidgetRef ref, String action) async {
    try {
      await ref.read(communityRepositoryProvider).resolveReport(item.id, action);
      ref.invalidate(openReportsProvider);
      ref.invalidate(feedProvider);
      if (context.mounted) {
        _toast(context, action == 'remove' ? 'Content removed.' : (action == 'handled' ? 'Marked as handled.' : 'Report dismissed.'));
      }
    } catch (e) {
      if (context.mounted) _toast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${item.targetType.toUpperCase()} · ${reportReasons[item.reason] ?? item.reason}',
            style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.error),
          ),
          const SizedBox(height: 8),
          Text(item.snippet ?? '(content no longer available)',
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(height: 1.35)),
          const SizedBox(height: 8),
          Text(
            'Author: ${item.authorName ?? 'unknown'} · reported ${timeAgo(item.createdAt)}',
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _resolve(context, ref, 'dismiss'),
                  child: const Text('Dismiss'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                  onPressed: () => _resolve(
                      context, ref, item.targetType == 'user' ? 'handled' : 'remove'),
                  child: Text(item.targetType == 'user' ? 'Mark handled' : 'Remove'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UploadsTab extends ConsumerWidget {
  const _UploadsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingMaterialsProvider);
    return pending.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        message: friendlyError(e),
        onRetry: () => ref.invalidate(pendingMaterialsProvider),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.task_alt_rounded,
            title: 'No uploads waiting',
            message: 'New past questions and study materials will appear here for review.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(pendingMaterialsProvider),
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) => _UploadCard(item: list[i]),
          ),
        );
      },
    );
  }
}

class _UploadCard extends ConsumerWidget {
  const _UploadCard({required this.item});

  final StudyMaterial item;

  Future<void> _preview(BuildContext context, WidgetRef ref) async {
    try {
      final url = await ref.read(academicsRepositoryProvider).signedUrl(item.filePath);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (context.mounted) _toast(context, friendlyError(e));
    }
  }

  Future<void> _review(BuildContext context, WidgetRef ref, bool approve) async {
    try {
      await ref.read(communityRepositoryProvider).reviewMaterial(item.id, approve);
      ref.invalidate(pendingMaterialsProvider);
      ref.invalidate(libraryProvider);
      if (context.mounted) _toast(context, approve ? 'Approved.' : 'Rejected.');
    } catch (e) {
      if (context.mounted) _toast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.isPastQuestion ? 'PAST QUESTION' : 'STUDY MATERIAL',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark)),
          const SizedBox(height: 6),
          Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(item.details,
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          const SizedBox(height: 4),
          Text('Uploaded by ${item.uploaderName ?? 'unknown'} · ${timeAgo(item.createdAt)}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: () => _preview(context, ref),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('Preview file'),
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _review(context, ref, false),
                  child: const Text('Reject'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                  onPressed: () => _review(context, ref, true),
                  child: const Text('Approve'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
