import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'auth_service.dart';

class ProfileApiException implements Exception {
  const ProfileApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// The person's health profile, as stored by the backend.
class HealthProfileData {
  const HealthProfileData({
    this.dateOfBirth,
    this.gender,
    this.heightCm,
    this.weightKg,
    this.bloodType,
    this.allergies = const <String>[],
    this.conditions = const <String>[],
    this.emergencyContactName,
    this.emergencyContactPhone,
    this.emergencyContactRelation,
  });

  /// "YYYY-MM-DD"
  final String? dateOfBirth;
  final String? gender;
  final double? heightCm;
  final double? weightKg;
  final String? bloodType;
  final List<String> allergies;
  final List<String> conditions;
  final String? emergencyContactName;
  final String? emergencyContactPhone;
  final String? emergencyContactRelation;

  static const List<String> bloodTypes = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  /// Values the backend accepts, with the text we show to people.
  static const Map<String, String> genderLabels = {
    'female': 'Female',
    'male': 'Male',
    'non_binary': 'Non-binary',
    'intergender': 'Intergender',
    'prefer_not_to_say': 'Prefer not to say',
  };

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "12 Mar 1998"
  static String formatDate(DateTime date) =>
      '${date.day} ${_months[date.month - 1]} ${date.year}';

  /// "1998-03-12"
  static String toIsoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static bool _isBlank(String? value) => value == null || value.trim().isEmpty;

  static String? _clean(String? value) {
    final text = value?.trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  /// True when the person has not filled in anything yet.
  bool get isEmpty =>
      dateOfBirth == null &&
      gender == null &&
      heightCm == null &&
      weightKg == null &&
      bloodType == null &&
      allergies.isEmpty &&
      conditions.isEmpty &&
      _isBlank(emergencyContactName) &&
      _isBlank(emergencyContactPhone) &&
      _isBlank(emergencyContactRelation);

  factory HealthProfileData.fromJson(Map<String, dynamic> json) {
    return HealthProfileData(
      dateOfBirth: json['date_of_birth'] as String?,
      gender: json['gender'] as String?,
      heightCm: _toDouble(json['height_cm']),
      weightKg: _toDouble(json['weight_kg']),
      bloodType: json['blood_type'] as String?,
      allergies: _toStringList(json['allergies']),
      conditions: _toStringList(json['conditions']),
      emergencyContactName: json['emergency_contact_name'] as String?,
      emergencyContactPhone: json['emergency_contact_phone'] as String?,
      emergencyContactRelation: json['emergency_contact_relation'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'date_of_birth': dateOfBirth,
      'gender': gender,
      'height_cm': heightCm,
      'weight_kg': weightKg,
      'blood_type': bloodType,
      'allergies': allergies,
      'conditions': conditions,
      'emergency_contact_name': _clean(emergencyContactName),
      'emergency_contact_phone': _clean(emergencyContactPhone),
      'emergency_contact_relation': _clean(emergencyContactRelation),
    };
  }

  // The backend may send numbers as text, like "170.5".
  static double? _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  static List<String> _toStringList(Object? value) {
    if (value is List) return value.whereType<String>().toList();
    return <String>[];
  }
}

/// Reads and saves the health profile: GET and PUT /api/v1/profile
class ProfileService {
  ProfileService({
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

  Uri get _uri => Uri.parse('$_apiBaseUrl/api/v1/profile');

  Future<HealthProfileData> getProfile() async {
    final response = await _send(
      (token) => _client.get(_uri, headers: _headers(token)),
    );
    return HealthProfileData.fromJson(_decodeObject(response));
  }

  Future<HealthProfileData> saveProfile(HealthProfileData profile) async {
    final response = await _send(
      (token) => _client.put(
        _uri,
        headers: {..._headers(token), 'Content-Type': 'application/json'},
        body: jsonEncode(profile.toJson()),
      ),
    );
    return HealthProfileData.fromJson(_decodeObject(response));
  }

  Map<String, String> _headers(String token) => {
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      };

  /// Sends the request. If the sign-in has expired (401), it refreshes the
  /// sign-in once and tries again.
  Future<http.Response> _send(
    Future<http.Response> Function(String token) request,
  ) async {
    try {
      return await _attempt(request);
    } on ProfileApiException catch (error) {
      if (error.statusCode != 401) rethrow;

      final bool refreshed;
      try {
        refreshed = await _authService.refreshAccessToken();
      } on AuthApiException catch (authError) {
        throw ProfileApiException(
          authError.message,
          statusCode: authError.statusCode,
        );
      }
      if (!refreshed) rethrow;
      return _attempt(request);
    }
  }

  Future<http.Response> _attempt(
    Future<http.Response> Function(String token) request,
  ) async {
    final token = _authService.accessToken;
    if (token == null || token.isEmpty) {
      throw const ProfileApiException('Please sign in again.', statusCode: 401);
    }

    try {
      final response =
          await request(token).timeout(const Duration(seconds: 20));
      _ensureSuccess(response);
      return response;
    } on TimeoutException {
      throw const ProfileApiException('The server took too long to respond.');
    } on http.ClientException {
      throw const ProfileApiException(
        'Could not reach the server. Check your connection.',
      );
    }
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;

    final message = switch (response.statusCode) {
      401 => 'Please sign in again.',
      422 => 'Please check the details you entered.',
      >= 500 => 'The service is temporarily unavailable.',
      _ => 'The request could not be completed.',
    };
    throw ProfileApiException(message, statusCode: response.statusCode);
  }

  Map<String, dynamic> _decodeObject(http.Response response) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ProfileApiException(
          'The server returned an invalid response.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ProfileApiException(
          'The server returned an invalid response.');
    }
    return decoded;
  }
}
