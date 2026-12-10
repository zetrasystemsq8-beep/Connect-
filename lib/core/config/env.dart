/// Supabase credentials are injected at build time with --dart-define,
/// so no secrets are stored in source code.
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// true only when the build included Firebase's google-services.json
  static const pushEnabled = bool.fromEnvironment('PUSH_ENABLED');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
