import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../auth/data/auth_repository.dart';
import '../auth/presentation/error_banner.dart';
import '../community/data/community_repository.dart';

class Club {
  const Club({
    required this.id,
    required this.name,
    required this.memberCount,
    required this.joined,
    this.description,
    this.category,
    this.contact,
  });

  final String id;
  final String name;
  final int memberCount;
  final bool joined;
  final String? description;
  final String? category;
  final String? contact;

  factory Club.fromMap(Map<String, dynamic> m) => Club(
        id: m['id'] as String,
        name: m['name'] as String,
        description: m['description'] as String?,
        category: m['category'] as String?,
        contact: m['contact'] as String?,
        memberCount: (m['member_count'] as num).toInt(),
        joined: (m['joined'] as bool?) ?? false,
      );
}

class ClubsRepository {
  ClubsRepository(this._c);

  final SupabaseClient _c;

  Future<List<Club>> list() async {
    final res = await _c.rpc('connect_clubs_list');
    return (res as List).map((e) => Club.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<void> toggle(String id) async {
    await _c.rpc('connect_club_toggle_join', params: {'p_id': id});
  }

  Future<void> save({String? id, required String name, String? description, String? category, String? contact}) async {
    String? clean(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
    await _c.rpc('connect_club_save', params: {
      'p_id': id,
      'p_name': name.trim(),
      'p_description': clean(description),
      'p_category': clean(category),
      'p_contact': clean(contact),
    });
  }

  Future<void> remove(String id) async {
    await _c.rpc('connect_club_remove', params: {'p_id': id});
  }
}

final clubsRepositoryProvider = Provider<ClubsRepository>(
  (ref) => ClubsRepository(ref.watch(supabaseClientProvider)),
);

final clubsProvider = FutureProvider.autoDispose<List<Club>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <Club>[];
  return ref.watch(clubsRepositoryProvider).list();
});

class ClubsScreen extends ConsumerWidget {
  const ClubsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final clubs = ref.watch(clubsProvider);
    final isMod = ref.watch(isModeratorProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Student clubs')),
      floatingActionButton: isMod
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () async {
                await context.push('/explore/clubs/form');
                ref.invalidate(clubsProvider);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add club'),
            )
          : null,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(clubsProvider),
        child: clubs.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [
            SizedBox(
              height: 420,
              child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(clubsProvider)),
            ),
          ]),
          data: (list) {
            if (list.isEmpty) {
              return ListView(children: const [
                SizedBox(
                  height: 420,
                  child: EmptyState(
                    icon: Icons.groups_2_outlined,
                    title: 'No clubs listed yet',
                    message: 'Student clubs and societies will be listed here once added.',
                  ),
                ),
              ]);
            }
            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _ClubTile(club: list[i], canEdit: isMod),
            );
          },
        ),
      ),
    );
  }
}

class _ClubTile extends ConsumerWidget {
  const _ClubTile({required this.club, required this.canEdit});

  final Club club;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      onTap: canEdit
          ? () async {
              await context.push('/explore/clubs/form', extra: club);
              ref.invalidate(clubsProvider);
            }
          : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (club.category != null)
                Text(club.category!.toUpperCase(),
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.primary)),
              Text(club.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
              Text('${club.memberCount} member${club.memberCount == 1 ? '' : 's'}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            ]),
          ),
          club.joined
              ? OutlinedButton(
                  onPressed: () => _toggle(context, ref),
                  child: const Text('Joined'),
                )
              : FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                  onPressed: () => _toggle(context, ref),
                  child: const Text('Join'),
                ),
        ]),
        if (club.description != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(club.description!,
                style: const TextStyle(color: AppColors.textSecondary, height: 1.35)),
          ),
        if (club.contact != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              const Icon(Icons.contact_phone_outlined, size: 16, color: AppColors.primary),
              const SizedBox(width: 6),
              Expanded(child: Text(club.contact!, style: const TextStyle(fontSize: 12.5))),
            ]),
          ),
      ]),
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(clubsRepositoryProvider).toggle(club.id);
      ref.invalidate(clubsProvider);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }
}

class ClubFormScreen extends ConsumerStatefulWidget {
  const ClubFormScreen({super.key, this.club});

  final Club? club;

  @override
  ConsumerState<ClubFormScreen> createState() => _ClubFormState();
}

class _ClubFormState extends ConsumerState<ClubFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _desc;
  late final TextEditingController _cat;
  late final TextEditingController _contact;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = widget.club;
    _name = TextEditingController(text: c?.name ?? '');
    _desc = TextEditingController(text: c?.description ?? '');
    _cat = TextEditingController(text: c?.category ?? '');
    _contact = TextEditingController(text: c?.contact ?? '');
  }

  @override
  void dispose() {
    for (final c in [_name, _desc, _cat, _contact]) {
      c.dispose();
    }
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
      await ref.read(clubsRepositoryProvider).save(
            id: widget.club?.id,
            name: _name.text,
            description: _desc.text,
            category: _cat.text,
            contact: _contact.text,
          );
      ref.invalidate(clubsProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.club != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit club' : 'Add club'),
        actions: [
          if (editing)
            IconButton(
              tooltip: 'Remove club',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                try {
                  await ref.read(clubsRepositoryProvider).remove(widget.club!.id);
                  ref.invalidate(clubsProvider);
                  if (context.mounted) context.pop();
                } catch (e) {
                  if (mounted) setState(() => _error = friendlyError(e));
                }
              },
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(children: [
              AppTextField(
                controller: _name,
                label: 'Club name',
                icon: Icons.groups_2_outlined,
                textCapitalization: TextCapitalization.words,
                validator: (v) {
                  final e = Validators.required(v, 'Club name');
                  if (e != null) return e;
                  return v!.trim().length < 3 ? 'Name is too short' : null;
                },
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _cat,
                label: 'Category (optional)',
                hint: 'Example: Academic, Sports, Religious',
                icon: Icons.label_outline_rounded,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _contact,
                label: 'Contact (optional)',
                icon: Icons.contact_phone_outlined,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _desc,
                minLines: 3,
                maxLines: 6,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                    labelText: 'About the club (optional)', alignLabelWithHint: true),
              ),
              if (_error != null) ...[
                ErrorBanner(message: _error!),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 8),
              PrimaryButton(
                label: editing ? 'Save changes' : 'Add club',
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
