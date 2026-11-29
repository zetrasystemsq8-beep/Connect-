import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/pick_tile.dart';
import '../../auth/presentation/error_banner.dart';
import '../data/academics_models.dart';
import '../data/academics_repository.dart';

class AssignmentsScreen extends ConsumerWidget {
  const AssignmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(assignmentsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Assignments')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/academics/assignments/form'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: items.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(assignmentsProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.assignment_rounded,
              title: 'No assignments yet',
              message: 'Add assignments with their due dates so you never miss a deadline.',
              actionLabel: 'Add an assignment',
              onAction: () => context.push('/academics/assignments/form'),
            );
          }
          final pending = list.where((a) => !a.isDone).toList();
          final done = list.where((a) => a.isDone).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              if (pending.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Nothing pending. Well done!',
                      style: TextStyle(color: AppColors.textSecondary)),
                ),
              for (final a in pending) ...[
                _AssignmentTile(item: a),
                const SizedBox(height: 10),
              ],
              if (done.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('Completed (${done.length})',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                for (final a in done) ...[
                  _AssignmentTile(item: a),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _AssignmentTile extends ConsumerWidget {
  const _AssignmentTile({required this.item});

  final Assignment item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overdue = item.isOverdue;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(6, 8, 14, 8),
      onTap: () => context.push('/academics/assignments/form', extra: item),
      child: Row(
        children: [
          Checkbox(
            value: item.isDone,
            activeColor: AppColors.primary,
            onChanged: (v) async {
              final messenger = ScaffoldMessenger.of(context);
              try {
                await ref
                    .read(academicsRepositoryProvider)
                    .setAssignmentDone(item.id!, v ?? false);
                ref.invalidate(assignmentsProvider);
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
              }
            },
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    decoration: item.isDone ? TextDecoration.lineThrough : null,
                    color: item.isDone ? AppColors.textSecondary : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (item.courseCode != null) item.courseCode!,
                    overdue ? 'Overdue · ${formatDateTime(item.dueAt)}' : 'Due ${formatDateTime(item.dueAt)}',
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: overdue ? AppColors.error : AppColors.textSecondary,
                    fontWeight: overdue ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ form

class AssignmentFormScreen extends ConsumerStatefulWidget {
  const AssignmentFormScreen({super.key, this.assignment});

  final Assignment? assignment;

  @override
  ConsumerState<AssignmentFormScreen> createState() => _AssignmentFormState();
}

class _AssignmentFormState extends ConsumerState<AssignmentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _code;
  late final TextEditingController _notes;
  DateTime? _date;
  TimeOfDay _time = const TimeOfDay(hour: 23, minute: 59);
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final a = widget.assignment;
    _title = TextEditingController(text: a?.title ?? '');
    _code = TextEditingController(text: a?.courseCode ?? '');
    _notes = TextEditingController(text: a?.notes ?? '');
    if (a != null) {
      _date = DateTime(a.dueAt.year, a.dueAt.month, a.dueAt.day);
      _time = TimeOfDay.fromDateTime(a.dueAt);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _code.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null) setState(() => _time = t);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_date == null) {
      setState(() => _error = 'Choose the due date.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final due = DateTime(_date!.year, _date!.month, _date!.day, _time.hour, _time.minute);
      await ref.read(academicsRepositoryProvider).saveAssignment(
            Assignment(
              id: widget.assignment?.id,
              title: _title.text,
              courseCode: _code.text,
              dueAt: due,
              notes: _notes.text,
            ),
          );
      ref.invalidate(assignmentsProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    try {
      await ref
          .read(academicsRepositoryProvider)
          .deleteAssignment(widget.assignment!.id!);
      ref.invalidate(assignmentsProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.assignment != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit assignment' : 'Add assignment'),
        actions: [
          if (editing)
            IconButton(
              tooltip: 'Delete assignment',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _delete,
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                AppTextField(
                  controller: _title,
                  label: 'Assignment title',
                  icon: Icons.assignment_outlined,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) => Validators.required(v, 'Title'),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _code,
                  label: 'Course code (optional)',
                  icon: Icons.tag_rounded,
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: PickTile(
                        label: 'Due date',
                        icon: Icons.event_outlined,
                        value: _date == null ? null : formatDate(_date!),
                        onTap: _pickDate,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: PickTile(
                        label: 'Time',
                        icon: Icons.schedule_rounded,
                        value: formatTime(_time),
                        onTap: _pickTime,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _notes,
                  label: 'Notes (optional)',
                  icon: Icons.notes_rounded,
                  textInputAction: TextInputAction.done,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 24),
                PrimaryButton(
                  label: editing ? 'Save changes' : 'Add assignment',
                  loading: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
