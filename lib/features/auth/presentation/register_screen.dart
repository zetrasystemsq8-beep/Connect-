import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/picker_field.dart';
import '../../lookups/lookup_item.dart';
import '../../lookups/lookup_repository.dart';
import '../data/auth_repository.dart';
import 'error_banner.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  static const _titles = ['About you', 'Your studies', 'Your account'];
  static const _gap = SizedBox(height: 14);

  final _keys = List.generate(3, (_) => GlobalKey<FormState>());

  final _name = TextEditingController();
  final _matric = TextEditingController();
  final _phone = TextEditingController();
  final _facultyOther = TextEditingController();
  final _departmentOther = TextEditingController();
  final _sessionText = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  int _step = 0;
  bool _submitting = false;
  bool _resending = false;
  String? _error;
  SignUpOutcome? _outcome;

  String? _facultyId;
  String? _departmentId;
  String? _level;
  String? _session;

  @override
  void dispose() {
    for (final c in [
      _name,
      _matric,
      _phone,
      _facultyOther,
      _departmentOther,
      _sessionText,
      _email,
      _password,
      _confirm,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _back() {
    if (_step == 0) {
      context.canPop() ? context.pop() : context.go('/welcome');
    } else {
      FocusScope.of(context).unfocus();
      setState(() {
        _step--;
        _error = null;
      });
    }
  }

  Future<void> _next() async {
    if (!_keys[_step].currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (_step < 2) {
      setState(() {
        _step++;
        _error = null;
      });
      return;
    }
    await _submit();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final session = (_session != null && _session!.isNotEmpty)
          ? _session!
          : _sessionText.text.trim();
      final data = RegistrationData(
        fullName: _name.text.trim(),
        matricNo: _matric.text.trim(),
        phone: _phone.text.trim(),
        currentLevel: int.parse(_level!),
        academicSession: session,
        email: _email.text.trim(),
        password: _password.text,
        facultyId: _facultyId,
        facultyOther: _facultyId == null ? _facultyOther.text.trim() : null,
        departmentId: _departmentId,
        departmentOther:
            _departmentId == null ? _departmentOther.text.trim() : null,
      );
      final outcome = await ref.read(authRepositoryProvider).signUp(data);
      if (mounted) setState(() => _outcome = outcome);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _resending = true);
    try {
      await ref.read(authRepositoryProvider).resendConfirmation(_email.text);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Confirmation email sent.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyAuthError(e))));
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_outcome != null) return _buildSuccess();

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _back,
          ),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: Column(
              children: [
                _progress(),
                const SizedBox(height: 20),
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Form(
                      key: _keys[_step],
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Step ${_step + 1} of 3',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _titles[_step],
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 20),
                          ..._stepFields(),
                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            ErrorBanner(message: _error!),
                          ],
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                PrimaryButton(
                  label: _step < 2 ? 'Continue' : 'Create account',
                  loading: _submitting,
                  onPressed: _next,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _progress() {
    return Row(
      children: List.generate(
        3,
        (i) => Expanded(
          child: Container(
            height: 4,
            margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
            decoration: BoxDecoration(
              color: i <= _step ? AppColors.primary : AppColors.border,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _stepFields() {
    switch (_step) {
      case 0:
        return [
          AppTextField(
            controller: _name,
            label: 'Full name',
            icon: Icons.person_outline_rounded,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            validator: Validators.fullName,
          ),
          _gap,
          AppTextField(
            controller: _matric,
            label: 'Matriculation number',
            icon: Icons.badge_outlined,
            textCapitalization: TextCapitalization.characters,
            validator: Validators.matric,
          ),
          _gap,
          AppTextField(
            controller: _phone,
            label: 'Phone number',
            icon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.telephoneNumber],
            validator: Validators.phone,
          ),
        ];
      case 1:
        return _studiesFields();
      default:
        return [
          AppTextField(
            controller: _email,
            label: 'Email address',
            icon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            validator: Validators.email,
          ),
          _gap,
          AppTextField(
            controller: _password,
            label: 'Password',
            icon: Icons.lock_outline_rounded,
            isPassword: true,
            validator: Validators.password,
          ),
          _gap,
          AppTextField(
            controller: _confirm,
            label: 'Confirm password',
            icon: Icons.lock_outline_rounded,
            isPassword: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _next(),
            validator: (v) =>
                v == _password.text ? null : 'Passwords do not match',
          ),
          const SizedBox(height: 12),
          const Text(
            'No ID card or document upload is needed to create an account.',
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ];
    }
  }

  // ---- Step 2: studies ----

  List<Widget> _studiesFields() {
    final faculties = ref.watch(facultiesProvider);
    final sessions = ref.watch(sessionsProvider);
    return [
      _facultyField(faculties),
      _gap,
      _departmentField(faculties),
      _gap,
      PickerField(
        label: 'Current level',
        icon: Icons.school_outlined,
        options: AcademicLevels.items,
        initialId: _level,
        validator: (v) => v == null ? 'Select your level' : null,
        onChanged: (id) => setState(() => _level = id),
      ),
      _gap,
      _sessionField(sessions),
    ];
  }

  Widget _facultyField(AsyncValue<List<LookupItem>> async) {
    return async.when(
      loading: () => const _LoadingField(label: 'Faculty or School'),
      error: (_, __) => _manual(
        controller: _facultyOther,
        label: 'Faculty or School',
        note: 'Could not load the official list. Type yours for now.',
      ),
      data: (list) {
        if (list.isEmpty) {
          return _manual(
            controller: _facultyOther,
            label: 'Faculty or School',
            note: 'The official list has not been added yet. Type yours for now.',
          );
        }
        return PickerField(
          label: 'Faculty or School',
          icon: Icons.account_balance_outlined,
          options: list,
          initialId: _facultyId,
          validator: (v) => v == null ? 'Select your faculty or school' : null,
          onChanged: (id) => setState(() {
            _facultyId = id;
            _departmentId = null;
          }),
        );
      },
    );
  }

  Widget _departmentField(AsyncValue<List<LookupItem>> faculties) {
    final facultyIsManual = faculties.maybeWhen(
      data: (l) => l.isEmpty,
      error: (_, __) => true,
      orElse: () => false,
    );
    if (facultyIsManual) {
      return _manual(controller: _departmentOther, label: 'Department');
    }
    if (_facultyId == null) {
      return const PickerField(
        label: 'Department',
        icon: Icons.apartment_outlined,
        options: [],
        enabled: false,
        helper: 'Select your faculty or school first',
      );
    }
    final depts = ref.watch(departmentsProvider(_facultyId!));
    return depts.when(
      loading: () => const _LoadingField(label: 'Department'),
      error: (_, __) => _manual(
        controller: _departmentOther,
        label: 'Department',
        note: 'Could not load departments. Type yours for now.',
      ),
      data: (list) {
        if (list.isEmpty) {
          return _manual(
            controller: _departmentOther,
            label: 'Department',
            note: 'No departments have been added for this faculty yet. '
                'Type yours for now.',
          );
        }
        return PickerField(
          key: ValueKey('dept-$_facultyId'),
          label: 'Department',
          icon: Icons.apartment_outlined,
          options: list,
          initialId: _departmentId,
          validator: (v) => v == null ? 'Select your department' : null,
          onChanged: (id) => setState(() => _departmentId = id),
        );
      },
    );
  }

  Widget _sessionField(AsyncValue<List<LookupItem>> async) {
    return async.when(
      loading: () => const _LoadingField(label: 'Academic session'),
      error: (_, __) => _sessionManual(),
      data: (list) {
        if (list.isEmpty) return _sessionManual();
        final options = list
            .map((s) => LookupItem(id: s.name, name: s.name, isCurrent: s.isCurrent))
            .toList();
        _session ??= options.where((o) => o.isCurrent).firstOrNull?.id;
        return PickerField(
          label: 'Academic session',
          icon: Icons.event_outlined,
          options: options,
          initialId: _session,
          validator: (v) => v == null ? 'Select your academic session' : null,
          onChanged: (id) => setState(() => _session = id),
        );
      },
    );
  }

  Widget _sessionManual() {
    return AppTextField(
      controller: _sessionText,
      label: 'Academic session',
      hint: 'Format: 2025/2026',
      icon: Icons.event_outlined,
      keyboardType: TextInputType.datetime,
      validator: Validators.session,
    );
  }

  Widget _manual({
    required TextEditingController controller,
    required String label,
    String? note,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          controller: controller,
          label: label,
          icon: Icons.edit_outlined,
          textCapitalization: TextCapitalization.words,
          validator: (v) => Validators.required(v, label),
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              note,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }

  // ---- Success ----

  Widget _buildSuccess() {
    final signedIn = _outcome == SignUpOutcome.signedIn;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(
                  color: AppColors.surfaceGreen,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_rounded,
                    size: 52, color: AppColors.primary),
              ),
              const SizedBox(height: 24),
              Text(
                signedIn ? 'Welcome to CONNECT!' : 'Account created',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text(
                signedIn
                    ? 'Your student profile is ready. Let us take you to your home screen.'
                    : 'We sent a confirmation link to ${_email.text.trim()}. '
                        'Confirm your email, then log in. Check your spam folder if you do not see it.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.45,
                  fontSize: 15,
                ),
              ),
              const Spacer(),
              PrimaryButton(
                label: signedIn ? 'Continue to CONNECT' : 'Go to log in',
                onPressed: () => context.go(signedIn ? '/home' : '/login'),
              ),
              if (!signedIn)
                TextButton(
                  onPressed: _resending ? null : _resend,
                  child: Text(
                    _resending ? 'Sending...' : 'Resend confirmation email',
                    style: const TextStyle(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingField extends StatelessWidget {
  const _LoadingField({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label, enabled: false),
      child: const SizedBox(
        height: 20,
        child: Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
    );
  }
}
