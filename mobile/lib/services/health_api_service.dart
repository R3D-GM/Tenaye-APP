import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'api_config.dart';
import 'auth_service.dart';

class HealthApiException implements Exception {
  const HealthApiException(this.message,
      {this.statusCode, this.isTimeout = false});

  final String message;
  final int? statusCode;

  /// True when this came from the client giving up waiting for a
  /// response (a slow server), as opposed to a real connectivity
  /// failure (no network at all). The two look identical as a plain
  /// "statusCode == null" check, so this flag is how callers tell them
  /// apart without guessing.
  final bool isTimeout;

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
        _apiBaseUrlOverride = apiBaseUrl?.replaceFirst(RegExp(r'/+$'), '');

  final http.Client _client;
  final AuthService _authService;
  final String? _apiBaseUrlOverride;

  String get _apiBaseUrl => _apiBaseUrlOverride ?? ApiConfig.baseUrl;

  Future<Map<String, dynamic>> listDocuments() async {
    final response = await _get('/api/v1/documents');
    return {'documents': _decodeList(response)};
  }

  Future<Uint8List> getDocumentFileBytes(String documentId) async {
    final response = await _get('/api/v1/documents/$documentId/file');
    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> uploadDocument({
    required String documentId,
    required Uint8List bytes,
    required String filename,
    String? mimeType,
  }) async {
    return _uploadDocumentAttempt(
      documentId: documentId,
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
    );
  }

  MediaType _resolveMediaType(String filename, String? mimeType) {
    if (mimeType != null && mimeType.contains('/')) {
      return MediaType.parse(mimeType);
    }
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) {
      return MediaType('image', 'png');
    }
    if (lower.endsWith('.pdf')) {
      return MediaType('application', 'pdf');
    }
    return MediaType('image', 'jpeg');
  }

  Future<Map<String, dynamic>> _uploadDocumentAttempt({
    required String documentId,
    required Uint8List bytes,
    required String filename,
    String? mimeType,
    bool retried = false,
  }) async {
    final uri = Uri.parse('$_apiBaseUrl/api/v1/documents');
    final accessToken = await _accessToken();

    try {
      final request = http.MultipartRequest('POST', uri)
        ..fields['document_id'] = documentId
        ..headers['Authorization'] = 'Bearer $accessToken'
        ..headers['Accept'] = 'application/json'
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            bytes,
            filename: filename,
            contentType: _resolveMediaType(filename, mimeType),
          ),
        );

      final streamed =
          await _client.send(request).timeout(const Duration(seconds: 30));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 401 && !retried) {
        final refreshed = await _tryRefreshSession();
        if (refreshed) {
          return await _uploadDocumentAttempt(
            documentId: documentId,
            bytes: bytes,
            filename: filename,
            mimeType: mimeType,
            retried: true,
          );
        }
      }
      _ensureSuccess(response);
      return _decodeObject(response);
    } on TimeoutException {
      throw const HealthApiException(
        'The upload took too long. Try again.',
        isTimeout: true,
      );
    } on http.ClientException {
      throw const HealthApiException(
          'Could not reach the server. Check your connection.');
    }
  }

  Future<Map<String, dynamic>> processDocument(String documentId) async {
    final response = await _post(
      '/api/v1/documents/$documentId/process',
      {},
      timeout: const Duration(minutes: 2),
    );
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
      throw const HealthApiException(
          'The server returned an invalid explanation.');
    }
    return text;
  }

  Future<List<Map<String, dynamic>>> listMedications() async {
    final response = await _get('/api/v1/medications');
    return _decodeList(response);
  }

  Future<List<Map<String, dynamic>>> listReminders() async {
    final response = await _get('/api/v1/medications/reminders');
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> getHealthProfile() async {
    final response = await _get('/api/v1/profile');
    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> updateHealthProfile(
    Map<String, dynamic> profile,
  ) async {
    final response = await _put('/api/v1/profile', profile);
    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> createReminder({
    required String medicationId,
    required String timeOfDay,
    required String timezone,
    required List<int> repeatDays,
    bool isEnabled = true,
  }) async {
    final response =
        await _post('/api/v1/medications/$medicationId/reminders', {
      'time_of_day': timeOfDay,
      'timezone': timezone,
      'repeat_days': repeatDays,
      'is_enabled': isEnabled,
    });
    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> updateReminder({
    required String reminderId,
    String? timeOfDay,
    String? timezone,
    List<int>? repeatDays,
    bool? isEnabled,
  }) async {
    final body = <String, dynamic>{};
    if (timeOfDay != null) {
      body['time_of_day'] = timeOfDay;
    }
    if (timezone != null) {
      body['timezone'] = timezone;
    }
    if (repeatDays != null) {
      body['repeat_days'] = repeatDays;
    }
    if (isEnabled != null) {
      body['is_enabled'] = isEnabled;
    }
    final response =
        await _patch('/api/v1/medications/reminders/$reminderId', body);
    return _decodeObject(response);
  }

  Future<void> deleteReminder(String reminderId) async {
    await _delete('/api/v1/medications/reminders/$reminderId');
  }

  Future<Map<String, dynamic>> syncPull({String? since}) async {
    final query = since != null && since.isNotEmpty
        ? '?since=${Uri.encodeQueryComponent(since)}'
        : '';
    final response = await _get('/api/v1/sync/pull$query');
    return _decodeObject(response);
  }

  Future<Map<String, dynamic>> askAssistant({
    required String question,
    String language = 'auto',
    String? imageBase64,
    String? imageMimeType,
    String? audioBase64,
    String? audioMimeType,
    List<Map<String, String>>? history,
    bool speak = false,
  }) async {
    final body = <String, dynamic>{
      'question': question,
      'language': language,
      'speak': speak,
    };
    if (imageBase64 != null && imageBase64.isNotEmpty) {
      body['image_base64'] = imageBase64;
      body['image_mime_type'] = imageMimeType ?? 'image/jpeg';
    }
    if (audioBase64 != null && audioBase64.isNotEmpty) {
      body['audio_base64'] = audioBase64;
      body['audio_mime_type'] = audioMimeType ?? 'audio/mp4';
    }
    if (history != null && history.isNotEmpty) {
      body['history'] = history;
    }
    final response = await _post(
      '/api/v1/assistant/ask',
      body,
      timeout: const Duration(seconds: 60),
    );
    return _decodeObject(response);
  }

  Future<Uint8List> speakAssistant(String text) async {
    final response = await _post(
      '/api/v1/assistant/speak',
      {'text': text},
      timeout: const Duration(seconds: 45),
    );
    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> getHealthTips() async {
    final response = await _get('/api/v1/assistant/tips');
    return _decodeObject(response);
  }

  Future<bool> _tryRefreshSession() async {
    try {
      return await _authService.refreshAccessToken();
    } on AuthApiException catch (error) {
      throw HealthApiException(error.message, statusCode: error.statusCode);
    }
  }

  Future<String> _accessToken() async {
    final token = _authService.accessToken;
    if (token == null || token.isEmpty) {
      throw const HealthApiException('Please sign in again.', statusCode: 401);
    }
    return token;
  }

  Future<http.Response> _get(String path) async {
    return _send(
      (token) => _client.get(
        Uri.parse('$_apiBaseUrl$path'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ),
    );
  }

  Future<http.Response> _post(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    return _send(
      (token) => _client.post(
        Uri.parse('$_apiBaseUrl$path'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      ),
      timeout: timeout,
    );
  }

  Future<http.Response> _patch(
    String path,
    Map<String, dynamic> body,
  ) async {
    return _send(
      (token) => _client.patch(
        Uri.parse('$_apiBaseUrl$path'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      ),
    );
  }

  Future<http.Response> _put(
    String path,
    Map<String, dynamic> body,
  ) async {
    return _send(
      (token) => _client.put(
        Uri.parse('$_apiBaseUrl$path'),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      ),
    );
  }

  Future<http.Response> _delete(String path) async {
    return _send(
      (token) => _client.delete(
        Uri.parse('$_apiBaseUrl$path'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ),
    );
  }

  Future<http.Response> _send(
    Future<http.Response> Function(String token) request, {
    Duration timeout = const Duration(seconds: 30),
    bool retried = false,
  }) async {
    final token = await _accessToken();
    try {
      final response = await request(token).timeout(timeout);
      if (response.statusCode == 401 && !retried) {
        final refreshed = await _tryRefreshSession();
        if (refreshed) {
          return await _send(request, timeout: timeout, retried: true);
        }
      }
      _ensureSuccess(response);
      return response;
    } on TimeoutException {
      throw const HealthApiException(
        'The server took too long to respond.',
        isTimeout: true,
      );
    } on http.ClientException {
      throw const HealthApiException(
          'Could not reach the server. Check your connection.');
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
      throw const HealthApiException(
          'The server returned an invalid response.');
    }
    return decoded;
  }

  List<Map<String, dynamic>> _decodeList(http.Response response) {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) {
      throw const HealthApiException(
          'The server returned an invalid response.');
    }
    return decoded.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const HealthApiException('The server returned an invalid item.');
      }
      return item;
    }).toList(growable: false);
  }
}
