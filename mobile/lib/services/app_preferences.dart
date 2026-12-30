import 'package:shared_preferences/shared_preferences.dart';

/// Stores local user preferences (default explanation/assistant language
/// and reference-only Fayda ID).
class AppPreferences {
  AppPreferences._();

  static const _languageKey = 'tenaye.preferred_language';
  static const _faydaKey = 'tenaye.fayda_id';

  static String _language = 'en';
  static String _faydaId = '';

  static String get language => _language;
  static String get languageLabel =>
      _language == 'am' ? 'አማርኛ (Amharic)' : 'English';
  static String get faydaId => _faydaId;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLang = prefs.getString(_languageKey);
      if (savedLang == 'en' || savedLang == 'am') {
        _language = savedLang!;
      }
      _faydaId = prefs.getString(_faydaKey) ?? '';
    } catch (_) {
      // Ignore storage errors in tests.
    }
  }

  static Future<void> setLanguage(String code) async {
    if (code != 'en' && code != 'am') return;
    _language = code;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_languageKey, code);
    } catch (_) {}
  }

  static Future<void> setFaydaId(String value) async {
    _faydaId = value.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_faydaId.isEmpty) {
        await prefs.remove(_faydaKey);
      } else {
        await prefs.setString(_faydaKey, _faydaId);
      }
    } catch (_) {}
  }

  static Future<void> clear() async {
    _faydaId = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_faydaKey);
    } catch (_) {}
  }
}
