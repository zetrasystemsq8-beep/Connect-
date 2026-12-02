import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/pick_tile.dart';
import '../../core/widgets/picker_field.dart';
import '../auth/presentation/error_banner.dart';
import '../community/data/community_repository.dart';
import '../lookups/lookup_item.dart';
import 'events_data.dart';

const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  bool _past = false;

  @override
  Widget build(BuildContext context) {
    final events = _past ? ref.watch(pastEventsProvider) : ref.watch(upcomingEventsProvider);
    final isMod = ref.watch(isModeratorProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Events')),
      floatingActionButton: isMod
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () async {
                await context.push('/explore/events/form');
                ref.invalidate(upcomingEventsProvider);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add event'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Upcoming'),
                  selected: !_past,
                  showCheckmark: false,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: !_past ? Colors.white : AppColors.textPrimary),
                  onSelected: (_) => setState(() => _past = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Past'),
                  selected: _past,
                  showCheckmark: false,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _past ? Colors.white : AppColors.textPrimary),
                  onSelected: (_) => setState(() => _past = true),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                ref.invalidate(upcomingEventsProvider);
                ref.invalidate(pastEventsProvider);
              },
              child: events.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ListView(children: [
                  SizedBox(
                    height: 360,
                    child: ErrorState(
                      message: friendlyError(e),
                      onRetry: () {
                        ref.invalidate(upcomingEventsProvider);
                        ref.invalidate(pastEventsProvider);
                      },
                    ),
                  ),
                ]),
                data: (list) {
                  if (list.isEmpty) {
                    return ListView(children: [
                      SizedBox(
                        height: 380,
                        child: EmptyState(
                          icon: Icons.event_busy_outlined,
                          title: _past ? 'No past events' : 'No upcoming events',
                          message: 'Only verified campus events are listed here.',
                        ),
                      ),
                    ]);
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => EventTile(event: list[i]),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DateBlock extends StatelessWidget {
  const DateBlock({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceGreen,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(_months[date.month - 1],
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
          Text('${date.day}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event});

  final CampusEvent event;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => context.push('/explore/events/item/${event.id}'),
      child: Row(
        children: [
          DateBlock(date: event.startsAt),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 3),
                Text(
                  [
                    formatTime(TimeOfDay.fromDateTime(event.startsAt)),
                    if (event.venue != null) event.venue!,
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                ),
                if (event.goingCount > 0)
                  Text('${event.goingCount} going',
                      style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class EventDetailScreen extends ConsumerWidget {
  const EventDetailScreen({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(eventProvider(eventId));
    final isMod = ref.watch(isModeratorProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Event')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(eventProvider(eventId)),
        ),
        data: (ev) {
          if (ev == null) {
            return const EmptyState(
              icon: Icons.event_busy_outlined,
              title: 'Event not available',
              message: 'It may have ended or been cancelled.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              Row(
                children: [
                  DateBlock(date: ev.startsAt),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(ev.title,
                        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _Row(Icons.schedule_rounded, formatDateTime(ev.startsAt) +
                  (ev.endsAt == null ? '' : ' to ${formatTime(TimeOfDay.fromDateTime(ev.endsAt!))}')),
              if (ev.venue != null) _Row(Icons.place_rounded, ev.venue!),
              if (ev.organizer != null) _Row(Icons.groups_rounded, 'By ${ev.organizer}'),
              _Row(Icons.label_outline_rounded, ev.categoryLabel),
              if (ev.description != null) ...[
                const SizedBox(height: 12),
                Text(ev.description!, style: const TextStyle(fontSize: 15, height: 1.45)),
              ],
              const SizedBox(height: 20),
              Text('${ev.goingCount} going',
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              ev.goingByMe
                  ? SecondaryButton(
                      label: "You're going. Tap to cancel",
                      onPressed: () => _toggle(context, ref),
                    )
                  : PrimaryButton(
                      label: "I'm going",
                      icon: Icons.check_rounded,
                      onPressed: () => _toggle(context, ref),
                    ),
              if (isMod) ...[
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Edit event',
                  onPressed: () async {
                    await context.push('/explore/events/form', extra: ev);
                    ref.invalidate(eventProvider(eventId));
                    ref.invalidate(upcomingEventsProvider);
                  },
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Cancel event',
                  color: AppColors.error,
                  onPressed: () async {
                    try {
                      await ref.read(eventsRepositoryProvider).cancel(eventId);
                      ref.invalidate(upcomingEventsProvider);
                      if (context.mounted) context.pop();
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
                      }
                    }
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(eventsRepositoryProvider).toggleGoing(eventId);
      ref.invalidate(eventProvider(eventId));
      ref.invalidate(upcomingEventsProvider);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }
}

class _Row extends StatelessWidget {
  const _Row(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ form (moderators)

class EventFormScreen extends ConsumerStatefulWidget {
  const EventFormScreen({super.key, this.event});

  final CampusEvent? event;

  @override
  ConsumerState<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends ConsumerState<EventFormScreen> {
  static final _categoryOptions = [
    for (final e in eventCategories.entries) LookupItem(id: e.key, name: e.value),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _venue;
  late final TextEditingController _organizer;
  late final TextEditingController _description;
  String? _category;
  DateTime? _date;
  TimeOfDay? _start;
  TimeOfDay? _end;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    _title = TextEditingController(text: e?.title ?? '');
    _venue = TextEditingController(text: e?.venue ?? '');
    _organizer = TextEditingController(text: e?.organizer ?? '');
    _description = TextEditingController(text: e?.description ?? '');
    _category = e?.category ?? 'general';
    if (e != null) {
      _date = DateTime(e.startsAt.year, e.startsAt.month, e.startsAt.day);
      _start = TimeOfDay.fromDateTime(e.startsAt);
      if (e.endsAt != null) _end = TimeOfDay.fromDateTime(e.endsAt!);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _venue.dispose();
    _organizer.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_date == null || _start == null) {
      setState(() => _error = 'Choose the date and start time.');
      return;
    }
    final startsAt = DateTime(_date!.year, _date!.month, _date!.day, _start!.hour, _start!.minute);
    DateTime? endsAt;
    if (_end != null) {
      endsAt = DateTime(_date!.year, _date!.month, _date!.day, _end!.hour, _end!.minute);
      if (!endsAt.isAfter(startsAt)) {
        setState(() => _error = 'The end time must be after the start time.');
        return;
      }
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(eventsRepositoryProvider).save(
            id: widget.event?.id,
            title: _title.text,
            category: _category!,
            startsAt: startsAt,
            endsAt: endsAt,
            venue: _venue.text,
            organizer: _organizer.text,
            description: _description.text,
          );
      ref.invalidate(upcomingEventsProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.event != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit event' : 'Add event')),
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
                  label: 'Event title',
                  icon: Icons.event_rounded,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) {
                    final e = Validators.required(v, 'Title');
                    if (e != null) return e;
                    return v!.trim().length < 3 ? 'Title is too short' : null;
                  },
                ),
                const SizedBox(height: 14),
                PickerField(
                  label: 'Category',
                  icon: Icons.category_outlined,
                  options: _categoryOptions,
                  initialId: _category,
                  validator: (v) => v == null ? 'Select a category' : null,
                  onChanged: (id) => _category = id,
                ),
                const SizedBox(height: 14),
                PickTile(
                  label: 'Date',
                  icon: Icons.calendar_today_outlined,
                  value: _date == null ? null : formatDate(_date!),
                  onTap: () async {
                    final now = DateTime.now();
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _date ?? now,
                      firstDate: DateTime(now.year - 1),
                      lastDate: DateTime(now.year + 2),
                    );
                    if (d != null) setState(() => _date = d);
                  },
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: PickTile(
                        label: 'Starts',
                        icon: Icons.schedule_rounded,
                        value: _start == null ? null : formatTime(_start!),
                        onTap: () async {
                          final t = await showTimePicker(
                              context: context,
                              initialTime: _start ?? const TimeOfDay(hour: 9, minute: 0));
                          if (t != null) setState(() => _start = t);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PickTile(
                        label: 'Ends (optional)',
                        icon: Icons.schedule_rounded,
                        value: _end == null ? null : formatTime(_end!),
                        onTap: () async {
                          final t = await showTimePicker(
                              context: context,
                              initialTime: _end ?? const TimeOfDay(hour: 12, minute: 0));
                          if (t != null) setState(() => _end = t);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _venue,
                  label: 'Venue',
                  icon: Icons.place_outlined,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _organizer,
                  label: 'Organiser (optional)',
                  icon: Icons.groups_outlined,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _description,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Details (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 16),
                PrimaryButton(
                  label: editing ? 'Save changes' : 'Publish event',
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
