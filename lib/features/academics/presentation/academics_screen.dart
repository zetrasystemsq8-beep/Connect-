import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/design_kit.dart';
import '../../../core/widgets/section_header.dart';
import '../data/academics_models.dart';
import '../data/academics_repository.dart';

class AcademicsScreen extends ConsumerWidget {
  const AcademicsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courses = ref.watch(myCoursesProvider).valueOrNull ?? const <Course>[];
    final assignments = ref.watch(assignmentsProvider).valueOrNull ?? const <Assignment>[];
    final timetable = ref.watch(timetableProvider).valueOrNull ?? const <TimetableEntry>[];
    final cgpa = computeGpa(courses);
    final pending = assignments.where((a) => !a.isDone).length;
    final todayCount = timetable.where((t) => t.day == DateTime.now().weekday).length;

    void go(String route) => context.push(route);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        edgeOffset: 90,
        onRefresh: () async {
          ref.invalidate(myCoursesProvider);
          ref.invalidate(assignmentsProvider);
          ref.invalidate(timetableProvider);
          try {
            await ref.read(myCoursesProvider.future);
          } catch (_) {}
        },
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ScreenHero(
              title: 'Academics',
              subtitle: 'Your studies, organised',
              bottom: GlassCard(
                onTap: () => go('/academics/cgpa'),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Cumulative GPA', style: TextStyle(color: Color(0xDDFFFFFF), fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(cgpa == null ? '--' : cgpa.gpa.toStringAsFixed(2),
                          style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, height: 1.1)),
                      const SizedBox(height: 4),
                      Text(
                        cgpa == null
                            ? (courses.isEmpty ? 'Add your courses and grades to see your CGPA' : 'Add grades to see your CGPA')
                            : '${degreeClass(cgpa.gpa)}  ·  ${cgpa.units} units',
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 74,
                    height: 74,
                    child: Stack(alignment: Alignment.center, children: [
                      SizedBox(
                        width: 74,
                        height: 74,
                        child: CircularProgressIndicator(
                          value: cgpa == null ? 0 : (cgpa.gpa / 5).clamp(0.0, 1.0),
                          strokeWidth: 7,
                          strokeCap: StrokeCap.round,
                          backgroundColor: const Color(0x33FFFFFF),
                          valueColor: const AlwaysStoppedAnimation(AppColors.accent),
                        ),
                      ),
                      const Icon(Icons.school_rounded, color: Colors.white, size: 28),
                    ]),
                  ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: StatBlock(value: '${courses.length}', label: 'Courses', icon: Icons.menu_book_rounded, accent: Accent.blue)),
                  const SizedBox(width: 10),
                  Expanded(child: StatBlock(value: '$todayCount', label: 'Classes today', icon: Icons.calendar_month_rounded, accent: Accent.teal)),
                  const SizedBox(width: 10),
                  Expanded(child: StatBlock(value: '$pending', label: 'Pending', icon: Icons.assignment_rounded, accent: Accent.amber)),
                ]),
                const SizedBox(height: 22),
                const SectionHeader(title: 'Study tools', icon: Icons.auto_awesome_rounded),
                const SizedBox(height: 12),
                TileGrid(children: [
                  FeatureTile(
                    icon: Icons.menu_book_rounded,
                    title: 'My Courses',
                    subtitle: courses.isEmpty ? 'Add your courses' : '${courses.length} courses this session',
                    accent: Accent.blue,
                    onTap: () => go('/academics/courses'),
                  ),
                  FeatureTile(
                    icon: Icons.calendar_month_rounded,
                    title: 'Timetable',
                    subtitle: todayCount == 0 ? 'Weekly lectures' : '$todayCount classes today',
                    accent: Accent.teal,
                    badge: todayCount == 0 ? null : 'TODAY',
                    onTap: () => go('/academics/timetable'),
                  ),
                  FeatureTile(
                    icon: Icons.assignment_rounded,
                    title: 'Assignments',
                    subtitle: pending == 0 ? 'Track your deadlines' : '$pending pending',
                    accent: Accent.amber,
                    badge: pending == 0 ? null : '$pending',
                    onTap: () => go('/academics/assignments'),
                  ),
                  FeatureTile(
                    icon: Icons.calculate_rounded,
                    title: 'CGPA Calculator',
                    subtitle: cgpa == null ? 'Not started' : 'Current ${cgpa.gpa.toStringAsFixed(2)}',
                    accent: Accent.pink,
                    onTap: () => go('/academics/cgpa'),
                  ),
                ]),
                const SizedBox(height: 22),
                const SectionHeader(title: 'Library', icon: Icons.local_library_rounded),
                const SizedBox(height: 12),
                TileGrid(children: [
                  FeatureTile(
                    icon: Icons.quiz_rounded,
                    title: 'Past Questions',
                    subtitle: 'By course and year',
                    accent: Accent.purple,
                    onTap: () => go('/academics/library/past_questions'),
                  ),
                  FeatureTile(
                    icon: Icons.folder_copy_rounded,
                    title: 'Study Materials',
                    subtitle: 'Notes and documents',
                    accent: Accent.orange,
                    onTap: () => go('/academics/library/study_materials'),
                  ),
                ]),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
