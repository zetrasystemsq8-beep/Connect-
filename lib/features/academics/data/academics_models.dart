import 'package:flutter/material.dart' show TimeOfDay;

import '../../../core/utils/format.dart';

/// Nigerian 5-point scale. Change [points] here if OAUSTECH uses another scale.
class Grading {
  static const grades = ['A', 'B', 'C', 'D', 'E', 'F'];
  static const maxPoint = 5.0;
  static const _points = {'A': 5, 'B': 4, 'C': 3, 'D': 2, 'E': 1, 'F': 0};

  static int points(String grade) => _points[grade] ?? 0;
}

class Course {
  const Course({
    this.id,
    required this.code,
    required this.title,
    required this.units,
    required this.semester,
    required this.session,
    this.lecturer,
    this.grade,
  });

  final String? id;
  final String code;
  final String title;
  final int units;
  final String semester; // 'first' | 'second'
  final String session; // e.g. 2025/2026
  final String? lecturer;
  final String? grade; // A..F or null

  String get semesterLabel =>
      semester == 'first' ? 'First semester' : 'Second semester';
  String get groupKey => '$session|$semester';
  String get groupLabel => '$session · $semesterLabel';

  factory Course.fromMap(Map<String, dynamic> m) => Course(
        id: m['id'] as String,
        code: m['code'] as String,
        title: m['title'] as String,
        units: (m['units'] as num).toInt(),
        semester: m['semester'] as String,
        session: m['session'] as String,
        lecturer: m['lecturer'] as String?,
        grade: m['grade'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'code': normalizeCode(code),
        'title': title.trim(),
        'units': units,
        'semester': semester,
        'session': session.trim(),
        'lecturer': lecturer,
        'grade': grade,
      };
}

class GpaResult {
  const GpaResult({
    required this.gpa,
    required this.units,
    required this.gradedCourses,
  });

  final double gpa;
  final int units;
  final int gradedCourses;
}

/// Weighted GPA over graded courses only. Returns null if nothing is graded.
GpaResult? computeGpa(Iterable<Course> courses) {
  var points = 0;
  var units = 0;
  var graded = 0;
  for (final c in courses) {
    final g = c.grade;
    if (g == null) continue;
    points += Grading.points(g) * c.units;
    units += c.units;
    graded++;
  }
  if (units == 0) return null;
  return GpaResult(gpa: points / units, units: units, gradedCourses: graded);
}

String degreeClass(double cgpa) {
  if (cgpa >= 4.5) return 'First Class';
  if (cgpa >= 3.5) return 'Second Class Upper';
  if (cgpa >= 2.4) return 'Second Class Lower';
  if (cgpa >= 1.5) return 'Third Class';
  if (cgpa >= 1.0) return 'Pass';
  return 'Below pass mark';
}

class TimetableEntry {
  const TimetableEntry({
    this.id,
    required this.courseCode,
    this.title,
    required this.day,
    required this.start,
    required this.end,
    this.venue,
  });

  final String? id;
  final String courseCode;
  final String? title;
  final int day; // 1 = Monday ... 7 = Sunday
  final TimeOfDay start;
  final TimeOfDay end;
  final String? venue;

  factory TimetableEntry.fromMap(Map<String, dynamic> m) => TimetableEntry(
        id: m['id'] as String,
        courseCode: m['course_code'] as String,
        title: m['title'] as String?,
        day: (m['day_of_week'] as num).toInt(),
        start: parseDbTime(m['start_time'] as String),
        end: parseDbTime(m['end_time'] as String),
        venue: m['venue'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'course_code': normalizeCode(courseCode),
        'title': (title == null || title!.trim().isEmpty) ? null : title!.trim(),
        'day_of_week': day,
        'start_time': toDbTime(start),
        'end_time': toDbTime(end),
        'venue': (venue == null || venue!.trim().isEmpty) ? null : venue!.trim(),
      };
}

class Assignment {
  const Assignment({
    this.id,
    required this.title,
    this.courseCode,
    required this.dueAt,
    this.isDone = false,
    this.notes,
  });

  final String? id;
  final String title;
  final String? courseCode;
  final DateTime dueAt;
  final bool isDone;
  final String? notes;

  bool get isOverdue => !isDone && dueAt.isBefore(DateTime.now());

  factory Assignment.fromMap(Map<String, dynamic> m) => Assignment(
        id: m['id'] as String,
        title: m['title'] as String,
        courseCode: m['course_code'] as String?,
        dueAt: DateTime.parse(m['due_at'] as String).toLocal(),
        isDone: (m['is_done'] as bool?) ?? false,
        notes: m['notes'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'title': title.trim(),
        'course_code': (courseCode == null || courseCode!.trim().isEmpty)
            ? null
            : normalizeCode(courseCode!),
        'due_at': dueAt.toUtc().toIso8601String(),
        'notes': (notes == null || notes!.trim().isEmpty) ? null : notes!.trim(),
      };
}

class StudyMaterial {
  const StudyMaterial({
    required this.id,
    required this.kind,
    required this.title,
    required this.courseCode,
    required this.filePath,
    required this.fileName,
    required this.createdAt,
    this.department,
    this.level,
    this.semester,
    this.examYear,
    this.fileSize,
    this.mimeType,
    this.uploaderName,
  });

  final String id;
  final String kind; // 'past_question' | 'study_material'
  final String title;
  final String courseCode;
  final String filePath;
  final String fileName;
  final DateTime createdAt;
  final String? department;
  final int? level;
  final String? semester;
  final int? examYear;
  final int? fileSize;
  final String? mimeType;
  final String? uploaderName;

  bool get isPastQuestion => kind == 'past_question';

  String get details {
    final parts = <String>[
      courseCode,
      if (level != null) '$level Level',
      if (semester != null) semester == 'first' ? '1st sem' : '2nd sem',
      if (examYear != null) '$examYear',
    ];
    return parts.join(' · ');
  }

  factory StudyMaterial.fromMap(Map<String, dynamic> m) => StudyMaterial(
        id: m['id'] as String,
        kind: m['kind'] as String,
        title: m['title'] as String,
        courseCode: m['course_code'] as String,
        filePath: m['file_path'] as String,
        fileName: m['file_name'] as String,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        department: m['department'] as String?,
        level: (m['level'] as num?)?.toInt(),
        semester: m['semester'] as String?,
        examYear: (m['exam_year'] as num?)?.toInt(),
        fileSize: (m['file_size'] as num?)?.toInt(),
        mimeType: m['mime_type'] as String?,
        uploaderName: m['uploader_name'] as String?,
      );
}

class LibraryQuery {
  const LibraryQuery({
    this.kind,
    this.search = '',
    this.level,
    this.semester,
    this.savedOnly = false,
  });

  final String? kind;
  final String search;
  final int? level;
  final String? semester;
  final bool savedOnly;

  @override
  bool operator ==(Object other) =>
      other is LibraryQuery &&
      other.kind == kind &&
      other.search == search &&
      other.level == level &&
      other.semester == semester &&
      other.savedOnly == savedOnly;

  @override
  int get hashCode => Object.hash(kind, search, level, semester, savedOnly);
}
