import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../community/presentation/report_sheet.dart';
import '../data/academics_models.dart';
import '../data/academics_repository.dart';

/// [section] is one of: past_questions, study_materials, saved.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key, required this.section});

  final String section;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  int? _level;
  String? _semester;

  bool get _saved => widget.section == 'saved';
  String? get _kind => _saved
      ? null
      : (widget.section == 'past_questions' ? 'past_question' : 'study_material');
  String get _title => _saved
      ? 'Saved resources'
      : (widget.section == 'past_questions' ? 'Past Questions' : 'Study Materials');

  LibraryQuery get _query => LibraryQuery(
        kind: _kind,
        search: _search,
        level: _level,
        semester: _semester,
        savedOnly: _saved,
      );

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _open(StudyMaterial m) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final url = await ref.read(academicsRepositoryProvider).signedUrl(m.filePath);
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) {
        messenger.showSnackBar(
          const SnackBar(content: Text('No app found to open this file.')),
        );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> _toggleSave(String id, bool save) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(academicsRepositoryProvider).setSaved(id, save);
      ref.invalidate(savedIdsProvider);
      if (_saved) ref.invalidate(libraryProvider);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(libraryProvider(_query));
    final saved = ref.watch(savedIdsProvider).valueOrNull ?? const <String>{};
    final pending = ref.watch(pendingUploadsProvider).valueOrNull ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      floatingActionButton: _saved
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () async {
                await context.push('/academics/upload', extra: _kind);
                ref.invalidate(pendingUploadsProvider);
              },
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Upload'),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: 'Search by title or course code',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _search = '');
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _chip('All levels', _level == null, () => setState(() => _level = null)),
                for (final l in const [100, 200, 300, 400, 500, 600])
                  _chip('$l', _level == l, () => setState(() => _level = l)),
                const SizedBox(width: 10),
                _chip('Any semester', _semester == null, () => setState(() => _semester = null)),
                _chip('1st sem', _semester == 'first', () => setState(() => _semester = 'first')),
                _chip('2nd sem', _semester == 'second', () => setState(() => _semester = 'second')),
              ],
            ),
          ),
          if (pending > 0 && !_saved)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceGreen,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$pending of your uploads ${pending == 1 ? 'is' : 'are'} waiting for moderator approval.',
                  style: const TextStyle(fontSize: 13, color: AppColors.primaryDark),
                ),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                ref.invalidate(libraryProvider(_query));
                try {
                  await ref.read(libraryProvider(_query).future);
                } catch (_) {}
              },
              child: items.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ListView(children: [
                  SizedBox(
                    height: 360,
                    child: ErrorState(
                      message: friendlyError(e),
                      onRetry: () => ref.invalidate(libraryProvider(_query)),
                    ),
                  ),
                ]),
                data: (list) {
                  if (list.isEmpty) {
                    return ListView(children: [
                      SizedBox(
                        height: 380,
                        child: EmptyState(
                          icon: _saved
                              ? Icons.bookmark_border_rounded
                              : Icons.folder_open_rounded,
                          title: _saved ? 'Nothing saved yet' : 'Nothing here yet',
                          message: _saved
                              ? 'Tap the bookmark on a resource to keep it here.'
                              : 'Be the first to share one. Uploads appear after a moderator approves them.',
                        ),
                      ),
                    ]);
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _MaterialTile(
                      item: list[i],
                      isSaved: saved.contains(list[i].id),
                      onOpen: () => _open(list[i]),
                      onToggleSave: () => _toggleSave(list[i].id, !saved.contains(list[i].id)),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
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
}

class _MaterialTile extends ConsumerWidget {
  const _MaterialTile({
    required this.item,
    required this.isSaved,
    required this.onOpen,
    required this.onToggleSave,
  });

  final StudyMaterial item;
  final bool isSaved;
  final VoidCallback onOpen;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPdf = (item.mimeType ?? '').contains('pdf');
    return AppCard(
      onTap: onOpen,
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: AppColors.surfaceGreen,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isPdf ? Icons.picture_as_pdf_rounded : Icons.description_rounded,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(item.details,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textSecondary)),
              ],
            ),
          ),
          IconButton(
            tooltip: isSaved ? 'Remove from saved' : 'Save',
            icon: Icon(
              isSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              color: isSaved ? AppColors.primary : AppColors.textSecondary,
            ),
            onPressed: onToggleSave,
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'report') {
                showReportSheet(context, ref, type: 'material', targetId: item.id);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'report', child: Text('Report this file')),
            ],
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ upload

