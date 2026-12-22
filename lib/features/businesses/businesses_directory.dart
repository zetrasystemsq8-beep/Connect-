// lib/features/businesses/businesses_directory.dart
// CONNECT Batch 8: student-facing directory, business profile, report sheet.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'businesses_core.dart';
import 'businesses_owner.dart';

// ───────────────────────── DIRECTORY ─────────────────────────

class BusinessesScreen extends ConsumerStatefulWidget {
  const BusinessesScreen({super.key});
  @override
  ConsumerState<BusinessesScreen> createState() => _BusinessesScreenState();
}

class _BusinessesScreenState extends ConsumerState<BusinessesScreen> {
  static const _page = 20;
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _deb;

  String? _cat;
  List<BizCategory> _cats = [];
  List<BizSummary> _featured = [];
  final List<BizSummary> _items = [];
  bool _loading = true, _loadingMore = false, _hasMore = true;
  String? _error;
  int _offset = 0;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadMeta();
    _reset();
  }

  @override
  void dispose() {
    _deb?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadMeta() async {
    final repo = ref.read(bizRepoProvider);
    try {
      final c = await repo.categories();
      if (mounted) setState(() => _cats = c);
    } catch (_) {}
    try {
      final f = await repo.featuredStrip();
      if (mounted) setState(() => _featured = f);
    } catch (_) {}
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400 && _hasMore && !_loadingMore && !_loading) {
      setState(() => _loadingMore = true);
      _loadPage(_gen);
    }
  }

  Future<void> _reset() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _error = null;
      _items.clear();
      _offset = 0;
      _hasMore = true;
    });
    await _loadPage(gen);
  }

  Future<void> _loadPage(int gen) async {
    try {
      final rows = await ref.read(bizRepoProvider).directory(
            search: _search.text,
            categoryId: _cat,
            limit: _page,
            offset: _offset,
          );
      if (!mounted || gen != _gen) return;
      setState(() {
        _items.addAll(rows);
        _offset += rows.length;
        _hasMore = rows.length == _page;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _open(BizSummary b) => bizPush<void>(context, BusinessProfileScreen(businessId: b.id));

  Widget _header() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          decoration: BizTheme.input('Search by business name', icon: Icons.search_rounded).copyWith(
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () {
                      _search.clear();
                      _reset();
                    },
                  ),
          ),
          onChanged: (_) {
            _deb?.cancel();
            _deb = Timer(const Duration(milliseconds: 400), _reset);
            setState(() {});
          },
          onSubmitted: (_) {
            _deb?.cancel();
            _reset();
          },
        ),
      ),
      if (_cats.isNotEmpty)
        SizedBox(
          height: 42,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _cats.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final selected = i == 0 ? _cat == null : _cat == _cats[i - 1].id;
              return ChoiceChip(
                label: Text(i == 0 ? 'All' : _cats[i - 1].name),
                selected: selected,
                showCheckmark: false,
                selectedColor: BizTheme.primary,
                backgroundColor: Colors.white,
                side: BorderSide(color: selected ? BizTheme.primary : BizTheme.line),
                labelStyle: TextStyle(
                  color: selected ? Colors.white : BizTheme.ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                onSelected: (_) {
                  setState(() => _cat = i == 0 ? null : _cats[i - 1].id);
                  _reset();
                },
              );
            },
          ),
        ),
      if (_search.text.trim().isEmpty && _cat == null && _featured.isNotEmpty) ...[
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Row(children: [
            Icon(Icons.star_rounded, size: 19, color: BizTheme.gold),
            SizedBox(width: 6),
            Text('Featured', style: BizTheme.h2),
          ]),
        ),
        SizedBox(
          height: 178,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _featured.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _FeaturedTile(biz: _featured[i], onTap: () => _open(_featured[i])),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 18, 16, 6),
          child: Text('All businesses', style: BizTheme.h2),
        ),
      ] else
        const SizedBox(height: 6),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final Widget content;
    if (_loading && _items.isEmpty) {
      content = const SliverFillRemaining(hasScrollBody: false, child: BizLoading());
    } else if (_error != null && _items.isEmpty) {
      content = SliverFillRemaining(
        hasScrollBody: false,
        child: BizErrorState(message: _error!, onRetry: _reset),
      );
    } else if (_items.isEmpty) {
      final filtered = _search.text.trim().isNotEmpty || _cat != null;
      content = SliverFillRemaining(
        hasScrollBody: false,
        child: BizEmptyState(
          icon: Icons.storefront_outlined,
          title: filtered ? 'No matching businesses' : 'No businesses yet',
          message: filtered
              ? 'Try a different name or category.'
              : 'Be the first to put your business on CONNECT.',
          actionLabel: filtered ? null : 'Register your business',
          onAction: filtered ? null : () => bizPush<void>(context, const BusinessFormScreen()),
        ),
      );
    } else {
      content = SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              if (i == _items.length) {
                return const Padding(padding: EdgeInsets.all(16), child: BizLoading());
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: BizCard(biz: _items[i], onTap: () => _open(_items[i])),
              );
            },
            childCount: _items.length + (_loadingMore ? 1 : 0),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Businesses', actions: [
        IconButton(
          tooltip: 'My businesses',
          icon: const Icon(Icons.storefront_outlined),
          onPressed: () => bizPush<void>(context, const MyBusinessesScreen()),
        ),
      ]),
      body: RefreshIndicator(
        color: BizTheme.primary,
        onRefresh: () async {
          _loadMeta();
          await _reset();
        },
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [SliverToBoxAdapter(child: _header()), content],
        ),
      ),
    );
  }
}

class _FeaturedTile extends StatelessWidget {
  const _FeaturedTile({required this.biz, required this.onTap});
  final BizSummary biz;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 230,
        child: Material(
          color: BizTheme.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(BizTheme.radius),
            side: const BorderSide(color: BizTheme.line),
          ),
          child: InkWell(
            onTap: onTap,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Stack(fit: StackFit.expand, children: [
                  BizImage(path: biz.cover, cacheWidth: 520),
                  const Positioned(
                    left: 8,
                    top: 8,
                    child: BizBadge(label: 'Featured', color: BizTheme.gold, icon: Icons.star_rounded, solid: true),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(biz.name,
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: BizTheme.ink),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ),
                    if (biz.verified) ...[const SizedBox(width: 4), const VerifiedMark(size: 16)],
                  ]),
                  const SizedBox(height: 2),
                  Text(biz.category, style: BizTheme.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ]),
          ),
        ),
      );
}

// ───────────────────────── PROFILE ─────────────────────────

class BusinessProfileScreen extends ConsumerWidget {
  const BusinessProfileScreen({super.key, required this.businessId});
  final String businessId;

  String? _socialUrl(String key, String v) {
    final t = v.trim();
    if (t.isEmpty) return null;
    if (t.startsWith('https://')) return t;
    if (t.startsWith('http://')) return 'https://${t.substring(7)}';
    final h = t.replaceAll('@', '');
    switch (key) {
      case 'instagram':
        return 'https://instagram.com/$h';
      case 'facebook':
        return 'https://facebook.com/$h';
      case 'tiktok':
        return 'https://tiktok.com/@$h';
      default:
        return t.contains('.') ? 'https://$t' : null;
    }
  }

  IconData _socialIcon(String key) {
    switch (key) {
      case 'instagram':
        return Icons.camera_alt_outlined;
      case 'facebook':
        return Icons.facebook_outlined;
      case 'tiktok':
        return Icons.music_note_rounded;
      default:
        return Icons.language_rounded;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: BizTheme.background,
      appBar: bizAppBar('Business'),
      body: BizAsync<BizDetail>(
        load: () => ref.read(bizRepoProvider).get(businessId),
        builder: (context, d, reload) => RefreshIndicator(
          color: BizTheme.primary,
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              if (d.isOwner && d.summary.status != 'approved') ...[
                BizNotice(
                  icon: Icons.hourglass_top_rounded,
                  color: BizTheme.warning,
                  message: d.summary.status == 'pending'
                      ? 'Waiting for admin approval. Only you can see this page until it is approved.'
                      : d.summary.status == 'suspended'
                          ? 'This business is suspended and hidden from the directory.'
                          : 'Not public yet (${statusLabel(d.summary.status)}). Open Manage to finish and submit it.',
                ),
                const SizedBox(height: 12),
              ],
              _Gallery(photos: d.photos),
              const SizedBox(height: 16),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(d.summary.name, style: BizTheme.h1)),
                if (d.summary.verified) ...[const SizedBox(width: 8), const VerifiedMark(size: 24)],
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                if (d.summary.category.isNotEmpty)
                  BizBadge(label: d.summary.category, color: BizTheme.primaryDark, icon: Icons.category_outlined),
                if (d.summary.verified)
                  const BizBadge(label: 'Verified', color: BizTheme.primary, icon: Icons.verified_rounded),
                if (d.summary.featured)
                  const BizBadge(label: 'Featured', color: BizTheme.gold, icon: Icons.star_rounded),
              ]),
              if (d.isOwner) ...[
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  style: bizOutlined(),
                  onPressed: () async {
                    await bizPush<void>(context, BusinessManageScreen(businessId: d.summary.id));
                    reload();
                  },
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Manage business'),
                ),
              ],
              if (d.description.isNotEmpty) ...[
                const BizSectionTitle('About'),
                BizPanel(child: Text(d.description, style: BizTheme.body)),
              ],
              const BizSectionTitle('Contact'),
              BizPanel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (d.ownerName.isNotEmpty)
                    Row(children: [
                      const Icon(Icons.person_outline_rounded, size: 18, color: BizTheme.muted),
                      const SizedBox(width: 8),
                      Expanded(child: Text(d.ownerName, style: BizTheme.body)),
                    ]),
                  if (d.summary.location.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(children: [
                      const Icon(Icons.place_outlined, size: 18, color: BizTheme.muted),
                      const SizedBox(width: 8),
                      Expanded(child: Text(d.summary.location, style: BizTheme.body)),
                    ]),
                  ],
                  if (d.phone.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(children: [
                      const Icon(Icons.phone_outlined, size: 18, color: BizTheme.muted),
                      const SizedBox(width: 8),
                      Expanded(child: Text(d.phone, style: BizTheme.body)),
                    ]),
                  ],
                  const SizedBox(height: 14),
                  Row(children: [
                    if (d.phone.isNotEmpty)
                      Expanded(
                        child: FilledButton.icon(
                          style: bizFilled(),
                          onPressed: () async {
                            final ok = await bizWhatsApp(
                              d.phone,
                              text: 'Hello ${d.summary.name}, I found your business on CONNECT.',
                            );
                            if (!ok && context.mounted) bizSnack(context, "Couldn't open WhatsApp", error: true);
                          },
                          icon: const Icon(Icons.chat_rounded, size: 18),
                          label: const Text('WhatsApp'),
                        ),
                      ),
                    if (d.phone.isNotEmpty) const SizedBox(width: 10),
                    if (d.phone.isNotEmpty)
                      Expanded(
                        child: OutlinedButton.icon(
                          style: bizOutlined(),
                          onPressed: () async {
                            final ok = await bizCall(d.phone);
                            if (!ok && context.mounted) bizSnack(context, "Couldn't start the call", error: true);
                          },
                          icon: const Icon(Icons.call_rounded, size: 18),
                          label: const Text('Call'),
                        ),
                      ),
                  ]),
                  if (d.email != null && d.email!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: bizOutlined(),
                        onPressed: () async {
                          final ok = await bizEmail(d.email!, subject: 'Enquiry from CONNECT');
                          if (!ok && context.mounted) bizSnack(context, "Couldn't open your email app", error: true);
                        },
                        icon: const Icon(Icons.mail_outline_rounded, size: 18),
                        label: Text(d.email!, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  if (d.summary.location.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: bizOutlined(),
                        onPressed: () async {
                          final u = 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(d.summary.location)}';
                          final ok = await bizOpenUrl(u);
                          if (!ok && context.mounted) bizSnack(context, "Couldn't open maps", error: true);
                        },
                        icon: const Icon(Icons.map_outlined, size: 18),
                        label: const Text('View location on map'),
                      ),
                    ),
                  ],
                  if (d.social.entries.any((e) => _socialUrl(e.key, e.value) != null)) ...[
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final e in d.social.entries)
                        if (_socialUrl(e.key, e.value) != null)
                          ActionChip(
                            avatar: Icon(_socialIcon(e.key), size: 16, color: BizTheme.primaryDark),
                            label: Text(statusLabel(e.key)),
                            backgroundColor: BizTheme.surface,
                            side: BorderSide.none,
                            onPressed: () async {
                              final ok = await bizOpenUrl(_socialUrl(e.key, e.value)!);
                              if (!ok && context.mounted) bizSnack(context, "Couldn't open the link", error: true);
                            },
                          ),
                    ]),
                  ],
                ]),
              ),
              BizSectionTitle('Products & services', trailing: Text('${d.items.length}', style: BizTheme.small)),
              if (d.items.isEmpty)
                const BizPanel(
                  child: Text('This business has not listed any products or services yet.', style: BizTheme.small),
                )
              else
                for (final it in d.items) _ItemTile(item: it, biz: d),
              const SizedBox(height: 20),
              if (!d.isOwner && d.summary.status == 'approved')
                Center(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: BizTheme.danger),
                    onPressed: () => showBizReportSheet(
                      context,
                      type: 'business',
                      targetId: d.summary.id,
                      title: 'Report this business',
                    ),
                    icon: const Icon(Icons.flag_outlined, size: 18),
                    label: const Text('Report suspicious business'),
                  ),
                ),
              const SizedBox(height: 4),
              const Center(
                child: Text(
                  'CONNECT does not process payments. Agree prices and payment directly with the business and stay safe.',
                  style: BizTheme.small,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Gallery extends StatefulWidget {
  const _Gallery({required this.photos});
  final List<String> photos;
  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _i = 0;
  @override
  Widget build(BuildContext context) {
    final p = widget.photos;
    return ClipRRect(
      borderRadius: BorderRadius.circular(BizTheme.radius),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: p.isEmpty
            ? const BizImage(path: null)
            : Stack(children: [
                PageView.builder(
                  itemCount: p.length,
                  onPageChanged: (i) => setState(() => _i = i),
                  itemBuilder: (_, i) => BizImage(path: p[i], cacheWidth: 1000),
                ),
                if (p.length > 1)
                  Positioned(
                    bottom: 10,
                    left: 0,
                    right: 0,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (var i = 0; i < p.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _i ? 18 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == _i ? Colors.white : Colors.white.withOpacity(0.6),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ]),
                  ),
              ]),
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.biz});
  final BizItem item;
  final BizDetail biz;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: BizPanel(
        padding: const EdgeInsets.all(10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 76,
            height: 76,
            child: BizImage(
              path: item.imagePath,
              cacheWidth: 240,
              icon: item.kind == 'service' ? Icons.handyman_outlined : Icons.shopping_bag_outlined,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(item.name, style: BizTheme.h2, maxLines: 2, overflow: TextOverflow.ellipsis)),
                if (!biz.isOwner)
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.more_vert_rounded, size: 19, color: BizTheme.muted),
                      onSelected: (_) => showBizReportSheet(
                        context,
                        type: 'business_item',
                        targetId: item.id,
                        title: 'Report this listing',
                      ),
                      itemBuilder: (_) => const [PopupMenuItem(value: 'report', child: Text('Report listing'))],
                    ),
                  ),
              ]),
              if (item.description.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(item.description, style: BizTheme.small, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
              const SizedBox(height: 8),
              Row(children: [
                Text(
                  item.price == null ? 'Ask for price' : formatNaira(item.price!),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: item.price == null ? BizTheme.muted : BizTheme.primaryDark,
                  ),
                ),
                const Spacer(),
                BizBadge(
                  label: item.availabilityLabel,
                  color: item.isAvailable ? BizTheme.primary : BizTheme.muted,
                ),
              ]),
              if (!biz.isOwner && biz.phone.isNotEmpty && item.isAvailable) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 38,
                  child: OutlinedButton.icon(
                    style: bizOutlined(height: 38),
                    onPressed: () async {
                      final ok = await bizWhatsApp(
                        biz.phone,
                        text: "Hello ${biz.summary.name}, I'm interested in \"${item.name}\" (seen on CONNECT).",
                      );
                      if (!ok && context.mounted) bizSnack(context, "Couldn't open WhatsApp", error: true);
                    },
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                    label: const Text('Enquire'),
                  ),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── REPORT SHEET ─────────────────────────

/// type: 'business' | 'business_item' | 'ad'. Reports go to the Batch 8 moderation queue.
Future<void> showBizReportSheet(
  BuildContext context, {
  required String type,
  required String targetId,
  required String title,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => _ReportSheet(type: type, targetId: targetId, title: title),
  );
}

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.type, required this.targetId, required this.title});
  final String type, targetId, title;
  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  static const _reasons = [
    'Scam or fraud',
    'Fake or misleading business',
    'Counterfeit goods',
    'Inappropriate content',
    'Wrong or outdated information',
    'Other',
  ];
  String? _reason;
  final _details = TextEditingController();
  bool _busy = false, _done = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_reason == null) {
      setState(() => _error = 'Choose a reason first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(bizRepoProvider).report(
            type: widget.type,
            target: widget.targetId,
            reason: _reason!,
            details: _details.text.trim().isEmpty ? null : _details.text.trim(),
          );
      if (mounted) setState(() => _done = true);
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
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: _done
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(height: 8),
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(color: BizTheme.surface, shape: BoxShape.circle),
                    child: const Icon(Icons.check_rounded, size: 34, color: BizTheme.primary),
                  ),
                  const SizedBox(height: 14),
                  const Text('Report sent', style: BizTheme.h2),
                  const SizedBox(height: 6),
                  const Text(
                    'Thank you. A CONNECT moderator will review it.',
                    style: BizTheme.small,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(style: bizFilled(), onPressed: () => Navigator.pop(context), child: const Text('Done')),
                  ),
                ])
              : SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(widget.title, style: BizTheme.h2),
                    const SizedBox(height: 4),
                    const Text('Why are you reporting this?', style: BizTheme.small),
                    const SizedBox(height: 8),
                    for (final r in _reasons)
                      RadioListTile<String>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        activeColor: BizTheme.primary,
                        title: Text(r, style: BizTheme.body),
                        value: r,
                        groupValue: _reason,
                        onChanged: _busy ? null : (v) => setState(() => _reason = v),
                      ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _details,
                      maxLines: 3,
                      minLines: 2,
                      maxLength: 500,
                      decoration: BizTheme.input('Details (optional)'),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 4),
                      Text(_error!, style: const TextStyle(color: BizTheme.danger, fontSize: 13)),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: bizFilled(color: BizTheme.danger),
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                              )
                            : const Text('Send report'),
                      ),
                    ),
                  ]),
                ),
        ),
      ),
    );
  }
}
