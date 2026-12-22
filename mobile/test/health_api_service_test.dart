import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tenaye/services/auth_service.dart';
import 'package:tenaye/services/health_api_service.dart';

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

http.Response _jsonResponse(Object body, int statusCode) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: {'content-type': 'application/json'},
  );
}

Future<AuthService> _signedInAuth(MockClient authClient) async {
  final store = _MemoryRefreshTokenStore();
  final auth = AuthService(
    client: authClient,
    tokenStore: store,
    apiBaseUrl: 'https://api.example.test',
  );
  await auth.login(email: 'user@example.com', password: 'password1234');
  return auth;
}

void main() {
  test('listReminders and updateReminder call the expected endpoints',
      () async {
    final auth = await _signedInAuth(MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return _jsonResponse({
          'access_token': 'access-1',
          'refresh_token': 'refresh-1',
          'token_type': 'bearer',
          'expires_in': 900,
        }, 200);
      }
      if (request.url.path == '/api/v1/auth/me') {
        return _jsonResponse({
          'id': 'user-1',
          'email': 'user@example.com',
          'full_name': 'Test User',
        }, 200);
      }
      return http.Response('', 404);
    }));

    final api = HealthApiService(
      authService: auth,
      apiBaseUrl: 'https://api.example.test',
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer access-1');
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/medications/reminders') {
          return _jsonResponse([
            {
              'id': 'rem-1',
              'medication_id': 'med-1',
              'time_of_day': '08:00:00',
              'timezone': 'Africa/Addis_Ababa',
              'repeat_days': [1, 2, 3],
              'is_enabled': true,
            }
          ], 200);
        }
        if (request.method == 'PATCH' &&
            request.url.path == '/api/v1/medications/reminders/rem-1') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body, {
            'time_of_day': '09:30:00',
            'repeat_days': [1, 3, 5],
            'is_enabled': false,
          });
          return _jsonResponse({
            'id': 'rem-1',
            'medication_id': 'med-1',
            'time_of_day': '09:30:00',
            'timezone': 'Africa/Addis_Ababa',
            'repeat_days': [1, 3, 5],
            'is_enabled': false,
          }, 200);
        }
        return http.Response('', 404);
      }),
    );

    final reminders = await api.listReminders();
    expect(reminders, hasLength(1));
    expect(reminders.first['id'], 'rem-1');

    final updated = await api.updateReminder(
      reminderId: 'rem-1',
      timeOfDay: '09:30:00',
      repeatDays: [1, 3, 5],
      isEnabled: false,
    );
    expect(updated['is_enabled'], isFalse);
    expect(updated['time_of_day'], '09:30:00');
  });

  test('refreshes expired access token once and retries request', () async {
    final auth = await _signedInAuth(MockClient((request) async {
      if (request.url.path == '/api/v1/auth/login') {
        return _jsonResponse({
          'access_token': 'expired-access',
          'refresh_token': 'refresh-1',
          'token_type': 'bearer',
          'expires_in': 900,
        }, 200);
      }
      if (request.url.path == '/api/v1/auth/refresh') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['refresh_token'], 'refresh-1');
        return _jsonResponse({
          'access_token': 'fresh-access',
          'refresh_token': 'refresh-2',
          'token_type': 'bearer',
          'expires_in': 900,
        }, 200);
      }
      if (request.url.path == '/api/v1/auth/me') {
        return _jsonResponse({
          'id': 'user-1',
          'email': 'user@example.com',
          'full_name': 'Test User',
        }, 200);
      }
      return http.Response('', 404);
    }));

    var attempts = 0;
    final api = HealthApiService(
      authService: auth,
      apiBaseUrl: 'https://api.example.test',
      client: MockClient((request) async {
        attempts += 1;
        if (attempts == 1) {
          expect(request.headers['authorization'], 'Bearer expired-access');
          return http.Response('', 401);
        }
        expect(request.headers['authorization'], 'Bearer fresh-access');
        return _jsonResponse({'blood_type': 'O+'}, 200);
      }),
    );

    final profile = await api.getHealthProfile();
    expect(attempts, 2);
    expect(profile['blood_type'], 'O+');
  });
}
