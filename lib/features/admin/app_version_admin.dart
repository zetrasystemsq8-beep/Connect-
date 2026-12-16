import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/env.dart';
import '../../core/providers/supabase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/error_state.dart';
import '../elections/elections_repository.dart';
import '../updates/update_gate.dart';

final appConfigProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final res = await ref.watch(supabaseClientProvider).rpc('connect_admin_app_config');
  return Map<String, dynamic>.from((res as List).first as Map);
});

class AppVersionAdminScreen extends ConsumerStatefulWidget {
  const AppVersionAdminScreen({super.key});

  @override
  ConsumerState<AppVersionAdminScreen> createState() => _AppVersionAdminState();
}

class _AppVersionAdminState extends ConsumerState<AppVersionAdminScreen> {
  final _version = TextEditingController();
  final _build = TextEditingController();
  final _url = TextEditingController();
  final _notes = TextEditingController();
  final _grace = TextEditingController(text: '168');
  final _minVersion = TextEditingController();
  final _minBuild = TextEditingController();
  final _maintMsg = TextEditingController();
  bool _force = false;
  bool _notify = true;
  bool _busy = false;
  bool _seeded = false;

  @override
  void dispose() {
    for (final c in [_version, _build, _url, _notes, _grace, _minVersion, _minBuild, _maintMsg]) {
      c.dispose();
    }
    super.dispose();
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _run(Future<void> Function() job, String done) async {
    setState(() => _busy = true);
    try {
      await job();
      ref.invalidate(appConfigProvider);
      ref.invalidate(appStatusProvider);
      _toast(done);
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(isSuperAdminProvider)) {
      return Scaffold(
        appBar: AppBar(title: const Text('App versions')),
        body: const Center(child: Text('Only the Super Admin can manage app versions.')),
      );
    }
    final cfg = ref.watch(appConfigProvider);
    final client = ref.read(supabaseClientProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('App versions and updates')),
      body: cfg.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(appConfigProvider)),
        data: (c) {
          if (!_seeded) {
            _seeded = true;
            _minVersion.text = (c['min_version'] as String?) ?? '';
            _minBuild.text = '${c['min_build'] ?? 0}';
            _grace.text = '${c['grace_hours'] ?? 168}';
            _maintMsg.text = (c['maintenance_message'] as String?) ?? '';
            _url.text = (c['update_url'] as String?) ?? '';
          }
          final graceEnds = c['grace_ends_at'] == null ? null : DateTime.parse(c['grace_ends_at'] as String).toLocal();
          final maint = (c['maintenance_mode'] as bool?) ?? false;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Current setting', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 6),
                  Text('Latest: ${c['latest_version']} (build ${c['latest_build']})'),
                  Text('Minimum supported: ${c['min_version']} (build ${c['min_build']})'),
                  Text('Grace period: ${c['grace_hours']} hours'),
                  Text(graceEnds == null ? 'Grace ends: not set' : 'Grace ends: ${formatDateTime(graceEnds)}'),
                  Text('Force update: ${(c['force_update'] as bool?) == true ? 'ON' : 'off'}'),
                  Text('Maintenance: ${maint ? 'ON' : 'off'}'),
                  const SizedBox(height: 6),
                  Text('This phone runs ${Env.appVersion} (build ${Env.appBuild}).',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                ]),
              ),
              const SizedBox(height: 18),
              const Text('Publish a new release', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: AppTextField(controller: _version, label: 'Version (1.1.0)', icon: Icons.sell_outlined)),
                const SizedBox(width: 10),
                Expanded(
                  child: AppTextField(
                    controller: _build,
                    label: 'Build number',
                    icon: Icons.numbers_rounded,
                    keyboardType: TextInputType.number,
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              AppTextField(
                controller: _url,
                label: 'Download link (https)',
                icon: Icons.link_rounded,
                keyboardType: TextInputType.url,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notes,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: "What's new (one point per line)",
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _grace,
                label: 'Grace period in hours (168 = 7 days)',
                icon: Icons.hourglass_bottom_rounded,
                keyboardType: TextInputType.number,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.primary,
                title: const Text('Force this update now'),
                subtitle: const Text('Skips the grace period. Older versions are blocked immediately.'),
                value: _force,
                onChanged: (v) => setState(() => _force = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.primary,
                title: const Text('Notify all students'),
                value: _notify,
                onChanged: (v) => setState(() => _notify = v),
              ),
              PrimaryButton(
                label: 'Publish release',
                loading: _busy,
                onPressed: () {
                  final build = int.tryParse(_build.text.trim());
                  final grace = int.tryParse(_grace.text.trim());
                  if (build == null || grace == null || _version.text.trim().isEmpty) {
                    _toast('Enter the version, build number and grace hours.');
                    return;
                  }
                  _run(
                    () async {
                      await client.rpc('connect_admin_publish_release', params: {
                        'p_version': _version.text.trim(),
                        'p_build': build,
                        'p_url': _url.text.trim().isEmpty ? null : _url.text.trim(),
                        'p_notes': _notes.text,
                        'p_grace_hours': grace,
                        'p_force': _force,
                        'p_notify': _notify,
                      });
                    },
                    'Release published.',
                  );
                },
              ),
              const SizedBox(height: 22),
              const Text('Grace period and minimum version',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              SecondaryButton(
                label: 'Change grace period to the hours above',
                onPressed: _busy
                    ? null
                    : () {
                        final h = int.tryParse(_grace.text.trim());
                        if (h == null) {
                          _toast('Enter the grace hours.');
                          return;
                        }
                        _run(() async {
                          await client.rpc('connect_admin_set_grace', params: {'p_hours': h});
                        }, 'Grace period updated.');
                      },
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: AppTextField(controller: _minVersion, label: 'Minimum version', icon: Icons.sell_outlined)),
                const SizedBox(width: 10),
                Expanded(
                  child: AppTextField(
                    controller: _minBuild,
                    label: 'Minimum build',
                    icon: Icons.numbers_rounded,
                    keyboardType: TextInputType.number,
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              SecondaryButton(
                label: 'Set minimum supported version',
                color: AppColors.error,
                onPressed: _busy
                    ? null
                    : () {
                        final b = int.tryParse(_minBuild.text.trim());
                        if (b == null) {
                          _toast('Enter the minimum build number.');
                          return;
                        }
                        _run(() async {
                          await client.rpc('connect_admin_set_minimum',
                              params: {'p_min_version': _minVersion.text.trim(), 'p_min_build': b});
                        }, 'Minimum version saved. Older builds are now blocked.');
                      },
              ),
              const SizedBox(height: 22),
              const Text('Maintenance mode', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              TextField(
                controller: _maintMsg,
                decoration: const InputDecoration(labelText: 'Message students will see'),
              ),
              const SizedBox(height: 10),
              maint
                  ? PrimaryButton(
                      label: 'Turn maintenance OFF',
                      onPressed: () => _run(() async {
                        await client.rpc('connect_admin_set_maintenance', params: {'p_on': false, 'p_message': null});
                      }, 'Maintenance is off.'),
                    )
                  : SecondaryButton(
                      label: 'Turn maintenance ON',
                      color: AppColors.error,
                      onPressed: () => _run(() async {
                        await client.rpc('connect_admin_set_maintenance',
                            params: {'p_on': true, 'p_message': _maintMsg.text});
                      }, 'Maintenance is on. Students see the message.'),
                    ),
            ],
          );
        },
      ),
    );
  }
}
