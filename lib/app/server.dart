import 'package:shared_preferences/shared_preferences.dart';

/// Where the database API lives. The build supplies a default
/// (--dart-define-from-file=config/*.json). On a phone the address can be
/// changed from the sign-in screen, so one APK works on any network.
class Server {
  static const _definedUrl = String.fromEnvironment('SUPABASE_URL');

  /// `same-origin` (web builds only) means the API sits behind the same address
  /// as the page, as on the hosted demo server where the URL is not known at build time.
  static String get buildUrl =>
      _definedUrl == 'same-origin' ? Uri.base.origin : _definedUrl;
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const _key = 'server.url';

  static String url = buildUrl;

  /// Set by the app root. Re-initialises Supabase against [url].
  static Future<void> Function(String url)? onChange;

  static Future<void> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      if (saved != null && normalize(saved) != null) url = saved;
    } catch (_) {
      // Storage can be unavailable. The build default still works.
    }
  }

  static Future<void> change(String newUrl) async {
    url = newUrl;
    try {
      final p = await SharedPreferences.getInstance();
      newUrl == buildUrl
          ? await p.remove(_key)
          : await p.setString(_key, newUrl);
    } catch (_) {}
    await onChange?.call(newUrl);
  }

  /// "10.42.0.1" becomes "http://10.42.0.1:54321". Returns null if unusable.
  static String? normalize(String input) {
    var s = input.trim();
    if (s.isEmpty) return null;
    if (!s.contains('://')) s = 'http://$s';
    final u = Uri.tryParse(s);
    if (u == null ||
        !RegExp(r'^[A-Za-z0-9.-]+$').hasMatch(u.host) ||
        !(u.scheme == 'http' || u.scheme == 'https')) {
      return null;
    }
    if (u.hasPort) return '${u.scheme}://${u.host}:${u.port}';
    // Bare addresses mean the laptop stack. Hosted Supabase is https on 443.
    return u.scheme == 'https' ? 'https://${u.host}' : 'http://${u.host}:54321';
  }

  /// "http://10.42.0.1:54321" shown as "10.42.0.1:54321".
  static String get display => url.replaceFirst(RegExp(r'^https?://'), '');
}
