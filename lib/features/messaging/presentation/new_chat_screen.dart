import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_text_field.dart';
import '../data/messaging_models.dart';
import '../data/messaging_repository.dart';
import 'people_search.dart';

class NewChatScreen extends ConsumerWidget {
  const NewChatScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New chat'),
        actions: [
          TextButton.icon(
            onPressed: () => context.pushReplacement('/home/messages/group'),
            icon: const Icon(Icons.group_add_rounded, size: 20),
            label: const Text('New group'),
          ),
        ],
      ),
      body: PeopleSearch(
        itemBuilder: (ctx, p) => ListTile(
          leading: CircleAvatar(
            backgroundColor: AppColors.surfaceGreen,
            child: Text(p.name[0].toUpperCase(),
                style: const TextStyle(
                    fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
          ),
          title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: p.subtitle.isEmpty ? null : Text(p.subtitle),
          onTap: () async {
            final messenger = ScaffoldMessenger.of(ctx);
            final router = GoRouter.of(ctx);
            try {
              final id = await ref.read(messagingRepositoryProvider).startDirect(p.id);
              ref.invalidate(conversationsProvider);
              router.pushReplacement('/chat/$id');
            } catch (e) {
              messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
            }
          },
        ),
      ),
    );
  }
}

class NewGroupScreen extends ConsumerStatefulWidget {
  const NewGroupScreen({super.key});

  @override
  ConsumerState<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends ConsumerState<NewGroupScreen> {
  final _title = TextEditingController();
  final Map<String, Person> _selected = {};
  bool _creating = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_title.text.trim().length < 2) {
      messenger.showSnackBar(const SnackBar(content: Text('Give the group a name.')));
      return;
    }
    if (_selected.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Add at least one student.')));
      return;
    }
    setState(() => _creating = true);
    try {
      final id = await ref
          .read(messagingRepositoryProvider)
          .createGroup(_title.text.trim(), _selected.keys.toList());
      ref.invalidate(conversationsProvider);
      if (mounted) context.pushReplacement('/chat/$id');
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New group')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: AppTextField(
              controller: _title,
              label: 'Group name',
              icon: Icons.groups_rounded,
              textCapitalization: TextCapitalization.words,
            ),
          ),
          if (_selected.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final p in _selected.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InputChip(
                        label: Text(p.name),
                        onDeleted: () => setState(() => _selected.remove(p.id)),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: PeopleSearch(
              itemBuilder: (ctx, p) {
                final on = _selected.containsKey(p.id);
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.surfaceGreen,
                    child: Text(p.name[0].toUpperCase(),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark)),
                  ),
                  title: Text(p.name),
                  subtitle: p.subtitle.isEmpty ? null : Text(p.subtitle),
                  trailing: Icon(
                    on ? Icons.check_circle_rounded : Icons.circle_outlined,
                    color: on ? AppColors.primary : AppColors.textSecondary,
                  ),
                  onTap: () => setState(() {
                    if (on) {
                      _selected.remove(p.id);
                    } else if (_selected.length < 49) {
                      _selected[p.id] = p;
                    }
                  }),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: PrimaryButton(
                label: 'Create group (${_selected.length})',
                loading: _creating,
                onPressed: _create,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
