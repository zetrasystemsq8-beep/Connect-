// lib/features/businesses/businesses_owner.dart
// CONNECT Batch 8: business-owner experience (register/edit, products & services,
// verification, featured status, advertising campaigns and private analytics).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../advertising/advertising.dart';
import 'businesses_core.dart';
import 'businesses_directory.dart';

// ───────────────────────── MY BUSINESSES ─────────────────────────

class MyBusinessesScreen extends ConsumerStatefulWidget {
  const MyBusinessesScreen({super.key});
  @override
  ConsumerState<MyBusinessesScreen> createState() => _MyBusinessesScreenState();
}

class _MyBusinessesScreenState extends ConsumerState<MyBusinessesScreen> {
  int _v = 0;

  Future<void> _register() async {
    await bizPush<bool>(context, const BusinessFormScreen());
    if (mounted) setState(() => _v++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('My businesses'),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: BizTheme.primary,
        foregroundColor: Colors.white,
        onPressed: _register,
        icon: const Icon(Icons.add_business_outlined),
        label: const Text('Register business'),
      ),
      body: BizAsync<List<BizSummary>>(
        key: ValueKey(_v),
        skeleton: const BizListSkeleton(),
        load: () => ref.read(bizRepoProvider).myList(),
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return BizEmptyState(
              icon: Icons.storefront_outlined,
              title: 'No business yet',
              message: 'Register your business to reach students across campus. Listing is free.',
              actionLabel: 'Register your business',
              onAction: _register,
            );
          }
          return RefreshIndicator(
            color: BizTheme.primary,
            onRefresh: reload,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (_, i) {
                final b = list[i];
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  BizCard(
                    biz: b,
                    showStatus: true,
                    onTap: () async {
                      await bizPush<void>(context, BusinessManageScreen(businessId: b.id));
                      reload();
                    },
                  ),
                  if (b.status == 'rejected' && (b.reviewNote ?? '').isNotEmpty) ...[
                    const SizedBox(height: 8),
                    BizNotice(
                      icon: Icons.error_outline_rounded,
                      color: BizTheme.danger,
                      message: 'Not approved: ${b.reviewNote}. Edit your details and submit again.',
                    ),
                  ],
                  if (b.status == 'suspended' && (b.suspendedReason ?? '').isNotEmpty) ...[
                    const SizedBox(height: 8),
                    BizNotice(
                      icon: Icons.block_rounded,
                      color: BizTheme.danger,
                      message: 'Suspended: ${b.suspendedReason}',
                    ),
                  ],
                  if (b.status == 'pending') ...[
                    const SizedBox(height: 8),
                    const BizNotice(
                      icon: Icons.hourglass_top_rounded,
                      color: BizTheme.warning,
                      message: 'Waiting for admin approval. You will see it in the directory once approved.',
                    ),
                  ],
                ]);
              },
            ),
          );
        },
      ),
    );
  }
}

// ───────────────────────── BUSINESS FORM ─────────────────────────

class BusinessFormScreen extends ConsumerStatefulWidget {
  const BusinessFormScreen({super.key, this.businessId});
  final String? businessId;
  @override
  ConsumerState<BusinessFormScreen> createState() => _BusinessFormScreenState();
}

class _BusinessFormScreenState extends ConsumerState<BusinessFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _owner = TextEditingController();
  final _desc = TextEditingController();
  final _loc = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _ig = TextEditingController();
  final _fb = TextEditingController();
  final _tt = TextEditingController();
  final _web = TextEditingController();

  String? _id;
  String? _cat;
  String _status = 'draft';
  List<BizCategory> _cats = [];
  final List<String> _photos = [];
  bool _loading = true, _busy = false, _photoBusy = false;
  String? _loadError;

  bool get _lockedIdentity => _status == 'approved';
  bool get _canSubmit => _id != null && (_status == 'draft' || _status == 'rejected');

  @override
  void initState() {
    super.initState();
    _id = widget.businessId;
    _init();
  }

  @override
  void dispose() {
    for (final c in [_name, _owner, _desc, _loc, _phone, _email, _ig, _fb, _tt, _web]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    final repo = ref.read(bizRepoProvider);
    try {
      _cats = await repo.categories();
      if (_id != null) {
        final d = await repo.get(_id!);
        _name.text = d.summary.name;
        _owner.text = d.ownerName;
        _desc.text = d.description;
        _loc.text = d.summary.location;
        _phone.text = d.phone;
        _email.text = d.email ?? '';
        _ig.text = d.social['instagram'] ?? '';
        _fb.text = d.social['facebook'] ?? '';
        _tt.text = d.social['tiktok'] ?? '';
        _web.text = d.social['website'] ?? '';
        _cat = d.summary.categoryId;
        _status = d.summary.status;
        _photos
          ..clear()
          ..addAll(d.photos);
      }
    } catch (e) {
      _loadError = friendlyError(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  Map<String, String> _social() {
    final m = <String, String>{};
    void put(String k, TextEditingController c) {
      final v = c.text.trim();
      if (v.isNotEmpty) m[k] = v;
    }

    put('instagram', _ig);
    put('facebook', _fb);
    put('tiktok', _tt);
    put('website', _web);
    return m;
  }

  Future<bool> _save({bool quiet = false}) async {
    if (!(_form.currentState?.validate() ?? false)) {
      bizSnack(context, 'Please fix the highlighted fields.', error: true);
      return false;
    }
    setState(() => _busy = true);
    try {
      final firstSave = _id == null;
      final id = await ref.read(bizRepoProvider).save(
            id: _id,
            name: _name.text.trim(),
            ownerName: _owner.text.trim(),
            categoryId: _cat,
            description: _desc.text.trim(),
            location: _loc.text.trim(),
            phone: _phone.text.trim(),
            email: _email.text.trim().isEmpty ? null : _email.text.trim(),
            social: _social(),
            photos: List<String>.from(_photos),
          );
      _id = id;
      if (mounted && !quiet) {
        bizSnack(context, firstSave ? 'Saved. You can now add photos.' : 'Changes saved.');
      }
      return true;
    } catch (e) {
      if (mounted) bizSnack(context, friendlyError(e), error: true);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!await _save(quiet: true)) return;
    if (_cat == null) {
      bizSnack(context, 'Choose a category before submitting.', error: true);
      return;
    }
    if (_desc.text.trim().length < 20) {
      bizSnack(context, 'Add a description (at least 20 characters).', error: true);
      return;
    }
    if (_loc.text.trim().length < 3) {
      bizSnack(context, 'Add your business location.', error: true);
      return;
    }
    final ok = await bizConfirm(
      context,
      title: 'Submit for approval?',
      message: 'An admin will review your business. It appears in the directory once approved.',
      confirmLabel: 'Submit',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(bizRepoProvider).submit(_id!);
      if (!mounted) return;
      bizSnack(context, 'Submitted. We will review it shortly.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) bizSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addPhoto() async {
    if (_id == null || _photos.length >= 5 || _photoBusy) return;
    final x = await pickBizImage();
    if (x == null || !mounted) return;
    setState(() => _photoBusy = true);
    final repo = ref.read(bizRepoProvider);
    String? path;
    try {
      path = await repo.uploadPublicImage(businessId: _id!, file: x);
      _photos.add(path);
      if (!await _save(quiet: true)) {
        _photos.remove(path);
        await repo.deletePublicImage(path);
      } else if (mounted) {
        bizSnack(context, 'Photo added.');
      }
    } catch (e) {
      if (path != null) _photos.remove(path);
      if (mounted) bizSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _removePhoto(String path) async {
    final ok = await bizConfirm(
      context,
      title: 'Remove photo?',
      message: 'This photo will be removed from your business.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (!ok || !mounted) return;
    final idx = _photos.indexOf(path);
    _photos.remove(path);
    setState(() => _photoBusy = true);
    if (await _save(quiet: true)) {
      await ref.read(bizRepoProvider).deletePublicImage(path);
    } else if (idx >= 0) {
      _photos.insert(idx, path);
    }
    if (mounted) setState(() => _photoBusy = false);
  }

  Widget _field(
    TextEditingController c,
    String label, {
    IconData? icon,
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboard,
    String? Function(String?)? validator,
    String? helper,
    bool enabled = true,
    String? hint,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          enabled: enabled,
          maxLines: maxLines,
          minLines: maxLines > 1 ? 3 : 1,
          maxLength: maxLength,
          keyboardType: keyboard,
          validator: validator,
          decoration: BizTheme.input(label, icon: icon, helper: helper, hint: hint),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final editing = widget.businessId != null || _id != null;
    return Scaffold(
        backgroundColor: BizTheme.background,
        appBar: bizAppBar(editing ? 'Edit business' : 'Register business'),
        body: _loading
            ? const BizLoading()
            : _loadError != null
                ? BizErrorState(
                    message: _loadError!,
                    onRetry: () {
                      setState(() {
                        _loading = true;
                        _loadError = null;
                      });
                      _init();
                    },
                  )
                : Form(
                    key: _form,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                      children: [
                        if (_lockedIdentity)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: BizNotice(
                              message: 'Name, owner and category of an approved business can only be changed by an admin.',
                            ),
                          ),
                        _field(
                          _name,
                          'Business name',
                          icon: Icons.storefront_outlined,
                          maxLength: 80,
                          enabled: !_lockedIdentity,
                          validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your business name' : null,
                        ),
                        _field(
                          _owner,
                          "Owner's name",
                          icon: Icons.person_outline_rounded,
                          maxLength: 80,
                          enabled: !_lockedIdentity,
                          validator: (v) => (v ?? '').trim().length < 2 ? "Enter the owner's name" : null,
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: DropdownButtonFormField<String>(
                            value: _cats.any((c) => c.id == _cat) ? _cat : null,
                            isExpanded: true,
                            decoration: BizTheme.input('Category', icon: Icons.category_outlined),
                            items: [
                              for (final c in _cats) DropdownMenuItem(value: c.id, child: Text(c.name)),
                            ],
                            onChanged: _lockedIdentity ? null : (v) => setState(() => _cat = v),
                          ),
                        ),
                        _field(
                          _desc,
                          'Description',
                          icon: Icons.notes_rounded,
                          maxLines: 5,
                          maxLength: 1000,
                          helper: 'What you sell or offer, opening hours, delivery, etc. (at least 20 characters to submit)',
                        ),
                        _field(
                          _loc,
                          'Business location',
                          icon: Icons.place_outlined,
                          maxLength: 200,
                          hint: 'e.g. Behind Hall 3, Ile-Ife road',
                        ),
                        _field(
                          _phone,
                          'Contact phone number',
                          icon: Icons.phone_outlined,
                          keyboard: TextInputType.phone,
                          maxLength: 20,
                          validator: (v) {
                            final t = (v ?? '').replaceAll(RegExp(r'[\s-]'), '');
                            return RegExp(r'^\+?[0-9]{7,15}$').hasMatch(t) ? null : 'Enter a valid phone number';
                          },
                        ),
                        _field(
                          _email,
                          'Email (optional)',
                          icon: Icons.mail_outline_rounded,
                          keyboard: TextInputType.emailAddress,
                          validator: (v) {
                            final t = (v ?? '').trim();
                            if (t.isEmpty) return null;
                            return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'Enter a valid email';
                          },
                        ),
                        const BizSectionTitle('Social links (optional)'),
                        _field(_ig, 'Instagram', icon: Icons.camera_alt_outlined, hint: '@yourbusiness'),
                        _field(_fb, 'Facebook', icon: Icons.facebook_outlined),
                        _field(_tt, 'TikTok', icon: Icons.music_note_rounded, hint: '@yourbusiness'),
                        _field(_web, 'Website', icon: Icons.language_rounded, keyboard: TextInputType.url),
                        BizSectionTitle('Photos', trailing: Text('${_photos.length}/5', style: BizTheme.small)),
                        if (_id == null)
                          const BizNotice(message: 'Save your business first, then you can add up to 5 photos.')
                        else
                          Wrap(spacing: 10, runSpacing: 10, children: [
                            for (final p in _photos)
                              Stack(children: [
                                SizedBox(
                                  width: 96,
                                  height: 96,
                                  child: BizImage(path: p, cacheWidth: 300, borderRadius: BorderRadius.circular(12)),
                                ),
                                Positioned(
                                  right: 4,
                                  top: 4,
                                  child: GestureDetector(
                                    onTap: _photoBusy ? null : () => _removePhoto(p),
                                    child: Container(
                                      width: 24,
                                      height: 24,
                                      decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                                      child: const Icon(Icons.close_rounded, size: 15, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ]),
                            if (_photos.length < 5)
                              InkWell(
                                onTap: _photoBusy ? null : _addPhoto,
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  width: 96,
                                  height: 96,
                                  decoration: BoxDecoration(
                                    color: BizTheme.surface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: BizTheme.primary.withOpacity(0.4)),
                                  ),
                                  child: _photoBusy
                                      ? const Center(
                                          child: SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(strokeWidth: 2.4, color: BizTheme.primary),
                                          ),
                                        )
                                      : const Icon(Icons.add_a_photo_outlined, color: BizTheme.primary, size: 28),
                                ),
                              ),
                          ]),
                        const SizedBox(height: 4),
                        const Text('Photos are compressed on your phone to save data.', style: BizTheme.small),
                        const SizedBox(height: 24),
                        FilledButton(
                          style: bizFilled(),
                          onPressed: _busy ? null : () => _save(),
                          child: _busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                                )
                              : Text(_id == null ? 'Save business' : 'Save changes'),
                        ),
                        if (_canSubmit) ...[
                          const SizedBox(height: 10),
                          OutlinedButton(
                            style: bizOutlined(),
                            onPressed: _busy ? null : _submit,
                            child: const Text('Submit for approval'),
                          ),
                        ],
                      ],
                    ),
                  ),
    );
  }
}

// ───────────────────────── MANAGE (tabs) ─────────────────────────

class BusinessManageScreen extends ConsumerWidget {
  const BusinessManageScreen({super.key, required this.businessId});
  final String businessId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Manage business'),
      body: BizAsync<BizDetail>(
        load: () => ref.read(bizRepoProvider).get(businessId),
        builder: (context, d, reload) {
          final approved = d.summary.status == 'approved';
          return DefaultTabController(
            length: 5,
            child: Column(children: [
              Container(
                color: BizTheme.background,
                child: const TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: BizTheme.primaryDark,
                  unselectedLabelColor: BizTheme.muted,
                  indicatorColor: BizTheme.primary,
                  labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  tabs: [
                    Tab(text: 'Overview'),
                    Tab(text: 'Products'),
                    Tab(text: 'Verified'),
                    Tab(text: 'Featured'),
                    Tab(text: 'Ads'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(children: [
                  _OverviewTab(detail: d, reload: reload),
                  _ItemsTab(biz: d, approved: approved),
                  _VerificationTab(biz: d),
                  _FeaturedTab(biz: d),
                  _CampaignsTab(biz: d),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({required this.detail, required this.reload});
  final BizDetail detail;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = detail.summary;
    String msg;
    Color color;
    IconData icon;
    switch (s.status) {
      case 'approved':
        msg = 'Live in the directory. Students can find and contact you.';
        color = BizTheme.primary;
        icon = Icons.check_circle_outline_rounded;
        break;
      case 'pending':
        msg = 'Waiting for admin approval.';
        color = BizTheme.warning;
        icon = Icons.hourglass_top_rounded;
        break;
      case 'rejected':
        msg = 'Not approved. Update your details and submit again.';
        color = BizTheme.danger;
        icon = Icons.error_outline_rounded;
        break;
      case 'suspended':
        msg = 'Suspended and hidden from the directory.';
        color = BizTheme.danger;
        icon = Icons.block_rounded;
        break;
      default:
        msg = 'Draft. Finish your profile and submit it for approval.';
        color = BizTheme.muted;
        icon = Icons.edit_note_rounded;
    }
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      BizCard(
        biz: s,
        showStatus: true,
        onTap: () => bizPush<void>(context, BusinessProfileScreen(businessId: s.id)),
      ),
      const SizedBox(height: 12),
      BizNotice(message: msg, icon: icon, color: color),
      const SizedBox(height: 14),
      if (s.status != 'suspended') ...[
        _Completeness(
          d: detail,
          onEdit: () async {
            await bizPush<bool>(context, BusinessFormScreen(businessId: s.id));
            reload();
          },
        ),
        const SizedBox(height: 14),
      ],
      FilledButton.icon(
        style: bizFilled(),
        onPressed: s.status == 'suspended'
            ? null
            : () async {
                await bizPush<bool>(context, BusinessFormScreen(businessId: s.id));
                reload();
              },
        icon: const Icon(Icons.edit_outlined, size: 18),
        label: Text(s.status == 'draft' || s.status == 'rejected' ? 'Edit & submit' : 'Edit profile & photos'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        style: bizOutlined(),
        onPressed: () => bizPush<void>(context, BusinessProfileScreen(businessId: s.id)),
        icon: const Icon(Icons.visibility_outlined, size: 18),
        label: const Text('Preview public page'),
      ),
      const BizSectionTitle('Status at a glance'),
      BizPanel(
        child: Column(children: [
          _row('Directory', statusLabel(s.status), statusColor(s.status)),
          const Divider(height: 20, color: BizTheme.line),
          _row(
            'Verification',
            s.verified ? 'Verified' : statusLabel(s.verification),
            s.verified ? BizTheme.primary : statusColor(s.verification),
          ),
          const Divider(height: 20, color: BizTheme.line),
          _row(
            'Featured',
            s.featured ? 'Until ${formatDate(s.featuredUntil)}' : 'Not featured',
            s.featured ? BizTheme.gold : BizTheme.muted,
          ),
        ]),
      ),
      const SizedBox(height: 10),
      const Text(
        'Verified and Featured are separate. Paying for a featured spot never gives verification.',
        style: BizTheme.small,
      ),
    ]);
  }

  Widget _row(String k, String v, Color c) => Row(children: [
        Text(k, style: BizTheme.body),
        const Spacer(),
        Text(v, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c)),
      ]);
}

class _Task {
  const _Task(this.label, this.done, this.tab);
  final String label;
  final bool done;
  final int tab; // -1 = edit profile, otherwise tab index
}

/// Profile strength ring + checklist that nudges owners toward a complete, trusted listing.
class _Completeness extends StatelessWidget {
  const _Completeness({required this.d, required this.onEdit});
  final BizDetail d;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final s = d.summary;
    final tasks = <_Task>[
      _Task('Add at least 3 photos', d.photos.length >= 3, -1),
      _Task('Write a clear description (40+ characters)', d.description.trim().length >= 40, -1),
      _Task('Add an email or social link', (d.email ?? '').isNotEmpty || d.social.isNotEmpty, -1),
      _Task('List 3 or more products or services', d.items.length >= 3, 1),
      if (s.status == 'approved') _Task('Get verified', s.verified, 2),
    ];
    final done = tasks.where((t) => t.done).length;
    final frac = done / tasks.length;
    final complete = done == tasks.length;

    return BizPanel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(
            width: 58,
            height: 58,
            child: Stack(fit: StackFit.expand, children: [
              CircularProgressIndicator(
                value: frac,
                strokeWidth: 6,
                backgroundColor: BizTheme.surface,
                color: BizTheme.primary,
              ),
              Center(
                child: Text(
                  '${(frac * 100).round()}%',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: BizTheme.primaryDark),
                ),
              ),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(complete ? 'Your profile is complete' : 'Strengthen your profile', style: BizTheme.h2),
              const SizedBox(height: 2),
              Text(
                complete
                    ? 'Complete, trusted profiles get contacted more.'
                    : 'Students contact businesses that look complete and trustworthy.',
                style: BizTheme.small,
              ),
            ]),
          ),
        ]),
        if (!complete) ...[
          const SizedBox(height: 12),
          for (final t in tasks)
            InkWell(
              onTap: t.done
                  ? null
                  : () {
                      if (t.tab < 0) {
                        onEdit();
                      } else {
                        DefaultTabController.of(context).animateTo(t.tab);
                      }
                    },
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  Icon(
                    t.done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    size: 21,
                    color: t.done ? BizTheme.primary : BizTheme.muted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      t.label,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: t.done ? BizTheme.muted : BizTheme.ink,
                        decoration: t.done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                  if (!t.done) const Icon(Icons.chevron_right_rounded, size: 20, color: BizTheme.muted),
                ]),
              ),
            ),
        ],
      ]),
    );
  }
}

// ───────────────────────── PRODUCTS & SERVICES ─────────────────────────

class _ItemsTab extends ConsumerStatefulWidget {
  const _ItemsTab({required this.biz, required this.approved});
  final BizDetail biz;
  final bool approved;
  @override
  ConsumerState<_ItemsTab> createState() => _ItemsTabState();
}

class _ItemsTabState extends ConsumerState<_ItemsTab> with AutomaticKeepAliveClientMixin {
  int _v = 0;
  @override
  bool get wantKeepAlive => true;

  Future<void> _edit([BizItem? item]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _ItemSheet(businessId: widget.biz.summary.id, item: item),
    );
    if (saved == true && mounted) setState(() => _v++);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.biz.summary.status == 'suspended') {
      return const BizEmptyState(
        icon: Icons.block_rounded,
        title: 'Business suspended',
        message: 'Products and services cannot be edited while the business is suspended.',
      );
    }
    return BizAsync<List<BizItem>>(
      key: ValueKey(_v),
      load: () => ref.read(bizRepoProvider).myItems(widget.biz.summary.id),
      builder: (context, items, reload) {
        return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          if (!widget.approved)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: BizNotice(
                message: 'You can prepare your products now. They are visible to students once the business is approved.',
              ),
            ),
          FilledButton.icon(
            style: bizFilled(),
            onPressed: items.length >= 50 ? null : () => _edit(),
            icon: const Icon(Icons.add_rounded, size: 20),
            label: Text(items.length >= 50 ? 'Listing limit reached (50)' : 'Add product or service'),
          ),
          const SizedBox(height: 14),
          if (items.isEmpty)
            const SizedBox(
              height: 280,
              child: BizEmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'Nothing listed yet',
                message: 'Show students what you sell or offer. Prices are optional. CONNECT does not process payments.',
              ),
            )
          else
            for (final it in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: BizPanel(
                  padding: const EdgeInsets.all(10),
                  child: Row(children: [
                    SizedBox(
                      width: 64,
                      height: 64,
                      child: BizImage(
                        path: it.imagePath,
                        cacheWidth: 200,
                        icon: it.kind == 'service' ? Icons.handyman_outlined : Icons.shopping_bag_outlined,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(it.name, style: BizTheme.h2, maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 3),
                        Text(
                          '${it.price == null ? 'No price' : formatNaira(it.price!)}  ·  ${it.availabilityLabel}',
                          style: BizTheme.small,
                        ),
                      ]),
                    ),
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined, size: 20, color: BizTheme.primaryDark),
                      onPressed: () => _edit(it),
                    ),
                    IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.delete_outline_rounded, size: 21, color: BizTheme.danger),
                      onPressed: () async {
                        final ok = await bizConfirm(
                          context,
                          title: 'Remove "${it.name}"?',
                          message: 'It will no longer be shown to students.',
                          confirmLabel: 'Remove',
                          danger: true,
                        );
                        if (!ok || !context.mounted) return;
                        final done = await bizRun(context, () => ref.read(bizRepoProvider).itemArchive(it.id), ok: 'Removed.');
                        if (done) reload();
                      },
                    ),
                  ]),
                ),
              ),
        ]);
      },
    );
  }
}

class _ItemSheet extends ConsumerStatefulWidget {
  const _ItemSheet({required this.businessId, this.item});
  final String businessId;
  final BizItem? item;
  @override
  ConsumerState<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends ConsumerState<_ItemSheet> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _desc = TextEditingController();
  final _price = TextEditingController();
  String _kind = 'product';
  String _avail = 'available';
  String? _image;
  bool _busy = false, _imgBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    if (i != null) {
      _name.text = i.name;
      _desc.text = i.description;
      _price.text = i.price == null ? '' : (i.price! == i.price!.roundToDouble() ? i.price!.round().toString() : i.price.toString());
      _kind = i.kind;
      _avail = i.availability;
      _image = i.imagePath;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final x = await pickBizImage();
    if (x == null || !mounted) return;
    setState(() {
      _imgBusy = true;
      _error = null;
    });
    try {
      final p = await ref.read(bizRepoProvider).uploadPublicImage(businessId: widget.businessId, file: x);
      if (mounted) setState(() => _image = p);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _imgBusy = false);
    }
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final t = _price.text.trim();
      await ref.read(bizRepoProvider).itemSave(
            id: widget.item?.id,
            businessId: widget.businessId,
            kind: _kind,
            name: _name.text.trim(),
            description: _desc.text.trim(),
            price: t.isEmpty ? null : num.parse(t),
            imagePath: _image,
            availability: _avail,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(widget.item == null ? 'Add product or service' : 'Edit listing', style: BizTheme.h1),
              const SizedBox(height: 14),
              Row(children: [
                for (final k in const ['product', 'service'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(k == 'product' ? 'Product' : 'Service'),
                      selected: _kind == k,
                      showCheckmark: false,
                      selectedColor: BizTheme.primary,
                      backgroundColor: Colors.white,
                      side: BorderSide(color: _kind == k ? BizTheme.primary : BizTheme.line),
                      labelStyle: TextStyle(
                        color: _kind == k ? Colors.white : BizTheme.ink,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) => setState(() => _kind = k),
                    ),
                  ),
              ]),
              const SizedBox(height: 14),
              TextFormField(
                controller: _name,
                maxLength: 80,
                decoration: BizTheme.input('Name'),
                validator: (v) => (v ?? '').trim().length < 2 ? 'Enter a name' : null,
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _desc,
                maxLength: 500,
                maxLines: 3,
                minLines: 2,
                decoration: BizTheme.input('Description (optional)'),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: BizTheme.input('Price in ₦ (optional)', helper: 'Leave empty to show "Ask for price".'),
                validator: (v) {
                  final t = (v ?? '').trim();
                  if (t.isEmpty) return null;
                  final n = num.tryParse(t);
                  return (n == null || n < 0 || n > 100000000) ? 'Enter a valid price' : null;
                },
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                value: _avail,
                decoration: BizTheme.input('Availability'),
                items: const [
                  DropdownMenuItem(value: 'available', child: Text('Available')),
                  DropdownMenuItem(value: 'out_of_stock', child: Text('Out of stock')),
                  DropdownMenuItem(value: 'unavailable', child: Text('Unavailable')),
                ],
                onChanged: (v) => setState(() => _avail = v ?? 'available'),
              ),
              const SizedBox(height: 14),
              Row(children: [
                SizedBox(
                  width: 72,
                  height: 72,
                  child: _imgBusy
                      ? const Center(child: CircularProgressIndicator(strokeWidth: 2.4, color: BizTheme.primary))
                      : BizImage(path: _image, cacheWidth: 220, borderRadius: BorderRadius.circular(12)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: OutlinedButton.icon(
                    style: bizOutlined(),
                    onPressed: _imgBusy ? null : _pickImage,
                    icon: const Icon(Icons.image_outlined, size: 18),
                    label: Text(_image == null ? 'Add image' : 'Change image'),
                  ),
                ),
              ]),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: BizTheme.danger, fontSize: 13)),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: bizFilled(),
                  onPressed: (_busy || _imgBusy) ? null : _save,
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                        )
                      : const Text('Save'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── VERIFICATION ─────────────────────────

class _VerificationTab extends ConsumerStatefulWidget {
  const _VerificationTab({required this.biz});
  final BizDetail biz;
  @override
  ConsumerState<_VerificationTab> createState() => _VerificationTabState();
}

class _VerificationTabState extends ConsumerState<_VerificationTab> with AutomaticKeepAliveClientMixin {
  int _v = 0;
  BizFile? _identity, _proof;
  bool _busy = false;

  @override
  bool get wantKeepAlive => true;

  Future<void> _choose(bool identity) async {
    try {
      final f = await pickEvidence(context);
      if (f == null || !mounted) return;
      if (f.bytes.length > 5242880) {
        bizSnack(context, 'File is too large (max 5 MB).', error: true);
        return;
      }
      setState(() {
        if (identity) {
          _identity = f;
        } else {
          _proof = f;
        }
      });
    } catch (e) {
      if (mounted) bizSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _submit() async {
    if (_identity == null || _proof == null) {
      bizSnack(context, 'Add both identity evidence and proof of business.', error: true);
      return;
    }
    final ok = await bizConfirm(
      context,
      title: 'Submit for verification?',
      message:
          'Your documents are stored privately and only reviewed by CONNECT admins. They are deleted 30 days after the decision.',
      confirmLabel: 'Submit',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final repo = ref.read(bizRepoProvider);
    final id = widget.biz.summary.id;
    try {
      final p1 = await repo.uploadEvidence(businessId: id, file: _identity!);
      final p2 = await repo.uploadEvidence(businessId: id, file: _proof!);
      await repo.verificationSubmit(id, [
        {'kind': 'identity', 'path': p1},
        {'kind': 'business_proof', 'path': p2},
      ]);
      if (!mounted) return;
      bizSnack(context, 'Submitted for review.');
      setState(() {
        _identity = null;
        _proof = null;
        _v++;
      });
    } catch (e) {
      if (mounted) bizSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _slot(String title, String hint, BizFile? f, bool identity) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: BizPanel(
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: BizTheme.surface, borderRadius: BorderRadius.circular(12)),
              child: Icon(
                f == null
                    ? (identity ? Icons.badge_outlined : Icons.receipt_long_outlined)
                    : Icons.check_circle_rounded,
                color: BizTheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: BizTheme.label),
                const SizedBox(height: 2),
                Text(f?.name ?? hint, style: BizTheme.small, maxLines: 2, overflow: TextOverflow.ellipsis),
              ]),
            ),
            TextButton(
              onPressed: _busy ? null : () => _choose(identity),
              child: Text(f == null ? 'Add' : 'Change'),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = widget.biz.summary;
    if (s.status != 'approved') {
      return const BizEmptyState(
        icon: Icons.verified_outlined,
        title: 'Verification opens after approval',
        message: 'Get your business approved first, then you can apply for the Verified badge.',
      );
    }
    return BizAsync<Map<String, dynamic>>(
      key: ValueKey(_v),
      load: () => ref.read(bizRepoProvider).verificationMy(s.id),
      builder: (context, v, reload) {
        final state = jStr(v['state'], 'none');
        final fee = jNum(v['fee_ngn']);
        final note = jStr(v['note']);
        final decided = jDate(v['decided_at']);
        return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          if (state == 'approved')
            BizPanel(
              color: BizTheme.surface,
              child: Column(children: [
                const Icon(Icons.verified_rounded, size: 46, color: BizTheme.primary),
                const SizedBox(height: 8),
                const Text('Your business is verified', style: BizTheme.h2),
                const SizedBox(height: 4),
                Text(
                  decided == null ? '' : 'Approved on ${formatDate(decided)}',
                  style: BizTheme.small,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your documents are deleted 30 days after the decision, unless the law requires CONNECT to keep them.',
                  style: BizTheme.small,
                  textAlign: TextAlign.center,
                ),
              ]),
            )
          else if (state == 'submitted')
            const BizPanel(
              color: BizTheme.surface,
              child: Row(children: [
                Icon(Icons.hourglass_top_rounded, color: BizTheme.warning, size: 30),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Your verification request is being reviewed. We will update this page when a decision is made.',
                    style: BizTheme.body,
                  ),
                ),
              ]),
            )
          else ...[
            if (state == 'rejected' || state == 'revoked')
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: BizNotice(
                  icon: Icons.error_outline_rounded,
                  color: BizTheme.danger,
                  message: state == 'rejected'
                      ? 'Your last request was not approved${note.isEmpty ? '.' : ': $note'} You can apply again.'
                      : 'Verification was removed${note.isEmpty ? '.' : ': $note'} You can apply again.',
                ),
              ),
            const BizPanel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('What the Verified badge means', style: BizTheme.h2),
                SizedBox(height: 6),
                Text(
                  'An admin has checked the owner\'s identity and proof that the business really operates. '
                  'It is never granted for paying for ads or a featured spot.',
                  style: BizTheme.small,
                ),
              ]),
            ),
            const SizedBox(height: 12),
            if (fee != null)
              BizNotice(
                icon: Icons.account_balance_outlined,
                color: BizTheme.warning,
                message:
                    'Verification fee: ${formatNaira(fee)}. Pay by bank transfer outside CONNECT, then ask an admin to record your payment. '
                    'You can submit once it is confirmed. Business ID: ${s.id}',
              )
            else
              const BizNotice(message: 'There is currently no fee for verification.'),
            const BizSectionTitle('Your documents'),
            _slot("Owner's identity", 'National ID, student ID, driver\'s licence or passport', _identity, true),
            _slot(
              'Proof of business',
              'CAC certificate, shop receipt, stall photo, social page screenshot, etc.',
              _proof,
              false,
            ),
            const Text(
              'Photos or PDF, up to 5 MB each. Stored privately, never public, and deleted 30 days after the decision.',
              style: BizTheme.small,
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: bizFilled(),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                    )
                  : const Text('Submit for verification'),
            ),
          ],
        ]);
      },
    );
  }
}

// ───────────────────────── FEATURED ─────────────────────────

class _FeaturedTab extends ConsumerWidget {
  const _FeaturedTab({required this.biz});
  final BizDetail biz;

  Widget _step(int n, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: BizTheme.primary, shape: BoxShape.circle),
            child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: BizTheme.body)),
        ]),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = biz.summary;
    if (s.status != 'approved') {
      return const BizEmptyState(
        icon: Icons.star_outline_rounded,
        title: 'Featured opens after approval',
        message: 'Only approved businesses can be featured.',
      );
    }
    return BizAsync<List<BizPrice>>(
      load: () => ref.read(bizRepoProvider).prices(),
      builder: (context, prices, reload) {
        BizPrice? p;
        for (final x in prices) {
          if (x.key == 'featured_period') p = x;
        }
        final priced = p != null && p.isActive && p.amount != null && p.durationDays != null;
        return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          if (s.featured)
            BizPanel(
              color: const Color(0xFFFFF7E0),
              child: Row(children: [
                const Icon(Icons.star_rounded, size: 40, color: BizTheme.gold),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('You are featured', style: BizTheme.h2),
                    const SizedBox(height: 2),
                    Text('Until ${formatDate(s.featuredUntil)}. It ends automatically.', style: BizTheme.small),
                  ]),
                ),
              ]),
            )
          else
            const BizPanel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Get seen first', style: BizTheme.h2),
                SizedBox(height: 6),
                Text(
                  'Featured businesses appear at the top of the directory and in the Featured strip for a set period.',
                  style: BizTheme.small,
                ),
              ]),
            ),
          const SizedBox(height: 12),
          if (priced)
            BizNotice(
              icon: Icons.sell_outlined,
              color: BizTheme.primaryDark,
              message: '${formatNaira(p!.amount!)} for ${p.durationDays} days.',
            )
          else
            const BizNotice(
              icon: Icons.schedule_rounded,
              color: BizTheme.warning,
              message: 'Featured pricing has not been announced yet. A basic listing stays free.',
            ),
          const BizSectionTitle('How it works'),
          _step(1, 'Pay by bank transfer outside CONNECT, using the details an admin gives you.'),
          _step(2, 'An admin records and confirms your payment. CONNECT never moves money.'),
          _step(3, 'Your featured period starts and ends on the dates the admin sets.'),
          const SizedBox(height: 4),
          const BizNotice(
            message: 'Featured is separate from Verified. Paying never gives you the Verified badge.',
            icon: Icons.verified_user_outlined,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: bizOutlined(),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: s.id));
              if (context.mounted) bizSnack(context, 'Business ID copied. Quote it when you pay.');
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy business ID for payment reference'),
          ),
        ]);
      },
    );
  }
}

// ───────────────────────── CAMPAIGNS & ANALYTICS ─────────────────────────

class _CampaignsTab extends ConsumerStatefulWidget {
  const _CampaignsTab({required this.biz});
  final BizDetail biz;
  @override
  ConsumerState<_CampaignsTab> createState() => _CampaignsTabState();
}

class _CampaignsTabState extends ConsumerState<_CampaignsTab> with AutomaticKeepAliveClientMixin {
  int _v = 0;
  @override
  bool get wantKeepAlive => true;

  Future<void> _open([AdCampaign? c]) async {
    await bizPush<bool>(context, CampaignFormScreen(businessId: widget.biz.summary.id, existing: c));
    if (mounted) setState(() => _v++);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.biz.summary.status != 'approved') {
      return const BizEmptyState(
        icon: Icons.campaign_outlined,
        title: 'Advertising opens after approval',
        message: 'Only approved businesses can request advertising campaigns.',
      );
    }
    return BizAsync<List<AdCampaign>>(
      key: ValueKey(_v),
      skeleton: const BizListSkeleton(card: false),
      load: () => ref.read(adsRepoProvider).myCampaigns(businessId: widget.biz.summary.id),
      builder: (context, list, reload) {
        return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          FilledButton.icon(
            style: bizFilled(),
            onPressed: () => _open(),
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text('Request a campaign'),
          ),
          const SizedBox(height: 6),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Every campaign is reviewed by an admin. Payment is made outside CONNECT by bank transfer and confirmed by an admin before approval.',
              style: BizTheme.small,
            ),
          ),
          if (list.isEmpty)
            const SizedBox(
              height: 260,
              child: BizEmptyState(
                icon: Icons.campaign_outlined,
                title: 'No campaigns yet',
                message: 'Promote your business on the Home or launch screen and track results here.',
              ),
            )
          else
            for (final c in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _CampaignCard(c: c, onChanged: reload, onEdit: () => _open(c)),
              ),
        ]);
      },
    );
  }
}

class _CampaignCard extends ConsumerWidget {
  const _CampaignCard({required this.c, required this.onChanged, required this.onEdit});
  final AdCampaign c;
  final Future<void> Function() onChanged;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(adsRepoProvider);
    return BizPanel(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (c.imagePath != null && c.imagePath!.isNotEmpty)
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(BizTheme.radius)),
            child: AspectRatio(aspectRatio: 16 / 7, child: BizImage(path: c.imagePath, icon: Icons.campaign_outlined)),
          ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(c.title, style: BizTheme.h2, maxLines: 2, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
              BizStatusChip(c.status),
            ]),
            const SizedBox(height: 6),
            Text(
              '${c.placementLabel}  ·  ${formatDate(c.startsAt)} to ${formatDate(c.endsAt)}',
              style: BizTheme.small,
            ),
            Text(
              'Limits: ${formatCount(c.totalLimit)} total, ${c.dailyLimit}/day and ${c.lifetimeLimit} in total per student',
              style: BizTheme.small,
            ),
            if (c.status == 'rejected' && (c.reviewNote ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              BizNotice(
                icon: Icons.error_outline_rounded,
                color: BizTheme.danger,
                message: 'Not approved: ${c.reviewNote}',
              ),
            ],
            if (c.status == 'paused' && (c.reviewNote ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              BizNotice(icon: Icons.pause_circle_outline_rounded, color: BizTheme.warning, message: c.reviewNote!),
            ],
            if (c.status == 'pending') ...[
              const SizedBox(height: 8),
              const BizNotice(
                icon: Icons.hourglass_top_rounded,
                color: BizTheme.warning,
                message: 'Waiting for admin review.',
              ),
            ],
            if (c.status == 'approved' || c.status == 'paused' || c.status == 'ended') ...[
              const SizedBox(height: 14),
              CampaignStats(c: c),
            ],
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (c.editable)
                OutlinedButton.icon(
                  style: bizOutlined(),
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: Text(c.status == 'rejected' ? 'Edit & resubmit' : 'Edit / submit'),
                ),
              if (c.status == 'pending')
                OutlinedButton(
                  style: bizOutlined(),
                  onPressed: () async {
                    final ok = await bizRun(context, () => repo.ownerAction(c.id, 'withdraw'), ok: 'Moved back to draft.');
                    if (ok) onChanged();
                  },
                  child: const Text('Withdraw'),
                ),
              if (c.status == 'approved' || c.status == 'paused')
                OutlinedButton(
                  style: bizOutlined(color: BizTheme.danger),
                  onPressed: () async {
                    final yes = await bizConfirm(
                      context,
                      title: 'End this campaign?',
                      message: 'It will stop showing immediately and cannot be restarted.',
                      confirmLabel: 'End campaign',
                      danger: true,
                    );
                    if (!yes || !context.mounted) return;
                    final ok = await bizRun(context, () => repo.ownerAction(c.id, 'end'), ok: 'Campaign ended.');
                    if (ok) onChanged();
                  },
                  child: const Text('End campaign'),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class CampaignFormScreen extends ConsumerStatefulWidget {
  const CampaignFormScreen({super.key, required this.businessId, this.existing});
  final String businessId;
  final AdCampaign? existing;
  @override
  ConsumerState<CampaignFormScreen> createState() => _CampaignFormScreenState();
}

class _CampaignFormScreenState extends ConsumerState<CampaignFormScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _label = TextEditingController(text: 'Learn more');
  final _link = TextEditingController();
  final _total = TextEditingController(text: '5000');
  final _daily = TextEditingController(text: '2');
  final _life = TextEditingController(text: '10');
  String _placement = 'home';
  DateTime? _start, _end;
  String? _image;
  bool _busy = false, _imgBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final x in [_title, _body, _label]) {
      x.addListener(_onText);
    }
    final c = widget.existing;
    if (c != null) {
      _title.text = c.title;
      _body.text = c.body;
      _label.text = c.ctaLabel;
      _link.text = c.ctaLink;
      _total.text = '${c.totalLimit}';
      _daily.text = '${c.dailyLimit}';
      _life.text = '${c.lifetimeLimit}';
      _placement = c.placement;
      _start = c.startsAt;
      _end = c.endsAt;
      _image = c.imagePath;
    }
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in [_title, _body, _label, _link, _total, _daily, _life]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(bool start) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = (start ? _start : _end) ?? (start ? today : (_start ?? today).add(const Duration(days: 7)));
    final d = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(today) ? today : initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (d != null && mounted) {
      setState(() {
        if (start) {
          _start = d;
        } else {
          _end = d;
        }
      });
    }
  }

  Future<void> _pickImage() async {
    final x = await pickBizImage();
    if (x == null || !mounted) return;
    setState(() {
      _imgBusy = true;
      _error = null;
    });
    try {
      final p = await ref.read(bizRepoProvider).uploadPublicImage(businessId: widget.businessId, file: x);
      if (mounted) setState(() => _image = p);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _imgBusy = false);
    }
  }

  Future<void> _save(bool submit) async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (_start == null || _end == null) {
      setState(() => _error = 'Choose a start and end date.');
      return;
    }
    final starts = DateTime(_start!.year, _start!.month, _start!.day);
    final ends = DateTime(_end!.year, _end!.month, _end!.day, 23, 59, 59);
    if (!ends.isAfter(starts)) {
      setState(() => _error = 'The end date must be after the start date.');
      return;
    }
    final daily = int.parse(_daily.text.trim());
    final life = int.parse(_life.text.trim());
    if (daily > life) {
      setState(() => _error = 'The per-student lifetime limit cannot be below the daily limit.');
      return;
    }
    if (submit) {
      final ok = await bizConfirm(
        context,
        title: 'Submit for approval?',
        message:
            'An admin will review the campaign. Payment is made outside CONNECT by bank transfer and must be confirmed by an admin before approval.',
        confirmLabel: 'Submit',
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(adsRepoProvider).request(
            id: widget.existing?.id,
            businessId: widget.businessId,
            title: _title.text.trim(),
            body: _body.text.trim(),
            imagePath: _image,
            ctaLabel: _label.text.trim(),
            ctaLink: _link.text.trim(),
            placement: _placement,
            starts: starts,
            ends: ends,
            total: int.parse(_total.text.trim()),
            daily: daily,
            lifetime: life,
            submit: submit,
          );
      if (!mounted) return;
      bizSnack(context, submit ? 'Submitted for approval.' : 'Draft saved.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _intIn(String? v, int min, int max, String what) {
    final n = int.tryParse((v ?? '').trim());
    if (n == null || n < min || n > max) return '$what must be $min to $max';
    return null;
  }

  Widget _dateTile(String label, DateTime? d, bool start) => Expanded(
        child: InkWell(
          onTap: _busy ? null : () => _pickDate(start),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: BizTheme.line),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: BizTheme.small),
              const SizedBox(height: 2),
              Row(children: [
                const Icon(Icons.event_rounded, size: 17, color: BizTheme.primary),
                const SizedBox(width: 6),
                Text(d == null ? 'Choose' : formatDate(d), style: BizTheme.label),
              ]),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar(widget.existing == null ? 'New campaign' : 'Edit campaign'),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          const BizSectionTitle('Live preview'),
          AdBannerCard(
            title: _title.text.trim().isEmpty ? 'Your campaign title' : _title.text.trim(),
            body: _body.text.trim(),
            ctaLabel: _label.text.trim().isEmpty ? 'Learn more' : _label.text.trim(),
            imagePath: _image,
            onTap: () {},
          ),
          const SizedBox(height: 6),
          const Text('This is how students will see your advert.', style: BizTheme.small),
          const SizedBox(height: 14),
          TextFormField(
            controller: _title,
            maxLength: 80,
            decoration: BizTheme.input('Campaign title', icon: Icons.title_rounded),
            validator: (v) => (v ?? '').trim().length < 3 ? 'Enter a title (3-80 characters)' : null,
          ),
          const SizedBox(height: 4),
          TextFormField(
            controller: _body,
            maxLength: 300,
            maxLines: 3,
            minLines: 2,
            decoration: BizTheme.input('Advertising text', icon: Icons.notes_rounded),
          ),
          const SizedBox(height: 4),
          Row(children: [
            SizedBox(
              width: 96,
              height: 72,
              child: _imgBusy
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2.4, color: BizTheme.primary))
                  : BizImage(path: _image, icon: Icons.campaign_outlined, cacheWidth: 300, borderRadius: BorderRadius.circular(12)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: OutlinedButton.icon(
                style: bizOutlined(),
                onPressed: _imgBusy ? null : _pickImage,
                icon: const Icon(Icons.image_outlined, size: 18),
                label: Text(_image == null ? 'Add advert image' : 'Change image'),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              flex: 2,
              child: TextFormField(
                controller: _label,
                maxLength: 24,
                decoration: BizTheme.input('Button label'),
                validator: (v) => (v ?? '').trim().length < 2 ? 'Enter a label' : null,
              ),
            ),
          ]),
          const SizedBox(height: 4),
          TextFormField(
            controller: _link,
            keyboardType: TextInputType.url,
            decoration: BizTheme.input('Destination link', icon: Icons.link_rounded, hint: 'https://...'),
            validator: (v) {
              final t = (v ?? '').trim();
              return RegExp(r'^https://\S+$', caseSensitive: false).hasMatch(t) && t.length <= 500
                  ? null
                  : 'Enter a valid https:// link';
            },
          ),
          const BizSectionTitle('Where should it appear?'),
          Row(children: [
            for (final p in const [
              ['home', 'Home screen', Icons.home_outlined],
              ['launch', 'Launch screen', Icons.rocket_launch_outlined],
            ])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: p[0] == 'home' ? 8 : 0),
                  child: InkWell(
                    onTap: () => setState(() => _placement = p[0] as String),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _placement == p[0] ? BizTheme.surface : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _placement == p[0] ? BizTheme.primary : BizTheme.line,
                          width: _placement == p[0] ? 1.6 : 1,
                        ),
                      ),
                      child: Column(children: [
                        Icon(p[2] as IconData, color: BizTheme.primary),
                        const SizedBox(height: 6),
                        Text(p[1] as String, style: BizTheme.label),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
          const BizSectionTitle('Schedule'),
          Row(children: [
            _dateTile('Starts', _start, true),
            const SizedBox(width: 10),
            _dateTile('Ends', _end, false),
          ]),
          const BizSectionTitle('Limits'),
          TextFormField(
            controller: _total,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: BizTheme.input('Total impressions', helper: 'The campaign stops after this many views (up to 1,000,000).'),
            validator: (v) => _intIn(v, 1, 1000000, 'Total impressions'),
          ),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: TextFormField(
                controller: _daily,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: BizTheme.input('Per student / day', helper: '1 to 20'),
                validator: (v) => _intIn(v, 1, 20, 'Daily limit'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextFormField(
                controller: _life,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: BizTheme.input('Per student / total', helper: '1 to 200'),
                validator: (v) => _intIn(v, 1, 200, 'Lifetime limit'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          const BizNotice(
            message: 'Students never see the same ad indefinitely. These limits are enforced by the server, not the app.',
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: BizTheme.danger, fontSize: 13.5)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            style: bizFilled(),
            onPressed: (_busy || _imgBusy) ? null : () => _save(true),
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                  )
                : const Text('Submit for approval'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            style: bizOutlined(),
            onPressed: (_busy || _imgBusy) ? null : () => _save(false),
            child: const Text('Save as draft'),
          ),
        ]),
      ),
    );
  }
}
