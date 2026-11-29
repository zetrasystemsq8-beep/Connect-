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
import '../../../core/widgets/picker_field.dart';
import '../../auth/presentation/error_banner.dart';
import '../../lookups/lookup_item.dart';
import '../data/academics_models.dart';
import '../data/academics_repository.dart';

class TimetableScreen extends ConsumerStatefulWidget {
  const TimetableScreen({super.key});

  @override
  ConsumerState<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends ConsumerState<TimetableScreen> {
  int _day = DateTime.now().weekday;

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(timetableProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Timetable')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/academics/timetable/form', extra: _day),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add class'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              itemCount: 7,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final d = i + 1;
                return ChoiceChip(
                  label: Text(weekdayShort(d)),
                  selected: _day == d,
                  showCheckmark: false,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _day == d ? Colors.white : AppColors.textPrimary,
                  ),
                  onSelected: (_) => setState(() => _day = d),
                );
              },
            ),
          ),
          Expanded(
            child: entries.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorState(
                message: friendlyError(e),
                onRetry: () => ref.invalidate(timetableProvider),
              ),
              data: (list) {
                final day = list.where((e) => e.day == _day).toList()
                  ..sort((a, b) =>
                      timeToMinutes(a.start).compareTo(timeToMinutes(b.start)));
                if (day.isEmpty) {
                  return EmptyState(
                    icon: Icons.event_available_rounded,
                    title: 'No classes on ${weekdayName(_day)}',
                    message: 'Add your lectures so CONNECT can show them on your home screen.',
                    actionLabel: 'Add a class',
                    onAction: () =>
                        context.push('/academics/timetable/form', extra: _day),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: day.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _EntryTile(entry: day[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry});

  final TimetableEntry entry;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => context.push('/academics/timetable/form', extra: entry),
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(formatTime(entry.start),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark)),
                Text(formatTime(entry.end),
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Container(width: 1, height: 40, color: AppColors.border),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.courseCode,
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w800)),
                if (entry.title != null)
                  Text(entry.title!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textSecondary)),
                if (entry.venue != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Row(
                      children: [
                        const Icon(Icons.place_rounded,
                            size: 14, color: AppColors.primary),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(entry.venue!,
                              style: const TextStyle(fontSize: 12.5)),
                        ),
                      ],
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

class TimetableFormScreen extends ConsumerStatefulWidget {
  const TimetableFormScreen({super.key, this.entry, this.initialDay});

  final TimetableEntry? entry;
  final int? initialDay;

  @override
  ConsumerState<TimetableFormScreen> createState() => _TimetableFormState();
}

class _TimetableFormState extends ConsumerState<TimetableFormScreen> {
  static final _dayOptions = [
    for (var d = 1; d <= 7; d++) LookupItem(id: '$d', name: weekdayName(d)),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _code;
  late final TextEditingController _title;
  late final TextEditingController _venue;
  String? _day;
  TimeOfDay? _start;
  TimeOfDay? _end;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _code = TextEditingController(text: e?.courseCode ?? '');
    _title = TextEditingController(text: e?.title ?? '');
    _venue = TextEditingController(text: e?.venue ?? '');
    _day = (e?.day ?? widget.initialDay)?.toString();
    _start = e?.start;
    _end = e?.end;
  }

  @override
  void dispose() {
    _code.dispose();
    _title.dispose();
    _venue.dispose();
    super.dispose();
  }

  Future<void> _pickTime(bool isStart) async {
    final t = await showTimePicker(
      context: context,
      initialTime: (isStart ? _start : _end) ?? const TimeOfDay(hour: 8, minute: 0),
    );
    if (t != null) {
      setState(() {
        if (isStart) {
          _start = t;
        } else {
          _end = t;
        }
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_start == null || _end == null) {
      setState(() => _error = 'Choose the start and end time.');
      return;
    }
    if (timeToMinutes(_end!) <= timeToMinutes(_start!)) {
      setState(() => _error = 'The end time must be after the start time.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(academicsRepositoryProvider).saveTimetableEntry(
            TimetableEntry(
              id: widget.entry?.id,
              courseCode: _code.text,
              title: _title.text,
              day: int.parse(_day!),
              start: _start!,
              end: _end!,
              venue: _venue.text,
            ),
          );
      ref.invalidate(timetableProvider);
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
          .deleteTimetableEntry(widget.entry!.id!);
      ref.invalidate(timetableProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.entry != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit class' : 'Add class'),
        actions: [
          if (editing)
            IconButton(
              tooltip: 'Delete class',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _delete,
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                AppTextField(
                  controller: _code,
                  label: 'Course code',
                  icon: Icons.tag_rounded,
                  textCapitalization: TextCapitalization.characters,
                  validator: (v) => Validators.required(v, 'Course code'),
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _title,
                  label: 'Course title (optional)',
                  icon: Icons.menu_book_outlined,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 14),
                PickerField(
                  label: 'Day',
                  icon: Icons.today_outlined,
                  options: _dayOptions,
                  initialId: _day,
                  validator: (v) => v == null ? 'Select a day' : null,
                  onChanged: (id) => _day = id,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: PickTile(
                        label: 'Starts',
                        icon: Icons.schedule_rounded,
                        value: _start == null ? null : formatTime(_start!),
                        onTap: () => _pickTime(true),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PickTile(
                        label: 'Ends',
                        icon: Icons.schedule_rounded,
                        value: _end == null ? null : formatTime(_end!),
                        onTap: () => _pickTime(false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _venue,
                  label: 'Venue (optional)',
                  icon: Icons.place_outlined,
                  textCapitalization: TextCapitalization.words,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 24),
                PrimaryButton(
                  label: editing ? 'Save changes' : 'Add class',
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
