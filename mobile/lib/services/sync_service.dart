import 'dart:convert';
import 'dart:typed_data';

import 'health_api_service.dart';
import 'local_db.dart';
import 'notification_service.dart';

/// Coordinates offline pending uploads and incremental `/api/v1/sync/pull`.
class SyncService {
  SyncService._();

  static final SyncService instance = SyncService._();
  static const _lastSyncKey = 'last_sync_at';

  Future<int> flushPendingUploads(HealthApiService api) async {
    final pending = await LocalDb.instance.getPendingUploads();
    var uploadedCount = 0;
    for (final item in pending) {
      final documentId = item['document_id']?.toString();
      final filename = item['filename']?.toString() ?? 'prescription.jpg';
      final mimeType = item['mime_type']?.toString();
      final bytesB64 = item['bytes_b64']?.toString();
      if (documentId == null || bytesB64 == null) continue;

      final bytes = Uint8List.fromList(base64Decode(bytesB64));
      await api.uploadDocument(
        documentId: documentId,
        bytes: bytes,
        filename: filename,
        mimeType: mimeType,
      );
      await api.processDocument(documentId);
      await LocalDb.instance.removePendingUpload(documentId);
      uploadedCount += 1;
    }
    return uploadedCount;
  }

  Future<void> syncNow(HealthApiService api) async {
    await flushPendingUploads(api);

    final since = await LocalDb.instance.getMeta(_lastSyncKey);
    final payload = await api.syncPull(since: since);

    if (payload['profile'] is Map) {
      await LocalDb.instance.saveProfile(
        Map<String, dynamic>.from(payload['profile'] as Map),
      );
    }
    if (payload['documents'] is List) {
      await LocalDb.instance.upsertDocuments(
        (payload['documents'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
      );
    }
    if (payload['records'] is List) {
      await LocalDb.instance.upsertRecords(
        (payload['records'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
      );
    }
    if (payload['medications'] is List) {
      await LocalDb.instance.upsertMedications(
        (payload['medications'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
      );
    }
    if (payload['reminders'] is List) {
      await LocalDb.instance.upsertReminders(
        (payload['reminders'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
      );
    }

    final serverTime = payload['server_time']?.toString();
    if (serverTime != null && serverTime.isNotEmpty) {
      await LocalDb.instance.setMeta(_lastSyncKey, serverTime);
    }

    final meds = await LocalDb.instance.getMedications();
    final reminders = await LocalDb.instance.getReminders();
    await NotificationService.instance.syncReminders(
      medications: meds,
      reminders: reminders,
    );
  }
}
