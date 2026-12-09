import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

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
  final List<TextEditingController> _options = [TextEditingController(), TextEditingController()];
  String _kind = 'discussion';
  bool _anonymous = false;
  bool _posting = false;
  XFile? _image;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _post() async {
    final text = _body.text.trim();
    if (text.length < 3) {
      setState(() => _error = _kind == 'poll' ? 'Write the poll question.' : 'Write at least a few words.');
      return;
    }
    List<String>? opts;
    if (_kind == 'poll') {
      opts = _options.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
      if (opts.length < 2) {
        setState(() => _error = 'A poll needs at least 2 options.');
        return;
      }
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _posting = true;
      _error = null;
    });
    try {
      final repo = ref.read(communityRepositoryProvider);
      final imagePath = _image == null ? null : await repo.uploadPostImage(_image!.path);
      await repo.createPost(
        communityId: widget.communityId,
        kind: _kind,
        body: text,
        anonymous: _anonymous,
        imagePath: imagePath,
        pollOptions: opts,
      );
      ref.invalidate(feedProvider);
      ref.invalidate(trendingProvider);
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
                  _kindChip('poll', 'Poll'),
                  if (canAnnounce) _kindChip('announcement', 'Announcement'),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _body,
                minLines: _kind == 'poll' ? 2 : 5,
                maxLines: 12,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: _kind == 'poll'
                      ? 'Ask a question...'
                      : (_kind == 'question'
                          ? 'Ask your question clearly...'
                          : 'Share something with your community...'),
                ),
              ),
              if (_kind == 'poll') ...[
                const Text('Options', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                for (var i = 0; i < _options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _options[i],
                          maxLength: 80,
                          decoration: InputDecoration(labelText: 'Option ${i + 1}', counterText: ''),
                        ),
                      ),
                      if (_options.length > 2)
                        IconButton(
                          icon: const Icon(Icons.remove_circle_outline_rounded, color: AppColors.error),
                          onPressed: () => setState(() => _options.removeAt(i).dispose()),
                        ),
                    ]),
                  ),
                if (_options.length < 6)
                  TextButton.icon(
                    onPressed: () => setState(() => _options.add(TextEditingController())),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add option'),
                  ),
              ],
              if (_image != null) ...[
                const SizedBox(height: 8),
                Stack(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(File(_image!.path),
                        width: double.infinity, height: 180, fit: BoxFit.cover, cacheWidth: 800),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: InkWell(
                      onTap: () => setState(() => _image = null),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(color: Color(0xCC000000), shape: BoxShape.circle),
                        child: const Icon(Icons.close_rounded, size: 18, color: Colors.white),
                      ),
                    ),
                  ),
                ]),
              ],
              TextButton.icon(
                onPressed: _posting
                    ? null
                    : () async {
                        final f = await ImagePicker().pickImage(
                            source: ImageSource.gallery, maxWidth: 1080, imageQuality: 70);
                        if (f != null) setState(() => _image = f);
                      },
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(_image == null ? 'Add a photo' : 'Change photo'),
              ),
              if (canAnon && _kind != 'announcement')
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppColors.primary,
                  title: const Text('Post anonymously', style: TextStyle(fontWeight: FontWeight.w600)),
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
