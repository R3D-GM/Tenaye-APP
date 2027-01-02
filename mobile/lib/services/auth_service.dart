import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

abstract interface class RefreshTokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

class SecureRefreshTokenStore implements RefreshTokenStore {
  SecureRefreshTokenStore({FlutterSecureStorage? storage})
      : _storage = storage ?? FlutterSecureStorage();

  static const _key = 'tenaye.refresh_token';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> delete() => _storage.delete(key: _key);
}

class AuthenticatedUser {
  const AuthenticatedUser({
    required this.id,
    required this.email,
    required this.fullName,
  });

  final String id;
  final String email;
  final String fullName;

  factory AuthenticatedUser.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final email = json['email'];
    final fullName = json['full_name'];
    if (id is! String || email is! String || fullName is! String) {
      throw const AuthApiException(
          'The server returned an invalid user profile.');
    }
    return AuthenticatedUser(id: id, email: email, fullName: fullName);
  }
}

class AuthApiException implements Exception {
  const AuthApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class AuthService {
  AuthService({
    http.Client? client,
    RefreshTokenStore? tokenStore,
    String? apiBaseUrl,
  })  : _client = client ?? http.Client(),
        _tokenStore = tokenStore ?? SecureRefreshTokenStore(),
        _apiBaseUrlOverride = apiBaseUrl?.replaceFirst(RegExp(r'/+$'), '');

  static final AuthService instance = AuthService();

  final http.Client _client;
  final RefreshTokenStore _tokenStore;
  final String? _apiBaseUrlOverride;
  String? _accessToken;
  AuthenticatedUser? currentUser;

  String get _apiBaseUrl => _apiBaseUrlOverride ?? ApiConfig.baseUrl;

  String? get accessToken => _accessToken;

  Future<bool> refreshAccessToken() async {
    try {
      await _refreshStoredToken();
      return true;
    } on AuthApiException catch (error) {
      if (error.statusCode == 401) {
        await _clearLocalSession();
        return false;
      }
      rethrow;
    }
  }

  Future<AuthenticatedUser> register({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final response = await _post('/api/v1/auth/register', {
      'full_name': fullName.trim(),
      'email': email.trim(),
      'password': password,
    });
    await _acceptTokens(_decodeObject(response));
    return _loadCurrentUser();
  }

  Future<AuthenticatedUser> login({
    required String email,
    required String password,
  }) async {
    final response = await _post('/api/v1/auth/login', {
      'email': email.trim(),
      'password': password,
    });
    await _acceptTokens(_decodeObject(response));
    return _loadCurrentUser();
  }

  Future<bool> restoreSession() async {
    if (await _tokenStore.read() == null) return false;

    try {
      await _refreshStoredToken();
      await _loadCurrentUser();
      return true;
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      await _clearLocalSession();
      return false;
    }
  }

  Future<void> logout() async {
    final refreshToken = await _tokenStore.read();
    if (refreshToken == null) {
      await _clearLocalSession();
      return;
    }

    try {
      final response = await _post('/api/v1/auth/logout', {
        'refresh_token': refreshToken,
      });
      _ensureSuccess(response);
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
    }

    await _clearLocalSession();
  }

  Future<void> verifyEmail({
    required String email,
    required String code,
  }) async {
    await _post('/api/v1/auth/verify-email', {
      'email': email.trim(),
      'code': code.trim(),
    });
  }

  Future<void> resendVerification({required String email}) async {
    await _post('/api/v1/auth/resend-verification', {
      'email': email.trim(),
    });
  }

  Future<void> requestPasswordReset({required String email}) async {
    await _post('/api/v1/auth/forgot-password', {
      'email': email.trim(),
    });
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _post('/api/v1/auth/reset-password', {
      'email': email.trim(),
      'code': code.trim(),
      'new_password': newPassword,
    });
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _sendAuthorized(
      (token) => _client.post(
        Uri.parse('$_apiBaseUrl/api/v1/auth/change-password'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'current_password': currentPassword,
          'new_password': newPassword,
        }),
      ),
    );
  }

  Future<void> deleteAccount() async {
    await _sendAuthorized(
      (token) => _client.delete(
        Uri.parse('$_apiBaseUrl/api/v1/auth/me'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ),
    );
    await _clearLocalSession();
  }

  Future<http.Response> _sendAuthorized(
    Future<http.Response> Function(String token) request, {
    bool retried = false,
  }) async {
    final token = _accessToken;
    if (token == null || token.isEmpty) {
      throw const AuthApiException('Sign in to continue.', statusCode: 401);
    }
    try {
      final response =
          await request(token).timeout(const Duration(seconds: 15));
      if (response.statusCode == 401 && !retried) {
        final refreshed = await refreshAccessToken();
        if (refreshed) {
          return await _sendAuthorized(request, retried: true);
        }
      }
      _ensureSuccess(response);
      return response;
    } on TimeoutException {
      throw const AuthApiException(
          'The server took too long to respond. Try again.');
    } on http.ClientException {
      throw const AuthApiException(
        'Could not reach the server. Check your connection and try again.',
      );
    }
  }

  Future<http.Response> _post(String path, Map<String, Object?> body) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$_apiBaseUrl$path'),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      _ensureSuccess(response);
      return response;
    } on TimeoutException {
      throw const AuthApiException(
          'The server took too long to respond. Try again.');
    } on http.ClientException {
      throw const AuthApiException(
        'Could not reach the server. Check your connection and try again.',
      );
    }
  }

  Future<http.Response> _get(String path, {String? accessToken}) async {
    try {
      final headers = <String, String>{'Accept': 'application/json'};
      if (accessToken != null) headers['Authorization'] = 'Bearer $accessToken';
      final response = await _client
          .get(Uri.parse('$_apiBaseUrl$path'), headers: headers)
          .timeout(const Duration(seconds: 15));
      _ensureSuccess(response);
      return response;
    } on TimeoutException {
      throw const AuthApiException(
          'The server took too long to respond. Try again.');
    } on http.ClientException {
      throw const AuthApiException(
        'Could not reach the server. Check your connection and try again.',
      );
    }
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;

    final message = switch (response.statusCode) {
      400 => _extractDetail(response) ??
          'The request could not be completed. Check your details.',
      401 => 'Email or password is incorrect, or the session has expired.',
      409 => 'An account with this email already exists.',
      422 =>
        'Check your details. Passwords must contain at least 12 characters.',
      >= 500 => 'The service is temporarily unavailable. Try again later.',
      _ => 'The request could not be completed. Try again.',
    };
    throw AuthApiException(message, statusCode: response.statusCode);
  }

  String? _extractDetail(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map && decoded['detail'] is String) {
        return decoded['detail'] as String;
      }
    } catch (_) {}
    return null;
  }

  Map<String, dynamic> _decodeObject(http.Response response) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const AuthApiException('The server returned an invalid response.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const AuthApiException('The server returned an invalid response.');
    }
    return decoded;
  }

  Future<void> _acceptTokens(Map<String, dynamic> response) async {
    final accessToken = response['access_token'];
    final refreshToken = response['refresh_token'];
    if (accessToken is! String || refreshToken is! String) {
      throw const AuthApiException(
          'The server returned invalid sign-in tokens.');
    }
    await _tokenStore.write(refreshToken);
    _accessToken = accessToken;
  }

  Future<void> _refreshStoredToken() async {
    final refreshToken = await _tokenStore.read();
    if (refreshToken == null) {
      throw const AuthApiException('Your session has expired.',
          statusCode: 401);
    }
    final response = await _post('/api/v1/auth/refresh', {
      'refresh_token': refreshToken,
    });
    await _acceptTokens(_decodeObject(response));
  }

  Future<AuthenticatedUser> _loadCurrentUser({bool retried = false}) async {
    final accessToken = _accessToken;
    if (accessToken == null) {
      throw const AuthApiException('Sign in to continue.', statusCode: 401);
    }

    try {
      final response = await _get(
        '/api/v1/auth/me',
        accessToken: accessToken,
      );
      currentUser = AuthenticatedUser.fromJson(_decodeObject(response));
      return currentUser!;
    } on AuthApiException catch (error) {
      if (error.statusCode != 401 || retried) rethrow;
      try {
        await _refreshStoredToken();
      } on AuthApiException catch (refreshError) {
        if (refreshError.statusCode == 401) await _clearLocalSession();
        rethrow;
      }
      return _loadCurrentUser(retried: true);
    }
  }

  Future<void> _clearLocalSession() async {
    _accessToken = null;
    currentUser = null;
    await _tokenStore.delete();
  }
}
