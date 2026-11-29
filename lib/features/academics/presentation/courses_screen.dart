import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/picker_field.dart';
import '../../auth/presentation/error_banner.dart';
import '../../lookups/lookup_item.dart';
import '../../profile/data/profile_repository.dart';
import '../data/academics_models.dart';
import '../data/academics_repository.dart';

class CoursesScreen extends ConsumerWidget {
  const CoursesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(myCoursesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My Courses')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/academics/courses/form'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add course'),
      ),
      body: courses.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(myCoursesProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.menu_book_rounded,
              title: 'No courses yet',
              message:
                  'Add the courses you are taking. They power your CGPA and your course communities.',
              actionLabel: 'Add a course',
              onAction: () => context.push('/academics/courses/form'),
            );
          }
          final groups = <String, List<Course>>{};
          for (final c in list) {
            groups.putIfAbsent(c.groupKey, () => []).add(c);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              for (final g in groups.values) ...[
                _GroupHeader(courses: g),
                const SizedBox(height: 8),
                for (final c in g) ...[
                  _CourseTile(course: c),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 10),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.courses});

  final List<Course> courses;

  @override
  Widget build(BuildContext context) {
    final gpa = computeGpa(courses);
    return Row(
      children: [
        Expanded(
          child: Text(courses.first.groupLabel,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
        if (gpa != null)
          Text('GPA ${gpa.gpa.toStringAsFixed(2)}',
              style: const TextStyle(
                  color: AppColors.primaryDark, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.course});

  final Course course;

  @override
  Widget build(BuildContext context) {
    final sub = [
      '${course.units} unit${course.units == 1 ? '' : 's'}',
      if (course.lecturer != null) course.lecturer!,
    ].join(' · ');
    return AppCard(
      onTap: () => context.push('/academics/courses/form', extra: course),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(course.code,
                    style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark)),
                const SizedBox(height: 2),
                Text(course.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(sub,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: course.grade == null
                  ? AppColors.background
                  : AppColors.surfaceGreen,
              shape: BoxShape.circle,
            ),
            child: Text(
              course.grade ?? '-',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: course.grade == null
                      ? AppColors.textSecondary
                      : AppColors.primaryDark),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ form

class CourseFormScreen extends ConsumerStatefulWidget {
  const CourseFormScreen({super.key, this.course});

  final Course? course;

  @override
  ConsumerState<CourseFormScreen> createState() => _CourseFormScreenState();
}

class _CourseFormScreenState extends ConsumerState<CourseFormScreen> {
  static final _unitOptions = List.generate(
    8,
    (i) => LookupItem(id: '${i + 1}', name: '${i + 1} unit${i == 0 ? '' : 's'}'),
  );
  static const _semesterOptions = [
    LookupItem(id: 'first', name: 'First semester'),
    LookupItem(id: 'second', name: 'Second semester'),
  ];
  static final _gradeOptions = [
    const LookupItem(id: '-', name: 'Not graded yet'),
    for (final g in Grading.grades)
      LookupItem(id: g, name: '$g (${Grading.points(g)} points)'),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _code;
  late final TextEditingController _title;
  late final TextEditingController _lecturer;
  late final TextEditingController _session;
  String? _units;
  String? _semester;
  String? _grade;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = widget.course;
    _code = TextEditingController(text: c?.code ?? '');
    _title = TextEditingController(text: c?.title ?? '');
    _lecturer = TextEditingController(text: c?.lecturer ?? '');
    _session = TextEditingController(
      text: c?.session ?? ref.read(profileProvider).valueOrNull?.academicSession ?? '',
    );
    _units = c?.units.toString();
    _semester = c?.semester;
    _grade = c?.grade ?? '-';
  }

  @override
  void dispose() {
    _code.dispose();
    _title.dispose();
    _lecturer.dispose();
    _session.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(academicsRepositoryProvider).saveCourse(
            Course(
              id: widget.course?.id,
              code: _code.text,
              title: _title.text,
              units: int.parse(_units!),
              semester: _semester!,
              session: _session.text,
              lecturer: _lecturer.text.trim().isEmpty ? null : _lecturer.text.trim(),
              grade: (_grade == null || _grade == '-') ? null : _grade,
            ),
          );
      ref.invalidate(myCoursesProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this course?'),
        content: const Text('It will also be removed from your CGPA.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Delete',
                  style: TextStyle(color: AppColors.error))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(academicsRepositoryProvider).deleteCourse(widget.course!.id!);
      ref.invalidate(myCoursesProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.course != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit course' : 'Add course'),
        actions: [
          if (editing)
            IconButton(
              tooltip: 'Delete course',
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
                  controller: _code,
                  label: 'Course code',
                  hint: 'As written on your course list',
                  icon: Icons.tag_rounded,
                  textCapitalization: TextCapitalization.characters,
                  validator: (v) {
                    final e = Validators.required(v, 'Course code');
                    if (e != null) return e;
                    final n = v!.trim().length;
                    return (n < 2 || n > 20) ? 'Enter a valid course code' : null;
                  },
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _title,
                  label: 'Course title',
                  icon: Icons.menu_book_outlined,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) => Validators.required(v, 'Course title'),
                ),
                const SizedBox(height: 14),
                PickerField(
                  label: 'Credit units',
                  icon: Icons.numbers_rounded,
                  options: _unitOptions,
                  initialId: _units,
                  validator: (v) => v == null ? 'Select the credit units' : null,
                  onChanged: (id) => _units = id,
                ),
                const SizedBox(height: 14),
                PickerField(
                  label: 'Semester',
                  icon: Icons.event_note_outlined,
                  options: _semesterOptions,
                  initialId: _semester,
                  validator: (v) => v == null ? 'Select the semester' : null,
                  onChanged: (id) => _semester = id,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _session,
                  label: 'Academic session',
                  hint: 'Format: 2025/2026',
                  icon: Icons.event_outlined,
                  validator: Validators.session,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _lecturer,
                  label: 'Lecturer (optional)',
                  icon: Icons.person_outline_rounded,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 14),
                PickerField(
                  label: 'Grade (optional)',
                  icon: Icons.grade_outlined,
                  options: _gradeOptions,
                  initialId: _grade,
                  onChanged: (id) => _grade = id,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 24),
                PrimaryButton(
                  label: editing ? 'Save changes' : 'Add course',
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
