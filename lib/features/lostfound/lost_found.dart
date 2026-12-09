import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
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
import '../../core/widgets/pick_tile.dart';
import '../../core/widgets/user_avatar.dart';
import '../auth/data/auth_repository.dart';
import '../auth/presentation/error_banner.dart';
import '../community/data/community_repository.dart';
import '../messaging/data/messaging_repository.dart';

class LostFoundItem {
  const LostFoundItem({
    required this.id,
    required this.reporterId,
    required this.reporterName,
    required this.kind,
    required this.title,
    required this.status,
    required this.createdAt,
    this.reporterAvatar,
    this.description,
    this.location,
    this.occurredOn,
    this.imagePath,
  });

  final String id;
  final String reporterId;
  final String reporterName;
  final String kind; // lost | found
  final String title;
  final String status;
  final DateTime createdAt;
  final String? reporterAvatar;
  final String? description;
  final String? location;
  final DateTime? occurredOn;
  final String? imagePath;

  bool get isLost => kind == 'lost';

  factory LostFoundItem.fromMap(Map<String, dynamic> m) => LostFoundItem(
        id: m['id'] as String,
        reporterId: m['reporter_id'] as String,
        reporterName: (m['reporter_name'] as String?) ?? 'Student',
        reporterAvatar: m['reporter_avatar'] as String?,
        kind: m['kind'] as String,
        title: m['title'] as String,
        description: m['description'] as String?,
        location: m['location'] as String?,
        occurredOn: m['occurred_on'] == null ? null : DateTime.parse(m['occurred_on'] as String),
        imagePath: m['image_path'] as String?,
        status: m['status'] as String,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      );
}

class LfQuery {
  const LfQuery({this.kind, this.search = '', this.mine = false});

  final String? kind;
  final String search;
  final bool mine;

  @override
  bool operator ==(Object other) =>
      other is LfQuery && other.kind == kind && other.search == search && other.mine == mine;

  @override
  int get hashCode => Object.hash(kind, search, mine);
}

class LostFoundRepository {
  LostFoundRepository(this._c);

  final SupabaseClient _c;

  String imageUrl(String path) => _c.storage.from('connect-posts').getPublicUrl(path);

  Future<List<LostFoundItem>> list(LfQuery q) async {
    final res = await _c.rpc('connect_lf_list', params: {
      'p_kind': q.kind,
      'p_search': q.search.trim().isEmpty ? null : q.search.trim(),
      'p_mine': q.mine,
    });
    return (res as List)
        .map((e) => LostFoundItem.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<LostFoundItem?> get(String id) async {
    final res = await _c.rpc('connect_lf_list', params: {'p_id': id});
    final rows = res as List;
    return rows.isEmpty ? null : LostFoundItem.fromMap(Map<String, dynamic>.from(rows.first as Map));
  }

  Future<String> uploadImage(String localPath) async {
    final uid = _c.auth.currentUser!.id;
    final bytes = await File(localPath).readAsBytes();
    final ext = localPath.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final path = '$uid/lf_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _c.storage.from('connect-posts').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: ext == 'png' ? 'image/png' : 'image/jpeg'),
        );
    return path;
  }

  Future<void> save({
    String? id,
    required String kind,
    required String title,
    String? description,
    String? location,
    DateTime? occurredOn,
    String? imagePath,
  }) async {
    String? clean(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
    await _c.rpc('connect_lf_save', params: {
      'p_id': id,
      'p_kind': kind,
      'p_title': title.trim(),
      'p_description': clean(description),
      'p_location': clean(location),
      'p_occurred_on': occurredOn == null
          ? null
          : '${occurredOn.year}-${occurredOn.month.toString().padLeft(2, '0')}-${occurredOn.day.toString().padLeft(2, '0')}',
      'p_image_path': imagePath,
    });
  }

  Future<void> setStatus(String id, String status) async {
    await _c.rpc('connect_lf_set_status', params: {'p_id': id, 'p_status': status});
  }
}

final lostFoundRepositoryProvider = Provider<LostFoundRepository>(
  (ref) => LostFoundRepository(ref.watch(supabaseClientProvider)),
);

final lostFoundListProvider = FutureProvider.autoDispose.family<List<LostFoundItem>, LfQuery>((ref, q) {
  if (ref.watch(currentUserIdProvider) == null) return <LostFoundItem>[];
  return ref.watch(lostFoundRepositoryProvider).list(q);
});

final lostFoundItemProvider = FutureProvider.autoDispose.family<LostFoundItem?, String>(
  (ref, id) => ref.watch(lostFoundRepositoryProvider).get(id),
);

class LostFoundScreen extends ConsumerStatefulWidget {
  const LostFoundScreen({super.key});

  @override
  ConsumerState<LostFoundScreen> createState() => _LostFoundScreenState();
}

class _LostFoundScreenState extends ConsumerState<LostFoundScreen> {
  final _search = TextEditingController();
  String _q = '';
  String? _kind;
  bool _mine = false;

  LfQuery get _query => LfQuery(kind: _kind, search: _q, mine: _mine);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          selectedColor: AppColors.primary,
          labelStyle: TextStyle(
              fontWeight: FontWeight.w600, color: selected ? Colors.white : AppColors.textPrimary),
          onSelected: (_) => onTap(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(lostFoundListProvider(_query));
    return Scaffold(
      appBar: AppBar(
        title: Text(_mine ? 'My reports' : 'Lost and found'),
        actions: [
          IconButton(
            tooltip: _mine ? 'Show everything' : 'My reports',
            icon: Icon(_mine ? Icons.search_rounded : Icons.person_outline_rounded),
            onPressed: () => setState(() => _mine = !_mine),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () async {
          await context.push('/explore/lost-found/form');
          ref.invalidate(lostFoundListProvider);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Report'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => setState(() => _q = v),
            decoration: const InputDecoration(
              hintText: 'Search lost and found items',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _chip('All', _kind == null, () => setState(() => _kind = null)),
              _chip('Lost', _kind == 'lost', () => setState(() => _kind = 'lost')),
              _chip('Found', _kind == 'found', () => setState(() => _kind = 'found')),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async => ref.invalidate(lostFoundListProvider(_query)),
            child: items.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ListView(children: [
                SizedBox(
                  height: 360,
                  child: ErrorState(
                    message: friendlyError(e),
                    onRetry: () => ref.invalidate(lostFoundListProvider(_query)),
                  ),
                ),
              ]),
              data: (list) {
                if (list.isEmpty) {
                  return ListView(children: [
                    SizedBox(
                      height: 380,
                      child: EmptyState(
                        icon: Icons.search_off_rounded,
                        title: _mine ? 'No reports from you' : 'Nothing reported yet',
                        message: 'Lost something, or found something? Tap Report so its owner can find it.',
                      ),
                    ),
                  ]);
                }
                return ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _LfTile(item: list[i]),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class _LfTile extends ConsumerWidget {
  const _LfTile({required this.item});

  final LostFoundItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      padding: const EdgeInsets.all(10),
      onTap: () => context.push('/explore/lost-found/item/${item.id}'),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: item.imagePath == null
              ? Container(
                  width: 72,
                  height: 72,
                  color: AppColors.surfaceGreen,
                  child: const Icon(Icons.inventory_2_outlined, color: AppColors.primary),
                )
              : Image.network(
                  ref.read(lostFoundRepositoryProvider).imageUrl(item.imagePath!),
                  width: 72,
                  height: 72,
                  fit: BoxFit.cover,
                  cacheWidth: 220,
                  errorBuilder: (_, __, ___) => Container(
                      width: 72, height: 72, color: AppColors.surfaceGreen),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: item.isLost ? const Color(0xFFFEF3F2) : AppColors.surfaceGreen,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(item.isLost ? 'LOST' : 'FOUND',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: item.isLost ? AppColors.error : AppColors.primaryDark)),
              ),
              if (item.status == 'resolved')
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Text('Resolved',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                ),
            ]),
            const SizedBox(height: 4),
            Text(item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(
              [if (item.location != null) item.location!, timeAgo(item.createdAt)].join(' · '),
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
          ]),
        ),
      ]),
    );
  }
}

class LostFoundDetailScreen extends ConsumerWidget {
  const LostFoundDetailScreen({super.key, required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(lostFoundItemProvider(itemId));
    final me = ref.watch(currentUserIdProvider);
    final isMod = ref.watch(isModeratorProvider);
    final repo = ref.read(lostFoundRepositoryProvider);

    Future<void> setStatus(String s, {bool pop = false}) async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await repo.setStatus(itemId, s);
        ref.invalidate(lostFoundItemProvider(itemId));
        ref.invalidate(lostFoundListProvider);
        if (pop && context.mounted) context.pop();
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Lost and found')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
            message: friendlyError(e), onRetry: () => ref.invalidate(lostFoundItemProvider(itemId))),
        data: (it) {
          if (it == null) {
            return const EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Not available',
              message: 'This report may have been removed.',
            );
          }
          final mine = it.reporterId == me;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            children: [
              if (it.imagePath != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.network(repo.imageUrl(it.imagePath!),
                      height: 240, width: double.infinity, fit: BoxFit.cover, cacheWidth: 1000),
                ),
              const SizedBox(height: 14),
              Text(it.isLost ? 'LOST' : 'FOUND',
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: it.isLost ? AppColors.error : AppColors.primary)),
              Text(it.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (it.location != null) Text('Where: ${it.location}'),
              if (it.occurredOn != null) Text('When: ${formatDate(it.occurredOn!)}'),
              if (it.status == 'resolved')
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('This has been resolved.',
                      style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary)),
                ),
              if (it.description != null) ...[
                const SizedBox(height: 12),
                Text(it.description!, style: const TextStyle(fontSize: 15, height: 1.45)),
              ],
              const SizedBox(height: 16),
              AppCard(
                child: Row(children: [
                  UserAvatar(name: it.reporterName, path: it.reporterAvatar, radius: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(mine ? 'You reported this' : 'Reported by ${it.reporterName}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              if (!mine && it.status == 'open')
                PrimaryButton(
                  label: it.isLost ? 'I found this' : 'This is mine',
                  icon: Icons.chat_bubble_outline_rounded,
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final router = GoRouter.of(context);
                    try {
                      final cid = await ref.read(messagingRepositoryProvider).startDirect(it.reporterId);
                      ref.invalidate(conversationsProvider);
                      router.push('/chat/$cid');
                    } catch (e) {
                      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
                    }
                  },
                ),
              if (mine) ...[
                PrimaryButton(
                  label: it.status == 'resolved' ? 'Reopen' : 'Mark as resolved',
                  onPressed: () => setStatus(it.status == 'resolved' ? 'open' : 'resolved'),
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Edit',
                  onPressed: () async {
                    await context.push('/explore/lost-found/form', extra: it);
                    ref.invalidate(lostFoundItemProvider(itemId));
                  },
                ),
              ],
              if (mine || isMod) ...[
                const SizedBox(height: 10),
                SecondaryButton(
                  label: mine ? 'Delete' : 'Remove (moderator)',
                  color: AppColors.error,
                  onPressed: () => setStatus('removed', pop: true),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class LostFoundFormScreen extends ConsumerStatefulWidget {
  const LostFoundFormScreen({super.key, this.item});

  final LostFoundItem? item;

  @override
  ConsumerState<LostFoundFormScreen> createState() => _LostFoundFormState();
}

class _LostFoundFormState extends ConsumerState<LostFoundFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _desc;
  late final TextEditingController _loc;
  String _kind = 'lost';
  DateTime? _date;
  XFile? _photo;
  String? _existing;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    _title = TextEditingController(text: i?.title ?? '');
    _desc = TextEditingController(text: i?.description ?? '');
    _loc = TextEditingController(text: i?.location ?? '');
    _kind = i?.kind ?? 'lost';
    _date = i?.occurredOn;
    _existing = i?.imagePath;
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _loc.dispose();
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
      final repo = ref.read(lostFoundRepositoryProvider);
      final path = _photo == null ? _existing : await repo.uploadImage(_photo!.path);
      await repo.save(
        id: widget.item?.id,
        kind: _kind,
        title: _title.text,
        description: _desc.text,
        location: _loc.text,
        occurredOn: _date,
        imagePath: path,
      );
      ref.invalidate(lostFoundListProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(lostFoundRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(widget.item == null ? 'New report' : 'Edit report')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, children: [
                for (final k in const ['lost', 'found'])
                  ChoiceChip(
                    label: Text(k == 'lost' ? 'I lost something' : 'I found something'),
                    selected: _kind == k,
                    showCheckmark: false,
                    selectedColor: AppColors.primary,
                    labelStyle: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _kind == k ? Colors.white : AppColors.textPrimary),
                    onSelected: (_) => setState(() => _kind = k),
                  ),
              ]),
              const SizedBox(height: 14),
              AppTextField(
                controller: _title,
                label: 'What is it?',
                hint: 'Example: Black Tecno phone',
                icon: Icons.inventory_2_outlined,
                textCapitalization: TextCapitalization.sentences,
                validator: (v) {
                  final e = Validators.required(v, 'Title');
                  if (e != null) return e;
                  return v!.trim().length < 3 ? 'Title is too short' : null;
                },
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _loc,
                label: 'Where? (optional)',
                icon: Icons.place_outlined,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 14),
              PickTile(
                label: 'When? (optional)',
                icon: Icons.event_outlined,
                value: _date == null ? null : formatDate(_date!),
                onTap: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _date ?? now,
                    firstDate: DateTime(now.year - 1),
                    lastDate: now,
                  );
                  if (d != null) setState(() => _date = d);
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _desc,
                minLines: 3,
                maxLines: 6,
                maxLength: 1500,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    labelText: 'Details (optional)', alignLabelWithHint: true),
              ),
              if (_photo != null || _existing != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: _photo != null
                      ? Image.file(File(_photo!.path),
                          height: 160, width: double.infinity, fit: BoxFit.cover, cacheWidth: 700)
                      : Image.network(repo.imageUrl(_existing!),
                          height: 160, width: double.infinity, fit: BoxFit.cover, cacheWidth: 700),
                ),
              TextButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        final f = await ImagePicker().pickImage(
                            source: ImageSource.gallery, maxWidth: 1080, imageQuality: 70);
                        if (f != null) setState(() => _photo = f);
                      },
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(_photo == null && _existing == null ? 'Add a photo' : 'Change photo'),
              ),
              if (_error != null) ...[
                ErrorBanner(message: _error!),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              PrimaryButton(label: 'Post report', loading: _saving, onPressed: _save),
            ]),
          ),
        ),
      ),
    );
  }
}
