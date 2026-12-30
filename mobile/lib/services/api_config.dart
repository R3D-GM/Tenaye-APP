import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _envApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8000',
);

/// Holds the active backend base URL, with optional runtime override stored in
/// SharedPreferences so a prebuilt APK can point at a local Wi-Fi IP.
class ApiConfig {
  ApiConfig._();

  static const _prefsKey = 'tenaye.api_base_url';
  static String? _override;

  static String get defaultBaseUrl {
    if (const String.fromEnvironment('API_BASE_URL').isNotEmpty) {
      return _normalize(const String.fromEnvironment('API_BASE_URL'));
    }
    if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb) {
      return 'http://10.0.2.2:8000';
    }
    return _normalize(_envApiBaseUrl);
  }

  static String get baseUrl => _override ?? defaultBaseUrl;

  static bool get hasOverride => _override != null;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved != null && saved.trim().isNotEmpty) {
        _override = _normalize(saved);
      }
    } catch (_) {
      // Ignore storage errors in tests or restricted environments.
    }
  }

  static Future<void> setOverride(String? url) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = url?.trim() ?? '';
    if (trimmed.isEmpty) {
      _override = null;
      await prefs.remove(_prefsKey);
      return;
    }
    final normalized = _normalize(trimmed);
    _override = normalized;
    await prefs.setString(_prefsKey, normalized);
  }

  static String _normalize(String url) =>
      url.trim().replaceFirst(RegExp(r'/+$'), '');
}
