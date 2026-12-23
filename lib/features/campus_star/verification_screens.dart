import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../auth/presentation/error_banner.dart';
import 'star_data.dart';

class VerificationScreen extends ConsumerStatefulWidget {
  const VerificationScreen({super.key});

  @override
  ConsumerState<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends ConsumerState<VerificationScreen> {
  String? _photoLocal;
  DateTime? _dob;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_photoLocal == null) {
      setState(() => _error = 'Add a clear photo of your student ID card.');
      return;
    }
    if (_dob == null) {
      setState(() => _error = 'Choose your date of birth.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(starRepositoryProvider);
      final path = await repo.uploadPhoto('connect-verification', _photoLocal!, maxBytes: 3000000);
      await repo.submitVerification(path, _dob!);
      ref.invalidate(myVerificationProvider);
      if (mounted) {
        setState(() => _photoLocal = null);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sent. An admin will review it.')));
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(myVerificationProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Verify my student status')),
      body: v.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(myVerificationProvider)),
        data: (d) {
          final student = d['student_verified'] == true;
          final adult = d['adult_verified'] == true;
          final pending = d['pending'] == true;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              AppCard(
                color: student && adult ? AppColors.surfaceGreen : AppColors.white,
                child: Row(children: [
                  Icon(student && adult ? Icons.verified_rounded : Icons.shield_outlined,
                      size: 34, color: AppColors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(student && adult ? 'You are verified' : (student ? 'Verified student' : 'Not verified yet'),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(
                        student && adult
                            ? 'You can take part in Campus Star.'
                            : (student
                                ? 'You are a verified student, but the Campus Star cash contest is for students aged 18 or older.'
                                : 'Verification confirms you are an OAUSTECH student aged 18 or older.'),
                        style: const TextStyle(color: AppColors.textSecondary, height: 1.35),
                      ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              if (pending)
                const AppCard(
                  child: Row(children: [
                    Icon(Icons.hourglass_top_rounded, color: AppColors.primary),
                    SizedBox(width: 12),
                    Expanded(child: Text('Your request is waiting for review. You will get a notification.')),
                  ]),
                )
              else if (!(student && adult)) ...[
                if (d['last_status'] == 'rejected')
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ErrorBanner(message: 'Not approved: ${d['last_note'] ?? 'please try again'}'),
                  ),
                const Text('Send your details', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('1. Photo of your student ID card', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    SecondaryButton(
                      label: _photoLocal == null ? 'Choose photo' : 'Photo chosen. Tap to change',
                      onPressed: _busy
                          ? null
                          : () async {
                              final f = await StarRepository.pickPhoto();
                              if (f != null) setState(() => _photoLocal = f.path);
                            },
                    ),
                    const SizedBox(height: 14),
                    const Text('2. Your date of birth', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    SecondaryButton(
                      label: _dob == null ? 'Choose date' : formatDate(_dob!),
                      onPressed: _busy
                          ? null
                          : () async {
                              final now = DateTime.now();
                              final d = await showDatePicker(
                                context: context,
                                initialDate: _dob ?? DateTime(now.year - 20, 1, 1),
                                firstDate: DateTime(now.year - 90),
                                lastDate: DateTime(now.year - 14, 12, 31),
                              );
                              if (d != null) setState(() => _dob = d);
                            },
                    ),
                  ]),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Only admins can see your ID photo. Your date of birth is erased as soon as the decision is made, and the photo is deleted 30 days later.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  ErrorBanner(message: _error!),
                ],
                const SizedBox(height: 16),
                PrimaryButton(label: 'Send for review', loading: _busy, onPressed: _submit),
              ],
            ],
          );
        },
      ),
    );
  }
}

class VerificationQueueScreen extends ConsumerStatefulWidget {
  const VerificationQueueScreen({super.key});

  @override
  ConsumerState<VerificationQueueScreen> createState() => _VerificationQueueState();
}

class _VerificationQueueState extends ConsumerState<VerificationQueueScreen> {
  String _status = 'pending';

  Future<void> _decide(Json item, bool approve) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(approve ? 'Approve this student?' : 'Reject this request?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(approve
              ? 'Check that the ID photo is clear, shows an OAUSTECH student, and the date of birth ${formatDate(DateTime.parse(item['date_of_birth'] as String))} makes them 18 or older where needed.'
              : 'Give a short reason so the student can fix it.'),
          const SizedBox(height: 10),
          TextField(
              controller: note,
              decoration: InputDecoration(labelText: approve ? 'Note (optional)' : 'Reason (required)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(approve ? 'Approve' : 'Reject')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(starRepositoryProvider).reviewVerification(item['id'] as String, approve, note.text);
      ref.invalidate(verificationQueueProvider);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(verificationQueueProvider(_status));
    return Scaffold(
      appBar: AppBar(title: const Text('Student verification')),
      body: Column(children: [
        SizedBox(
          height: 48,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            for (final s in const ['pending', 'approved', 'rejected'])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(s[0].toUpperCase() + s.substring(1)),
                  selected: _status == s,
                  showCheckmark: false,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(color: _status == s ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w600),
                  onSelected: (_) => setState(() => _status = s),
                ),
              ),
          ]),
        ),
        Expanded(
          child: q.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(verificationQueueProvider)),
            data: (list) => list.isEmpty
                ? const EmptyState(icon: Icons.verified_user_outlined, title: 'Nothing here', message: 'No requests in this list.')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final it = list[i];
                      return AppCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${it['full_name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          Text('${it['matric_no']} · ${it['level']} Level',
                              style: const TextStyle(color: AppColors.textSecondary)),
                          const SizedBox(height: 10),
                          StarPhoto(bucket: 'connect-verification', path: it['id_photo_path'] as String?, height: 200, width: double.infinity),
                          if (it['date_of_birth'] != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text('Date of birth: ${formatDate(DateTime.parse(it['date_of_birth'] as String))}'),
                            ),
                          if (it['review_note'] != null) Text('Note: ${it['review_note']}'),
                          if (_status == 'pending') ...[
                            const SizedBox(height: 10),
                            Row(children: [
                              Expanded(child: SecondaryButton(label: 'Reject', color: AppColors.error, onPressed: () => _decide(it, false))),
                              const SizedBox(width: 10),
                              Expanded(child: PrimaryButton(label: 'Approve', onPressed: () => _decide(it, true))),
                            ]),
                          ],
                        ]),
                      );
                    },
                  ),
          ),
        ),
      ]),
    );
  }
}
