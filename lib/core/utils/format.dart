import 'package:flutter/material.dart';

const _days = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

/// 1 = Monday ... 7 = Sunday (same as DateTime.weekday).
String weekdayName(int d) {
  final i = d < 1 ? 0 : (d > 7 ? 6 : d - 1);
  return _days[i];
}

String weekdayShort(int d) => weekdayName(d).substring(0, 3);

String formatTime(TimeOfDay t) {
  final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.period == DayPeriod.am ? 'AM' : 'PM'}';
}

String formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

String formatDateTime(DateTime d) =>
    '${formatDate(d)}, ${formatTime(TimeOfDay.fromDateTime(d))}';

TimeOfDay parseDbTime(String s) {
  final p = s.split(':');
  return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
}

String toDbTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';

int timeToMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

String timeAgo(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return formatDate(d);
}

String normalizeCode(String s) =>
    s.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');

String formatNaira(num v) {
  final whole = v.truncate().toString();
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  final frac = v - v.truncate();
  final cents =
      frac > 0 ? '.${(frac * 100).round().toString().padLeft(2, '0')}' : '';
  return '\u20A6$buf$cents';
}
