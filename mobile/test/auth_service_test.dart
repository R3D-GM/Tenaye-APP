import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tenaye/services/auth_service.dart';

class _MemoryRefreshTokenStore implements RefreshTokenStore {
  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async {
    token = value;
  }

  @override
  Future<void> delete() async {
    token = null;
  }
}

http.Response _jsonResponse(Map<String, Object?> body, int statusCode) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: {'content-type': 'application/json'},
  );
}

void main() {
  test('registration stores refresh token and loads the current user',
      () async {
    final tokenStore = _MemoryRefreshTokenStore();
    final client = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/register') {
        return _jsonResponse({
          'access_token': 'access-1',
          'refresh_token': 'refresh-1',
          'token_type': 'bearer',
          'expires_in': 900,
        }, 201);
      }
      if (request.url.path == '/api/v1/auth/me') {
        expect(request.headers['authorization'], 'Bearer access-1');
        return _jsonResponse({
          'id': 'user-1',
          'email': 'new@example.com',
          'full_name': 'New User',
        }, 200);
      }
      return http.Response('', 404);
    });
    final service = AuthService(
      client: client,
      tokenStore: tokenStore,
      apiBaseUrl: 'https://api.example.test',
    );

    final user = await service.register(
      fullName: 'New User',
      email: 'new@example.com',
      password: 'a-strong-password',
    );

    expect(user.email, 'new@example.com');
    expect(tokenStore.token, 'refresh-1');
  });

  test('session restoration rotates and replaces the refresh token', () async {
    final tokenStore = _MemoryRefreshTokenStore()..token = 'old-refresh';
    final client = MockClient((request) async {
      if (request.url.path == '/api/v1/auth/refresh') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['refresh_token'], 'old-refresh');
        return _jsonResponse({
          'access_token': 'access-2',
          'refresh_token': 'new-refresh',
          'token_type': 'bearer',
          'expires_in': 900,
        }, 200);
      }
      if (request.url.path == '/api/v1/auth/me') {
        expect(request.headers['authorization'], 'Bearer access-2');
        return _jsonResponse({
          'id': 'user-1',
          'email': 'new@example.com',
          'full_name': 'New User',
        }, 200);
      }
      return http.Response('', 404);
    });
    final service = AuthService(
      client: client,
      tokenStore: tokenStore,
      apiBaseUrl: 'https://api.example.test',
    );

    expect(await service.restoreSession(), isTrue);
    expect(tokenStore.token, 'new-refresh');
    expect(service.currentUser?.id, 'user-1');
  });

  test('logout sends refresh token and clears local storage', () async {
    final tokenStore = _MemoryRefreshTokenStore()..token = 'active-refresh';
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/auth/logout');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['refresh_token'], 'active-refresh');
      return http.Response('', 204);
    });
    final service = AuthService(
      client: client,
      tokenStore: tokenStore,
      apiBaseUrl: 'https://api.example.test',
    );

    await service.logout();

    expect(tokenStore.token, isNull);
  });
}
