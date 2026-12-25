import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../data/creator_providers.dart';
import '../data/creator_repository.dart';
import 'creator_ui.dart';
import 'creator_work_screens.dart';

// ================================================================= review
class AdminReviewScreen extends ConsumerStatefulWidget {
  const AdminReviewScreen({super.key, required this.id, this.role = 'admin', this.creatorName});
  final String id;
  final String role;
  final String? creatorName;
  @override
  ConsumerState<AdminReviewScreen> createState() => _AdminReviewScreenState();
}

class _AdminReviewScreenState extends ConsumerState<AdminReviewScreen> {
  String _decision = '';
  String _originality = '';
  bool _flag = false;
  bool _busy = false;
  final _reason = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    _note.dispose();
    super.dispose();
  }

  void _refresh() {
    ref.invalidate(creatorBundleProvider(widget.id));
    ref.invalidate(creatorReviewQueueProvider);
    ref.invalidate(creatorAdminOverviewProvider);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(creatorBundleProvider(widget.id));
    final repo = ref.read(creatorRepositoryProvider);
    final isAdmin = widget.role == 'admin';
    final canApprove = isAdmin || widget.role == 'lead_approver';

    return Scaffold(
      appBar: AppBar(title: const Text('Review work')),
      body: AsyncView<Map<String, dynamic>>(
        value: async,
        onRetry: () => ref.invalidate(creatorBundleProvider(widget.id)),
        builder: (b) {
          final d = asMap(b['deliverable']);
          if (d.isEmpty) {
            return const EmptyPanel(icon: Icons.search_off_rounded, title: 'Not found', message: 'This deliverable is not available.');
          }
          final a = asMap(b['assignment']);
          final versions = asList(b['versions']);
          final files = asMap(b['files']);
          final reviews = asList(b['reviews']);
          final status = str(d['status']);
          final reviewable = ['submitted', 'resubmitted', 'under_review'].contains(status);
          final latest = versions.isEmpty
              ? <String, dynamic>{}
              : versions.firstWhere((v) => str(v['state']) == 'submitted', orElse: () => versions.first);
          final latestFiles = asList(files[str(latest['id'])]);
          final cat = str(a['category']);
          final used = numOf(d['revision_count']).toInt();
          final max = numOf(d['max_revisions']).toInt();
          final canRevise = used < max;

          final options = <String, String>{
            if (canApprove) 'approve': 'Approve',
            if (canRevise) 'request_revision': 'Request revision',
            if (isAdmin) 'reject': 'Reject',
          };
          final needsReason = _decision == 'request_revision' || _decision == 'reject';
          final ok = _decision.isNotEmpty &&
              (!needsReason || _reason.text.trim().length >= 10) &&
              (_decision != 'approve' || _originality == 'original' || _originality == 'minor_concerns') &&
              !(_decision == 'approve' && _flag);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
            children: [
              FadeSlide(
                child: SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(color: tint(categoryColor(cat), 0.12), borderRadius: BorderRadius.circular(14)),
                        child: Icon(categoryIcon(cat), color: categoryColor(cat)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(str(a['title']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                          if (widget.creatorName != null) Text('By ${widget.creatorName}', style: const TextStyle(color: AppColors.textSecondary)),
                        ]),
                      ),
                      StatusPill(status, dense: true),
                    ]),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      InfoPill(icon: Icons.schedule_rounded, text: 'Due ${fmtDate(a['deadline'])}'),
                      InfoPill(icon: Icons.replay_rounded, text: 'Revisions $used of $max used', color: CP.amber, soft: CP.amberSoft),
                      if (str(latest['submitted_at']).isNotEmpty)
                        InfoPill(
                            icon: Icons.send_rounded,
                            text: 'Submitted ${fmtDateTime(latest['submitted_at'])}',
                            color: CP.blue,
                            soft: CP.blueSoft),
                    ]),
                  ]),
                ),
              ),
              const SectionTitle('Submission'),
              if (latest.isEmpty)
                const SoftCard(child: Text('Nothing has been submitted yet.'))
              else
                SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (str(latest['title']).isNotEmpty)
                      Text(str(latest['title']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (str(latest['body']).isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SelectableText(str(latest['body']), style: const TextStyle(height: 1.55)),
                    ],
                    if (str(latest['notes']).isNotEmpty) ...[
                      const Divider(height: 24),
                      const Text('Notes to reviewer', style: TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(str(latest['notes']), style: const TextStyle(height: 1.45)),
                    ],
                    if (str(latest['sources']).isNotEmpty) ...[
                      const Divider(height: 24),
                      const Text('Sources and attribution', style: TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(str(latest['sources']), style: const TextStyle(height: 1.45)),
                    ],
                    const Divider(height: 24),
                    Row(children: [
                      Icon(latest['originality_declared'] == true ? Icons.check_circle_rounded : Icons.cancel_rounded,
                          color: latest['originality_declared'] == true ? AppColors.primary : CP.rose, size: 18),
                      const SizedBox(width: 6),
                      const Expanded(child: Text('Originality declared', style: TextStyle(fontWeight: FontWeight.w700))),
                      Icon(latest['licence_confirmed'] == true ? Icons.check_circle_rounded : Icons.cancel_rounded,
                          color: latest['licence_confirmed'] == true ? AppColors.primary : CP.rose, size: 18),
                      const SizedBox(width: 6),
                      const Text('Licence confirmed', style: TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                    if (str(latest['originality_statement']).isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text('"${str(latest['originality_statement'])}"', style: const TextStyle(fontStyle: FontStyle.italic, height: 1.4)),
                    ],
                  ]),
                ),
              if (latestFiles.isNotEmpty) ...[
                const SectionTitle('Files'),
                for (final f in latestFiles)
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: _FilePreview(repo: repo, file: f)),
              ],
              if (reviews.isNotEmpty) ...[
                const SectionTitle('Earlier reviews'),
                for (final r in reviews)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SoftCard(
                      padding: const EdgeInsets.all(14),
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
                        if (str(r['reason']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(str(r['reason']))),
                        if (str(r['originality_assessment']) != 'not_assessed')
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('Originality: ${titleCase(str(r['originality_assessment']))}',
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                          ),
                      ]),
                    ),
                  ),
              ],
              if (!reviewable)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: SoftCard(
                    color: AppColors.surfaceGreen,
                    border: false,
                    child: Text('This deliverable is not waiting for review.', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                )
              else ...[
                const SectionTitle('Your decision'),
                if (status != 'under_review')
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: BigButton(
                      label: 'Claim this review',
                      tonal: true,
                      icon: Icons.pan_tool_alt_rounded,
                      onPressed: () async {
                        final done = await runAction(context, () => repo.startReview(widget.id), success: 'You are reviewing this work');
                        if (done) _refresh();
                      },
                    ),
                  ),
                SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final e in options.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: _decision == e.key,
                          showCheckmark: false,
                          selectedColor: e.key == 'reject' ? CP.rose : (e.key == 'approve' ? AppColors.primary : CP.amber),
                          labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _decision == e.key ? Colors.white : AppColors.textPrimary),
                          onSelected: (_) => setState(() => _decision = e.key),
                        ),
                    ]),
                    if (!canRevise)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('The revision limit has been reached. Approve or reject this work.',
                            style: TextStyle(fontSize: 12.5, color: CP.rose)),
                      ),
                    const SizedBox(height: 16),
                    const Text('Originality check', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final e in const {'original': 'Original', 'minor_concerns': 'Minor concerns', 'major_concerns': 'Major concerns'}.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: _originality == e.key,
                          showCheckmark: false,
                          selectedColor: AppColors.primary,
                          labelStyle: TextStyle(fontWeight: FontWeight.w700, color: _originality == e.key ? Colors.white : AppColors.textPrimary),
                          onSelected: (_) => setState(() => _originality = e.key),
                        ),
                    ]),
                    const SizedBox(height: 4),
                    SwitchListTile(
                      value: _flag,
                      contentPadding: EdgeInsets.zero,
                      activeColor: CP.rose,
                      title: const Text('Flag suspected copying', style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: const Text('Opens an originality case. Approval is blocked until it is resolved.'),
                      onChanged: (v) => setState(() => _flag = v),
                    ),
                    const SizedBox(height: 8),
                    CField(
                      controller: _reason,
                      label: needsReason ? 'Feedback for the creator (required)' : 'Feedback for the creator (optional)',
                      minLines: 3,
                      maxLines: 6,
                      onChanged: (_) => setState(() {}),
                    ),
                    CField(controller: _note, label: 'Internal originality note (optional)', minLines: 2, maxLines: 4),
                    BigButton(
                      label: _decision == 'approve'
                          ? 'Approve work'
                          : _decision == 'reject'
                              ? 'Reject work'
                              : _decision == 'request_revision'
                                  ? 'Send revision request'
                                  : 'Choose a decision',
                      danger: _decision == 'reject',
                      icon: Icons.gavel_rounded,
                      loading: _busy,
                      onPressed: !ok
                          ? null
                          : () async {
                              setState(() => _busy = true);
                              final done = await runAction(
                                  context,
                                  () => repo.reviewDeliverable(
                                        deliverableId: widget.id,
                                        decision: _decision,
                                        reason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
                                        originality: _originality.isEmpty ? 'not_assessed' : _originality,
                                        originalityNote: _note.text.trim().isEmpty ? null : _note.text.trim(),
                                        plagiarismFlag: _flag,
                                      ),
                                  success: 'Review recorded');
                              if (mounted) setState(() => _busy = false);
                              if (done) {
                                _refresh();
                                if (mounted) context.pop();
                              }
                            },
                    ),
                  ]),
                ),
              ],
              if (status == 'approved' && isAdmin) ...[
                const SizedBox(height: 16),
                BigButton(
                  label: 'Publish this work',
                  icon: Icons.public_rounded,
                  onPressed: () => _publishSheet(context, ref, widget.id, _refresh),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

void _publishSheet(BuildContext context, WidgetRef ref, String id, VoidCallback refresh) {
  final repo = ref.read(creatorRepositoryProvider);
  final channel = TextEditingController(text: 'CONNECT announcements');
  final reference = TextEditingController();
  var busy = false;
  showFormSheet<void>(context, title: 'Publish approved work', builder: (ctx) {
    return StatefulBuilder(builder: (ctx, setState) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Records where the work was published. The creator is notified.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 14),
        CField(controller: channel, label: 'Where was it published?', onChanged: (_) => setState(() {})),
        CField(controller: reference, label: 'Link or reference (optional)'),
        BigButton(
          label: 'Mark as published',
          loading: busy,
          onPressed: channel.text.trim().length < 2
              ? null
              : () async {
                  setState(() => busy = true);
                  final ok = await runAction(
                      ctx, () => repo.publish(id, channel: channel.text.trim(), reference: reference.text.trim().isEmpty ? null : reference.text.trim()),
                      success: 'Published');
                  if (ctx.mounted) setState(() => busy = false);
                  if (ok) {
                    refresh();
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                },
        ),
      ]);
    });
  });
}

class _FilePreview extends StatelessWidget {
  const _FilePreview({required this.repo, required this.file});
  final CreatorRepository repo;
  final Map<String, dynamic> file;

  @override
  Widget build(BuildContext context) {
    final isImage = str(file['mime_type']).startsWith('image/');
    if (!isImage) {
      return SoftCard(
        onTap: () => openCreatorFile(context, repo, str(file['path'])),
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          const Icon(Icons.picture_as_pdf_rounded, color: CP.rose, size: 30),
          const SizedBox(width: 12),
          Expanded(child: Text(str(file['original_name'], 'Document'), style: const TextStyle(fontWeight: FontWeight.w700))),
          const Icon(Icons.open_in_new_rounded, size: 18),
        ]),
      );
    }
    return SoftCard(
      padding: EdgeInsets.zero,
      onTap: () => openCreatorFile(context, repo, str(file['path'])),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: FutureBuilder<String>(
          future: repo.signedFileUrl(str(file['path'])),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Skeleton(height: 220, radius: 20);
            if (!snap.hasData) {
              return const SizedBox(height: 120, child: Center(child: Text('Preview unavailable. Tap to open.')));
            }
            return Image.network(
              snap.data!,
              height: 240,
              width: double.infinity,
              fit: BoxFit.cover,
              loadingBuilder: (c, child, p) => p == null ? child : const Skeleton(height: 240, radius: 20),
              errorBuilder: (c, e, s) => const SizedBox(height: 120, child: Center(child: Text('Preview unavailable. Tap to open.'))),
            );
          },
        ),
      ),
    );
  }
}

// ===================================================== new assignment form
class AdminAssignmentFormScreen extends ConsumerStatefulWidget {
  const AdminAssignmentFormScreen({super.key});
  @override
  ConsumerState<AdminAssignmentFormScreen> createState() => _AdminAssignmentFormScreenState();
}

class _AdminAssignmentFormScreenState extends ConsumerState<AdminAssignmentFormScreen> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _sub = TextEditingController();
  final _instr = TextEditingController();
  final _refs = TextEditingController();
  final _campaign = TextEditingController();
  String _category = 'graphic';
  String _priority = 'normal';
  int _per = 1;
  int _rounds = 2;
  late DateTime _deadline = () {
    final d = DateTime.now().add(const Duration(days: 3));
    return DateTime(d.year, d.month, d.day, 18);
  }();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_title, _desc, _sub, _instr, _refs, _campaign]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = _title.text.trim().length >= 3 && _desc.text.trim().length >= 10;
    return Scaffold(
      appBar: AppBar(title: const Text('New assignment')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        const Text('What kind of content?', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Row(children: [
          for (final e in const {'graphic': 'Graphic', 'written': 'Written', 'infographic': 'Infographic'}.entries)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SoftCard(
                  onTap: () => setState(() => _category = e.key),
                  color: _category == e.key ? tint(categoryColor(e.key), 0.12) : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Column(children: [
                    Icon(categoryIcon(e.key), color: categoryColor(e.key)),
                    const SizedBox(height: 6),
                    Text(e.value, style: TextStyle(fontWeight: FontWeight.w800, color: _category == e.key ? categoryColor(e.key) : AppColors.textPrimary)),
                  ]),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 18),
        CField(controller: _title, label: 'Title', maxLength: 120, onChanged: (_) => setState(() {})),
        CField(controller: _desc, label: 'What should the creator make?', minLines: 3, maxLines: 6, onChanged: (_) => setState(() {})),
        CField(controller: _sub, label: 'Format, e.g. event flyer, study guide (optional)'),
        CField(controller: _instr, label: 'Detailed instructions (optional)', minLines: 3, maxLines: 8),
        CField(controller: _refs, label: 'Reference notes or links (optional)', minLines: 2, maxLines: 5),
        CField(controller: _campaign, label: 'Campaign name (optional, groups results)'),
        const Text('Priority', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ChipRow(
          options: const {'low': 'Low', 'normal': 'Normal', 'high': 'High', 'urgent': 'Urgent'},
          selected: _priority,
          onSelected: (v) => setState(() => _priority = v),
        ),
        const SizedBox(height: 14),
        SoftCard(
          child: Column(children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_rounded, color: AppColors.primary),
              title: const Text('Deadline', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(fmtDateTime(_deadline.toIso8601String())),
              trailing: const Icon(Icons.edit_calendar_rounded),
              onTap: () async {
                final d = await showDatePicker(
                    context: context, initialDate: _deadline, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                if (d == null || !context.mounted) return;
                final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_deadline));
                setState(() => _deadline = DateTime(d.year, d.month, d.day, t?.hour ?? 18, t?.minute ?? 0));
              },
            ),
            Row(children: [
              const Expanded(child: Text('Deliverables per creator', style: TextStyle(fontWeight: FontWeight.w700))),
              IconButton(onPressed: _per > 1 ? () => setState(() => _per--) : null, icon: const Icon(Icons.remove_circle_outline_rounded)),
              Text('$_per', style: const TextStyle(fontWeight: FontWeight.w800)),
              IconButton(onPressed: _per < 10 ? () => setState(() => _per++) : null, icon: const Icon(Icons.add_circle_outline_rounded)),
            ]),
            Row(children: [
              const Expanded(child: Text('Revision rounds allowed', style: TextStyle(fontWeight: FontWeight.w700))),
              IconButton(onPressed: _rounds > 0 ? () => setState(() => _rounds--) : null, icon: const Icon(Icons.remove_circle_outline_rounded)),
              Text('$_rounds', style: const TextStyle(fontWeight: FontWeight.w800)),
              IconButton(onPressed: _rounds < 5 ? () => setState(() => _rounds++) : null, icon: const Icon(Icons.add_circle_outline_rounded)),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        BigButton(
          label: 'Create assignment',
          icon: Icons.add_task_rounded,
          loading: _busy,
          onPressed: !ok
              ? null
              : () async {
                  setState(() => _busy = true);
                  final repo = ref.read(creatorRepositoryProvider);
                  String? newId;
                  final done = await runAction(context, () async {
                    newId = await repo.createAssignment(
                      title: _title.text.trim(),
                      description: _desc.text.trim(),
                      category: _category,
                      subtype: _sub.text.trim().isEmpty ? null : _sub.text.trim(),
                      instructions: _instr.text.trim().isEmpty ? null : _instr.text.trim(),
                      referenceNotes: _refs.text.trim().isEmpty ? null : _refs.text.trim(),
                      priority: _priority,
                      deadline: _deadline,
                      perCreator: _per,
                      revisionRounds: _rounds,
                      campaign: _campaign.text.trim().isEmpty ? null : _campaign.text.trim(),
                    );
                  }, success: 'Assignment created. Add creators, then open it.');
                  if (mounted) setState(() => _busy = false);
                  if (done && newId != null) {
                    ref.invalidate(creatorAdminAssignmentsProvider);
                    if (mounted) context.pushReplacement('/creator-admin/assignment/$newId');
                  }
                },
        ),
      ]),
    );
  }
}

// ====================================================== assignment detail
class AdminAssignmentDetailScreen extends ConsumerWidget {
  const AdminAssignmentDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorAssignmentDetailProvider(id));
    final repo = ref.read(creatorRepositoryProvider);

    void refresh() {
      ref.invalidate(creatorAssignmentDetailProvider(id));
      ref.invalidate(creatorAdminAssignmentsProvider);
      ref.invalidate(creatorReviewQueueProvider);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Assignment')),
      body: AsyncView<Map<String, dynamic>>(
        value: async,
        onRetry: () => ref.invalidate(creatorAssignmentDetailProvider(id)),
        builder: (d) {
          final a = asMap(d['assignment']);
          if (a.isEmpty) {
            return const EmptyPanel(icon: Icons.search_off_rounded, title: 'Not found', message: 'This assignment is not available.');
          }
          final assignees = asList(d['assignees']);
          final deliverables = asList(d['deliverables']);
          final status = str(a['status']);
          final cat = str(a['category']);
          final live = assignees.where((x) => str(x['status']) != 'removed').toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              FadeSlide(
                child: SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(color: tint(categoryColor(cat), 0.12), borderRadius: BorderRadius.circular(15)),
                        child: Icon(categoryIcon(cat), color: categoryColor(cat)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(str(a['title']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
                      StatusPill(status, dense: true),
                    ]),
                    const SizedBox(height: 10),
                    Text(str(a['description']), style: const TextStyle(height: 1.45)),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      InfoPill(icon: Icons.schedule_rounded, text: fmtDateTime(a['deadline'])),
                      InfoPill(icon: Icons.layers_rounded, text: '${numOf(a['deliverables_per_creator']).toInt()} each', color: CP.blue, soft: CP.blueSoft),
                      InfoPill(icon: Icons.replay_rounded, text: '${numOf(a['revision_rounds']).toInt()} revisions', color: CP.amber, soft: CP.amberSoft),
                      if (str(a['campaign_label']).isNotEmpty)
                        InfoPill(icon: Icons.campaign_rounded, text: str(a['campaign_label']), color: CP.violet, soft: CP.violetSoft),
                    ]),
                  ]),
                ),
              ),
              SectionTitle('Creators (${live.length})', action: status == 'draft' || status == 'open' ? 'Add creator' : null, onAction: () => _addCreatorSheet(context, ref, id, refresh)),
              if (live.isEmpty)
                const SoftCard(child: Text('No creators assigned yet. Add at least one before opening the assignment.'))
              else
                for (final x in live)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SoftCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        InitialsAvatar(_assigneeName(x), size: 42),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(_assigneeName(x), style: const TextStyle(fontWeight: FontWeight.w800)),
                            if (str(x['status']) == 'declined' && str(x['decline_reason']).isNotEmpty)
                              Text('Declined: ${str(x['decline_reason'])}', style: const TextStyle(fontSize: 12.5, color: CP.rose)),
                          ]),
                        ),
                        StatusPill(str(x['status']), dense: true),
                        IconButton(
                          tooltip: 'Remove (no penalty to the creator)',
                          icon: const Icon(Icons.person_remove_rounded, color: CP.rose),
                          onPressed: () async {
                            final r = await showReasonSheet(context,
                                title: 'Remove this creator?',
                                message: 'Unfinished deliverables are cancelled and will not count against them.',
                                confirmLabel: 'Remove',
                                danger: true);
                            if (r == null || !context.mounted) return;
                            final ok = await runAction(context, () => repo.removeAssignee(str(x['id']), r), success: 'Creator removed');
                            if (ok) refresh();
                          },
                        ),
                      ]),
                    ),
                  ),
              if (deliverables.isNotEmpty) ...[
                const SectionTitle('Deliverables'),
                for (final dl in deliverables)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SoftCard(
                      onTap: ['submitted', 'resubmitted', 'under_review', 'approved'].contains(str(dl['status']))
                          ? () => context.push('/creator-admin/review/${str(dl['id'])}')
                          : null,
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Expanded(child: Text('Deliverable ${numOf(dl['seq']).toInt()}', style: const TextStyle(fontWeight: FontWeight.w700))),
                        Text('${numOf(dl['revision_count']).toInt()}/${numOf(dl['max_revisions']).toInt()} rev.',
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                        const SizedBox(width: 10),
                        StatusPill(str(dl['status']), dense: true),
                      ]),
                    ),
                  ),
              ],
              const SizedBox(height: 18),
              if (status == 'draft')
                BigButton(
                  label: 'Open assignment',
                  icon: Icons.rocket_launch_rounded,
                  onPressed: live.isEmpty
                      ? null
                      : () async {
                          final yes = await confirmDialog(context,
                              title: 'Open this assignment?',
                              message: 'Creators are notified and deliverable slots are created against their monthly targets.',
                              confirmLabel: 'Open');
                          if (!yes || !context.mounted) return;
                          final ok = await runAction(context, () => repo.openAssignment(id), success: 'Assignment opened');
                          if (ok) refresh();
                        },
                ),
              if (status == 'open') ...[
                BigButton(
                  label: 'Close assignment',
                  tonal: true,
                  icon: Icons.lock_rounded,
                  onPressed: () async {
                    final ok = await runAction(context, () => repo.closeAssignment(id), success: 'Assignment closed');
                    if (ok) refresh();
                  },
                ),
              ],
              if (status == 'draft' || status == 'open') ...[
                const SizedBox(height: 10),
                BigButton(
                  label: 'Cancel assignment',
                  danger: true,
                  icon: Icons.cancel_rounded,
                  onPressed: () async {
                    final r = await showReasonSheet(context,
                        title: 'Cancel this assignment?',
                        message: 'Nothing will count against the creators.',
                        confirmLabel: 'Cancel assignment',
                        danger: true);
                    if (r == null || !context.mounted) return;
                    final ok = await runAction(context, () => repo.cancelAssignment(id, r), success: 'Assignment cancelled');
                    if (ok) refresh();
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

String _assigneeName(Map<String, dynamic> x) {
  final creator = asMap(x['creator']);
  final prof = asMap(creator['connect_profiles']);
  final n = str(prof['full_name']);
  return n.isEmpty ? 'Creator' : n;
}

void _addCreatorSheet(BuildContext context, WidgetRef ref, String assignmentId, VoidCallback refresh) {
  final repo = ref.read(creatorRepositoryProvider);
  showFormSheet<void>(context, title: 'Add a creator', builder: (ctx) {
    return Consumer(builder: (ctx, ref2, _) {
      final async = ref2.watch(creatorAdminListProvider('active'));
      return async.when(
        loading: () => const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
        error: (e, _) => Text(creatorErrorMessage(e)),
        data: (list) {
          if (list.isEmpty) return const Text('There are no active creators yet.');
          return Column(children: [
            for (final c in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: InitialsAvatar(str(c['name'], '?'), size: 40),
                title: Text(str(c['name'], 'Creator'), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(str(c['level'])),
                trailing: const Icon(Icons.add_circle_rounded, color: AppColors.primary),
                onTap: () async {
                  final ok = await runAction(ctx, () => repo.addAssignee(assignmentId, str(c['id'])), success: 'Creator added');
                  if (ok) {
                    refresh();
                    if (ctx.mounted) Navigator.pop(ctx);
                  }
                },
              ),
          ]);
        },
      );
    });
  });
}
