import 'dart:async';

import 'package:flutter/material.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/env.dart';
import '../../core/providers/messenger_provider.dart';
import '../../core/providers/supabase_providers.dart';
import '../../core/router/app_router.dart';
import '../auth/data/auth_repository.dart';

/// Registers this phone for push notifications and opens the right screen when
/// a notification is tapped. Does nothing unless the build included Firebase.
final pushServiceProvider = Provider<void>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null || !Env.pushEnabled) return;

  final client = ref.watch(supabaseClientProvider);
  final subs = <StreamSubscription<dynamic>>[];
  var disposed = false;

  Future<void> register(String token) async {
    try {
      await client.rpc('connect_register_device',
          params: {'p_token': token, 'p_platform': 'android'});
    } catch (_) {}
  }

  void open(RemoteMessage m) {
    if (disposed) return;
    final link = m.data['link'];
    final target = (link is String && link.isNotEmpty) ? link : (m.data['kind'] == 'creator' ? '/creator' : null);
    if (target != null) {
      ref.read(routerProvider).push(target);
    }
    //     final link = m.data['link'];
    if (link is String && link.isNotEmpty) {
      ref.read(routerProvider).push(link);
    }
  }

  void showBanner(RemoteMessage m) {
    if (disposed) return;
    final n = m.notification;
    if (n == null) return;
    ref.read(messengerKeyProvider).currentState?.showSnackBar(
          SnackBar(
            content: Text([if (n.title != null) n.title!, if (n.body != null) n.body!].join(': ')),
            action: SnackBarAction(label: 'Open', onPressed: () => open(m)),
          ),
        );
  }

  () async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      final fm = FirebaseMessaging.instance;
      final perm = await fm.requestPermission();
      if (perm.authorizationStatus == AuthorizationStatus.denied) return;
      final token = await fm.getToken();
      if (token != null && !disposed) await register(token);
      if (disposed) return;
      subs.add(fm.onTokenRefresh.listen(register));
      subs.add(FirebaseMessaging.onMessageOpenedApp.listen(open));
      subs.add(FirebaseMessaging.onMessage.listen(showBanner));
      final initial = await fm.getInitialMessage();
      if (initial != null) open(initial);
    } catch (_) {}
  }();

  ref.onDispose(() {
    disposed = true;
    for (final s in subs) {
      s.cancel();
    }
  });
});

/// Called before logging out so this phone stops receiving the account's alerts.
Future<void> unregisterPush(SupabaseClient client) async {
  if (!Env.pushEnabled) return;
  try {
    if (Firebase.apps.isEmpty) return;
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) {
      await client.rpc('connect_unregister_device', params: {'p_token': token});
    }
    await FirebaseMessaging.instance.deleteToken();
  } catch (_) {}
}
