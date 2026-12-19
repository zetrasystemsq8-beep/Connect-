import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/supabase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/picker_field.dart';
import '../auth/presentation/error_banner.dart';
import '../elections/elections_repository.dart';
import '../lookups/lookup_item.dart';
import '../lookups/lookup_repository.dart';

// ------------------------------------------------------------------ analytics

final analyticsProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final res = await ref.watch(supabaseClientProvider).rpc('connect_admin_analytics', params: {'p_days': 14});
  return Map<String, dynamic>.from(res as Map);
});

class MiniBars extends StatelessWidget {
  const MiniBars({super.key, required this.values, this.firstLabel, this.lastLabel});

  final List<int> values;
  final String? firstLabel;
  final String? lastLabel;

  @override
  Widget build(BuildContext context) {
    final mx = values.fold<int>(1, math.max);
    return Column(children: [
      SizedBox(
        height: 84,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final v in values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: Container(
                    height: 4 + 76 * v / mx,
                    decoration: BoxDecoration(
                      color: v == 0 ? AppColors.border : AppColors.primary,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 4),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(firstLabel ?? '', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
        Text('peak $mx', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
        Text(lastLabel ?? '', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ]),
    ]);
  }
}

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  List<int> _series(dynamic list) =>
      (list as List).map((e) => ((e as Map)['n'] as num).toInt()).toList();

  String _day(dynamic list, int index) {
    final l = list as List;
    if (l.isEmpty) return '';
    final d = DateTime.parse((l[index < 0 ? l.length - 1 : index] as Map)['day'] as String);
    return formatDate(d);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(analyticsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Platform analytics')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => ref.invalidate(analyticsProvider),
        child: data.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [
            SizedBox(
              height: 420,
              child: ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(analyticsProvider)),
            ),
          ]),
          data: (d) {
            Widget chart(String title, String key) => Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      MiniBars(
                        values: _series(d[key]),
                        firstLabel: _day(d[key], 0),
                        lastLabel: _day(d[key], -1),
                      ),
                    ]),
                  ),
                );
            final levels = (d['by_level'] as List).cast<Map>();
            final communities = (d['top_communities'] as List).cast<Map>();
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                AppCard(
                  child: Row(children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(color: AppColors.surfaceGreen, shape: BoxShape.circle),
                      child: const Icon(Icons.local_fire_department_rounded, color: AppColors.primary),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${(d['engaged_7d'] as num).toInt()}',
                            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                        const Text('students active in the last 7 days',
                            style: TextStyle(color: AppColors.textSecondary)),
                        const Text('posted, commented, liked or sent a message',
                            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                chart('New students per day (14 days)', 'signups'),
                chart('Posts per day', 'posts'),
                chart('Messages per day (count only)', 'messages'),
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Students by level', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final l in levels)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(children: [
                          SizedBox(width: 70, child: Text('${l['level']} Level')),
                          Expanded(
                            child: LayoutBuilder(builder: (ctx, c) {
                              final mx = levels.map((e) => (e['n'] as num).toInt()).fold<int>(1, math.max);
                              return Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  height: 14,
                                  width: c.maxWidth * (l['n'] as num).toInt() / mx,
                                  decoration: BoxDecoration(
                                      color: AppColors.primary, borderRadius: BorderRadius.circular(7)),
                                ),
                              );
                            }),
                          ),
                          const SizedBox(width: 8),
                          Text('${l['n']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ]),
                      ),
                  ]),
                ),
                const SizedBox(height: 14),
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Most active communities', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    if (communities.isEmpty)
                      const Text('No activity yet.', style: TextStyle(color: AppColors.textSecondary)),
                    for (final c in communities)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          Expanded(child: Text('${c['name']}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                          Text('${c['posts']} posts · ${c['members']} members',
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                        ]),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                const Text('Analytics use counts only. No private messages or posts are shown here.',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ campaigns

final campaignsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final res = await ref.watch(supabaseClientProvider).rpc('connect_admin_campaigns');
  return (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

class CampaignsScreen extends ConsumerStatefulWidget {
  const CampaignsScreen({super.key});

  @override
  ConsumerState<CampaignsScreen> createState() => _CampaignsState();
}

class _CampaignsState extends ConsumerState<CampaignsScreen> {
  static const _links = [
    LookupItem(id: '', name: 'No link (opens notifications)'),
    LookupItem(id: '/home/announcements', name: 'Announcements'),
    LookupItem(id: '/explore/events', name: 'Events'),
    LookupItem(id: '/explore/marketplace', name: 'Marketplace'),
    LookupItem(id: '/explore/opportunities', name: 'Opportunities'),
    LookupItem(id: '/community', name: 'Community'),
    LookupItem(id: '/explore/elections', name: 'Elections'),
  ];

  final _title = TextEditingController();
  final _body = TextEditingController();
  String _kind = 'all';
  String? _level;
  String? _faculty;
  String? _department;
  String _link = '';
  int? _count;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  String? get _value {
    switch (_kind) {
      case 'level':
        return _level;
      case 'faculty':
        return _faculty;
      case 'department':
        return _department;
      default:
        return null;
    }
  }

  bool get _audienceReady => _kind == 'all' || _value != null;

  Future<void> _check() async {
    if (!_audienceReady) {
      setState(() => _error = 'Choose who should receive it.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(supabaseClientProvider).rpc('connect_admin_audience_count',
          params: {'p_kind': _kind, 'p_value': _value});
      if (mounted) setState(() => _count = (res as num).toInt());
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    if (!_audienceReady) {
      setState(() => _error = 'Choose who should receive it.');
      return;
    }
    if (_title.text.trim().length < 3 || _body.text.trim().length < 3) {
      setState(() => _error = 'Write a title and a message.');
      return;
    }
    await _check();
    if (_count == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send this notification?'),
        content: Text('It will reach about $_count student${_count == 1 ? '' : 's'}. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Send')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(supabaseClientProvider).rpc('connect_admin_send_campaign', params: {
        'p_title': _title.text.trim(),
        'p_body': _body.text.trim(),
        'p_link': _link.isEmpty ? null : _link,
        'p_kind': _kind,
        'p_value': _value,
      });
      ref.invalidate(campaignsProvider);
      if (!mounted) return;
      _title.clear();
      _body.clear();
      setState(() => _count = null);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Sent to ${(res as num).toInt()} students.')));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(campaignsProvider);
    final faculties = ref.watch(facultiesProvider).valueOrNull ?? const <LookupItem>[];
    final depts = _faculty == null
        ? const <LookupItem>[]
        : (ref.watch(departmentsProvider(_faculty!)).valueOrNull ?? const <LookupItem>[]);

    Widget kindChip(String id, String label) => ChoiceChip(
          label: Text(label),
          selected: _kind == id,
          showCheckmark: false,
          selectedColor: AppColors.primary,
          labelStyle: TextStyle(
              fontWeight: FontWeight.w600, color: _kind == id ? Colors.white : AppColors.textPrimary),
          onSelected: (_) => setState(() {
            _kind = id;
            _count = null;
          }),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Notification campaigns')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          const Text('Send a notification', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('Students who turned off announcements will not receive it. Limit: 5 campaigns per day.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 6, children: [
            kindChip('all', 'Everyone'),
            kindChip('level', 'A level'),
            kindChip('faculty', 'A faculty'),
            kindChip('department', 'A department'),
          ]),
          const SizedBox(height: 12),
          if (_kind == 'level')
            PickerField(
              key: const ValueKey('lvl'),
              label: 'Level',
              icon: Icons.school_outlined,
              options: AcademicLevels.items,
              initialId: _level,
              onChanged: (v) => setState(() {
                _level = v;
                _count = null;
              }),
            ),
          if (_kind == 'faculty' || _kind == 'department')
            PickerField(
              key: const ValueKey('fac'),
              label: 'Faculty or School',
              icon: Icons.account_balance_outlined,
              options: faculties,
              initialId: _faculty,
              onChanged: (v) => setState(() {
                _faculty = v;
                _department = null;
                _count = null;
              }),
            ),
          if (_kind == 'department') ...[
            const SizedBox(height: 12),
            PickerField(
              key: ValueKey('dep-$_faculty'),
              label: 'Department',
              icon: Icons.apartment_outlined,
              options: depts,
              initialId: _department,
              enabled: _faculty != null,
              helper: _faculty == null ? 'Choose the faculty first' : null,
              onChanged: (v) => setState(() {
                _department = v;
                _count = null;
              }),
            ),
          ],
          const SizedBox(height: 12),
          AppTextField(controller: _title, label: 'Title', icon: Icons.title_rounded),
          const SizedBox(height: 12),
          TextField(
            controller: _body,
            minLines: 2,
            maxLines: 4,
            maxLength: 300,
            decoration: const InputDecoration(labelText: 'Message', alignLabelWithHint: true),
          ),
          PickerField(
            key: const ValueKey('link'),
            label: 'When tapped, open',
            icon: Icons.open_in_new_rounded,
            options: _links,
            initialId: _link,
            onChanged: (v) => _link = v,
          ),
          if (_count != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('Audience size: about $_count students',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
            ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            ErrorBanner(message: _error!),
          ],
          const SizedBox(height: 14),
          SecondaryButton(label: 'Check audience size', onPressed: _busy ? null : _check),
          const SizedBox(height: 10),
          PrimaryButton(label: 'Send notification', loading: _busy, onPressed: _send),
          const SizedBox(height: 22),
          const Text('Recent campaigns', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          history.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text(friendlyError(e)),
            data: (list) => list.isEmpty
                ? const Text('Nothing sent yet.', style: TextStyle(color: AppColors.textSecondary))
                : Column(children: [
                    for (final c in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${c['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text(
                              '${c['audience_kind']} · ${c['recipients']} students · ${timeAgo(DateTime.parse(c['created_at'] as String).toLocal())}${c['sender'] == null ? '' : ' · by ${c['sender']}'}',
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                            ),
                          ]),
                        ),
                      ),
                  ]),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ platform settings

final platformSettingsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final res = await ref.watch(supabaseClientProvider).rpc('connect_admin_settings');
  return (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

class PlatformSettingsScreen extends ConsumerWidget {
  const PlatformSettingsScreen({super.key});

  static const _titles = {
    'registration_open': 'Registration open',
    'messaging_enabled': 'Chat messaging enabled',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSuper = ref.watch(isSuperAdminProvider);
    final data = ref.watch(platformSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Platform settings')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) =>
            ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(platformSettingsProvider)),
        data: (list) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            if (!isSuper)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text('Only the Super Admin can change these.',
                    style: TextStyle(color: AppColors.textSecondary)),
              ),
            for (final s in list)
              SwitchListTile(
                activeColor: AppColors.primary,
                title: Text(_titles[s['key']] ?? '${s['key']}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${s['description'] ?? ''}'),
                value: s['bool_value'] as bool,
                onChanged: !isSuper
                    ? null
                    : (v) async {
                        final messenger = ScaffoldMessenger.of(context);
                        final ok = !v
                            ? await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Turn this off?'),
                                  content: Text(s['key'] == 'registration_open'
                                      ? 'New students will not be able to register until you turn it back on.'
                                      : 'Nobody will be able to send chat messages until you turn it back on.'),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
                                    FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Turn off')),
                                  ],
                                ),
                              )
                            : true;
                        if (ok != true) return;
                        try {
                          await ref.read(supabaseClientProvider).rpc('connect_admin_set_flag',
                              params: {'p_key': s['key'], 'p_value': v});
                          ref.invalidate(platformSettingsProvider);
                        } catch (e) {
                          messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
                        }
                      },
              ),
          ],
        ),
      ),
    );
  }
}
