import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers/supabase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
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

const serviceCategories = {
  'health': 'Health',
  'security': 'Security',
  'admin': 'Administration',
  'library': 'Library',
  'ict': 'ICT',
  'finance': 'Finance',
  'transport': 'Transport',
  'accommodation': 'Accommodation',
  'other': 'Other',
};

class CampusService {
  const CampusService({
    required this.id,
    required this.category,
    required this.name,
    this.description,
    this.phone,
    this.email,
    this.location,
    this.hours,
  });

  final String id;
  final String category;
  final String name;
  final String? description;
  final String? phone;
  final String? email;
  final String? location;
  final String? hours;

  String get categoryLabel => serviceCategories[category] ?? category;

  factory CampusService.fromMap(Map<String, dynamic> m) => CampusService(
        id: m['id'] as String,
        category: m['category'] as String,
        name: m['name'] as String,
        description: m['description'] as String?,
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        location: m['location'] as String?,
        hours: m['hours'] as String?,
      );
}

List<Map<String, dynamic>> _rows(dynamic res) =>
    (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

class ServicesRepository {
  ServicesRepository(this._c);

  final SupabaseClient _c;

  Future<List<CampusService>> list() async {
    final res = await _c.rpc('connect_services_list');
    return _rows(res).map(CampusService.fromMap).toList();
  }

  Future<void> save({
    String? id,
    required String category,
    required String name,
    String? description,
    String? phone,
    String? email,
    String? location,
    String? hours,
  }) async {
    String? clean(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
    await _c.rpc('connect_service_save', params: {
      'p_id': id,
      'p_category': category,
      'p_name': name.trim(),
      'p_description': clean(description),
      'p_phone': clean(phone),
      'p_email': clean(email),
      'p_location': clean(location),
      'p_hours': clean(hours),
    });
  }

  Future<void> remove(String id) async {
    await _c.rpc('connect_service_remove', params: {'p_id': id});
  }
}

final servicesRepositoryProvider = Provider<ServicesRepository>(
  (ref) => ServicesRepository(ref.watch(supabaseClientProvider)),
);

final servicesProvider = FutureProvider.autoDispose<List<CampusService>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <CampusService>[];
  return ref.watch(servicesRepositoryProvider).list();
});

class ServicesScreen extends ConsumerWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(servicesProvider);
    final isMod = ref.watch(isModeratorProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Student Services')),
      floatingActionButton: isMod
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () async {
                await context.push('/explore/services/form');
                ref.invalidate(servicesProvider);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            )
          : null,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(servicesProvider),
        child: items.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [
            SizedBox(
              height: 420,
              child: ErrorState(
                message: friendlyError(e),
                onRetry: () => ref.invalidate(servicesProvider),
              ),
            ),
          ]),
          data: (list) {
            if (list.isEmpty) {
              return ListView(children: const [
                SizedBox(
                  height: 420,
                  child: EmptyState(
                    icon: Icons.support_agent_outlined,
                    title: 'No services listed yet',
                    message: 'Useful campus contacts and services will be listed here once added.',
                  ),
                ),
              ]);
            }
            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _ServiceTile(item: list[i], canEdit: isMod),
            );
          },
        ),
      ),
    );
  }
}

class _ServiceTile extends ConsumerWidget {
  const _ServiceTile({required this.item, required this.canEdit});

  final CampusService item;
  final bool canEdit;

  Future<void> _open(BuildContext context, String url) async {
    final ok = await launchUrl(Uri.parse(url));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open that.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      onTap: canEdit
          ? () async {
              await context.push('/explore/services/form', extra: item);
              ref.invalidate(servicesProvider);
            }
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.categoryLabel.toUpperCase(),
              style: const TextStyle(
                  fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.primary)),
          const SizedBox(height: 3),
          Text(item.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          if (item.description != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(item.description!,
                  style: const TextStyle(color: AppColors.textSecondary, height: 1.35)),
            ),
          if (item.location != null || item.hours != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                [
                  if (item.location != null) item.location!,
                  if (item.hours != null) item.hours!,
                ].join(' · '),
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          if (item.phone != null || item.email != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  if (item.phone != null)
                    ActionChip(
                      avatar: const Icon(Icons.call_rounded, size: 18, color: AppColors.primary),
                      label: Text(item.phone!),
                      onPressed: () => _open(context, 'tel:${item.phone!.replaceAll(' ', '')}'),
                    ),
                  if (item.email != null)
                    ActionChip(
                      avatar: const Icon(Icons.mail_outline_rounded, size: 18, color: AppColors.primary),
                      label: Text(item.email!),
                      onPressed: () => _open(context, 'mailto:${item.email}'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ServiceFormScreen extends ConsumerStatefulWidget {
  const ServiceFormScreen({super.key, this.item});

  final CampusService? item;

  @override
  ConsumerState<ServiceFormScreen> createState() => _ServiceFormState();
}

class _ServiceFormState extends ConsumerState<ServiceFormScreen> {
  static final _categoryOptions = [
    for (final e in serviceCategories.entries) LookupItem(id: e.key, name: e.value),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _desc;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _location;
  late final TextEditingController _hours;
  String? _category;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = widget.item;
    _name = TextEditingController(text: s?.name ?? '');
    _desc = TextEditingController(text: s?.description ?? '');
    _phone = TextEditingController(text: s?.phone ?? '');
    _email = TextEditingController(text: s?.email ?? '');
    _location = TextEditingController(text: s?.location ?? '');
    _hours = TextEditingController(text: s?.hours ?? '');
    _category = s?.category;
  }

  @override
  void dispose() {
    for (final c in [_name, _desc, _phone, _email, _location, _hours]) {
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
      await ref.read(servicesRepositoryProvider).save(
            id: widget.item?.id,
            category: _category!,
            name: _name.text,
            description: _desc.text,
            phone: _phone.text,
            email: _email.text,
            location: _location.text,
            hours: _hours.text,
          );
      ref.invalidate(servicesProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    try {
      await ref.read(servicesRepositoryProvider).remove(widget.item!.id);
      ref.invalidate(servicesProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.item != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit service' : 'Add service'),
        actions: [
          if (editing)
            IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _remove,
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                PickerField(
                  label: 'Category',
                  icon: Icons.category_outlined,
                  options: _categoryOptions,
                  initialId: _category,
                  validator: (v) => v == null ? 'Select a category' : null,
                  onChanged: (id) => _category = id,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _name,
                  label: 'Name',
                  icon: Icons.badge_outlined,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) {
                    final e = Validators.required(v, 'Name');
                    if (e != null) return e;
                    return v!.trim().length < 3 ? 'Name is too short' : null;
                  },
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _phone,
                  label: 'Phone (optional)',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _email,
                  label: 'Email (optional)',
                  icon: Icons.mail_outline_rounded,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? null : Validators.email(v),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _location,
                  label: 'Location (optional)',
                  icon: Icons.place_outlined,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _hours,
                  label: 'Opening hours (optional)',
                  icon: Icons.schedule_rounded,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _desc,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 16),
                PrimaryButton(
                  label: editing ? 'Save changes' : 'Add service',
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
