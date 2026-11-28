class Validators {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _phonePattern = RegExp(r'^\+?\d{10,15}$');
  static final _sessionPattern = RegExp(r'^\d{4}/\d{4}$');

  static String? required(String? v, String label) {
    if (v == null || v.trim().isEmpty) return '$label is required';
    return null;
  }

  static String? fullName(String? v) {
    final e = required(v, 'Full name');
    if (e != null) return e;
    if (v!.trim().split(RegExp(r'\s+')).length < 2) {
      return 'Enter at least your first and last name';
    }
    return null;
  }

  /// No official matric format is known yet, so only presence and length
  /// are checked.
  static String? matric(String? v) {
    final e = required(v, 'Matriculation number');
    if (e != null) return e;
    if (v!.trim().length > 40) return 'That looks too long';
    return null;
  }

  static String? phone(String? v) {
    final e = required(v, 'Phone number');
    if (e != null) return e;
    final digits = v!.replaceAll(RegExp(r'[\s\-]'), '');
    return _phonePattern.hasMatch(digits) ? null : 'Enter a valid phone number';
  }

  static String? email(String? v) {
    final e = required(v, 'Email address');
    if (e != null) return e;
    return _emailPattern.hasMatch(v!.trim()) ? null : 'Enter a valid email';
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Password is required';
    if (v.length < 8) return 'Use at least 8 characters';
    return null;
  }

  static String? session(String? v) {
    final e = required(v, 'Academic session');
    if (e != null) return e;
    return _sessionPattern.hasMatch(v!.trim())
        ? null
        : 'Use the format 2025/2026';
  }
}
