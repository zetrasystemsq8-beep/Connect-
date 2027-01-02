// lib/features/businesses/businesses_directory.dart
// CONNECT Batch 8: student-facing directory, business profile, report sheet.

import 'dart:async';

import 'package:flutter/material.dart';
import 'businesses_polish.dart';
import 'package:flutter/services.dart';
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
    final showFeatured = _search.text.trim().isEmpty && _cat == null && _featured.isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        decoration: const BoxDecoration(
          gradient: BizTheme.hero,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                IconButton(
                  tooltip: 'Back',
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'My businesses',
                  icon: const Icon(Icons.storefront_outlined, color: Colors.white),
                  onPressed: () => bizPush<void>(context, const MyBusinessesScreen()),
                ),
              ]),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text(
                    'ZETRA  ·  CONNECT',
                    style: TextStyle(fontSize: 11, letterSpacing: 1.8, fontWeight: FontWeight.w700, color: Color(0xCCFFFFFF)),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Campus Businesses',
                    style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: Colors.white, height: 1.15),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Shops, services and talent around you',
                    style: TextStyle(fontSize: 13.5, color: Color(0xE6FFFFFF)),
                  ),
                  const SizedBox(height: 16),
                  TextField(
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
                ]),
              ),
            ]),
          ),
        ),
      ),
      if (_cats.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _cats.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final selected = i == 0 ? _cat == null : _cat == _cats[i - 1].id;
                return ChoiceChip(
                  avatar: Icon(
                    i == 0 ? Icons.apps_rounded : bizCategoryIcon(_cats[i - 1].name),
                    size: 17,
                    color: selected ? Colors.white : BizTheme.primary,
                  ),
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
        ),
      if (showFeatured) ...[
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 22, 16, 12),
          child: Row(children: [
            Icon(Icons.star_rounded, size: 20, color: BizTheme.gold),
            SizedBox(width: 6),
            Text('Featured', style: BizTheme.h2),
          ]),
        ),
        SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _featured.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _FeaturedTile(biz: _featured[i], onTap: () => _open(_featured[i])),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 22, 16, 8),
          child: Text('All businesses', style: BizTheme.h2),
        ),
      ] else
        const SizedBox(height: 12),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final Widget content;
    if (_loading && _items.isEmpty) {
      content = const SliverToBoxAdapter(child: BizListSkeleton());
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: BizTheme.background,
        body: RefreshIndicator(
          color: BizTheme.primary,
          edgeOffset: 90,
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: BizTheme.background,
        body: Stack(children: [
          Positioned.fill(
            child: BizAsync<BizDetail>(
              load: () => ref.read(bizRepoProvider).get(businessId),
              skeleton: const _ProfileSkeleton(),
              builder: (context, d, reload) => _ProfileBody(d: d, reload: reload),
            ),
          ),
          Positioned(left: 12, top: MediaQuery.of(context).padding.top + 8, child: const _RoundBack()),
        ]),
      ),
    );
  }
}

class _RoundBack extends StatelessWidget {
  const _RoundBack();
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black.withOpacity(0.38),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => Navigator.of(context).maybePop(),
          child: const Padding(
            padding: EdgeInsets.all(10),
            child: Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
          ),
        ),
      );
}

class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();
  @override
  Widget build(BuildContext context) => BizShimmer(
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          children: const [
            BizBone(height: 320, radius: 0),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 22, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                BizBone(width: 230, height: 26),
                SizedBox(height: 12),
                BizBone(width: 150, height: 16),
                SizedBox(height: 24),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  BizBone(width: 56, height: 56, radius: 28),
                  BizBone(width: 56, height: 56, radius: 28),
                  BizBone(width: 56, height: 56, radius: 28),
                  BizBone(width: 56, height: 56, radius: 28),
                ]),
                SizedBox(height: 26),
                BizBone(height: 96, radius: 16),
              ]),
            ),
          ],
        ),
      );
}

class _ProfileBody extends StatelessWidget {
  const _ProfileBody({required this.d, required this.reload});
  final BizDetail d;
  final Future<void> Function() reload;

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

  Future<void> _whatsApp(BuildContext context, String text) async {
    final ok = await bizWhatsApp(d.phone, text: text);
    if (!ok && context.mounted) bizSnack(context, "Couldn't open WhatsApp", error: true);
  }

  Future<void> _call(BuildContext context) async {
    final ok = await bizCall(d.phone);
    if (!ok && context.mounted) bizSnack(context, "Couldn't start the call", error: true);
  }

  Future<void> _directions(BuildContext context) async {
    final u = 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(d.summary.location)}';
    final ok = await bizOpenUrl(u);
    if (!ok && context.mounted) bizSnack(context, "Couldn't open maps", error: true);
  }

  Future<void> _mail(BuildContext context) async {
    final ok = await bizEmail(d.email!, subject: 'Enquiry from CONNECT');
    if (!ok && context.mounted) bizSnack(context, "Couldn't open your email app", error: true);
  }

  Widget _quick(IconData icon, String label, VoidCallback onTap) => Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: BizTheme.line),
                  boxShadow: BizTheme.shadow,
                ),
                child: Icon(icon, color: BizTheme.primary, size: 24),
              ),
              const SizedBox(height: 7),
              Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: BizTheme.ink)),
            ]),
          ),
        ),
      );

  Widget _infoRow(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: BizTheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: BizTheme.body)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = d.summary;
    final hasPhone = d.phone.isNotEmpty;
    final hasEmail = d.email != null && d.email!.isNotEmpty;
    final hasLocation = s.location.isNotEmpty;
    final socials = d.social.entries.where((e) => _socialUrl(e.key, e.value) != null).toList();

    return Column(children: [
      Expanded(
        child: RefreshIndicator(
          color: BizTheme.primary,
          edgeOffset: 90,
          onRefresh: reload,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _HeroGallery(photos: d.photos),
              Transform.translate(
                offset: const Offset(0, -26),
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: BizTheme.background,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Text(
                          s.name,
                          style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: BizTheme.ink, height: 1.18),
                        ),
                      ),
                      if (s.verified) ...[const SizedBox(width: 8), const Padding(padding: EdgeInsets.only(top: 3), child: VerifiedPop(size: 26))],
                    ]),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (s.category.isNotEmpty)
                        BizBadge(label: s.category, color: BizTheme.primaryDark, icon: bizCategoryIcon(s.category)),
                      if (s.verified) const BizBadge(label: 'Verified', color: BizTheme.primary, icon: Icons.verified_rounded),
                      if (s.featured) const BizBadge(label: 'Featured', color: BizTheme.gold, icon: Icons.star_rounded),
                    ]),
                    if (hasLocation) ...[
                      const SizedBox(height: 12),
                      Row(children: [
                        const Icon(Icons.place_rounded, size: 17, color: BizTheme.primary),
                        const SizedBox(width: 6),
                        Expanded(child: Text(s.location, style: BizTheme.body)),
                      ]),
                    ],
                    if (d.isOwner && s.status != 'approved') ...[
                      const SizedBox(height: 14),
                      BizNotice(
                        icon: Icons.hourglass_top_rounded,
                        color: BizTheme.warning,
                        message: s.status == 'pending'
                            ? 'Waiting for admin approval. Only you can see this page until it is approved.'
                            : s.status == 'suspended'
                                ? 'This business is suspended and hidden from the directory.'
                                : 'Not public yet (${statusLabel(s.status)}). Open Manage to finish and submit it.',
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(children: [
                      if (hasPhone) _quick(Icons.call_rounded, 'Call', () => _call(context)),
                      if (hasPhone)
                        _quick(Icons.chat_rounded, 'WhatsApp', () => _whatsApp(context, 'Hello ${s.name}, I found your business on CONNECT.')),
                      if (hasLocation) _quick(Icons.directions_rounded, 'Directions', () => _directions(context)),
                      if (hasEmail) _quick(Icons.mail_outline_rounded, 'Email', () => _mail(context)),
                    ]),
                    if (d.description.isNotEmpty) ...[
                      const BizSectionTitle('About'),
                      BizPanel(child: Text(d.description, style: BizTheme.body)),
                    ],
                    const SizedBox(height: 14),
                    BizPanel(
                      color: s.verified ? BizTheme.surface : Colors.white,
                      child: Row(children: [
                        Icon(
                          s.verified ? Icons.verified_rounded : Icons.shield_outlined,
                          size: 32,
                          color: s.verified ? BizTheme.primary : BizTheme.muted,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(s.verified ? 'Verified by CONNECT' : 'Not verified yet', style: BizTheme.h2),
                            const SizedBox(height: 2),
                            Text(
                              s.verified
                                  ? 'CONNECT admins checked the owner\'s identity and proof that this business operates.'
                                  : 'This business has not completed verification. Meet in public places and agree prices first.',
                              style: BizTheme.small,
                            ),
                          ]),
                        ),
                      ]),
                    ),
                    if (d.ownerName.isNotEmpty || hasPhone || socials.isNotEmpty) ...[
                      const BizSectionTitle('Contact'),
                      BizPanel(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (d.ownerName.isNotEmpty) _infoRow(Icons.person_outline_rounded, d.ownerName),
                          if (hasPhone) _infoRow(Icons.phone_outlined, d.phone),
                          if (hasEmail) _infoRow(Icons.mail_outline_rounded, d.email!),
                          if (socials.isNotEmpty)
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              for (final e in socials)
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
                        ]),
                      ),
                    ],
                    BizSectionTitle('Products & services', trailing: Text('${d.items.length}', style: BizTheme.small)),
                    if (d.items.isEmpty)
                      const BizPanel(
                        child: Text('This business has not listed any products or services yet.', style: BizTheme.small),
                      )
                    else
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.72,
                        ),
                        itemCount: d.items.length,
                        itemBuilder: (_, i) => _ItemCard(item: d.items[i], onTap: () => _showItem(context, d.items[i])),
                      ),
                    const SizedBox(height: 22),
                    if (!d.isOwner && s.status == 'approved')
                      Center(
                        child: TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: BizTheme.danger),
                          onPressed: () => showBizReportSheet(
                            context,
                            type: 'business',
                            targetId: s.id,
                            title: 'Report this business',
                          ),
                          icon: const Icon(Icons.flag_outlined, size: 18),
                          label: const Text('Report suspicious business'),
                        ),
                      ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 4, 8, 28),
                      child: Text(
                        'CONNECT does not process payments. Agree prices and payment directly with the business and stay safe.',
                        style: BizTheme.small,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
      if (d.isOwner)
        _BottomBar(
          child: FilledButton.icon(
            style: bizFilled(),
            onPressed: () async {
              await bizPush<void>(context, BusinessManageScreen(businessId: s.id));
              reload();
            },
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text('Manage business'),
          ),
        )
      else if (hasPhone)
        _BottomBar(
          child: Row(children: [
            Expanded(
              flex: 3,
              child: FilledButton.icon(
                style: bizFilled(),
                onPressed: () => _whatsApp(context, 'Hello ${s.name}, I found your business on CONNECT.'),
                icon: const Icon(Icons.chat_rounded, size: 18),
                label: const Text('Chat on WhatsApp'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                style: bizOutlined(height: 48),
                onPressed: () => _call(context),
                icon: const Icon(Icons.call_rounded, size: 18),
                label: const Text('Call'),
              ),
            ),
          ]),
        ),
    ]);
  }

  void _showItem(BuildContext context, BizItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _ItemDetailSheet(item: item, biz: d),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: BizTheme.line)),
          boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, -4))],
        ),
        child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: child)),
      );
}

class _HeroGallery extends StatefulWidget {
  const _HeroGallery({required this.photos});
  final List<String> photos;
  @override
  State<_HeroGallery> createState() => _HeroGalleryState();
}

class _HeroGalleryState extends State<_HeroGallery> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final p = widget.photos;
    return SizedBox(
      height: 320,
      child: Stack(fit: StackFit.expand, children: [
        if (p.isEmpty)
          Container(
            decoration: const BoxDecoration(gradient: BizTheme.hero),
            alignment: Alignment.center,
            child: const Icon(Icons.storefront_rounded, size: 72, color: Colors.white38),
          )
        else
          PageView.builder(
            itemCount: p.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, i) => GestureDetector(onTap: () => bizPush<void>(context, BizPhotoViewer(photos: p, initialIndex: i)), child: BizImage(path: p[i], cacheWidth: 1100)),
          ),
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x66000000), Colors.transparent, Colors.transparent, Color(0x4D000000)],
                stops: [0.0, 0.28, 0.72, 1.0],
              ),
            ),
          ),
        ),
        if (p.length > 1) ...[
          Positioned(
            top: MediaQuery.of(context).padding.top + 14,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: Colors.black.withOpacity(0.42), borderRadius: BorderRadius.circular(20)),
              child: Text(
                '${_i + 1}/${p.length}',
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < p.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _i ? 20 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _i ? Colors.white : Colors.white.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.onTap});
  final BizItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: BizTheme.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: BizTheme.line),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              BizImage(
                path: item.imagePath,
                cacheWidth: 420,
                icon: item.kind == 'service' ? Icons.handyman_outlined : Icons.shopping_bag_outlined,
              ),
              if (!item.isAvailable)
                Positioned(
                  left: 8,
                  top: 8,
                  child: BizBadge(label: item.availabilityLabel, color: BizTheme.muted, solid: true),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                item.name,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: BizTheme.ink),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                item.price == null ? 'Ask for price' : formatNaira(item.price!),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: item.price == null ? BizTheme.muted : BizTheme.primaryDark,
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ItemDetailSheet extends StatelessWidget {
  const _ItemDetailSheet({required this.item, required this.biz});
  final BizItem item;
  final BizDetail biz;

  @override
  Widget build(BuildContext context) {
    final canEnquire = !biz.isOwner && biz.phone.isNotEmpty && item.isAvailable;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(color: BizTheme.line, borderRadius: BorderRadius.circular(4)),
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: BizImage(
                path: item.imagePath,
                cacheWidth: 1000,
                icon: item.kind == 'service' ? Icons.handyman_outlined : Icons.shopping_bag_outlined,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Text(item.name, style: BizTheme.h1)),
            BizBadge(label: item.availabilityLabel, color: item.isAvailable ? BizTheme.primary : BizTheme.muted),
          ]),
          const SizedBox(height: 6),
          Text(
            item.price == null ? 'Ask for price' : formatNaira(item.price!),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: item.price == null ? BizTheme.muted : BizTheme.primaryDark,
            ),
          ),
          if (item.description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(item.description, style: BizTheme.body),
          ],
          const SizedBox(height: 18),
          if (canEnquire)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: bizFilled(),
                onPressed: () async {
                  final ok = await bizWhatsApp(
                    biz.phone,
                    text: "Hello ${biz.summary.name}, I'm interested in \"${item.name}\" (seen on CONNECT).",
                  );
                  if (!ok && context.mounted) bizSnack(context, "Couldn't open WhatsApp", error: true);
                },
                icon: const Icon(Icons.chat_rounded, size: 18),
                label: const Text('Enquire on WhatsApp'),
              ),
            ),
          if (!biz.isOwner)
            Center(
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: BizTheme.danger),
                onPressed: () {
                  Navigator.pop(context);
                  showBizReportSheet(context, type: 'business_item', targetId: item.id, title: 'Report this listing');
                },
                icon: const Icon(Icons.flag_outlined, size: 17),
                label: const Text('Report listing'),
              ),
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
