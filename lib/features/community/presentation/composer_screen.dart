import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../auth/presentation/error_banner.dart';
import '../data/community_repository.dart';

class ComposerScreen extends ConsumerStatefulWidget {
  const ComposerScreen({super.key, required this.communityId});

  final String communityId;

  @override
  ConsumerState<ComposerScreen> createState() => _ComposerScreenState();
}

class _ComposerScreenState extends ConsumerState<ComposerScreen> {
  final _body = TextEditingController();
  String _kind = 'discussion';
  bool _anonymous = false;
  bool _posting = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final text = _body.text.trim();
    if (text.length < 3) {
      setState(() => _error = 'Write at least a few words.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _posting = true;
      _error = null;
    });
    try {
      await ref.read(communityRepositoryProvider).createPost(
            communityId: widget.communityId,
            kind: _kind,
            body: text,
            anonymous: _anonymous,
          );
      ref.invalidate(feedProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final community = ref
        .watch(myCommunitiesProvider)
        .valueOrNull
        ?.where((c) => c.id == widget.communityId)
        .firstOrNull;
    final roles = ref.watch(rolesProvider).valueOrNull ?? const <String>{};
    final canAnnounce = ref.watch(isModeratorProvider) || roles.contains('course_rep');
    final canAnon = community?.allowsAnonymous ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('New post')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (community != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text('Posting in ${community.name}',
                      style: const TextStyle(color: AppColors.textSecondary)),
                ),
              Wrap(
                spacing: 8,
                children: [
                  _kindChip('discussion', 'Discussion'),
                  _kindChip('question', 'Question'),
                  if (canAnnounce) _kindChip('announcement', 'Announcement'),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _body,
                minLines: 6,
                maxLines: 12,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: _kind == 'question'
                      ? 'Ask your question clearly...'
                      : 'Share something with your community...',
                ),
              ),
              if (canAnon && _kind != 'announcement')
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppColors.primary,
                  title: const Text('Post anonymously',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text(
                    'Other students will not see your name. Moderators can still identify you if the post is reported.',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  value: _anonymous,
                  onChanged: (v) => setState(() => _anonymous = v),
                ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                ErrorBanner(message: _error!),
              ],
              const SizedBox(height: 18),
              PrimaryButton(label: 'Post', loading: _posting, onPressed: _post),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kindChip(String id, String label) {
    final selected = _kind == id;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppColors.primary,
      labelStyle: TextStyle(
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : AppColors.textPrimary,
      ),
      onSelected: (_) => setState(() {
        _kind = id;
        if (id == 'announcement') _anonymous = false;
      }),
    );
  }
}
