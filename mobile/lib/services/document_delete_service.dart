import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'auth_service.dart';
import 'health_api_service.dart';
import 'local_db.dart';
import 'notification_service.dart';

Future<void> deleteDocumentEverywhere(
  String documentId,
  HealthApiService api,
) async {
  final auth = AuthService.instance;
  final uri = Uri.parse('${ApiConfig.baseUrl}/api/v1/documents/$documentId');

  Future<http.Response> send() => http.delete(uri, headers: {
        'Accept': 'application/json',
        'Authorization': 'Bearer ${auth.accessToken}',
      }).timeout(const Duration(seconds: 30));

  var response = await send();
  if (response.statusCode == 401 && await auth.refreshAccessToken()) {
    response = await send();
  }
  if (response.statusCode != 200) {
    throw Exception('Delete failed (${response.statusCode})');
  }

  final body = jsonDecode(response.body) as Map<String, dynamic>;
  final now = DateTime.now().toIso8601String();
  List<Map<String, dynamic>> removed(String key) => [
        for (final id in body[key] as List) {'id': id, 'deleted_at': now},
      ];

  // The server delete worked. Now tidy the copy saved on the phone.
  try {
    final db = LocalDb.instance;
    await db.upsertDocuments([
      {'id': documentId, 'deleted_at': now},
    ]);
    await db.upsertRecords(removed('record_ids'));
    await db.upsertMedications(removed('medication_ids'));
    await db.upsertReminders(removed('reminder_ids'));
    for (final id in body['record_ids'] as List) {
      await db.deleteReviewDraft(id.toString());
    }
    await NotificationService.instance.syncReminders(
      medications: await api.listMedications(),
      reminders: await api.listReminders(),
    );
  } catch (error) {
    debugPrint('Deleted, but local cleanup failed: $error');
  }
}
