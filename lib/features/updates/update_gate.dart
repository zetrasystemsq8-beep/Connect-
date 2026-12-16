import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/env.dart';
import '../../core/providers/supabase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/connect_logo.dart';

class AppStatus {
  const AppStatus({
    required this.status,
    required this.latestVersion,
    required this.latestBuild,
    required this.serverNow,
    required this.fetchedAt,
    this.updateUrl,
    this.releaseNotes,
    this.graceEndsAt,
    this.message,
  });

  final String status; // ok | available | required | maintenance
  final String latestVersion;
  final int latestBuild;
  final DateTime serverNow;
  final DateTime fetchedAt;
  final String? updateUrl;
  final String? releaseNotes;
  final DateTime? graceEndsAt;
  final String? message;

  bool get blocked => status == 'required' || status == 'maintenance';
  bool get available => status == 'available';

  /// Time left in the grace period, measured with the SERVER clock.
  Duration? get graceRemaining {
    if (graceEndsAt == null) return null;
    final elapsed = DateTime.now().difference(fetchedAt);
    return graceEndsAt!.difference(serverNow) - elapsed;
  }

  factory AppStatus.fromMap(Map<String, dynamic> m) => AppStatus(
        status: m['status'] as String,
        latestVersion: (m['latest_version'] as String?) ?? '',
        latestBuild: (m['latest_build'] as num?)?.toInt() ?? 0,
        updateUrl: m['update_url'] as String?,
        releaseNotes: m['release_notes'] as String?,
        graceEndsAt: m['grace_ends_at'] == null
            ? null
            : DateTime.parse(m['grace_ends_at'] as String),
        message: m['message'] as String?,
        serverNow: DateTime.parse(m['server_now'] as String),
        fetchedAt: DateTime.now(),
      );
}

/// Asks the server which action this build needs. If the server cannot be
/// reached, the answer is "no restriction" so a network glitch never locks
/// students out.
final appStatusProvider = FutureProvider<AppStatus?>((ref) async {
  try {
    final res = await ref
        .watch(supabaseClientProvider)
        .rpc('connect_app_status', params: {'p_build': Env.appBuild}).timeout(const Duration(seconds: 8));
    final rows = res as List;
    if (rows.isEmpty) return null;
    return AppStatus.fromMap(Map<String, dynamic>.from(rows.first as Map));
  } catch (_) {
    return null;
  }
});

String formatRemaining(Duration d) {
  if (d.isNegative) return 'now';
  if (d.inDays >= 1) {
    final h = d.inHours - d.inDays * 24;
    return '${d.inDays} day${d.inDays == 1 ? '' : 's'}${h > 0 ? ' $h h' : ''}';
  }
  if (d.inHours >= 1) return '${d.inHours} h ${d.inMinutes - d.inHours * 60} min';
  return '${d.inMinutes < 1 ? 1 : d.inMinutes} min';
}

class UpdateGate extends ConsumerStatefulWidget {
  const UpdateGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate> with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(minutes: 30), (_) => ref.invalidate(appStatusProvider));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(appStatusProvider);
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(appStatusProvider).valueOrNull;
    if (st != null && st.blocked) {
      return UpdateScreen(
        status: st,
        mandatory: true,
        onRetry: () => ref.invalidate(appStatusProvider),
      );
    }
    return widget.child;
  }
}

/// Full-screen update / maintenance screen.
class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key, required this.status, this.mandatory = false, this.onRetry});

  final AppStatus status;
  final bool mandatory;
  final VoidCallback? onRetry;

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _open() async {
    final url = widget.status.updateUrl;
    final messenger = ScaffoldMessenger.of(context);
    if (url == null || url.isEmpty) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Download the latest version from the Zetra Systems website.')));
      return;
    }
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not open the download link.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.status;
    final maintenance = st.status == 'maintenance';
    final remaining = st.graceRemaining;
    final notes = (st.releaseNotes ?? '')
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.replaceFirst(RegExp(r'^[-*•]\s*'), '').trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final title = maintenance
        ? 'We will be right back'
        : (widget.mandatory ? 'Update required' : 'A new CONNECT is here');
    final body = maintenance
        ? (st.message ?? 'CONNECT is being improved. Please try again in a little while.')
        : (widget.mandatory
            ? 'This version of CONNECT is no longer supported. Please update to keep using the app.'
            : 'Update to get the latest features and fixes.');

    return Scaffold(
      backgroundColor: AppColors.primaryDark,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!widget.mandatory)
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  ),
                ),
              const Spacer(),
              Center(
                child: Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  alignment: Alignment.center,
                  child: maintenance
                      ? const Icon(Icons.build_rounded, size: 52, color: Colors.white)
                      : const ConnectMark(size: 84),
                ),
              ),
              const SizedBox(height: 22),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 27, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(body,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 15, height: 1.45)),
              if (!maintenance) ...[
                const SizedBox(height: 14),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0x29FFFFFF),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Version ${st.latestVersion} (build ${st.latestBuild})   you have ${Env.appVersion} (${Env.appBuild})',
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0x1FFFFFFF),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("What's new",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        for (final n in notes.take(6))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('•  ', style: TextStyle(color: Color(0xFFFFC83D))),
                                Expanded(
                                  child: Text(n,
                                      style: const TextStyle(
                                          color: Color(0xE6FFFFFF), fontSize: 13.5, height: 1.35)),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (!widget.mandatory && remaining != null) ...[
                  const SizedBox(height: 14),
                  Center(
                    child: Text(
                      remaining.isNegative
                          ? 'This update becomes mandatory very soon.'
                          : 'Update within ${formatRemaining(remaining)}. After that, this version stops working.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Color(0xFFFFC83D), fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                  ),
                ],
              ],
              const Spacer(),
              if (!maintenance)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primaryDark,
                    minimumSize: const Size.fromHeight(54),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    textStyle: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                  ),
                  onPressed: _open,
                  child: const Text('Update now'),
                ),
              const SizedBox(height: 6),
              if (widget.mandatory)
                TextButton(
                  onPressed: widget.onRetry,
                  child: const Text('I have updated / Check again',
                      style: TextStyle(color: Color(0xCCFFFFFF))),
                )
              else
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Later', style: TextStyle(color: Color(0xCCFFFFFF))),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opened from the home card or an "Update available" notification.
class UpdateRouteScreen extends ConsumerWidget {
  const UpdateRouteScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(appStatusProvider);
    return st.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, __) => const Scaffold(body: Center(child: Text('Could not check for updates.'))),
      data: (s) {
        if (s == null || s.status == 'ok') {
          return Scaffold(
            appBar: AppBar(title: const Text('Updates')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.verified_rounded, size: 56, color: AppColors.primary),
                  const SizedBox(height: 12),
                  Text('You are up to date',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text('CONNECT ${Env.appVersion} (build ${Env.appBuild})',
                      style: const TextStyle(color: AppColors.textSecondary)),
                  TextButton(onPressed: () => context.pop(), child: const Text('Back')),
                ]),
              ),
            ),
          );
        }
        return UpdateScreen(status: s, mandatory: false);
      },
    );
  }
}

/// Card shown on the home screen while an optional update is waiting.
class UpdateCard extends ConsumerWidget {
  const UpdateCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(appStatusProvider).valueOrNull;
    if (st == null || !st.available) return const SizedBox.shrink();
    final rem = st.graceRemaining;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/update'),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF0C7),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(children: [
            const Icon(Icons.system_update_rounded, color: Color(0xFF93370D)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Update to CONNECT ${st.latestVersion}',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF93370D))),
                Text(
                  rem == null || rem.isNegative
                      ? 'Tap to update now.'
                      : 'Please update within ${formatRemaining(rem)}.',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF93370D)),
                ),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF93370D)),
          ]),
        ),
      ),
    );
  }
}
