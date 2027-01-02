// lib/features/secret_matching/matching_screens.dart
// CONNECT Secret Matching: all screens, built only from the CONNECT design kit.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/design_kit.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/user_avatar.dart';
import '../community/presentation/report_sheet.dart';
import 'matching_core.dart';

const TextStyle _title = TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary);
const TextStyle _body = TextStyle(fontSize: 14, height: 1.45, color: AppColors.textPrimary);
const TextStyle _small = TextStyle(fontSize: 12.5, height: 1.4, color: AppColors.textSecondary);

/// Standard screen frame: the kit's ScreenHero on top, content below.
class SmScaffold extends StatelessWidget {
  const SmScaffold({super.key, required this.title, this.subtitle, required this.body, this.actions = const [], this.back = true});
  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget> actions;
  final bool back;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        body: Column(children: [
          ScreenHero(
            title: title,
            subtitle: subtitle,
            compact: true,
            leading: back
                ? HeroAction(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => Navigator.of(context).maybePop())
                : null,
            actions: actions,
          ),
          Expanded(child: body),
        ]),
      );
}

// ═════════════════════════ HUB ═════════════════════════

class SecretMatchingHub extends ConsumerStatefulWidget {
  const SecretMatchingHub({super.key});
  @override
  ConsumerState<SecretMatchingHub> createState() => _SecretMatchingHubState();
}

class _SecretMatchingHubState extends ConsumerState<SecretMatchingHub> {
  late Future<SmState> _f;

  @override
  void initState() {
    super.initState();
    _f = _load();
  }

  Future<SmState> _load() async {
    final repo = ref.read(smRepoProvider);
    try {
      await repo.loadTags();
    } catch (_) {}
    return repo.state();
  }

  void _reload() => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SmState>(
      future: _f,
      builder: (context, snap) {
        final done = snap.connectionState == ConnectionState.done;
        final st = snap.data;
        final joined = done && st != null && st.optedIn;
        Widget body;
        if (!done) {
          body = const ListSkeleton(count: 3);
        } else if (snap.hasError || st == null) {
          body = ErrorState(message: smError(snap.error ?? 'error'), onRetry: _reload);
        } else if (joined) {
          body = SmMainView(state: st);
        } else {
          body = SmIntroView(state: st, onJoined: _reload);
        }
        return SmScaffold(
          title: 'Secret Matching',
          subtitle: joined ? 'Only mutual sparks reveal anything' : 'Interest stays secret until it is mutual',
          actions: [
            if (joined)
              HeroAction(
                icon: Icons.tune_rounded,
                tooltip: 'Settings',
                onTap: () async {
                  await smPush<void>(context, SmSettingsScreen(state: st!));
                  _reload();
                },
              ),
          ],
          body: body,
        );
      },
    );
  }
}

// ═════════════════════════ INTRO ═════════════════════════

class SmIntroView extends StatelessWidget {
  const SmIntroView({super.key, required this.state, required this.onJoined});
  final SmState state;
  final VoidCallback onJoined;

  Widget _step(IconData icon, String title, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: kSmAccent.soft, borderRadius: BorderRadius.circular(AppRadius.field)),
            child: Icon(icon, color: kSmAccent.end),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: _title),
              const SizedBox(height: 2),
              Text(text, style: _small),
            ]),
          ),
        ]),
      );

  Widget _promise(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.check_circle_rounded, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: _body)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: kSmAccent.gradient,
          borderRadius: BorderRadius.circular(AppRadius.card),
          boxShadow: AppShadows.lifted,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(color: AppColors.onDarkSoft, shape: BoxShape.circle),
            child: const Icon(Icons.auto_awesome_rounded, color: AppColors.white, size: 28),
          ),
          const SizedBox(height: 14),
          const Text(
            'Say it without saying it',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.white, height: 1.2),
          ),
          const SizedBox(height: 8),
          const Text(
            'Send a private spark to someone you like. If they spark you back, it is a match. If not, nobody ever knows.',
            style: TextStyle(fontSize: 14.5, height: 1.45, color: AppColors.white),
          ),
        ]),
      ),
      const SizedBox(height: 20),
      const SectionHeader(title: 'How it works', icon: Icons.route_rounded),
      AppCard(
        child: Column(children: [
          _step(Icons.search_rounded, 'Discover', 'Browse verified students who chose to take part.'),
          _step(Icons.auto_awesome_rounded, 'Send a spark', 'Your spark is completely private. Only you can see it.'),
          _step(Icons.celebration_rounded, 'It is mutual?', 'If they sparked you too, you both get a match and can chat.'),
        ]),
      ),
      const SizedBox(height: 20),
      const SectionHeader(title: 'Your privacy', icon: Icons.lock_outline_rounded),
      AppCard(
        child: Column(children: [
          _promise('Nobody sees who you sparked, ever, unless it is mutual.'),
          _promise('Received sparks show as a count only, never a name.'),
          _promise('Only verified students aged 18+ can take part.'),
          _promise('Pause, leave, block or report at any time.'),
        ]),
      ),
      if (!state.eligible) ...[
        const SizedBox(height: 16),
        SmNotice(
          message: state.reasonText,
          icon: Icons.verified_user_outlined,
          color: AppColors.warning,
          background: AppColors.surfaceAlt,
        ),
      ],
      const SizedBox(height: 20),
      PrimaryButton(
        label: state.eligible ? 'Get started' : 'Verification needed',
        icon: Icons.auto_awesome_rounded,
        onPressed: state.eligible
            ? () async {
                final ok = await smPush<bool>(context, SmOptInScreen(state: state));
                if (ok == true) onJoined();
              }
            : null,
      ),
    ]);
  }
}

// ═════════════════════════ OPT-IN ═════════════════════════

String? _clean(String t) => t.trim().isEmpty ? null : t.trim();

String? _nameRule(String? v) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return null;
  return t.length < 2 || t.length > 30 ? 'Use 2 to 30 characters' : null;
}

String? _headlineRule(String? v) => (v ?? '').trim().length > 140 ? 'Keep it under 140 characters' : null;

class SmOptInScreen extends ConsumerStatefulWidget {
  const SmOptInScreen({super.key, required this.state});
  final SmState state;
  @override
  ConsumerState<SmOptInScreen> createState() => _SmOptInScreenState();
}

class _SmOptInScreenState extends ConsumerState<SmOptInScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: widget.state.settings.displayName ?? '');
  late final TextEditingController _head = TextEditingController(text: widget.state.settings.headline ?? '');
  late final Set<String> _picked = widget.state.settings.interests.toSet();
  late final Future<List<SmTag>> _tags = ref.read(smRepoProvider).loadTags();
  bool _agree = false, _busy = false;

  late final Future<SmCard> _me = _loadMe();

  Future<SmCard> _loadMe() async {
    final repo = ref.read(smRepoProvider);
    final id = repo.myId;
    if (id == null) throw StateError('not signed in');
    return repo.preview(id);
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _name.addListener(_onText);
    _head.addListener(_onText);
  }

  @override
  void dispose() {
    _name.dispose();
    _head.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (!_agree) {
      smSnack(context, 'Please accept the rules to continue.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final repo = ref.read(smRepoProvider);
      final s = widget.state.settings;
      await repo.saveSettings(
        displayName: _clean(_name.text),
        headline: _clean(_head.text),
        interests: _picked.toList(),
        sameFaculty: s.sameFaculty,
        levelMin: s.levelMin,
        levelMax: s.levelMax,
        sharedInterests: s.sharedInterests,
      );
      await repo.optIn();
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SmScaffold(
      title: 'Join Secret Matching',
      subtitle: 'Set up how you appear',
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          if (!widget.state.hasPhoto) ...[
            const SmNotice(
              message: 'Add a profile photo in your CONNECT profile first. People only spark profiles with a real photo.',
              icon: Icons.photo_camera_outlined,
              color: AppColors.warning,
              background: AppColors.surfaceAlt,
            ),
            const SizedBox(height: 16),
          ],
          const SectionHeader(title: 'Your card', icon: Icons.badge_outlined),
          AppTextField(
            controller: _name,
            label: 'Display name (optional)',
            icon: Icons.person_outline_rounded,
            hint: 'Defaults to your first name',
            validator: _nameRule,
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _head,
            label: 'One line about you (optional)',
            icon: Icons.short_text_rounded,
            hint: 'Coffee, code and football',
            validator: _headlineRule,
          ),
          const SizedBox(height: 20),
          const SectionHeader(title: 'Interests (up to 6)', icon: Icons.interests_outlined),
          FutureBuilder<List<SmTag>>(
            future: _tags,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Skeleton(height: 90);
              final tags = snap.data ?? const <SmTag>[];
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in tags)
                  SmChoiceChip(
                    label: t.label,
                    selected: _picked.contains(t.slug),
                    onTap: () => setState(() {
                      if (_picked.contains(t.slug)) {
                        _picked.remove(t.slug);
                      } else if (_picked.length < 6) {
                        _picked.add(t.slug);
                      } else {
                        smSnack(context, 'You can pick up to 6 interests.', error: true);
                      }
                    }),
                  ),
              ]);
            },
          ),
          const SizedBox(height: 20),
          const SectionHeader(title: 'How others see you', icon: Icons.visibility_outlined),
          SmLivePreview(me: _me, name: _name.text, headline: _head.text, interests: _picked),
          const SizedBox(height: 20),
          const SectionHeader(title: 'The rules', icon: Icons.gavel_rounded),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Be respectful. No harassment, pressure or fake profiles.', style: _body),
              const SizedBox(height: 8),
              const Text('Sparks are private. Never share or screenshot someone else\'s profile.', style: _body),
              const SizedBox(height: 8),
              const Text('Moderators can restrict accounts that break these rules.', style: _body),
              const SizedBox(height: 4),
              CheckboxListTile(
                value: _agree,
                onChanged: (v) => setState(() => _agree = v ?? false),
                activeColor: AppColors.primary,
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text('I am 18 or older and I agree to these rules', style: _body),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            label: 'Join Secret Matching',
            icon: Icons.auto_awesome_rounded,
            loading: _busy,
            onPressed: (_busy || !widget.state.hasPhoto) ? null : _join,
          ),
        ]),
      ),
    );
  }
}

// ═════════════════════════ SETTINGS + PREFERENCES ═════════════════════════

class SmSettingsScreen extends ConsumerStatefulWidget {
  const SmSettingsScreen({super.key, required this.state});
  final SmState state;
  @override
  ConsumerState<SmSettingsScreen> createState() => _SmSettingsScreenState();
}

class _SmSettingsScreenState extends ConsumerState<SmSettingsScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: widget.state.settings.displayName ?? '');
  late final TextEditingController _head = TextEditingController(text: widget.state.settings.headline ?? '');
  late final Set<String> _picked = widget.state.settings.interests.toSet();
  late final Future<List<SmTag>> _tags = ref.read(smRepoProvider).loadTags();
  late bool _same = widget.state.settings.sameFaculty;
  late bool _shared = widget.state.settings.sharedInterests;
  late bool _paused = widget.state.paused;
  late int? _min = widget.state.settings.levelMin;
  late int? _max = widget.state.settings.levelMax;
  bool _busy = false;
  static const _levels = [100, 200, 300, 400, 500, 600];

  late final Future<SmCard> _me = _loadMe();

  Future<SmCard> _loadMe() async {
    final repo = ref.read(smRepoProvider);
    final id = repo.myId;
    if (id == null) throw StateError('not signed in');
    return repo.preview(id);
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _name.addListener(_onText);
    _head.addListener(_onText);
  }

  @override
  void dispose() {
    _name.dispose();
    _head.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (_min != null && _max != null && _min! > _max!) {
      smSnack(context, 'The minimum level cannot be above the maximum.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(smRepoProvider).saveSettings(
            displayName: _clean(_name.text),
            headline: _clean(_head.text),
            interests: _picked.toList(),
            sameFaculty: _same,
            levelMin: _min,
            levelMax: _max,
            sharedInterests: _shared,
          );
      if (!mounted) return;
      smSnack(context, 'Saved.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePause(bool v) async {
    setState(() => _paused = v);
    try {
      await ref.read(smRepoProvider).setPaused(v);
      if (mounted) smSnack(context, v ? 'Paused. Others cannot see you.' : 'You are visible again.');
    } catch (e) {
      if (mounted) {
        setState(() => _paused = !v);
        smSnack(context, smError(e), error: true);
      }
    }
  }

  Future<void> _leave() async {
    final ok = await smConfirm(
      context,
      title: 'Leave Secret Matching?',
      message:
          'Your open sparks are withdrawn and you disappear from discovery. Existing matches stay until you disconnect from them.',
      confirmLabel: 'Leave',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(smRepoProvider).optOut();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    }
  }

  Widget _levelBox(String label, int? value, ValueChanged<int?> onChanged) => Expanded(
        child: DropdownButtonFormField<int?>(
          value: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('Any')),
            for (final l in _levels) DropdownMenuItem<int?>(value: l, child: Text('$l level')),
          ],
          onChanged: onChanged,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return SmScaffold(
      title: 'Settings',
      subtitle: 'Your card and who you see',
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          const SectionHeader(title: 'Your card', icon: Icons.badge_outlined),
          AppTextField(
            controller: _name,
            label: 'Display name',
            icon: Icons.person_outline_rounded,
            hint: 'Defaults to your first name',
            validator: _nameRule,
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _head,
            label: 'One line about you',
            icon: Icons.short_text_rounded,
            validator: _headlineRule,
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<SmTag>>(
            future: _tags,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Skeleton(height: 90);
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in snap.data ?? const <SmTag>[])
                  SmChoiceChip(
                    label: t.label,
                    selected: _picked.contains(t.slug),
                    onTap: () => setState(() {
                      if (_picked.contains(t.slug)) {
                        _picked.remove(t.slug);
                      } else if (_picked.length < 6) {
                        _picked.add(t.slug);
                      } else {
                        smSnack(context, 'You can pick up to 6 interests.', error: true);
                      }
                    }),
                  ),
              ]);
            },
          ),
          const SizedBox(height: 20),
          const SectionHeader(title: 'How others see you', icon: Icons.visibility_outlined),
          SmLivePreview(me: _me, name: _name.text, headline: _head.text, interests: _picked),
          const SizedBox(height: 20),
          const SectionHeader(title: 'Matching preferences', icon: Icons.tune_rounded),
          AppCard(
            child: Column(children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.primary,
                title: const Text('Same faculty only', style: _body),
                value: _same,
                onChanged: (v) => setState(() => _same = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.primary,
                title: const Text('Only people who share an interest', style: _body),
                value: _shared,
                onChanged: (v) => setState(() => _shared = v),
              ),
              const SizedBox(height: 8),
              Row(children: [
                _levelBox('Lowest level', _min, (v) => setState(() => _min = v)),
                const SizedBox(width: 12),
                _levelBox('Highest level', _max, (v) => setState(() => _max = v)),
              ]),
            ]),
          ),
          const SizedBox(height: 20),
          const SectionHeader(title: 'Visibility', icon: Icons.visibility_outlined),
          AppCard(
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: AppColors.primary,
              title: const Text('Pause my profile', style: _body),
              subtitle: const Text('Hidden from discovery. Matches stay.', style: _small),
              value: _paused,
              onChanged: _togglePause,
            ),
          ),
          const SizedBox(height: 20),
          PrimaryButton(label: 'Save changes', loading: _busy, onPressed: _busy ? null : _save),
          const SizedBox(height: 12),
          SecondaryButton(
            label: 'Leave Secret Matching',
            icon: Icons.logout_rounded,
            color: AppColors.error,
            onPressed: _leave,
          ),
        ]),
      ),
    );
  }
}

// ═════════════════════════ MAIN (TABS) ═════════════════════════

/// Fades and slides a tab in once each time it becomes active (skipped when animations are off).
class _TabFade extends StatefulWidget {
  const _TabFade({required this.active, required this.child});
  final bool active;
  final Widget child;
  @override
  State<_TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<_TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 240), value: 1);
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOut);

  @override
  void didUpdateWidget(covariant _TabFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active && !MediaQuery.of(context).disableAnimations) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _a,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0.03, 0), end: Offset.zero).animate(_a),
          child: widget.child,
        ),
      );
}

class SmMainView extends ConsumerStatefulWidget {
  const SmMainView({super.key, required this.state});
  final SmState state;
  @override
  ConsumerState<SmMainView> createState() => _SmMainViewState();
}

class _SmMainViewState extends ConsumerState<SmMainView> {
  int _tab = 0;
  int _sparksV = 0, _matchesV = 0;
  late SmState _st = widget.state;

  Future<void> _refresh() async {
    try {
      final s = await ref.read(smRepoProvider).state();
      if (mounted) setState(() => _st = s);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: SmSegmented(
          labels: const ['Discover', 'Sparks', 'Matches'],
          index: _tab,
          badges: {2: _st.newMatches},
          onChanged: (i) => setState(() {
            _tab = i;
            if (i == 1) _sparksV++;
            if (i == 2) _matchesV++;
          }),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
        child: Row(children: [
          SizedBox(
            width: 36,
            height: 36,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(
                begin: 0,
                end: _st.dailyLimit == 0 ? 0.0 : (_st.sparksLeft / _st.dailyLimit).clamp(0.0, 1.0).toDouble(),
              ),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => Stack(alignment: Alignment.center, children: [
                CircularProgressIndicator(value: v, strokeWidth: 4, backgroundColor: AppColors.surfaceAlt, color: kSmAccent.end),
                Text('${_st.sparksLeft}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
              ]),
            ),
          ),
          const SizedBox(width: 10),
          Text('sparks left today (of ${_st.dailyLimit})', style: _small),
        ]),
      ),
      if (_st.paused || _st.restricted)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: SmNotice(
            message: _st.restricted
                ? 'Secret Matching is limited on your account right now.'
                : 'Your profile is paused, so others cannot see you. Resume it in Settings.',
            icon: Icons.pause_circle_outline_rounded,
            color: AppColors.warning,
            background: AppColors.surfaceAlt,
          ),
        ),
      Expanded(
        child: IndexedStack(index: _tab, children: [
          _TabFade(active: _tab == 0, child: SmDiscoverTab(onActivity: _refresh)),
          _TabFade(active: _tab == 1, child: SmSparksTab(key: ValueKey('sparks$_sparksV'), onActivity: _refresh)),
          _TabFade(active: _tab == 2, child: SmMatchesTab(key: ValueKey('matches$_matchesV'), onActivity: _refresh)),
        ]),
      ),
    ]);
  }
}

// ═════════════════════════ SHARED: PROFILE CARD ═════════════════════════

class _SmProfileCardBase extends StatelessWidget {
  const _SmProfileCardBase({required this.card, this.onTap, this.footer});
  final SmCard card;
  final VoidCallback? onTap;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
          child: Container(height: 8, decoration: BoxDecoration(gradient: kSmAccent.gradient)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              UserAvatar(name: card.name, path: card.avatar, radius: 34),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(card.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                  if (card.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(card.subtitle, style: _small),
                  ],
                  if (card.shared > 0) ...[
                    const SizedBox(height: 8),
                    SmChip('${card.shared} shared interest${card.shared == 1 ? '' : 's'}', highlight: true, icon: Icons.favorite_border_rounded),
                  ],
                ]),
              ),
            ]),
            if ((card.headline ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('"${card.headline!.trim()}"', style: _body),
            ],
            if (card.interests.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final i in card.interests) SmChip(smTagLabel(i))]),
            ],
            if (footer != null) ...[const SizedBox(height: 16), footer!],
          ]),
        ),
      ]),
    );
  }
}

/// Shows the card exactly as others will see it, updating while you type.
class SmLivePreview extends StatelessWidget {
  const SmLivePreview({super.key, required this.me, required this.name, required this.headline, required this.interests});
  final Future<SmCard> me;
  final String name, headline;
  final Iterable<String> interests;

  @override
  Widget build(BuildContext context) => FutureBuilder<SmCard>(
        future: me,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Skeleton(width: double.infinity, height: 150, radius: 20);
          final base = snap.data;
          return SmProfileCardView(
            card: SmCard(
              userId: base?.userId ?? 'preview',
              name: name.trim().isEmpty ? (base?.name ?? 'You') : name.trim(),
              avatar: base?.avatar,
              faculty: base?.faculty,
              department: base?.department,
              level: base?.level,
              headline: headline.trim().isEmpty ? null : headline.trim(),
              interests: interests.toList(),
            ),
          );
        },
      );
}

/// The profile card. With [sparkle] it plays a one-shot spark burst over the card.
class SmProfileCardView extends StatelessWidget {
  const SmProfileCardView({super.key, required this.card, this.onTap, this.footer, this.sparkle = false});
  final SmCard card;
  final VoidCallback? onTap;
  final Widget? footer;
  final bool sparkle;

  @override
  Widget build(BuildContext context) {
    final base = _SmProfileCardBase(card: card, onTap: onTap, footer: footer);
    if (!sparkle) return base;
    return Stack(children: [base, const Positioned.fill(child: IgnorePointer(child: SmSparkBurst()))]);
  }
}

/// One-shot sparkle (no looping): a badge pops in while small stars fly outwards and fade.
class SmSparkBurst extends StatelessWidget {
  const SmSparkBurst({super.key});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return const SizedBox.shrink();
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOut,
      builder: (context, v, _) {
        final pop = Curves.easeOutBack.transform(math.min(v * 2, 1.0));
        final out = v < 0.8 ? 1.0 : (1 - (v - 0.8) / 0.2);
        return Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _SparklePainter(v)))),
          Opacity(
            opacity: out.clamp(0.0, 1.0).toDouble(),
            child: Transform.scale(
              scale: pop,
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(gradient: kSmAccent.gradient, shape: BoxShape.circle, boxShadow: AppShadows.lifted),
                child: const Icon(Icons.auto_awesome_rounded, color: AppColors.white, size: 32),
              ),
            ),
          ),
        ]);
      },
    );
  }
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    if (v <= 0 || v >= 1) return;
    final c = Offset(size.width / 2, size.height / 2);
    for (var i = 0; i < 16; i++) {
      final a = (i / 16) * 2 * math.pi + (i.isEven ? 0.1 : 0);
      final d = 36 + (80 + (i % 3) * 26) * v;
      final p = c + Offset(math.cos(a) * d, math.sin(a) * d);
      final paint = Paint()..color = (i % 3 == 0 ? AppColors.accent : kSmAccent.end).withOpacity((1 - v).clamp(0.0, 1.0).toDouble());
      canvas.drawCircle(p, (1 - v) * 4.5 + 1.2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SparklePainter old) => old.v != v;
}

/// Handles every possible outcome of "Send a spark". Returns true when the person should leave the list.
Future<bool> smHandleSparkResult(BuildContext context, WidgetRef ref, SmSendResult r, SmCard card) async {
  switch (r.status) {
    case 'matched':
      await showSmCelebration(context, ref, other: r.other ?? card, pairId: r.pairId);
      return true;
    case 'sent':
      smSnack(context, 'Spark sent. Only a mutual spark reveals anything.');
      return true;
    case 'already_matched':
      smSnack(context, 'You are already matched with ${card.name}.');
      return true;
    case 'closed':
      await smInfo(context, 'Connection ended',
          'You and ${card.name} are no longer connected. You can ask to reconnect from Match history.');
      return false;
    case 'cooldown':
      await smInfo(context, 'Give it a little time',
          'You recently withdrew a spark for this person. You can try again in a few days.');
      return false;
    case 'limit_daily':
      await smInfo(context, 'Daily limit reached',
          'You have used all your sparks for today. They refresh at midnight (Lagos time).');
      return false;
    case 'limit_outstanding':
      await smInfo(context, 'Too many open sparks', 'Withdraw an older spark in the Sparks tab to make room.');
      return false;
    default:
      smSnack(context, 'Something unexpected happened. Please try again.', error: true);
      return false;
  }
}

// ═════════════════════════ DISCOVER ═════════════════════════

class SmDiscoverTab extends ConsumerStatefulWidget {
  const SmDiscoverTab({super.key, required this.onActivity});
  final VoidCallback onActivity;
  @override
  ConsumerState<SmDiscoverTab> createState() => _SmDiscoverTabState();
}

class _SmDiscoverTabState extends ConsumerState<SmDiscoverTab> {
  static const _page = 12;
  final _scroll = ScrollController();
  final List<SmCard> _items = [];
  final Set<String> _busy = {}, _leaving = {}, _sparkled = {};
  bool _loading = true, _loadingMore = false, _end = false;
  String? _error;
  int _offset = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients &&
          _scroll.position.pixels > _scroll.position.maxScrollExtent - 300 &&
          !_loading &&
          !_loadingMore &&
          !_end) {
        _load();
      }
    });
    _load(reset: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _end = false;
        _offset = 0;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final rows = await ref.read(smRepoProvider).discover(limit: _page, offset: _offset);
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(rows);
        _offset += rows.length;
        _end = rows.length < _page;
        _loading = false;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = smError(e);
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  Future<void> _dismiss(SmCard c) async {
    setState(() => _leaving.add(c.userId));
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!mounted) return;
    setState(() {
      _items.removeWhere((x) => x.userId == c.userId);
      _leaving.remove(c.userId);
      _offset = _offset > 0 ? _offset - 1 : 0;
    });
  }

  Future<void> _spark(SmCard c) async {
    setState(() => _busy.add(c.userId));
    try {
      HapticFeedback.lightImpact();
      final r = await ref.read(smRepoProvider).sendSpark(c.userId);
      if (!mounted) return;
      final remove = await smHandleSparkResult(context, ref, r, c);
      widget.onActivity();
      if (remove && mounted) {
        if (r.status == 'sent') {
          HapticFeedback.mediumImpact();
          setState(() => _sparkled.add(c.userId));
          await Future<void>.delayed(const Duration(milliseconds: 700));
        }
        if (mounted) await _dismiss(c);
      }
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(c.userId));
    }
  }

  Future<void> _pass(SmCard c) async {
    try {
      await ref.read(smRepoProvider).pass(c.userId);
      if (mounted) await _dismiss(c);
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    }
  }

  Future<void> _open(SmCard c) async {
    await smPush<void>(context, SmPreviewScreen(userId: c.userId));
    widget.onActivity();
    if (mounted) _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _DiscoverSkeleton();
    if (_error != null && _items.isEmpty) return ErrorState(message: _error!, onRetry: () => _load(reset: true));
    if (_items.isEmpty) {
      return EmptyState(
        icon: Icons.travel_explore_rounded,
        title: 'No one new right now',
        message: 'Check back later, or widen your matching preferences. People you hid can be shown again.',
        actionLabel: 'Show hidden people again',
        onAction: () async {
          try {
            await ref.read(smRepoProvider).resetPasses();
            if (mounted) _load(reset: true);
          } catch (e) {
            if (mounted) smSnack(context, smError(e), error: true);
          }
        },
      );
    }
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        itemCount: _items.length + (_loadingMore ? 1 : 0),
        itemBuilder: (context, i) {
          if (i >= _items.length) return const Padding(padding: EdgeInsets.all(16), child: Skeleton(height: 120, radius: 20));
          final c = _items[i];
          final leaving = _leaving.contains(c.userId);
          final busy = _busy.contains(c.userId);
          return AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOut,
            child: leaving
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: SmProfileCardView(
                      card: c,
                      sparkle: _sparkled.contains(c.userId),
                      onTap: () => _open(c),
                      footer: Row(children: [
                        Expanded(child: SecondaryButton(label: 'Not now', onPressed: busy ? null : () => _pass(c))),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: PrimaryButton(
                            label: 'Send a spark',
                            icon: Icons.auto_awesome_rounded,
                            loading: busy,
                            onPressed: busy ? null : () => _spark(c),
                          ),
                        ),
                      ]),
                    ),
                  ),
          );
        },
      ),
    );
  }
}

/// Skeleton shaped like a discovery card.
class _DiscoverSkeleton extends StatelessWidget {
  const _DiscoverSkeleton();

  Widget _card() => Container(
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(color: AppColors.white, borderRadius: BorderRadius.circular(AppRadius.card), boxShadow: AppShadows.soft),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Skeleton(width: 68, height: 68, radius: 34),
            SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Skeleton(width: 150, height: 18),
                SizedBox(height: 8),
                Skeleton(width: 200, height: 12),
              ]),
            ),
          ]),
          SizedBox(height: 16),
          Skeleton(width: double.infinity, height: 13),
          SizedBox(height: 14),
          Row(children: [
            Skeleton(width: 70, height: 28, radius: 14),
            SizedBox(width: 8),
            Skeleton(width: 90, height: 28, radius: 14),
            SizedBox(width: 8),
            Skeleton(width: 60, height: 28, radius: 14),
          ]),
          SizedBox(height: 18),
          Row(children: [
            Expanded(child: Skeleton(height: 48, radius: 16)),
            SizedBox(width: 10),
            Expanded(flex: 2, child: Skeleton(height: 48, radius: 16)),
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(children: [_card(), _card()]),
      );
}

// ═════════════════════════ SPARKS (SENT + RECEIVED) ═════════════════════════

class _SparksData {
  const _SparksData(this.received, this.sent);
  final int received;
  final List<SmCard> sent;
}

class SmSparksTab extends ConsumerWidget {
  const SmSparksTab({super.key, required this.onActivity});
  final VoidCallback onActivity;

  Widget _silhouettes(int n) {
    final k = n == 0 ? 1 : math.min(n, 3);
    return SizedBox(
      width: 46.0 + 24.0 * (k - 1),
      height: 46,
      child: Stack(children: [
        for (var i = 0; i < k; i++)
          Positioned(
            left: i * 24.0,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                gradient: n == 0 ? null : kSmAccent.gradient,
                color: n == 0 ? AppColors.surfaceAlt : null,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.white, width: 2),
              ),
              child: Icon(Icons.person_rounded, size: 24, color: n == 0 ? AppColors.textTertiary : AppColors.white),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(smRepoProvider);
    return SmAsync<_SparksData>(
      load: () async {
        final r = await Future.wait<Object>([repo.receivedCount(), repo.sentSparks()]);
        return _SparksData(r[0] as int, r[1] as List<SmCard>);
      },
      builder: (context, d, reload) => RefreshIndicator(
        color: AppColors.primary,
        onRefresh: reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const SectionHeader(title: 'Received', icon: Icons.mark_email_unread_outlined),
            AppCard(
              padding: const EdgeInsets.all(18),
              child: Column(children: [
                Row(children: [
                  _silhouettes(d.received),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: d.received >= 2 ? 1.0 : d.received.toDouble(), end: d.received.toDouble()),
                        duration: const Duration(milliseconds: 800),
                        curve: Curves.easeOut,
                        builder: (context, v, _) => Text(
                          d.received == 0
                              ? 'No new interest yet'
                              : d.received == 1
                                  ? 'Someone is interested in you'
                                  : '${v.round()} people are interested in you',
                          style: _title,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text('Names stay hidden. Updated once a day.', style: _small),
                    ]),
                  ),
                ]),
                const SizedBox(height: 14),
                SmNotice(
                  message: 'Spark the people you like. If it is mutual, you will both find out.',
                  icon: Icons.auto_awesome_rounded,
                  color: kSmAccent.end,
                  background: kSmAccent.soft,
                ),
              ]),
            ),
            const SizedBox(height: 16),
            SectionHeader(title: 'Sparks you sent', icon: Icons.send_rounded, trailing: Text('${d.sent.length} open', style: _small)),
            if (d.sent.isEmpty)
              const SizedBox(
                height: 260,
                child: EmptyState(
                  icon: Icons.auto_awesome_outlined,
                  title: 'No open sparks',
                  message: 'Head to Discover and spark someone you like. Only you can see this list.',
                ),
              )
            else
              for (final c in d.sent)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    onTap: () async {
                      await smPush<void>(context, SmPreviewScreen(userId: c.userId));
                      reload();
                      onActivity();
                    },
                    child: Row(children: [
                      UserAvatar(name: c.name, path: c.avatar, radius: 26),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(c.name, style: _title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          if (c.sentOn != null) Text('Sent ${formatDate(c.sentOn!)}', style: _small),
                          if (c.expiresOn != null) Text('Expires ${formatDate(c.expiresOn!)}', style: _small),
                        ]),
                      ),
                      TextButton(
                        onPressed: () async {
                          final ok = await smConfirm(context,
                              title: 'Withdraw spark?',
                              message: 'Your spark for ${c.name} is removed. You can only re-send it after a few days.',
                              confirmLabel: 'Withdraw',
                              danger: true);
                          if (!ok || !context.mounted) return;
                          try {
                            await repo.withdraw(c.userId);
                            await reload();
                            onActivity();
                          } catch (e) {
                            if (context.mounted) smSnack(context, smError(e), error: true);
                          }
                        },
                        child: const Text('Withdraw', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.error)),
                      ),
                    ]),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════ MATCHES ═════════════════════════

Future<void> smOpenChat(BuildContext context, WidgetRef ref, String userId) async {
  try {
    final id = await ref.read(smRepoProvider).startChat(userId);
    if (!context.mounted) return;
    GoRouter.of(context).push('/chat/$id');
  } catch (e) {
    if (context.mounted) smSnack(context, smError(e), error: true);
  }
}

class SmMatchesTab extends ConsumerStatefulWidget {
  const SmMatchesTab({super.key, required this.onActivity});
  final VoidCallback onActivity;
  @override
  ConsumerState<SmMatchesTab> createState() => _SmMatchesTabState();
}

class _SmMatchesTabState extends ConsumerState<SmMatchesTab> {
  late Future<List<SmMatch>> _f;
  bool _celebrated = false;

  @override
  void initState() {
    super.initState();
    _f = _load();
  }

  Future<List<SmMatch>> _load() async {
    final list = await ref.read(smRepoProvider).matches();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeCelebrate(list));
    return list;
  }

  Future<void> _maybeCelebrate(List<SmMatch> list) async {
    if (_celebrated || !mounted) return;
    _celebrated = true;
    final pending = list.where((m) => m.celebrate).toList();
    for (final m in pending) {
      if (!mounted) return;
      await showSmCelebration(context, ref, other: m.other, pairId: m.pairId);
    }
    if (pending.isNotEmpty && mounted) widget.onActivity();
  }

  void _reload() => setState(() => _f = _load());

  Future<void> _disconnect(SmMatch m) async {
    final ok = await smConfirm(context,
        title: 'Disconnect from ${m.other.name}?',
        message: 'The match ends for both of you. You cannot match again unless you both agree to reconnect later.',
        confirmLabel: 'Disconnect',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await ref.read(smRepoProvider).disconnect(m.pairId);
      if (!mounted) return;
      smSnack(context, 'Disconnected.');
      _reload();
      widget.onActivity();
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    }
  }

  Future<void> _block(SmMatch m) async {
    final ok = await smConfirm(context,
        title: 'Block ${m.other.name}?',
        message: 'You will not see each other anywhere in Secret Matching, and chat is blocked too.',
        confirmLabel: 'Block',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await ref.read(smRepoProvider).block(m.other.userId);
      if (!mounted) return;
      smSnack(context, 'Blocked.');
      _reload();
      widget.onActivity();
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<SmMatch>>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const ListSkeleton(count: 3);
        if (snap.hasError) return ErrorState(message: smError(snap.error!), onRetry: _reload);
        final list = snap.data ?? const <SmMatch>[];
        return RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () async => _reload(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              SectionHeader(
                title: 'My matches',
                icon: Icons.favorite_border_rounded,
                actionLabel: 'History',
                onAction: () async {
                  await smPush<void>(context, const SmHistoryScreen());
                  _reload();
                },
              ),
              if (list.isEmpty)
                const SizedBox(
                  height: 280,
                  child: EmptyState(
                    icon: Icons.celebration_outlined,
                    title: 'No matches yet',
                    message: 'When someone you spark sparks you back, your match appears here.',
                  ),
                )
              else
                for (final m in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppCard(
                      child: Column(children: [
                        Row(children: [
                          UserAvatar(name: m.other.name, path: m.other.avatar, radius: 30),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(m.other.name, style: _title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              if (m.other.subtitle.isNotEmpty) Text(m.other.subtitle, style: _small, maxLines: 2, overflow: TextOverflow.ellipsis),
                              if (m.matchedAt != null) Text('Matched ${timeAgo(m.matchedAt!)}', style: _small),
                            ]),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'More',
                            icon: const Icon(Icons.more_vert_rounded, color: AppColors.textSecondary),
                            onSelected: (v) {
                              if (v == 'disconnect') {
                                _disconnect(m);
                              } else if (v == 'report') {
                                showReportSheet(context, ref, type: 'user', targetId: m.other.userId);
                              } else {
                                _block(m);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'disconnect', child: Text('Disconnect')),
                              PopupMenuItem(value: 'report', child: Text('Report')),
                              PopupMenuItem(value: 'block', child: Text('Block')),
                            ],
                          ),
                        ]),
                        const SizedBox(height: 14),
                        SecondaryButton(
                          label: 'Say hello',
                          icon: Icons.chat_bubble_outline_rounded,
                          onPressed: () => smOpenChat(context, ref, m.other.userId),
                        ),
                      ]),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

// ═════════════════════════ HISTORY ═════════════════════════

class SmHistoryScreen extends ConsumerStatefulWidget {
  const SmHistoryScreen({super.key});
  @override
  ConsumerState<SmHistoryScreen> createState() => _SmHistoryScreenState();
}

class _SmHistoryScreenState extends ConsumerState<SmHistoryScreen> {
  int _v = 0;

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (!mounted) return;
      smSnack(context, done);
      setState(() => _v++);
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(smRepoProvider);
    return SmScaffold(
      title: 'Match history',
      subtitle: 'Everyone you have matched with',
      body: SmAsync<List<SmHistoryItem>>(
        key: ValueKey(_v),
        load: repo.history,
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.history_rounded,
              title: 'Nothing here yet',
              message: 'Your matches, past and present, will be listed here.',
            );
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                for (final h in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          UserAvatar(name: h.other.name, path: h.other.avatar, radius: 26),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(h.other.name, style: _title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              if (h.matchedAt != null) Text('Matched ${formatDate(h.matchedAt!)}', style: _small),
                              if (h.state == 'ended' && h.endedAt != null)
                                Text('Ended ${formatDate(h.endedAt!)}${h.endedByMe ? ' (by you)' : ''}', style: _small),
                            ]),
                          ),
                          SmChip(h.state == 'matched' ? 'Connected' : 'Ended', highlight: h.state == 'matched'),
                        ]),
                        if (h.state == 'matched') ...[
                          const SizedBox(height: 12),
                          SecondaryButton(
                            label: 'Open chat',
                            icon: Icons.chat_bubble_outline_rounded,
                            onPressed: () => smOpenChat(context, ref, h.other.userId),
                          ),
                        ],
                        if (h.state == 'ended') ...[
                          const SizedBox(height: 12),
                          if (h.reconnectForMe) ...[
                            const SmNotice(message: 'They would like to reconnect.', icon: Icons.replay_rounded),
                            const SizedBox(height: 10),
                            Row(children: [
                              Expanded(
                                child: SecondaryButton(
                                  label: 'Decline',
                                  color: AppColors.error,
                                  onPressed: () => _run(() => repo.respondReconnect(h.pairId, false), 'Declined.'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: PrimaryButton(
                                  label: 'Accept',
                                  onPressed: () => _run(() => repo.respondReconnect(h.pairId, true), 'Reconnected.'),
                                ),
                              ),
                            ]),
                          ] else if (h.reconnectFromMe)
                            const SmNotice(message: 'Reconnect request sent. They will be notified.', icon: Icons.hourglass_top_rounded)
                          else if (h.canRequestReconnect)
                            SecondaryButton(
                              label: 'Ask to reconnect',
                              icon: Icons.replay_rounded,
                              onPressed: () => _run(() => repo.requestReconnect(h.pairId), 'Request sent.'),
                            )
                          else
                            const Text('Reconnecting is not available for this connection right now.', style: _small),
                        ],
                      ]),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ═════════════════════════ PROFILE PREVIEW ═════════════════════════

class SmPreviewScreen extends ConsumerStatefulWidget {
  const SmPreviewScreen({super.key, required this.userId});
  final String userId;
  @override
  ConsumerState<SmPreviewScreen> createState() => _SmPreviewScreenState();
}

class _SmPreviewScreenState extends ConsumerState<SmPreviewScreen> {
  SmCard? _card;
  String? _error;
  bool _loading = true, _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final c = await ref.read(smRepoProvider).preview(widget.userId);
      if (mounted) setState(() => _card = c);
    } catch (e) {
      if (mounted) setState(() => _error = smError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _spark() async {
    final c = _card;
    if (c == null) return;
    setState(() => _busy = true);
    try {
      HapticFeedback.lightImpact();
      final r = await ref.read(smRepoProvider).sendSpark(c.userId);
      if (!mounted) return;
      await smHandleSparkResult(context, ref, r, c);
      if (mounted) await _load();
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _withdraw() async {
    final c = _card;
    if (c == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(smRepoProvider).withdraw(c.userId);
      if (mounted) {
        smSnack(context, 'Spark withdrawn.');
        await _load();
      }
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _menu() async {
    final c = _card;
    if (c == null) return;
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.flag_outlined, color: AppColors.textPrimary),
            title: Text('Report ${c.name}', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            onTap: () => Navigator.pop(ctx, 'report'),
          ),
          ListTile(
            leading: const Icon(Icons.block_rounded, color: AppColors.error),
            title: Text('Block ${c.name}', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.error)),
            onTap: () => Navigator.pop(ctx, 'block'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (pick == 'report' && mounted) {
      await showReportSheet(context, ref, type: 'user', targetId: c.userId);
      return;
    }
    if (pick != 'block' || !mounted) return;
    final ok = await smConfirm(context,
        title: 'Block ${c.name}?',
        message: 'You will not see each other anywhere in Secret Matching, and chat is blocked too.',
        confirmLabel: 'Block',
        danger: true);
    if (!ok || !mounted) return;
    try {
      await ref.read(smRepoProvider).block(c.userId);
      if (!mounted) return;
      smSnack(context, 'Blocked.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _card;
    Widget body;
    if (_loading && c == null) {
      body = const ListSkeleton(count: 1);
    } else if (_error != null || c == null) {
      body = ErrorState(message: _error ?? 'Profile unavailable', onRetry: _load);
    } else {
      Widget action;
      if (c.pairState == 'matched') {
        action = PrimaryButton(
          label: 'Say hello',
          icon: Icons.chat_bubble_outline_rounded,
          onPressed: () => smOpenChat(context, ref, c.userId),
        );
      } else if (c.pairState == 'ended') {
        action = const SmNotice(
          message: 'This connection has ended. You can ask to reconnect from Match history.',
          icon: Icons.link_off_rounded,
        );
      } else if (c.sparked) {
        action = Column(children: [
          const SmNotice(
            message: 'You sent a spark. It stays secret unless they spark you back.',
            icon: Icons.auto_awesome_rounded,
          ),
          const SizedBox(height: 12),
          SecondaryButton(label: 'Withdraw spark', color: AppColors.error, onPressed: _busy ? null : _withdraw),
        ]);
      } else {
        action = PrimaryButton(
          label: 'Send a spark',
          icon: Icons.auto_awesome_rounded,
          loading: _busy,
          onPressed: _busy ? null : _spark,
        );
      }
      body = Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                SizedBox(
                  height: 196,
                  child: Stack(children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 124,
                      child: ClipRRect(
                        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
                        child: Container(decoration: BoxDecoration(gradient: kSmAccent.gradient)),
                      ),
                    ),
                    Positioned(
                      top: 66,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0.85, end: 1),
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutBack,
                          builder: (context, v, child) => Transform.scale(scale: v, child: child),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(color: AppColors.white, shape: BoxShape.circle, boxShadow: AppShadows.lifted),
                            child: UserAvatar(name: c.name, path: c.avatar, radius: 56),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 22),
                  child: Column(children: [
                    Text(c.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                    if (c.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(c.subtitle, textAlign: TextAlign.center, style: _small),
                    ],
                    if ((c.headline ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text('"${c.headline!.trim()}"', textAlign: TextAlign.center, style: _body),
                    ],
                    if (c.interests.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [for (final i in c.interests) SmChip(smTagLabel(i))],
                      ),
                    ],
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            const Text(
              'Sparks are private. Nobody is told unless it is mutual.',
              textAlign: TextAlign.center,
              style: _small,
            ),
          ]),
        ),
        Container(
          decoration: const BoxDecoration(color: AppColors.white, boxShadow: AppShadows.lifted),
          child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: action)),
        ),
      ]);
    }
    return SmScaffold(
      title: c?.name ?? 'Profile',
      subtitle: 'Secret Matching',
      actions: [if (c != null && c.pairState != 'ended') HeroAction(icon: Icons.more_horiz_rounded, tooltip: 'More', onTap: _menu)],
      body: body,
    );
  }
}

// ═════════════════════════ MATCH CELEBRATION ═════════════════════════

/// Plays once (no looping), is skipped when the phone has reduced motion on, and uses no packages.
Future<void> showSmCelebration(BuildContext context, WidgetRef ref, {required SmCard other, String? pairId}) async {
  SmCard? me;
  try {
    final repo = ref.read(smRepoProvider);
    final id = repo.myId;
    if (id != null) me = await repo.preview(id);
  } catch (_) {}
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(PageRouteBuilder<void>(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, __, ___) => SmCelebrationScreen(me: me, other: other, pairId: pairId),
    transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
  ));
}

double _seg(double t, double a, double b, [Curve curve = Curves.linear]) =>
    curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0).toDouble());

class SmCelebrationScreen extends ConsumerStatefulWidget {
  const SmCelebrationScreen({super.key, required this.me, required this.other, this.pairId});
  final SmCard? me;
  final SmCard other;
  final String? pairId;
  @override
  ConsumerState<SmCelebrationScreen> createState() => _SmCelebrationScreenState();
}

class _SmCelebrationScreenState extends ConsumerState<SmCelebrationScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  bool _started = false, _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.of(context).disableAnimations) {
      _c.value = 1;
    } else {
      _c.forward();
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (mounted) HapticFeedback.mediumImpact();
      });
    }
    final pid = widget.pairId;
    if (pid != null) {
      ref.read(smRepoProvider).ackCelebration(pid).catchError((Object _) {});
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _avatar(SmCard? c, String fallback, double glow) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AppColors.white,
          shape: BoxShape.circle,
          boxShadow: [
            ...AppShadows.lifted,
            BoxShadow(color: AppColors.white.withOpacity(0.55 * glow), blurRadius: 34 * glow, spreadRadius: 5 * glow),
          ],
        ),
        child: UserAvatar(name: c?.name ?? fallback, path: c?.avatar, radius: 46),
      );

  Future<void> _hello() async {
    setState(() => _busy = true);
    try {
      final id = await ref.read(smRepoProvider).startChat(widget.other.userId);
      if (!mounted) return;
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      router.push('/chat/$id');
    } catch (e) {
      if (mounted) smSnack(context, smError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final mine = (widget.me?.interests ?? const <String>[]).toSet();
    final shared = widget.other.interests.where(mine.contains).take(4).toList();
    return Scaffold(
      backgroundColor: AppColors.primaryDark,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final bloom = _seg(t, 0.0, 0.35, Curves.easeOut);
          final slide = _seg(t, 0.10, 0.55, Curves.easeOutBack);
          final ring = _seg(t, 0.52, 0.92, Curves.easeOut);
          final burst = _seg(t, 0.50, 1.0, Curves.easeOut);
          final title = _seg(t, 0.48, 0.78, Curves.easeOutBack);
          final sub = _seg(t, 0.62, 0.90, Curves.easeOut);
          final btns = _seg(t, 0.78, 1.0, Curves.easeOut);
          final glow = _seg(t, 0.50, 0.85, Curves.easeOut);
          return Container(
            decoration: BoxDecoration(gradient: kSmAccent.gradient),
            child: Stack(children: [
              Positioned.fill(
                child: Opacity(
                  opacity: bloom * 0.55,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.3),
                        radius: 0.9,
                        colors: [AppColors.white.withOpacity(0.35), AppColors.white.withOpacity(0)],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Column(children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded, color: AppColors.white),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  const Spacer(flex: 2),
                  SizedBox(
                    width: double.infinity,
                    height: 160,
                    child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                      Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _BurstPainter(progress: burst)))),
                      if (ring > 0 && ring < 1)
                        Opacity(
                          opacity: 1 - ring,
                          child: Container(
                            width: 120 + 220 * ring,
                            height: 120 + 220 * ring,
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.white, width: 3)),
                          ),
                        ),
                      Transform.translate(offset: Offset(-(1 - slide) * width * 0.5 - 54, 0), child: _avatar(widget.me, 'You', glow)),
                      Transform.translate(offset: Offset((1 - slide) * width * 0.5 + 54, 0), child: _avatar(widget.other, 'Match', glow)),
                      Transform.scale(
                        scale: title.clamp(0.0, 1.0).toDouble(),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: const BoxDecoration(color: AppColors.white, shape: BoxShape.circle, boxShadow: AppShadows.soft),
                          child: Icon(Icons.auto_awesome_rounded, size: 22, color: kSmAccent.end),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 28),
                  Opacity(
                    opacity: title.clamp(0.0, 1.0).toDouble(),
                    child: Transform.scale(
                      scale: 0.85 + 0.15 * title,
                      child: const Text(
                        'It\'s a match',
                        style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: AppColors.white, height: 1.1),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Opacity(
                    opacity: sub,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        'You and ${widget.other.name} are interested in each other.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 16, height: 1.4, color: AppColors.white),
                      ),
                    ),
                  ),
                  if (shared.isNotEmpty)
                    Opacity(
                      opacity: sub,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(32, 18, 32, 0),
                        child: Column(children: [
                          const Text('You both like', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.white)),
                          const SizedBox(height: 8),
                          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                            for (final tag in shared)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(color: AppColors.onDarkSoft, borderRadius: BorderRadius.circular(AppRadius.pill)),
                                child: Text(smTagLabel(tag), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.white)),
                              ),
                          ]),
                        ]),
                      ),
                    ),
                  const Spacer(flex: 3),
                  IgnorePointer(
                    ignoring: btns < 0.6,
                    child: Opacity(
                      opacity: btns,
                      child: Transform.translate(
                        offset: Offset(0, 24 * (1 - btns)),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                          child: Column(children: [
                            PrimaryButton(
                              label: 'Say hello',
                              icon: Icons.chat_bubble_rounded,
                              loading: _busy,
                              onPressed: _busy ? null : _hello,
                            ),
                            const SizedBox(height: 6),
                            TextButton(
                              onPressed: () => Navigator.of(context).maybePop(),
                              child: const Text('Later', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.white)),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  _BurstPainter({required this.progress});
  final double progress;
  static const int _n = 54;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height / 2);
    final colors = <Color>[AppColors.accent, AppColors.white, kSmAccent.soft, AppColors.primaryLight];
    for (var i = 0; i < _n; i++) {
      final delay = (i % 5) * 0.05;
      final pp = ((progress - delay) / (1 - delay)).clamp(0.0, 1.0).toDouble();
      if (pp <= 0) continue;
      final a = (i / _n) * 2 * math.pi + (i % 3) * 0.21;
      final speed = 80.0 + ((i * 37) % 150);
      final dist = speed * pp * 2.5;
      final drift = 52 * pp * pp;
      final p = center + Offset(math.cos(a) * dist, math.sin(a) * dist + drift);
      final paint = Paint()..color = colors[i % colors.length].withOpacity((1 - pp).clamp(0.0, 1.0).toDouble());
      final r = 2.5 + (i % 4);
      switch (i % 3) {
        case 0:
          canvas.drawCircle(p, r, paint);
          break;
        case 1:
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: p, width: r * 2.2, height: r * 1.2), const Radius.circular(2)),
            paint,
          );
          break;
        default:
          final path = Path()
            ..moveTo(p.dx, p.dy - r * 1.6)
            ..lineTo(p.dx + r * 1.1, p.dy)
            ..lineTo(p.dx, p.dy + r * 1.6)
            ..lineTo(p.dx - r * 1.1, p.dy)
            ..close();
          canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter oldDelegate) => oldDelegate.progress != progress;
}
