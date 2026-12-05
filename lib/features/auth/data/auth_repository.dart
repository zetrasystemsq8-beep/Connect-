import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/supabase_providers.dart';

enum SignUpOutcome { signedIn, confirmEmail }

class RegistrationData {
  const RegistrationData({
    required this.fullName,
    required this.matricNo,
    required this.phone,
    required this.currentLevel,
    required this.academicSession,
    required this.email,
    required this.password,
    this.facultyId,
    this.facultyOther,
    this.departmentId,
    this.departmentOther,
  });

  final String fullName;
  final String matricNo;
  final String phone;
  final int currentLevel;
  final String academicSession;
  final String email;
  final String password;
  final String? facultyId;
  final String? facultyOther;
  final String? departmentId;
  final String? departmentOther;

  /// Read by the database trigger `handle_new_user` to create the profile.
  Map<String, dynamic> toMetadata() => {
        'app': 'connect',
        'full_name': fullName,
        'matric_no': matricNo,
        'phone': phone,
        'current_level': currentLevel,
        'academic_session': academicSession,
        'faculty_id': facultyId ?? '',
        'faculty_other': facultyOther ?? '',
        'department_id': departmentId ?? '',
        'department_other': departmentOther ?? '',
      };
}

class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Session? get currentSession => _client.auth.currentSession;
  Stream<AuthState> get authChanges => _client.auth.onAuthStateChange;

  Future<SignUpOutcome> signUp(RegistrationData data) async {
    final res = await _client.auth.signUp(
      email: data.email.trim(),
      password: data.password,
      data: data.toMetadata(),
    );
    return res.session != null
        ? SignUpOutcome.signedIn
        : SignUpOutcome.confirmEmail;
  }

  Future<void> signIn({required String email, required String password}) async {
    await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> resendConfirmation(String email) async {
    await _client.auth.resend(type: OtpType.signup, email: email.trim());
  }

  Future<void> sendResetCode(String email) async {
    await _client.auth.resetPasswordForEmail(email.trim());
  }

  /// Checks the emailed code, then sets the new password.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _client.auth.verifyOTP(
      email: email.trim(),
      token: code.trim(),
      type: OtpType.recovery,
    );
    await _client.auth.updateUser(UserAttributes(password: newPassword));
  }

  Future<void> signOut() => _client.auth.signOut();
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(supabaseClientProvider)),
);

final authStateProvider = StreamProvider<AuthState>(
  (ref) => ref.watch(authRepositoryProvider).authChanges,
);

/// Current signed-in user id; changes only on login/logout, not token refresh.
final currentUserIdProvider = Provider<String?>((ref) {
  final fromStream = ref.watch(
    authStateProvider.select((s) => s.valueOrNull?.session?.user.id),
  );
  return fromStream ??
      ref.watch(supabaseClientProvider).auth.currentUser?.id;
});

/// Turns technical errors into messages a student can act on.
String friendlyAuthError(Object e) {
  const network =
      'No internet connection. Check your data or Wi-Fi and try again.';
  if (e is SocketException) return network;
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    if (m.contains('socketexception') ||
        m.contains('failed host lookup') ||
        m.contains('clientexception')) {
      return network;
    }
    if (m.contains('banned') || m.contains('suspended')) {
      return 'This account has been suspended. Contact the university admin.';
    }
    if (m.contains('invalid login')) {
      return 'Email or password is incorrect.';
    }
    if (m.contains('email not confirmed')) {
      return 'Please confirm your email first. Check your inbox (and spam).';
    }
    if (m.contains('already registered') || m.contains('already been')) {
      return 'An account with this email already exists. Try logging in.';
    }
    if (m.contains('database error')) {
      return 'Could not create your profile. This matriculation number or '
          'email may already be registered.';
    }
    if (m.contains('token') && (m.contains('expired') || m.contains('invalid'))) {
      return 'That code is wrong or has expired. Request a new one.';
    }
    if (m.contains('different from the old password') || m.contains('same password')) {
      return 'Choose a password different from your old one.';
    }
    if (m.contains('rate limit') || m.contains('too many') || m.contains('seconds')) {
      return 'Too many attempts. Please wait a few minutes and try again.';
    }
    return e.message;
  }
  if (e is PostgrestException) {
    return 'The server could not complete that request. Please try again.';
  }
  return 'Something went wrong. Please try again.';
}
