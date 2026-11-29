import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_card.dart';
import '../data/academics_models.dart';
import '../data/academics_repository.dart';

class AcademicsScreen extends ConsumerWidget {
  const AcademicsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(myCoursesProvider).valueOrNull ?? const <Course>[];
    final assignments =
        ref.watch(assignmentsProvider).valueOrNull ?? const <Assignment>[];
    final timetable =
        ref.watch(timetableProvider).valueOrNull ?? const <TimetableEntry>[];
    final cgpa = computeGpa(courses);
    final pending = assignments.where((a) => !a.isDone).length;
    final today = DateTime.now().weekday;
    final todayCount = timetable.where((t) => t.day == today).length;

    final tiles = [
      _Tile(Icons.menu_book_rounded, 'My Courses',
          courses.isEmpty ? 'Add your courses' : '${courses.length} courses',
          '/academics/courses'),
      _Tile(Icons.quiz_rounded, 'Past Questions', 'By course and year',
          '/academics/library/past_questions'),
      _Tile(Icons.folder_copy_rounded, 'Study Materials', 'Notes and documents',
          '/academics/library/study_materials'),
      _Tile(Icons.calendar_month_rounded, 'Timetable',
          todayCount == 0 ? 'Weekly lectures' : '$todayCount classes today',
          '/academics/timetable'),
      _Tile(Icons.calculate_rounded, 'CGPA Calculator',
          cgpa == null ? 'Not started' : cgpa.gpa.toStringAsFixed(2),
          '/academics/cgpa'),
      _Tile(Icons.assignment_rounded, 'Assignments',
          pending == 0 ? 'Deadlines' : '$pending pending', '/academics/assignments'),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Academics')),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref.invalidate(myCoursesProvider);
          ref.invalidate(assignmentsProvider);
          ref.invalidate(timetableProvider);
          try {
            await ref.read(myCoursesProvider.future);
          } catch (_) {}
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _SummaryCard(cgpa: cgpa, courseCount: courses.length),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.15,
              children: [for (final t in tiles) _TileCard(tile: t)],
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile {
  const _Tile(this.icon, this.title, this.subtitle, this.route);

  final IconData icon;
  final String title;
  final String subtitle;
  final String route;
}

class _TileCard extends StatelessWidget {
  const _TileCard({required this.tile});

  final _Tile tile;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => context.push(tile.route),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: AppColors.surfaceGreen,
              shape: BoxShape.circle,
            ),
            child: Icon(tile.icon, color: AppColors.primary),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tile.title,
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(tile.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, color: AppColors.textSecondary)),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.cgpa, required this.courseCount});

  final GpaResult? cgpa;
  final int courseCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.primaryDark,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Cumulative GPA',
                    style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 13)),
                const SizedBox(height: 4),
                Text(
                  cgpa == null ? '--' : cgpa!.gpa.toStringAsFixed(2),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      height: 1.1),
                ),
                const SizedBox(height: 4),
                Text(
                  cgpa == null
                      ? (courseCount == 0
                          ? 'Add your courses and grades to see your CGPA.'
                          : 'Add grades to your courses to see your CGPA.')
                      : '${degreeClass(cgpa!.gpa)} · ${cgpa!.units} units',
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                ),
              ],
            ),
          ),
          const Icon(Icons.school_rounded, color: Color(0x66FFFFFF), size: 54),
        ],
      ),
    );
  }
}
