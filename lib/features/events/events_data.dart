import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/supabase_providers.dart';
import '../auth/data/auth_repository.dart';

const eventCategories = {
  'general': 'General',
  'academic': 'Academic',
  'career': 'Career',
  'social': 'Social',
  'sports': 'Sports',
  'religious': 'Religious',
  'department': 'Department',
};

class CampusEvent {
  const CampusEvent({
    required this.id,
    required this.title,
    required this.category,
    required this.startsAt,
    required this.goingCount,
    required this.goingByMe,
    this.endsAt,
    this.venue,
    this.organizer,
    this.description,
  });

  final String id;
  final String title;
  final String category;
  final DateTime startsAt;
  final int goingCount;
  final bool goingByMe;
  final DateTime? endsAt;
  final String? venue;
  final String? organizer;
  final String? description;

  String get categoryLabel => eventCategories[category] ?? category;

  factory CampusEvent.fromMap(Map<String, dynamic> m) => CampusEvent(
        id: m['id'] as String,
        title: m['title'] as String,
        category: m['category'] as String,
        startsAt: DateTime.parse(m['starts_at'] as String).toLocal(),
        endsAt: m['ends_at'] == null
            ? null
            : DateTime.parse(m['ends_at'] as String).toLocal(),
        venue: m['venue'] as String?,
        organizer: m['organizer'] as String?,
        description: m['description'] as String?,
        goingCount: (m['going_count'] as num).toInt(),
        goingByMe: (m['going_by_me'] as bool?) ?? false,
      );
}

List<Map<String, dynamic>> _rows(dynamic res) =>
    (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

class EventsRepository {
  EventsRepository(this._c);

  final SupabaseClient _c;

  Future<List<CampusEvent>> list({bool past = false}) async {
    final res = await _c.rpc('connect_events_list', params: {'p_past': past});
    return _rows(res).map(CampusEvent.fromMap).toList();
  }

  Future<CampusEvent?> get(String id) async {
    final res = await _c.rpc('connect_events_list', params: {'p_past': false, 'p_id': id});
    final rows = _rows(res);
    return rows.isEmpty ? null : CampusEvent.fromMap(rows.first);
  }

  Future<bool> toggleGoing(String id) async {
    final res = await _c.rpc('connect_event_toggle_going', params: {'p_id': id});
    return res == true;
  }

  Future<void> save({
    String? id,
    required String title,
    required String category,
    required DateTime startsAt,
    DateTime? endsAt,
    String? venue,
    String? organizer,
    String? description,
  }) async {
    String? clean(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
    await _c.rpc('connect_event_save', params: {
      'p_id': id,
      'p_title': title.trim(),
      'p_category': category,
      'p_starts': startsAt.toUtc().toIso8601String(),
      'p_ends': endsAt?.toUtc().toIso8601String(),
      'p_venue': clean(venue),
      'p_organizer': clean(organizer),
      'p_description': clean(description),
    });
  }

  Future<void> cancel(String id) async {
    await _c.rpc('connect_event_cancel', params: {'p_id': id});
  }
}

final eventsRepositoryProvider = Provider<EventsRepository>(
  (ref) => EventsRepository(ref.watch(supabaseClientProvider)),
);

final upcomingEventsProvider = FutureProvider<List<CampusEvent>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return <CampusEvent>[];
  return ref.watch(eventsRepositoryProvider).list();
});

final pastEventsProvider = FutureProvider.autoDispose<List<CampusEvent>>(
  (ref) => ref.watch(eventsRepositoryProvider).list(past: true),
);

final eventProvider = FutureProvider.autoDispose.family<CampusEvent?, String>(
  (ref, id) => ref.watch(eventsRepositoryProvider).get(id),
);
