import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/env.dart';
import '../../core/providers/supabase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';

class PushDiagnostics extends ConsumerStatefulWidget {
  const PushDiagnostics({super.key});

  @override
  ConsumerState<PushDiagnostics> createState() => _PushDiagnosticsState();
}

class _PushDiagnosticsState extends ConsumerState<PushDiagnostics> {
  String _permission = 'checking...';
  int? _devices;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final client = ref.read(supabaseClientProvider);
    String perm = 'not available in this build';
    if (Env.pushEnabled) {
      try {
        if (Firebase.apps.isEmpty) await Firebase.initializeApp();
        final s = await FirebaseMessaging.instance.getNotificationSettings();
        perm = s.authorizationStatus == AuthorizationStatus.authorized ||
                s.authorizationStatus == AuthorizationStatus.provisional
            ? 'allowed'
            : 'blocked: allow notifications for CONNECT in phone settings';
      } catch (e) {
        perm = 'error: ${friendlyError(e)}';
      }
    }
    int? devices;
    try {
      final res = await client.rpc('connect_my_devices_count');
      devices = (res as num).toInt();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _permission = perm;
        _devices = devices;
      });
    }
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _reregister() async {
    setState(() => _busy = true);
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      await FirebaseMessaging.instance.requestPermission();
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) throw Exception('No device token was issued');
      await ref.read(supabaseClientProvider).rpc('connect_register_device',
          params: {'p_token': token, 'p_platform': 'android'});
      _toast('This phone is registered.');
      await _refresh();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _test() async {
    setState(() => _busy = true);
    try {
      await ref.read(supabaseClientProvider).rpc('connect_test_push');
      _toast('Sent. Lock your phone and wait a few seconds.');
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget row(String k, String v, {bool ok = true}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                size: 18, color: ok ? AppColors.primary : AppColors.error),
            const SizedBox(width: 8),
            Expanded(child: Text('$k: $v', style: const TextStyle(fontSize: 13.5))),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Phone notifications check',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        row('This build includes push',
            Env.pushEnabled ? 'yes' : 'no (Firebase secret missing at build time)',
            ok: Env.pushEnabled),
        row('Notification permission', _permission, ok: _permission == 'allowed'),
        row('Phones registered to your account', _devices?.toString() ?? 'unknown',
            ok: (_devices ?? 0) > 0),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: (!Env.pushEnabled || _busy) ? null : _reregister,
              child: const Text('Register this phone'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: (!Env.pushEnabled || _busy) ? null : _test,
              child: const Text('Send test'),
            ),
          ),
        ]),
      ]),
    );
  }
}
