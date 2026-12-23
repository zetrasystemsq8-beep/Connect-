import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/error_state.dart';
import '../campus_star/star_hub.dart';
import '../push/push_diagnostics.dart';

class UserSettings {
  const UserSettings({
    this.searchable = true,
    this.allowMessages = true,
    this.comments = true,
    this.announcements = true,
    this.elections = true,
    this.uploads = true,
    this.reminders = true,
  });

  final bool searchable;
  final bool allowMessages;
  final bool comments;
  final bool announcements;
  final bool elections;
  final bool uploads;
  final bool reminders;

  UserSettings copyWith({
    bool? searchable,
    bool? allowMessages,
    bool? comments,
    bool? announcements,
    bool? elections,
    bool? uploads,
    bool? reminders,
  }) =>
      UserSettings(
        searchable: searchable ?? this.searchable,
        allowMessages: allowMessages ?? this.allowMessages,
        comments: comments ?? this.comments,
        announcements: announcements ?? this.announcements,
        elections: elections ?? this.elections,
        uploads: uploads ?? this.uploads,
        reminders: reminders ?? this.reminders,
      );

  factory UserSettings.fromMap(Map<String, dynamic> m) => UserSettings(
        searchable: (m['searchable'] as bool?) ?? true,
        allowMessages: (m['allow_messages'] as bool?) ?? true,
        comments: (m['notif_comments'] as bool?) ?? true,
        announcements: (m['notif_announcements'] as bool?) ?? true,
        elections: (m['notif_elections'] as bool?) ?? true,
        uploads: (m['notif_uploads'] as bool?) ?? true,
        reminders: (m['notif_reminders'] as bool?) ?? true,
      );
}

class SettingsRepository {
  SettingsRepository(this._c);

  final SupabaseClient _c;

  Future<UserSettings> load() async {
    final res = await _c.rpc('connect_my_settings');
    final rows = res as List;
    return UserSettings.fromMap(Map<String, dynamic>.from(rows.first as Map));
  }

  Future<void> save(UserSettings s) async {
    await _c.rpc('connect_save_settings', params: {
      'p_searchable': s.searchable,
      'p_allow_messages': s.allowMessages,
      'p_comments': s.comments,
      'p_announcements': s.announcements,
      'p_elections': s.elections,
      'p_uploads': s.uploads,
      'p_reminders': s.reminders,
    });
  }
}

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(supabaseClientProvider)),
);

final settingsProvider = FutureProvider.autoDispose<UserSettings>(
  (ref) => ref.watch(settingsRepositoryProvider).load(),
);

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  UserSettings? _s;

  Future<void> _change(UserSettings next) async {
    final prev = _s;
    setState(() => _s = next);
    try {
      await ref.read(settingsRepositoryProvider).save(next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _s = prev);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(settingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy and notifications')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(settingsProvider),
        ),
        data: (loaded) {
          final s = _s ??= loaded;
          Widget sw(String title, String sub, bool v, ValueChanged<bool> on) => SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                activeColor: AppColors.primary,
                title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(sub, style: const TextStyle(fontSize: 12.5)),
                value: v,
                onChanged: on,
              );
          Widget header(String t) => Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                child: Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              );
          return ListView(children: [
            header('Privacy'),
            sw('Let students find me by name', 'Turn off to hide yourself from people search.',
                s.searchable, (v) => _change(s.copyWith(searchable: v))),
            sw('Accept new messages', 'Existing chats keep working. Turn off to stop new people starting chats with you.',
                s.allowMessages, (v) => _change(s.copyWith(allowMessages: v))),
            header('Notifications'),
            sw('Comments on my posts', 'When someone replies to a post you wrote.',
                s.comments, (v) => _change(s.copyWith(comments: v))),
            sw('Announcements', 'Official announcements and community announcements.',
                s.announcements, (v) => _change(s.copyWith(announcements: v))),
            sw('Elections', 'Election updates for elections you are registered in.',
                s.elections, (v) => _change(s.copyWith(elections: v))),
            sw('Reminders', 'A nudge before your classes and when assignment deadlines are close.',
                s.reminders, (v) => _change(s.copyWith(reminders: v))),
            sw('Upload reviews', 'When your uploaded materials are approved or rejected.',
                s.uploads, (v) => _change(s.copyWith(uploads: v))),
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Complaint updates and committee assignments are always delivered.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
            ),
            const SpotlightSetting(),
            const PushDiagnostics(),
          ]);
        },
      ),
    );
  }
}
