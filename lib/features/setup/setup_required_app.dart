import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/connect_logo.dart';

/// Shown when the app was built without Supabase credentials.
class SetupRequiredApp extends StatelessWidget {
  const SetupRequiredApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildConnectTheme(),
      home: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const ConnectLogo(size: 40),
              const SizedBox(height: 28),
              const Text(
                'Supabase is not configured',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              const Text(
                'This build has no SUPABASE_URL or SUPABASE_ANON_KEY. Add them '
                'as GitHub repository secrets, then run the "Build CONNECT '
                'APK" workflow again. See README.md.',
                style: TextStyle(
                  height: 1.45,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceGreen,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const SelectableText(
                  'flutter run \\\n'
                  '  --dart-define=SUPABASE_URL=<your project url> \\\n'
                  '  --dart-define=SUPABASE_ANON_KEY=<your anon key>',
                  style: TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
