import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'auth_service.dart';

const _defaultApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://127.0.0.1:8000',
);

class HealthApiException implements Exception {
  const HealthApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class HealthApiService {
  HealthApiService({
    http.Client? client,
    AuthService? authService,
    String? apiBaseUrl,
  })  : _client = client ?? http.Client(),
        _authService = authService ?? AuthService.instance,
        _apiBaseUrl = (apiBaseUrl ?? _defaultApiBaseUrl).replaceFirst(
          RegExp(r'/+$'),
          '',
        );

  final http.Client _client;
  final AuthService _authService;
  final String _apiBaseUrl;

  Future<Map<String, dynamic>> listDocuments() async {
    final response = await _get('/api/v1/documents');
    return {'documents': _decodeList(response)};
  }

  Future<Map<String, dynamic>> uploadDocument({
    required String documentId,
    required File file,
  }) async {
    final uri = Uri.parse('$_apiBaseUrl/api/v1/documents');
    final accessToken = await _accessToken();

    try {
      final request = http.MultipartRequest('POST', uri)
        ..fields['document_id'] = documentId
        ..headers['Authorization'] = 'Bearer $accessToken'
        ..headers['Accept'] = 'application/json'
        ..files.add(await http.MultipartFile.fromPath('file', file.path));

      final streamed = await _client.send(request).timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamed);
      _ensureSuccess(response);
      return _decodeObject(response);
    } on TimeoutException {
      throw const HealthApiException('The upload took too long. Try again.');
    } on http.ClientException {
      throw const HealthApiException('Could not reach the server. Check your connection.');
    } on FileSystemException {
      throw const HealthApiException('The selected file could not be read.');
    }
  }

  Future<Map<String, dynamic>> processDocument(String documentId) async {
    final response = await _post('/api/v1/documents/$documentId/process', {});
    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> getRecordByDocument(String documentId) async {
    final response = await _get('/api/v1/records/by-document/$documentId');
    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> confirmRecord(
    String recordId,
    Map<String, dynamic> confirmedJson,
  ) async {
    final response = await _patch(
      '/api/v1/records/$recordId/confirm',
      {'confirmed_json': confirmedJson},
    );
    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> rejectRecord(String recordId) async {
    final response = await _patch('/api/v1/records/$recordId/reject', {});
    return _decodeObject(response);
  }

  Future<String> getExplanation(String recordId, String language) async {
    final response = await _get(
      '/api/v1/records/$recordId/explanation?language=$language',
    );
    final object = _decodeObject(response);
    final text = object['text'];
    if (text is! String) {
      throw const HealthApiException('The server returned an invalid explanation.');
    }
    return text;
  }

  Future<List<Map<String, dynamic>>> listMedications() async {
    final response = await _get('/api/v1/medications');
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createReminder({
    required String medicationId,
    required String timeOfDay,
    required String timezone,
    required List<int> repeatDays,
  }) async {
    final response = await _post('/api/v1/medications/$medicationId/reminders', {
      'time_of_day': timeOfDay,
      'timezone': timezone,
      'repeat_days': repeatDays,
    });
    return _decodeObject(response);
  }

  Future<void> deleteReminder(String reminderId) async {
    await _delete('/api/v1/medications/reminders/$reminderId');
  }

  Future<String> _accessToken() async {
    final token = _authService.accessToken;
    if (token == null || token.isEmpty) {
      throw const HealthApiException('Please sign in again.', statusCode: 401);
    }
    return token;
  }

  Future<http.Response> _get(String path) async {
    final token = await _accessToken();
    return _send(() => _client.get(
      Uri.parse('$_apiBaseUrl$path'),
      headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      },
    ));
  }

  Future<http.Response> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final token = await _accessToken();
    return _send(() => _client.post(
      Uri.parse('$_apiBaseUrl$path'),
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    ));
  }

  Future<http.Response> _patch(
    String path,
    Map<String, dynamic> body,
  ) async {
    final token = await _accessToken();
    return _send(() => _client.patch(
      Uri.parse('$_apiBaseUrl$path'),
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    ));
  }

  Future<http.Response> _delete(String path) async {
    final token = await _accessToken();
    return _send(() => _client.delete(
      Uri.parse('$_apiBaseUrl$path'),
      headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      },
    ));
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      final response = await request().timeout(const Duration(seconds: 30));
      _ensureSuccess(response);
      return response;
    } on TimeoutException {
      throw const HealthApiException('The server took too long to respond.');
    } on http.ClientException {
      throw const HealthApiException('Could not reach the server. Check your connection.');
    }
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;

    final message = switch (response.statusCode) {
      401 => 'Please sign in again.',
      409 => 'The request conflicts with the current record state.',
      422 => 'Check the submitted details and try again.',
      503 => 'The AI service is temporarily unavailable.',
      >= 500 => 'The service is temporarily unavailable.',
      _ => 'The request could not be completed.',
    };
    throw HealthApiException(message, statusCode: response.statusCode);
  }

  Map<String, dynamic> _decodeObject(http.Response response) {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const HealthApiException('The server returned an invalid response.');
    }
    return decoded;
  }

  List<Map<String, dynamic>> _decodeList(http.Response response) {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) {
      throw const HealthApiException('The server returned an invalid response.');
    }
    return decoded.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const HealthApiException('The server returned an invalid item.');
      }
      return item;
    }).toList(growable: false);
  }
}
