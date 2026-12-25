import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../data/creator_providers.dart';
import '../data/creator_repository.dart';
import 'creator_ui.dart';

/// Opens a private storage file through a short-lived signed link.
Future<void> openCreatorFile(BuildContext context, CreatorRepository repo, String path) async {
  try {
    final url = await repo.signedFileUrl(path);
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) toast(context, 'Could not open the file', error: true);
  } catch (e) {
    if (context.mounted) toast(context, creatorErrorMessage(e), error: true);
  }
}

String _fileSize(num bytes) {
  if (bytes >= 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).ceil()} KB';
}

// ================================================================ list card
class DeliverableCard extends StatelessWidget {
  const DeliverableCard({super.key, required this.item, required this.onTap});
  final Map<String, dynamic> item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cat = str(item['category']);
    final color = categoryColor(cat);
    final status = str(item['status']);
    final open = status == 'draft' || status == 'revision_requested';
    final overdue = open && isOverdue(item['deadline']);
    final seq = numOf(item['seq']).toInt();
    return SoftCard(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: tint(color, 0.12), borderRadius: BorderRadius.circular(15)),
            child: Icon(categoryIcon(cat), color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(item['title'], 'Assignment'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, height: 1.25)),
              const SizedBox(height: 3),
              Text('${categoryLabel(cat)}${seq > 1 ? ' · Deliverable $seq' : ''}',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            ]),
          ),
          const SizedBox(width: 8),
          StatusPill(status, dense: true),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 6, children: [
          InfoPill(
            icon: overdue ? Icons.warning_amber_rounded : Icons.schedule_rounded,
            text: open ? timeLeft(item['deadline']) : 'Due ${fmtDate(item['deadline'])}',
            color: overdue ? CP.rose : CP.slate,
            soft: overdue ? CP.roseSoft : CP.slateSoft,
          ),
          if (str(item['priority']) == 'high' || str(item['priority']) == 'urgent')
            InfoPill(icon: Icons.priority_high_rounded, text: titleCase(str(item['priority'])), color: CP.amber, soft: CP.amberSoft),
          if (numOf(item['revisions_used']) > 0)
            InfoPill(
                icon: Icons.replay_rounded,
                text: 'Revision ${numOf(item['revisions_used']).toInt()}/${numOf(item['revisions_max']).toInt()}',
                color: CP.amber,
                soft: CP.amberSoft),
          if (str(item['assignee_status']) == 'assigned')
            const InfoPill(icon: Icons.mark_email_unread_rounded, text: 'Needs your reply', color: CP.blue, soft: CP.blueSoft),
        ]),
      ]),
    );
  }
}

// ================================================================== work tab
class CreatorWorkTab extends ConsumerStatefulWidget {
  const CreatorWorkTab({super.key});
  @override
  ConsumerState<CreatorWorkTab> createState() => _CreatorWorkTabState();
}

class _CreatorWorkTabState extends ConsumerState<CreatorWorkTab> {
  String _filter = 'todo';

  static const _groups = <String, List<String>>{
    'todo': ['draft', 'revision_requested'],
    'review': ['submitted', 'under_review', 'resubmitted'],
    'done': ['approved', 'published', 'archived'],
  };

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(creatorAssignmentsProvider);
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async => ref.invalidate(creatorAssignmentsProvider),
      child: AsyncView<List<Map<String, dynamic>>>(
        value: async,
        onRetry: () => ref.invalidate(creatorAssignmentsProvider),
        builder: (all) {
          final items = all.where((e) => str(e['status']) != 'cancelled').toList();
          int count(String k) => items.where((e) => _groups[k]!.contains(str(e['status']))).length;
          final shown = _filter == 'all'
              ? items
              : items.where((e) => _groups[_filter]!.contains(str(e['status']))).toList();
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              const SizedBox(height: 4),
              ChipRow(
                options: {
                  'todo': 'To do (${count('todo')})',
                  'review': 'In review (${count('review')})',
                  'done': 'Done (${count('done')})',
                  'all': 'All (${items.length})',
                },
                selected: _filter,
                onSelected: (v) => setState(() => _filter = v),
              ),
              const SizedBox(height: 14),
              if (shown.isEmpty)
                EmptyPanel(
                  icon: _filter == 'done' ? Icons.emoji_events_rounded : Icons.inbox_rounded,
                  title: _filter == 'todo' ? 'Nothing to do right now' : 'Nothing here yet',
                  message: _filter == 'todo'
                      ? 'When CONNECT assigns you work it will show up here with its deadline.'
                      : 'Items will move here as they progress through review.',
                )
              else
                for (var i = 0; i < shown.length; i++)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: FadeSlide(
                      delay: i < 6 ? 40 * i : 0,
                      child: DeliverableCard(
                        item: shown[i],
                        onTap: () => context.push('/creator/work/${str(shown[i]['deliverable_id'])}'),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================== detail screen
class CreatorDeliverableScreen extends ConsumerWidget {
  const CreatorDeliverableScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorBundleProvider(id));
    final repo = ref.read(creatorRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Assignment')),
      body: AsyncView<Map<String, dynamic>>(
        value: async,
        onRetry: () => ref.invalidate(creatorBundleProvider(id)),
        builder: (b) {
          final d = asMap(b['deliverable']);
          if (d.isEmpty) {
            return const EmptyPanel(
                icon: Icons.search_off_rounded, title: 'Not found', message: 'This assignment is not available any more.');
          }
          final a = asMap(b['assignment']);
          final assignee = asMap(b['assignee']);
          final reviews = asList(b['reviews']);
          final versions = asList(b['versions']);
          final refs = asList(b['references']);
          final status = str(d['status']);
          final cat = str(a['category']);
          final color = categoryColor(cat);
          final awaitingReply = str(assignee['status']) == 'assigned';
          final declined = str(assignee['status']) == 'declined';

          void refresh() {
            ref.invalidate(creatorBundleProvider(id));
            ref.invalidate(creatorAssignmentsProvider);
            ref.invalidate(creatorDashboardProvider);
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              FadeSlide(
                child: SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(color: tint(color, 0.12), borderRadius: BorderRadius.circular(16)),
                        child: Icon(categoryIcon(cat), color: color, size: 26),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: StatusPill(status)),
                    ]),
                    const SizedBox(height: 14),
                    Text(str(a['title']), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.2)),
                    const SizedBox(height: 4),
                    Text(categoryLabel(cat), style: const TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      InfoPill(
                          icon: Icons.schedule_rounded,
                          text: '${fmtDateTime(a['deadline'])} · ${timeLeft(a['deadline'])}',
                          color: isOverdue(a['deadline']) && (status == 'draft' || status == 'revision_requested') ? CP.rose : CP.slate,
                          soft: isOverdue(a['deadline']) && (status == 'draft' || status == 'revision_requested') ? CP.roseSoft : CP.slateSoft),
                      InfoPill(icon: Icons.flag_rounded, text: titleCase(str(a['priority'], 'normal')), color: CP.amber, soft: CP.amberSoft),
                      InfoPill(
                          icon: Icons.replay_rounded,
                          text: '${numOf(d['revision_count']).toInt()}/${numOf(d['max_revisions']).toInt()} revisions used',
                          color: CP.blue,
                          soft: CP.blueSoft),
                    ]),
                  ]),
                ),
              ),
              if (awaitingReply)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: FadeSlide(
                    delay: 60,
                    child: SoftCard(
                      color: CP.blueSoft,
                      border: false,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Will you take this assignment?',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 4),
                        const Text('Accept to start working. Declining needs a reason; an administrator decides how it counts.',
                            style: TextStyle(color: AppColors.textSecondary, height: 1.35, fontSize: 13)),
                        const SizedBox(height: 12),
                        Row(children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () async {
                                final reason = await showReasonSheet(context,
                                    title: 'Decline assignment',
                                    message: 'Tell the team why you cannot take this on.',
                                    confirmLabel: 'Decline',
                                    danger: true);
                                if (reason == null || !context.mounted) return;
                                final ok = await runAction(
                                    context, () => repo.respondAssignment(str(assignee['id']), accept: false, reason: reason),
                                    success: 'Assignment declined');
                                if (ok) refresh();
                              },
                              style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                              child: const Text('Decline'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: BigButton(
                              label: 'Accept',
                              icon: Icons.check_rounded,
                              onPressed: () async {
                                final ok = await runAction(
                                    context, () => repo.respondAssignment(str(assignee['id']), accept: true),
                                    success: 'Assignment accepted');
                                if (ok) refresh();
                              },
                            ),
                          ),
                        ]),
                      ]),
                    ),
                  ),
                ),
              if (declined)
                const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: SoftCard(
                    color: CP.amberSoft,
                    border: false,
                    child: Text('You declined this assignment. An administrator will decide whether it still counts toward your target.',
                        style: TextStyle(height: 1.4, fontWeight: FontWeight.w600)),
                  ),
                ),
              const SectionTitle('The brief'),
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(str(a['description']), style: const TextStyle(height: 1.5)),
                  if (str(a['instructions']).isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text('Instructions', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(str(a['instructions']), style: const TextStyle(height: 1.5, color: AppColors.textSecondary)),
                  ],
                  if (str(a['reference_notes']).isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text('Reference notes', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(str(a['reference_notes']), style: const TextStyle(height: 1.5, color: AppColors.textSecondary)),
                  ],
                ]),
              ),
              if (refs.isNotEmpty) ...[
                const SectionTitle('Reference files'),
                for (final f in refs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SoftCard(
                      onTap: () => openCreatorFile(context, repo, str(f['path'])),
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        Icon(str(f['mime_type']) == 'application/pdf' ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                            color: CP.blue),
                        const SizedBox(width: 12),
                        Expanded(child: Text(str(f['original_name'], 'Reference'), overflow: TextOverflow.ellipsis)),
                        const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.textSecondary),
                      ]),
                    ),
                  ),
              ],
              if (reviews.isNotEmpty) ...[
                const SectionTitle('Reviewer feedback'),
                for (final r in reviews)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          StatusPill(
                              str(r['decision']) == 'approve'
                                  ? 'approved'
                                  : str(r['decision']) == 'reject'
                                      ? 'rejected'
                                      : 'revision_requested',
                              dense: true),
                          const Spacer(),
                          Text(fmtDate(r['created_at']), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                        ]),
                        if (str(r['reason']).isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(str(r['reason']), style: const TextStyle(height: 1.45)),
                        ],
                      ]),
                    ),
                  ),
              ],
              if (versions.isNotEmpty) ...[
                const SectionTitle('Submission history'),
                SoftCard(
                  child: Column(children: [
                    for (final v in versions)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Container(
                            width: 34,
                            height: 34,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: AppColors.surfaceGreen, borderRadius: BorderRadius.circular(11)),
                            child: Text('v${numOf(v['version']).toInt()}',
                                style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryDark, fontSize: 12)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(str(v['state']) == 'submitted' ? 'Submitted ${fmtDateTime(v['submitted_at'])}' : 'Draft in progress',
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ]),
                      ),
                  ]),
                ),
              ],
              const SizedBox(height: 18),
              _ActionPanel(
                bundle: b,
                onEdit: () async {
                  await context.push('/creator/editor/$id');
                  refresh();
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ActionPanel extends StatelessWidget {
  const _ActionPanel({required this.bundle, required this.onEdit});
  final Map<String, dynamic> bundle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final d = asMap(bundle['deliverable']);
    final a = asMap(bundle['assignment']);
    final assignee = asMap(bundle['assignee']);
    final status = str(d['status']);
    final canWork = str(assignee['status']) == 'accepted' &&
        (status == 'draft' || status == 'revision_requested') &&
        str(a['status']) == 'open';
    if (canWork) {
      return BigButton(
        label: status == 'revision_requested' ? 'Revise and resubmit' : 'Open editor',
        icon: Icons.edit_rounded,
        onPressed: onEdit,
      );
    }
    if (status == 'approved' || status == 'published') {
      return const SoftCard(
        color: AppColors.surfaceGreen,
        border: false,
        child: Row(children: [
          Icon(Icons.verified_rounded, color: AppColors.primary, size: 28),
          SizedBox(width: 12),
          Expanded(
            child: Text('Approved. This deliverable counts toward your monthly target, and CONNECT may publish it under your Creator licence.',
                style: TextStyle(fontWeight: FontWeight.w600, height: 1.4)),
          ),
        ]),
      );
    }
    if (status == 'submitted' || status == 'under_review' || status == 'resubmitted') {
      return const SoftCard(
        color: CP.violetSoft,
        border: false,
        child: Row(children: [
          Icon(Icons.hourglass_top_rounded, color: CP.violet, size: 28),
          SizedBox(width: 12),
          Expanded(
            child: Text('Your work is with the review team. You will be notified as soon as there is a decision.',
                style: TextStyle(fontWeight: FontWeight.w600, height: 1.4)),
          ),
        ]),
      );
    }
    return const SizedBox.shrink();
  }
}

// ================================================================== editor
class CreatorEditorScreen extends ConsumerStatefulWidget {
  const CreatorEditorScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<CreatorEditorScreen> createState() => _CreatorEditorScreenState();
}

class _CreatorEditorScreenState extends ConsumerState<CreatorEditorScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _notes = TextEditingController();
  final _sources = TextEditingController();
  final _statement = TextEditingController();
  bool _declared = false;
  bool _licence = false;
  bool _hydrated = false;
  bool _busy = false;
  String? _submissionId;
  List<Map<String, dynamic>> _files = [];

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _notes.dispose();
    _sources.dispose();
    _statement.dispose();
    super.dispose();
  }

  void _hydrate(Map<String, dynamic> b) {
    if (_hydrated) return;
    _hydrated = true;
    final versions = asList(b['versions']);
    if (versions.isEmpty) return;
    final latest = versions.first;
    _title.text = str(latest['title']);
    _body.text = str(latest['body']);
    _notes.text = str(latest['notes']);
    _sources.text = str(latest['sources']);
    _statement.text = str(latest['originality_statement']);
    _declared = latest['originality_declared'] == true;
    _licence = latest['licence_confirmed'] == true;
    final files = asMap(b['files']);
    if (str(latest['state']) == 'draft') {
      _submissionId = str(latest['id']);
      _files = asList(files[str(latest['id'])]);
    } else {
      _files = asList(files[str(latest['id'])]);
    }
  }

  Future<String?> _save({bool quiet = false}) async {
    final repo = ref.read(creatorRepositoryProvider);
    try {
      final id = await repo.saveDraft(
        deliverableId: widget.id,
        title: _title.text.trim().isEmpty ? null : _title.text.trim(),
        body: _body.text.trim().isEmpty ? null : _body.text.trim(),
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        sources: _sources.text.trim().isEmpty ? null : _sources.text.trim(),
        originalityDeclared: _declared,
        originalityStatement: _statement.text.trim().isEmpty ? null : _statement.text.trim(),
        licenceConfirmed: _licence,
      );
      final files = await repo.submissionFiles(id);
      if (mounted) {
        setState(() {
          _submissionId = id;
          _files = files;
        });
        if (!quiet) toast(context, 'Draft saved');
      }
      return id;
    } catch (e) {
      if (mounted) toast(context, creatorErrorMessage(e), error: true);
      return null;
    }
  }

  String _mimeFor(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.pdf')) return 'application/pdf';
    return 'image/jpeg';
  }

  Future<void> _addFile(Map<String, dynamic> deliverable, {required bool pdf}) async {
    final repo = ref.read(creatorRepositoryProvider);
    Uint8List? bytes;
    String name = 'file';
    try {
      if (pdf) {
        final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
        if (r == null || r.files.isEmpty) return;
        bytes = r.files.first.bytes;
        name = r.files.first.name;
      } else {
        final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
        if (x == null) return;
        bytes = await x.readAsBytes();
        name = x.name;
      }
    } catch (e) {
      if (mounted) toast(context, 'Could not read that file', error: true);
      return;
    }
    if (bytes == null) return;
    setState(() => _busy = true);
    try {
      final sid = _submissionId ?? await _save(quiet: true);
      if (sid == null) return;
      await repo.uploadAndRegisterFile(
        creatorId: str(deliverable['creator_id']),
        deliverableId: widget.id,
        submissionId: sid,
        bytes: bytes,
        mimeType: _mimeFor(name),
        originalName: name,
      );
      final files = await repo.submissionFiles(sid);
      if (mounted) {
        setState(() => _files = files);
        toast(context, 'File added');
      }
    } on FormatException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, creatorErrorMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeFile(String fileId) async {
    final repo = ref.read(creatorRepositoryProvider);
    final ok = await runAction(context, () => repo.removeFile(fileId));
    if (ok && _submissionId != null) {
      final files = await repo.submissionFiles(_submissionId!);
      if (mounted) setState(() => _files = files);
    }
  }

  Future<void> _submit() async {
    final repo = ref.read(creatorRepositoryProvider);
    final yes = await confirmDialog(context,
        title: 'Submit for review?',
        message: 'You will not be able to edit this version after submitting.',
        confirmLabel: 'Submit');
    if (!yes) return;
    setState(() => _busy = true);
    final sid = await _save(quiet: true);
    if (sid != null && mounted) {
      final ok = await runAction(context, () => repo.submit(widget.id), success: 'Submitted for review');
      if (ok && mounted) {
        ref.invalidate(creatorBundleProvider(widget.id));
        ref.invalidate(creatorAssignmentsProvider);
        ref.invalidate(creatorDashboardProvider);
        context.pop();
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(creatorBundleProvider(widget.id));
    final repo = ref.read(creatorRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Your submission')),
      body: AsyncView<Map<String, dynamic>>(
        value: async,
        onRetry: () => ref.invalidate(creatorBundleProvider(widget.id)),
        builder: (b) {
          _hydrate(b);
          final d = asMap(b['deliverable']);
          final a = asMap(b['assignment']);
          final reviews = asList(b['reviews']);
          final cat = str(a['category']);
          final written = cat == 'written';
          final lastFeedback = reviews.isNotEmpty && str(d['status']) == 'revision_requested' ? reviews.first : null;
          final bodyLen = _body.text.trim().length;

          return Stack(children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 130),
              children: [
                SoftCard(
                  child: Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: tint(categoryColor(cat), 0.12), borderRadius: BorderRadius.circular(14)),
                      child: Icon(categoryIcon(cat), color: categoryColor(cat)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(str(a['title']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text('Due ${fmtDateTime(a['deadline'])}',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                      ]),
                    ),
                  ]),
                ),
                if (lastFeedback != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SoftCard(
                      color: CP.amberSoft,
                      border: false,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Row(children: [
                          Icon(Icons.published_with_changes_rounded, color: CP.amber),
                          SizedBox(width: 8),
                          Text('Revision requested', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        ]),
                        const SizedBox(height: 8),
                        Text(str(lastFeedback['reason']), style: const TextStyle(height: 1.45)),
                      ]),
                    ),
                  ),
                const SectionTitle('Your content'),
                SoftCard(
                  child: Column(children: [
                    CField(controller: _title, label: 'Title (optional)', maxLength: 160),
                    CField(
                      controller: _body,
                      label: written ? 'Write your piece' : 'Description or caption (optional)',
                      hint: written ? 'At least 200 characters' : 'Add context for the reviewers',
                      minLines: written ? 10 : 3,
                      maxLines: written ? 24 : 8,
                      maxLength: 20000,
                      onChanged: (_) => setState(() {}),
                      helper: written ? '$bodyLen characters${bodyLen < 200 ? ' · ${200 - bodyLen} more needed' : ''}' : null,
                    ),
                    CField(controller: _notes, label: 'Notes to the reviewer (optional)', minLines: 2, maxLines: 4, maxLength: 1000),
                  ]),
                ),
                SectionTitle(written ? 'Images or PDF (optional)' : 'Your design files'),
                SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (_files.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                            written ? 'You can attach illustrations or a PDF version.' : 'Attach at least one image or PDF before submitting.',
                            style: const TextStyle(color: AppColors.textSecondary)),
                      ),
                    for (final f in _files)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(14)),
                          child: Row(children: [
                            Icon(str(f['mime_type']) == 'application/pdf' ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                                color: str(f['mime_type']) == 'application/pdf' ? CP.rose : CP.blue),
                            const SizedBox(width: 10),
                            Expanded(
                              child: InkWell(
                                onTap: () => openCreatorFile(context, repo, str(f['path'])),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(str(f['original_name'], 'File'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Text(_fileSize(numOf(f['size_bytes'])), style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                                ]),
                              ),
                            ),
                            IconButton(
                              onPressed: _busy ? null : () => _removeFile(str(f['id'])),
                              icon: const Icon(Icons.close_rounded, color: CP.rose),
                            ),
                          ]),
                        ),
                      ),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : () => _addFile(d, pdf: false),
                          icon: const Icon(Icons.add_photo_alternate_rounded),
                          label: const Text('Add image'),
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : () => _addFile(d, pdf: true),
                          icon: const Icon(Icons.picture_as_pdf_rounded),
                          label: const Text('Add PDF'),
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    const Text('JPEG, PNG, WebP or PDF · up to 5 MB each · up to 6 files · images are resized for you. Video is not supported.',
                        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary, height: 1.4)),
                  ]),
                ),
                const SectionTitle('Sources and attribution'),
                SoftCard(
                  child: CField(
                    controller: _sources,
                    label: 'Where did your references come from?',
                    hint: 'Credit any text, images, data or ideas you used',
                    minLines: 2,
                    maxLines: 5,
                    maxLength: 2000,
                  ),
                ),
                const SectionTitle('Originality and licence'),
                SoftCard(
                  child: Column(children: [
                    CField(
                      controller: _statement,
                      label: 'Originality statement',
                      hint: 'Briefly explain how you made this work',
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 1000,
                    ),
                    CheckboxListTile(
                      value: _declared,
                      onChanged: (v) => setState(() => _declared = v == true),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: AppColors.primary,
                      title: const Text('This is my own original work and every source is credited.',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                    CheckboxListTile(
                      value: _licence,
                      onChanged: (v) => setState(() => _licence = v == true),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: AppColors.primary,
                      title: const Text('CONNECT and Zetra Company may publish and reuse this work if it is approved, under my Creator agreement.',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                    ),
                  ]),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: [BoxShadow(color: Color(0x1A0F2A1E), blurRadius: 20, offset: Offset(0, -6))],
                ),
                child: Row(children: [
                  Expanded(
                    child: BigButton(label: 'Save draft', tonal: true, icon: Icons.save_rounded, onPressed: _busy ? null : () => _save()),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: BigButton(label: 'Submit', icon: Icons.send_rounded, loading: _busy, onPressed: _busy ? null : _submit),
                  ),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
