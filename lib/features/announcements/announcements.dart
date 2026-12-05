import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/picker_field.dart';
import '../auth/data/auth_repository.dart';
import '../auth/presentation/error_banner.dart';
import '../community/data/community_repository.dart';
import '../lookups/lookup_item.dart';

const announcementSources = {
  'university': 'University',
  'faculty': 'Faculty',
  'department': 'Department',
  'students_union': "Students' Union",
  'committee': 'Electoral Committee',
  'platform': 'CONNECT',
};

class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    required this.sourceKind,
    required this.sourceLabel,
    required this.isPinned,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String sourceKind;
  final String sourceLabel;
  final bool isPinned;
  final DateTime createdAt;

  factory Announcement.fromMap(Map<String, dynamic> m) => Announcement(
        id: m['id'] as String,
        title: m['title'] as String,
        body: m['body'] as String,
        sourceKind: m['source_kind'] as String,
        sourceLabel: m['source_label'] as String,
        isPinned: (m['is_pinned'] as bool?) ?? false,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      );
}

class AnnouncementsRepository {
  AnnouncementsRepository(this._c);

  final SupabaseClient _c;

  Future<List<Announcement>> list({int limit = 30}) async {
    final res = await _c.rpc('connect_announcements_list', params: {'p_limit': limit});
    return (res as List)
        .map((e) => Announcement.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> save({
    String? id,
    required String title,
    required String body,
    required String sourceKind,
    required String sourceLabel,
    required bool pinned,
  }) async {
    await _c.rpc('connect_announcement_save', params: {
      'p_id': id,
      'p_title': title.trim(),
      'p_body': body.trim(),
      'p_source_kind': sourceKind,
      'p_source_label': sourceLabel.trim(),
      'p_pinned': pinned,
    });
  }

  Future<void> remove(String id) async {
    await _c.rpc('connect_announcement_remove', params: {'p_id': id});
  }
}

final announcementsRepositoryProvider = Provider<AnnouncementsRepository>(
  (ref) => AnnouncementsRepository(ref.watch(supabaseClientProvider)),
);

final announcementsProvider = FutureProvider.autoDispose<List<Announcement>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <Announcement>[];
  return ref.watch(announcementsRepositoryProvider).list();
});

class SourceChip extends StatelessWidget {
  const SourceChip(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceGreen,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: const TextStyle(
              fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
    );
  }
}

class AnnouncementsScreen extends ConsumerWidget {
  const AnnouncementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(announcementsProvider);
    final isMod = ref.watch(isModeratorProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Announcements')),
      floatingActionButton: isMod
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () async {
                await context.push('/home/announcements/form');
                ref.invalidate(announcementsProvider);
              },
              icon: const Icon(Icons.campaign_rounded),
              label: const Text('Publish'),
            )
          : null,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(announcementsProvider),
        child: items.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [
            SizedBox(
              height: 420,
              child: ErrorState(
                message: friendlyError(e),
                onRetry: () => ref.invalidate(announcementsProvider),
              ),
            ),
          ]),
          data: (list) {
            if (list.isEmpty) {
              return ListView(children: const [
                SizedBox(
                  height: 420,
                  child: EmptyState(
                    icon: Icons.campaign_outlined,
                    title: 'No announcements yet',
                    message: 'Official notices from the university, faculties and departments appear here.',
                  ),
                ),
              ]);
            }
            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => AnnouncementCard(item: list[i], canEdit: isMod),
            );
          },
        ),
      ),
    );
  }
}

class AnnouncementCard extends ConsumerWidget {
  const AnnouncementCard({super.key, required this.item, this.canEdit = false, this.compact = false});

  final Announcement item;
  final bool canEdit;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      onTap: compact
          ? () => context.push('/home/announcements')
          : () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.white,
                shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                builder: (ctx) => SafeArea(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SourceChip(item.sourceLabel),
                        const SizedBox(height: 10),
                        Text(item.title,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(formatDateTime(item.createdAt),
                            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                        const SizedBox(height: 14),
                        Text(item.body, style: const TextStyle(fontSize: 15.5, height: 1.5)),
                        if (canEdit) ...[
                          const SizedBox(height: 18),
                          SecondaryButton(
                            label: 'Edit',
                            onPressed: () async {
                              Navigator.of(ctx).pop();
                              await context.push('/home/announcements/form', extra: item);
                              ref.invalidate(announcementsProvider);
                            },
                          ),
                          const SizedBox(height: 10),
                          SecondaryButton(
                            label: 'Remove',
                            color: AppColors.error,
                            onPressed: () async {
                              Navigator.of(ctx).pop();
                              try {
                                await ref.read(announcementsRepositoryProvider).remove(item.id);
                                ref.invalidate(announcementsProvider);
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(SnackBar(content: Text(friendlyError(e))));
                                }
                              }
                            },
                          ),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(color: AppColors.surfaceGreen, shape: BoxShape.circle),
          child: Icon(item.isPinned ? Icons.push_pin_rounded : Icons.campaign_rounded,
              color: AppColors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SourceChip(item.sourceLabel),
              const SizedBox(width: 8),
              Text(timeAgo(item.createdAt),
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
            const SizedBox(height: 6),
            Text(item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
            const SizedBox(height: 2),
            Text(item.body,
                maxLines: compact ? 1 : 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textSecondary, height: 1.35)),
          ]),
        ),
      ]),
    );
  }
}

class AnnouncementFormScreen extends ConsumerStatefulWidget {
  const AnnouncementFormScreen({super.key, this.item});

  final Announcement? item;

  @override
  ConsumerState<AnnouncementFormScreen> createState() => _AnnouncementFormState();
}

class _AnnouncementFormState extends ConsumerState<AnnouncementFormScreen> {
  static final _sourceOptions = [
    for (final e in announcementSources.entries) LookupItem(id: e.key, name: e.value),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _body;
  late final TextEditingController _label;
  String? _kind;
  bool _pinned = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final a = widget.item;
    _title = TextEditingController(text: a?.title ?? '');
    _body = TextEditingController(text: a?.body ?? '');
    _label = TextEditingController(text: a?.sourceLabel ?? '');
    _kind = a?.sourceKind;
    _pinned = a?.isPinned ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _label.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(announcementsRepositoryProvider).save(
            id: widget.item?.id,
            title: _title.text,
            body: _body.text,
            sourceKind: _kind!,
            sourceLabel: _label.text,
            pinned: _pinned,
          );
      ref.invalidate(announcementsProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.item != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit announcement' : 'Publish announcement')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(children: [
              PickerField(
                label: 'Source',
                icon: Icons.account_balance_outlined,
                options: _sourceOptions,
                initialId: _kind,
                validator: (v) => v == null ? 'Select the source' : null,
                onChanged: (id) => _kind = id,
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _label,
                label: 'Source name shown to students',
                hint: 'Example: University Registry',
                icon: Icons.verified_outlined,
                textCapitalization: TextCapitalization.words,
                validator: (v) => Validators.required(v, 'Source name'),
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _title,
                label: 'Title',
                icon: Icons.title_rounded,
                textCapitalization: TextCapitalization.sentences,
                validator: (v) => (v == null || v.trim().length < 3) ? 'Enter a title' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _body,
                minLines: 5,
                maxLines: 12,
                maxLength: 4000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Announcement', alignLabelWithHint: true),
                validator: (v) => (v == null || v.trim().length < 3) ? 'Write the announcement' : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.primary,
                title: const Text('Pin to the top'),
                value: _pinned,
                onChanged: (v) => setState(() => _pinned = v),
              ),
              if (!editing)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('Publishing sends a notification to every active student.',
                      style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                ),
              if (_error != null) ...[
                ErrorBanner(message: _error!),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              PrimaryButton(
                label: editing ? 'Save changes' : 'Publish',
                loading: _saving,
                onPressed: _save,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
