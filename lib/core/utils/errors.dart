import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/auth_repository.dart';

/// One place that turns any backend error into a message a student can act on.
String friendlyError(Object e) {
  final raw = e.toString().toLowerCase();
  if (raw.contains('socketexception') || raw.contains('failed host lookup')) {
    return 'No internet connection. Check your data or Wi-Fi and try again.';
  }
  if (e is PostgrestException) {
    if (e.code == '23505') return 'That already exists.';
    if (e.code == 'P0001') return e.message;
    if (e.message.toLowerCase().contains('row-level security')) {
      return 'You do not have permission to do that.';
    }
    if (e.code == '23514') return 'Some of the details are not valid. Please check and try again.';
  }
  if (e is StorageException) return e.message;
  return friendlyAuthError(e);
}
