import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/picker_field.dart';
import '../auth/presentation/error_banner.dart';
import '../lookups/lookup_item.dart';
import 'marketplace_data.dart';

class ListingFormScreen extends ConsumerStatefulWidget {
  const ListingFormScreen({super.key, this.listing, this.initialCategory});

  final Listing? listing;
  final String? initialCategory;

  @override
  ConsumerState<ListingFormScreen> createState() => _ListingFormScreenState();
}

class _ListingFormScreenState extends ConsumerState<ListingFormScreen> {
  static final _categoryOptions = [
    for (final e in marketCategories.entries) LookupItem(id: e.key, name: e.value),
  ];
  static const _conditionOptions = [
    LookupItem(id: 'new', name: 'Brand new'),
    LookupItem(id: 'used', name: 'Used'),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _price;
  late final TextEditingController _location;
  String? _category;
  String? _condition;
  late List<String> _existing;
  final List<XFile> _picked = [];
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final l = widget.listing;
    _title = TextEditingController(text: l?.title ?? '');
    _description = TextEditingController(text: l?.description ?? '');
    _price = TextEditingController(text: l?.price == null ? '' : l!.price!.toStringAsFixed(l.price! % 1 == 0 ? 0 : 2));
    _location = TextEditingController(text: l?.location ?? '');
    _category = l?.category ?? widget.initialCategory;
    _condition = l?.condition;
    _existing = List<String>.from(l?.imagePaths ?? const <String>[]);
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _price.dispose();
    _location.dispose();
    super.dispose();
  }

  int get _count => _existing.length + _picked.length;

  Future<void> _pick() async {
    final remaining = 3 - _count;
    if (remaining <= 0) return;
    final files = await ImagePicker().pickMultiImage(maxWidth: 1080, imageQuality: 70);
    if (files.isEmpty) return;
    setState(() => _picked.addAll(files.take(remaining)));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(marketRepositoryProvider);
      final uploaded = await repo.uploadImages(_picked);
      final priceText = _price.text.trim().replaceAll(',', '');
      final id = await repo.save(
        id: widget.listing?.id,
        category: _category!,
        title: _title.text,
        description: _description.text,
        price: priceText.isEmpty ? null : double.parse(priceText),
        condition: _category == 'items' ? _condition : null,
        location: _location.text,
        images: [..._existing, ...uploaded],
      );
      ref.invalidate(marketListProvider);
      ref.invalidate(listingProvider(id));
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.listing != null;
    final repo = ref.read(marketRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit listing' : 'New listing')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 92,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (var i = 0; i < _existing.length; i++)
                        _Thumb(
                          image: Image.network(repo.imageUrl(_existing[i]),
                              width: 92, height: 92, fit: BoxFit.cover, cacheWidth: 300),
                          onRemove: () => setState(() => _existing.removeAt(i)),
                        ),
                      for (var i = 0; i < _picked.length; i++)
                        _Thumb(
                          image: Image.file(File(_picked[i].path),
                              width: 92, height: 92, fit: BoxFit.cover, cacheWidth: 300),
                          onRemove: () => setState(() => _picked.removeAt(i)),
                        ),
                      if (_count < 3)
                        InkWell(
                          onTap: _pick,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 92,
                            height: 92,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceGreen,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.add_a_photo_outlined, color: AppColors.primary),
                                SizedBox(height: 4),
                                Text('Add photo', style: TextStyle(fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                const Text('Up to 3 photos. They are compressed to save data.',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(height: 14),
                PickerField(
                  label: 'Category',
                  icon: Icons.category_outlined,
                  options: _categoryOptions,
                  initialId: _category,
                  validator: (v) => v == null ? 'Select a category' : null,
                  onChanged: (id) => setState(() => _category = id),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _title,
                  label: 'Title',
                  icon: Icons.title_rounded,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) {
                    final e = Validators.required(v, 'Title');
                    if (e != null) return e;
                    return v!.trim().length < 3 ? 'Title is too short' : null;
                  },
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _price,
                  label: 'Price in naira (optional)',
                  icon: Icons.payments_outlined,
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final n = double.tryParse(v.trim().replaceAll(',', ''));
                    return (n == null || n < 0) ? 'Enter a valid amount' : null;
                  },
                ),
                if (_category == 'items') ...[
                  const SizedBox(height: 14),
                  PickerField(
                    key: const ValueKey('condition'),
                    label: 'Condition (optional)',
                    icon: Icons.verified_outlined,
                    options: _conditionOptions,
                    initialId: _condition,
                    onChanged: (id) => _condition = id,
                  ),
                ],
                const SizedBox(height: 14),
                AppTextField(
                  controller: _location,
                  label: 'Location (optional)',
                  icon: Icons.place_outlined,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _description,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 2000,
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
                const SizedBox(height: 18),
                PrimaryButton(
                  label: editing ? 'Save changes' : 'Publish listing',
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

class _Thumb extends StatelessWidget {
  const _Thumb({required this.image, required this.onRemove});

  final Widget image;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Stack(
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(12), child: image),
          Positioned(
            top: 2,
            right: 2,
            child: InkWell(
              onTap: onRemove,
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0xCC000000),
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(3),
                child: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
