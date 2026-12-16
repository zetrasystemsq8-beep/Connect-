import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/messenger_provider.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/updates/update_gate.dart';

class ConnectApp extends ConsumerWidget {
  const ConnectApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'CONNECT',
      debugShowCheckedModeBanner: false,
      theme: buildConnectTheme(),
      scaffoldMessengerKey: ref.watch(messengerKeyProvider),
      builder: (context, child) => UpdateGate(child: child ?? const SizedBox.shrink()),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
