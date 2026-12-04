import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/picker_field.dart';
import '../auth/presentation/error_banner.dart';
import '../lookups/lookup_item.dart';
import 'elections_models.dart';
import 'elections_repository.dart';
import 'elections_widgets.dart';
import 'elections_screens.dart';

// ------------------------------------------------------------------ apply

class ApplyScreen extends ConsumerStatefulWidget {
  const ApplyScreen({super.key, required this.electionId});

  final String electionId;

  @override
  ConsumerState<ApplyScreen> createState() => _ApplyScreenState();
}

class _ApplyScreenState extends ConsumerState<ApplyScreen> {
  final _formKey = GlobalKey<FormState>();
  final _manifesto = TextEditingController();
  final _eligibility = TextEditingController();
  String? _position;
  XFile? _photo;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _manifesto.dispose();
    _eligibility.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final f = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 75,
    );
    if (f != null) setState(() => _photo = f);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_photo == null) {
      setState(() => _error = 'Add your passport photograph.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(electionsRepositoryProvider);
      final path = await repo.uploadPhoto(_photo!.path);
      await repo.apply(
        election: widget.electionId,
        position: _position!,
        manifesto: _manifesto.text,
        eligibility: _eligibility.text,
        photoPath: path,
      );
      ref.invalidate(candidatesProvider(widget.electionId));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Application sent. The committee will review it.')),
      );
      context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final positions = ref.watch(positionsProvider(widget.electionId));
    return Scaffold(
      appBar: AppBar(title: const Text('Apply as a candidate')),
      body: positions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(positionsProvider(widget.electionId)),
        ),
        data: (list) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Form(
              key: _formKey,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const InfoBanner(
                    'Your name, matriculation number, department and faculty are taken from your CONNECT profile. The committee verifies every application.'),
                const SizedBox(height: 16),
                PickerField(
                  label: 'Position',
                  icon: Icons.badge_outlined,
                  options: [for (final p in list) LookupItem(id: p.id, name: p.title)],
                  initialId: _position,
                  validator: (v) => v == null ? 'Select a position' : null,
                  onChanged: (id) => _position = id,
                ),
                const SizedBox(height: 14),
                Row(children: [
                  if (_photo != null)
                    ClipOval(
                      child: Image.file(File(_photo!.path),
                          width: 72, height: 72, fit: BoxFit.cover, cacheWidth: 250),
                    )
                  else
                    const CircleAvatar(
                      radius: 36,
                      backgroundColor: AppColors.surfaceGreen,
                      child: Icon(Icons.person_rounded, size: 36, color: AppColors.primary),
                    ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : _pickPhoto,
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: Text(_photo == null ? 'Add passport photo' : 'Change photo'),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _manifesto,
                  minLines: 5,
                  maxLines: 12,
                  maxLength: 3000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Manifesto',
                    hintText: 'What will you do if elected?',
                    alignLabelWithHint: true,
                  ),
                  validator: (v) =>
                      (v == null || v.trim().length < 20) ? 'Write at least 20 characters' : null,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _eligibility,
                  label: 'Eligibility information (optional)',
                  icon: Icons.fact_check_outlined,
                  textInputAction: TextInputAction.done,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 20),
                PrimaryButton(label: 'Submit application', loading: _saving, onPressed: _submit),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ vote

class VoteScreen extends ConsumerStatefulWidget {
  const VoteScreen({super.key, required this.electionId});

  final String electionId;

  @override
  ConsumerState<VoteScreen> createState() => _VoteScreenState();
}

class _VoteScreenState extends ConsumerState<VoteScreen> {
  // positionId -> candidateId, or '' for abstain
  final Map<String, String> _choices = {};
  bool _submitting = false;
  bool _done = false;
  String? _error;

  Future<void> _submit(List<ElectionPosition> positions, List<Candidate> cands) async {
    if (_choices.length != positions.length) {
      setState(() => _error = 'Make a choice for every position (or abstain).');
      return;
    }
    String nameFor(String posId) {
      final c = _choices[posId]!;
      if (c.isEmpty) return 'Abstain';
      return cands.firstWhere((x) => x.id == c).fullName;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm your vote'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final p in positions)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text('${p.title}: ${nameFor(p.id)}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 10),
            const Text('Your vote is secret. You cannot change it after submitting.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Go back')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Submit vote'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(electionsRepositoryProvider).castVote(widget.electionId, [
        for (final p in positions)
          {
            'position_id': p.id,
            'candidate_id': _choices[p.id]!.isEmpty ? null : _choices[p.id],
          },
      ]);
      ref.invalidate(electionProvider(widget.electionId));
      ref.invalidate(electionsProvider);
      if (mounted) setState(() => _done = true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const Spacer(),
              Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(color: AppColors.surfaceGreen, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded, size: 52, color: AppColors.primary),
              ),
              const SizedBox(height: 22),
              const Text('Vote recorded',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text(
                'Thank you for voting. Your vote is secret and cannot be changed or traced back to you.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, height: 1.45),
              ),
              const Spacer(),
              PrimaryButton(label: 'Back to election', onPressed: () => context.pop()),
            ]),
          ),
        ),
      );
    }
    final positions = ref.watch(positionsProvider(widget.electionId));
    final cands = ref.watch(candidatesProvider(widget.electionId));
    return Scaffold(
      appBar: AppBar(title: const Text('Cast your vote')),
      body: positions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
            message: friendlyError(e), onRetry: () => ref.invalidate(positionsProvider(widget.electionId))),
        data: (pos) => cands.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorState(
              message: friendlyError(e), onRetry: () => ref.invalidate(candidatesProvider(widget.electionId))),
          data: (all) {
            final approved = all.where((c) => c.status == 'approved').toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                const InfoBanner('You can vote only once. Choose one candidate for each position, or abstain.'),
                const SizedBox(height: 14),
                for (final p in pos) ...[
                  Text(p.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  for (final c in approved.where((c) => c.positionId == p.id))
                    _Option(
                      selected: _choices[p.id] == c.id,
                      onTap: () => setState(() => _choices[p.id] = c.id),
                      leading: CandidateAvatar(path: c.photoPath, name: c.fullName, radius: 24),
                      title: c.fullName,
                      subtitle: c.department,
                      trailing: TextButton(
                        onPressed: () => showCandidateSheet(context, c),
                        child: const Text('Manifesto'),
                      ),
                    ),
                  _Option(
                    selected: _choices[p.id] == '',
                    onTap: () => setState(() => _choices[p.id] = ''),
                    leading: const CircleAvatar(
                      radius: 24,
                      backgroundColor: AppColors.background,
                      child: Icon(Icons.not_interested_rounded, color: AppColors.textSecondary),
                    ),
                    title: 'Abstain',
                    subtitle: 'I do not choose any candidate',
                  ),
                  const SizedBox(height: 18),
                ],
                if (_error != null) ...[
                  ErrorBanner(message: _error!),
                  const SizedBox(height: 12),
                ],
                PrimaryButton(
                  label: 'Review and submit',
                  loading: _submitting,
                  onPressed: () => _submit(pos, approved),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.selected,
    required this.onTap,
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        color: selected ? AppColors.surfaceGreen : Colors.white,
        padding: const EdgeInsets.all(10),
        onTap: onTap,
        child: Row(children: [
          Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: selected ? AppColors.primary : AppColors.textSecondary),
          const SizedBox(width: 10),
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (subtitle != null)
                Text(subtitle!, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ complaint

class ComplaintFormScreen extends ConsumerStatefulWidget {
  const ComplaintFormScreen({super.key, required this.electionId});

  final String electionId;

  @override
  ConsumerState<ComplaintFormScreen> createState() => _ComplaintFormState();
}

class _ComplaintFormState extends ConsumerState<ComplaintFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _description = TextEditingController();
  PlatformFile? _file;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _subject.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
      withData: false,
    );
    if (res == null || res.files.isEmpty) return;
    final f = res.files.single;
    if (f.size > 5 * 1024 * 1024) {
      setState(() => _error = 'Evidence files can be at most 5 MB.');
      return;
    }
    setState(() {
      _file = f;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(electionsRepositoryProvider);
      String? evidence;
      if (_file?.path != null) {
        evidence = await repo.uploadEvidence(widget.electionId, _file!.path!, _file!.name);
      }
      await repo.submitComplaint(widget.electionId, _subject.text, _description.text, evidence);
      ref.invalidate(myComplaintsProvider(widget.electionId));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Complaint submitted. The committee will investigate.')),
      );
      context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Submit a complaint')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(children: [
              const InfoBanner('Complaints go to the electoral committee, who must investigate and respond. You can attach one photo or PDF as evidence.'),
              const SizedBox(height: 16),
              AppTextField(
                controller: _subject,
                label: 'Subject',
                icon: Icons.title_rounded,
                textCapitalization: TextCapitalization.sentences,
                validator: (v) =>
                    (v == null || v.trim().length < 5) ? 'Write at least 5 characters' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _description,
                minLines: 5,
                maxLines: 10,
                maxLength: 3000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'What happened?',
                  alignLabelWithHint: true,
                ),
                validator: (v) =>
                    (v == null || v.trim().length < 10) ? 'Describe the problem (10+ characters)' : null,
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _saving ? null : _pick,
                icon: const Icon(Icons.attach_file_rounded),
                label: Text(_file == null ? 'Attach evidence (optional)' : _file!.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                ErrorBanner(message: _error!),
              ],
              const SizedBox(height: 20),
              PrimaryButton(label: 'Submit complaint', loading: _saving, onPressed: _submit),
            ]),
          ),
        ),
      ),
    );
  }
}
