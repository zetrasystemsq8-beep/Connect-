import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/errors.dart';
import '../data/messaging_models.dart';
import '../data/messaging_repository.dart';

/// Search box plus results. [itemBuilder] decides what a result row looks like.
class PeopleSearch extends ConsumerStatefulWidget {
  const PeopleSearch({super.key, required this.itemBuilder});

  final Widget Function(BuildContext context, Person person) itemBuilder;

  @override
  ConsumerState<PeopleSearch> createState() => _PeopleSearchState();
}

class _PeopleSearchState extends ConsumerState<PeopleSearch> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<Person> _results = const [];
  bool _loading = false;
  String? _error;
  String _last = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    final q = v.trim();
    if (q.length < 3) {
      setState(() {
        _results = const [];
        _error = null;
        _last = q;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () => _run(q));
  }

  Future<void> _run(String q) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(messagingRepositoryProvider).searchPeople(q);
      if (mounted) setState(() {
        _results = res;
        _last = q;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _ctrl,
            autofocus: true,
            onChanged: _onChanged,
            decoration: const InputDecoration(
              hintText: 'Search students by name',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: _error != null
              ? Center(child: Text(_error!))
              : _results.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          _last.length < 3
                              ? 'Type at least 3 letters of a name.'
                              : 'No students found.',
                          style: const TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (ctx, i) => widget.itemBuilder(ctx, _results[i]),
                    ),
        ),
      ],
    );
  }
}
