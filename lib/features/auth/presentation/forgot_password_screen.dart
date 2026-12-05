import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_text_field.dart';
import '../data/auth_repository.dart';
import 'error_banner.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordState();
}

class _ForgotPasswordState extends ConsumerState<ForgotPasswordScreen> {
  final _emailKey = GlobalKey<FormState>();
  final _resetKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_emailKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendResetCode(_email.text);
      if (mounted) setState(() => _codeSent = true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (!_resetKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).resetPassword(
            email: _email.text,
            code: _code.text,
            newPassword: _password.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password changed. You are now logged in.')),
      );
      context.go('/home');
    } catch (e) {
      if (mounted) setState(() => _error = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go('/login'),
        ),
        title: const Text('Reset password'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: _codeSent ? _resetStep() : _emailStep(),
        ),
      ),
    );
  }

  Widget _emailStep() {
    return Form(
      key: _emailKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Forgot your password?',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text(
          'Enter the email you registered with. We will send you a code.',
          style: TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 22),
        AppTextField(
          controller: _email,
          label: 'Email address',
          icon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _sendCode(),
          validator: Validators.email,
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          ErrorBanner(message: _error!),
        ],
        const SizedBox(height: 22),
        PrimaryButton(label: 'Send code', loading: _busy, onPressed: _sendCode),
      ]),
    );
  }

  Widget _resetStep() {
    return Form(
      key: _resetKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Check your email',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          'We sent a code to ${_email.text.trim()}. Enter it below with your new password. Check your spam folder too.',
          style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 22),
        AppTextField(
          controller: _code,
          label: 'Code from the email',
          icon: Icons.pin_outlined,
          keyboardType: TextInputType.number,
          validator: (v) => (v == null || v.trim().length < 6) ? 'Enter the code from your email' : null,
        ),
        const SizedBox(height: 14),
        AppTextField(
          controller: _password,
          label: 'New password',
          icon: Icons.lock_outline_rounded,
          isPassword: true,
          validator: Validators.password,
        ),
        const SizedBox(height: 14),
        AppTextField(
          controller: _confirm,
          label: 'Confirm new password',
          icon: Icons.lock_outline_rounded,
          isPassword: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _reset(),
          validator: (v) => v == _password.text ? null : 'Passwords do not match',
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          ErrorBanner(message: _error!),
        ],
        const SizedBox(height: 22),
        PrimaryButton(label: 'Change password', loading: _busy, onPressed: _reset),
        TextButton(
          onPressed: _busy ? null : () => setState(() {
            _codeSent = false;
            _error = null;
          }),
          child: const Text('Use a different email or resend the code'),
        ),
      ]),
    );
  }
}
