import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../data/academics_models.dart';
import '../data/academics_repository.dart';

class CgpaScreen extends ConsumerWidget {
  const CgpaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(myCoursesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('CGPA Calculator')),
      body: courses.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(myCoursesProvider),
        ),
        data: (list) {
          final overall = computeGpa(list);
          if (overall == null) {
            return EmptyState(
              icon: Icons.calculate_rounded,
              title: 'No graded courses yet',
              message: list.isEmpty
                  ? 'Add your courses with their credit units and grades to calculate your GPA and CGPA.'
                  : 'You have courses but no grades yet. Open a course and pick its grade.',
              actionLabel: list.isEmpty ? 'Add courses' : 'Open my courses',
              onAction: () => context.push('/academics/courses'),
            );
          }
          final groups = <String, List<Course>>{};
          for (final c in list) {
            groups.putIfAbsent(c.groupKey, () => []).add(c);
          }
          final ungraded = list.where((c) => c.grade == null).length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              AppCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    SizedBox(
                      width: 150,
                      height: 150,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 150,
                            height: 150,
                            child: CircularProgressIndicator(
                              value: _ratio(overall.gpa),
                              strokeWidth: 12,
                              backgroundColor: AppColors.surfaceGreen,
                              color: AppColors.primary,
                              strokeCap: StrokeCap.round,
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(overall.gpa.toStringAsFixed(2),
                                  style: const TextStyle(
                                      fontSize: 36, fontWeight: FontWeight.w800)),
                              const Text('CGPA',
                                  style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(degreeClass(overall.gpa),
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark)),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _Stat(label: 'Graded', value: '${overall.gradedCourses}'),
                        _Stat(label: 'Units', value: '${overall.units}'),
                        _Stat(label: 'Ungraded', value: '$ungraded'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Text('Semester breakdown',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              for (final g in groups.values) ...[
                _SemesterRow(courses: g),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 6),
              SecondaryButton(
                label: 'Manage courses and grades',
                onPressed: () => context.push('/academics/courses'),
              ),
              const SizedBox(height: 14),
              const Text(
                'Scale used: A = 5, B = 4, C = 3, D = 2, E = 1, F = 0. '
                'Only graded courses count.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
            ],
          );
        },
      ),
    );
  }
}

double _ratio(double gpa) {
  final v = gpa / Grading.maxPoint;
  if (v > 1.0) return 1.0;
  if (v < 0.0) return 0.0;
  return v;
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text(label,
              style: const TextStyle(
                  fontSize: 12.5, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

class _SemesterRow extends StatelessWidget {
  const _SemesterRow({required this.courses});

  final List<Course> courses;

  @override
  Widget build(BuildContext context) {
    final gpa = computeGpa(courses);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(courses.first.groupLabel,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${courses.length} courses',
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Text(
            gpa == null ? 'No grades' : 'GPA ${gpa.gpa.toStringAsFixed(2)}',
            style: TextStyle(
                fontWeight: FontWeight.w800,
                color: gpa == null
                    ? AppColors.textSecondary
                    : AppColors.primaryDark),
          ),
        ],
      ),
    );
  }
}
