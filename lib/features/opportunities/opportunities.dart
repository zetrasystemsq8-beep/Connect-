import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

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
import '../../core/widgets/picker_field.dart';
import '../auth/data/auth_repository.dart';
import '../auth/presentation/error_banner.dart';
import '../community/data/community_repository.dart';
import '../lookups/lookup_item.dart';

const opportunityKinds = {
  'scholarship': 'Scholarship',
  'internship': 'Internship',
  'competition': 'Competition',
  'programme': 'Programme',
  'job': 'Career',
};

class Opportunity {
  const Opportunity({
    required this.id,
    required this.title,
    required this.kind,
    this.organisation,
    this.description,
    this.applyUrl,
    this.deadline,
    this.location,
  });

  final String id;
  final String title;
  final String kind;
  final String? organisation;
  final String? description;
  final String? applyUrl;
  final DateTime? deadline;
  final String? location;

  String get kindLabel => opportunityKinds[kind] ?? kind;

  factory Opportunity.fromMap(Map<String, dynamic> m) => Opportunity(
        id: m['id'] as String,
        title: m['title'] as String,
        kind: m['kind'] as String,
        organisation: m['organisation'] as String?,
        description: m['description'] as String?,
        applyUrl: m['apply_url'] as String?,
        deadline: m['deadline'] == null ? null : DateTime.parse(m['deadline'] as String),
        location: m['location'] as String?,
      );
}

List<Map<String, dynamic>> _rows(dynamic res) =>
    (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

String _dateString(DateTime d) {
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$m-$day';
}

class OpportunitiesRepository {
  OpportunitiesRepository(this._c);

  final SupabaseClient _c;

  Future<List<Opportunity>> list({String? kind, String? id}) async {
    final res = await _c.rpc('connect_opportunities_list', params: {'p_kind': kind, 'p_id': id});
    return _rows(res).map(Opportunity.fromMap).toList();
  }

  Future<void> save({
    String? id,
    required String title,
    required String kind,
    String? organisation,
    String? description,
    String? applyUrl,
    DateTime? deadline,
    String? location,
  }) async {
    String? clean(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
    await _c.rpc('connect_opportunity_save', params: {
      'p_id': id,
      'p_title': title.trim(),
      'p_kind': kind,
      'p_organisation': clean(organisation),
      'p_description': clean(description),
      'p_apply_url': clean(applyUrl),
      'p_deadline': deadline == null ? null : _dateString(deadline),
      'p_location': clean(location),
    });
  }

  Future<void> close(String id) async {
    await _c.rpc('connect_opportunity_close', params: {'p_id': id});
  }
}

final opportunitiesRepositoryProvider = Provider<OpportunitiesRepository>(
  (ref) => OpportunitiesRepository(ref.watch(supabaseClientProvider)),
);

final opportunitiesProvider =
    FutureProvider.autoDispose.family<List<Opportunity>, String?>((ref, kind) {
  if (ref.watch(currentUserIdProvider) == null) return <Opportunity>[];
  return ref.watch(opportunitiesRepositoryProvider).list(kind: kind);
});

final opportunityProvider =
    FutureProvider.autoDispose.family<Opportunity?, String>((ref, id) async {
  final list = await ref.watch(opportunitiesRepositoryProvider).list(id: id);
  return list.isEmpty ? null : list.first;
});

class OpportunitiesScreen extends ConsumerStatefulWidget {
  const OpportunitiesScreen({super.key});

  @override
  ConsumerState<OpportunitiesScreen> createState() => _OpportunitiesScreenState();
}

class _OpportunitiesScreenState extends ConsumerState<OpportunitiesScreen> {
  String? _kind;

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(opportunitiesProvider(_kind));
    final isMod = ref.watch(isModeratorProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Opportunities')),
      floatingActionButton: isMod
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () async {
                await context.push('/explore/opportunities/form');
                ref.invalidate(opportunitiesProvider);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            )
          : null,
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              children: [
                _chip('All', _kind == null, () => setState(() => _kind = null)),
                for (final e in opportunityKinds.entries)
                  _chip(e.value, _kind == e.key, () => setState(() => _kind = e.key)),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async => ref.invalidate(opportunitiesProvider),
              child: items.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ListView(children: [
                  SizedBox(
                    height: 360,
                    child: ErrorState(
                      message: friendlyError(e),
                      onRetry: () => ref.invalidate(opportunitiesProvider),
                    ),
                  ),
                ]),
                data: (list) {
                  if (list.isEmpty) {
                    return ListView(children: const [
                      SizedBox(
                        height: 380,
                        child: EmptyState(
                          icon: Icons.work_outline_rounded,
                          title: 'No opportunities listed',
                          message: 'Scholarships, internships and competitions will appear here once added.',
                        ),
                      ),
                    ]);
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _OpportunityTile(item: list[i]),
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
              color: selected ? Colors.white : AppColors.textPrimary),
          onSelected: (_) => onTap(),
        ),
      );
}

class _OpportunityTile extends StatelessWidget {
  const _OpportunityTile({required this.item});

  final Opportunity item;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => context.push('/explore/opportunities/item/${item.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.kindLabel.toUpperCase(),
              style: const TextStyle(
                  fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.primary)),
          const SizedBox(height: 4),
          Text(item.title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          if (item.organisation != null)
            Text(item.organisation!, style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          Text(
            item.deadline == null ? 'No deadline listed' : 'Deadline: ${formatDate(item.deadline!)}',
            style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryDark),
          ),
        ],
      ),
    );
  }
}

class OpportunityDetailScreen extends ConsumerWidget {
  const OpportunityDetailScreen({super.key, required this.opportunityId});

  final String opportunityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(opportunityProvider(opportunityId));
    final isMod = ref.watch(isModeratorProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Opportunity')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(opportunityProvider(opportunityId)),
        ),
        data: (o) {
          if (o == null) {
            return const EmptyState(
              icon: Icons.work_off_outlined,
              title: 'No longer available',
              message: 'This opportunity has closed or been removed.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              Text(o.kindLabel.toUpperCase(),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, color: AppColors.primary)),
              const SizedBox(height: 4),
              Text(o.title,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              if (o.organisation != null)
                Text(o.organisation!,
                    style: const TextStyle(fontSize: 15, color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              if (o.deadline != null)
                Text('Deadline: ${formatDate(o.deadline!)}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              if (o.location != null) Text('Location: ${o.location}'),
              if (o.description != null) ...[
                const SizedBox(height: 14),
                Text(o.description!, style: const TextStyle(fontSize: 15, height: 1.45)),
              ],
              const SizedBox(height: 22),
              if (o.applyUrl != null)
                PrimaryButton(
                  label: 'Apply or learn more',
                  icon: Icons.open_in_new_rounded,
                  onPressed: () async {
                    final ok = await launchUrl(Uri.parse(o.applyUrl!),
                        mode: LaunchMode.externalApplication);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Could not open the link.')));
                    }
                  },
                ),
              const SizedBox(height: 8),
              const Text('Always confirm details on the official site before applying.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              if (isMod) ...[
                const SizedBox(height: 14),
                SecondaryButton(
                  label: 'Edit',
                  onPressed: () async {
                    await context.push('/explore/opportunities/form', extra: o);
                    ref.invalidate(opportunityProvider(opportunityId));
                    ref.invalidate(opportunitiesProvider);
                  },
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Close this opportunity',
                  color: AppColors.error,
                  onPressed: () async {
                    try {
                      await ref.read(opportunitiesRepositoryProvider).close(opportunityId);
                      ref.invalidate(opportunitiesProvider);
                      if (context.mounted) context.pop();
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
                      }
                    }
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class OpportunityFormScreen extends ConsumerStatefulWidget {
  const OpportunityFormScreen({super.key, this.item});

  final Opportunity? item;

  @override
  ConsumerState<OpportunityFormScreen> createState() => _OpportunityFormState();
}

class _OpportunityFormState extends ConsumerState<OpportunityFormScreen> {
  static final _kindOptions = [
    for (final e in opportunityKinds.entries) LookupItem(id: e.key, name: e.value),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _org;
  late final TextEditingController _desc;
  late final TextEditingController _url;
  late final TextEditingController _location;
  String? _kind;
  DateTime? _deadline;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final o = widget.item;
    _title = TextEditingController(text: o?.title ?? '');
    _org = TextEditingController(text: o?.organisation ?? '');
    _desc = TextEditingController(text: o?.description ?? '');
    _url = TextEditingController(text: o?.applyUrl ?? '');
    _location = TextEditingController(text: o?.location ?? '');
    _kind = o?.kind;
    _deadline = o?.deadline;
  }

  @override
  void dispose() {
    _title.dispose();
    _org.dispose();
    _desc.dispose();
    _url.dispose();
    _location.dispose();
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
      await ref.read(opportunitiesRepositoryProvider).save(
            id: widget.item?.id,
            title: _title.text,
            kind: _kind!,
            organisation: _org.text,
            description: _desc.text,
            applyUrl: _url.text,
            deadline: _deadline,
            location: _location.text,
          );
      ref.invalidate(opportunitiesProvider);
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
      appBar: AppBar(title: Text(editing ? 'Edit opportunity' : 'Add opportunity')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                PickerField(
                  label: 'Type',
                  icon: Icons.category_outlined,
                  options: _kindOptions,
                  initialId: _kind,
                  validator: (v) => v == null ? 'Select a type' : null,
                  onChanged: (id) => _kind = id,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _title,
                  label: 'Title',
                  icon: Icons.title_rounded,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) {
                    final e = Validators.required(v, 'Title');
                    if (e != null) return e;
                    return v!.trim().length < 3 ? 'Title is too short' : null;
                  },
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _org,
                  label: 'Organisation (optional)',
                  icon: Icons.business_outlined,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _url,
                  label: 'Application link (optional)',
                  icon: Icons.link_rounded,
                  keyboardType: TextInputType.url,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final t = v.trim().toLowerCase();
                    return (t.startsWith('http://') || t.startsWith('https://'))
                        ? null
                        : 'The link must start with https://';
                  },
                ),
                const SizedBox(height: 14),
                PickTile(
                  label: 'Deadline (optional)',
                  icon: Icons.event_outlined,
                  value: _deadline == null ? null : formatDate(_deadline!),
                  onTap: () async {
                    final now = DateTime.now();
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _deadline ?? now,
                      firstDate: DateTime(now.year - 1),
                      lastDate: DateTime(now.year + 3),
                    );
                    if (d != null) setState(() => _deadline = d);
                  },
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _location,
                  label: 'Location (optional)',
                  icon: Icons.place_outlined,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _desc,
                  minLines: 3,
                  maxLines: 8,
                  maxLength: 3000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Details (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 16),
                PrimaryButton(
                  label: editing ? 'Save changes' : 'Publish',
                  loading: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
