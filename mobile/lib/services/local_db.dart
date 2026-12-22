import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local SQLite store for offline viewing, review drafts, pending uploads,
/// and local-only medication dose logs. On web, operations safely fall back to
/// an in-memory cache for the active session.
class LocalDb {
  LocalDb._();

  static final LocalDb instance = LocalDb._();

  Database? _db;
  final Map<String, String> _memMeta = {};
  Map<String, dynamic>? _memProfile;
  final Map<String, Map<String, dynamic>> _memDocuments = {};
  final Map<String, Map<String, dynamic>> _memRecords = {};
  final Map<String, Map<String, dynamic>> _memMedications = {};
  final Map<String, Map<String, dynamic>> _memReminders = {};
  final Map<String, Map<String, dynamic>> _memDrafts = {};
  final Set<String> _memDoseLogs = {};

  bool get _useSqlite => !kIsWeb;

  Future<Database?> _database() async {
    if (!_useSqlite) return null;
    if (_db != null) return _db;
    try {
      final dbPath = await getDatabasesPath();
      _db = await openDatabase(
        p.join(dbPath, 'tenaye_local.db'),
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE sync_meta (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE cached_profile (
              id TEXT PRIMARY KEY,
              json TEXT NOT NULL,
              updated_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE cached_documents (
              id TEXT PRIMARY KEY,
              json TEXT NOT NULL,
              updated_at TEXT,
              deleted_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE cached_records (
              id TEXT PRIMARY KEY,
              document_id TEXT NOT NULL,
              json TEXT NOT NULL,
              updated_at TEXT,
              deleted_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE cached_medications (
              id TEXT PRIMARY KEY,
              record_id TEXT NOT NULL,
              json TEXT NOT NULL,
              updated_at TEXT,
              deleted_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE local_reminders (
              id TEXT PRIMARY KEY,
              medication_id TEXT NOT NULL,
              json TEXT NOT NULL,
              updated_at TEXT,
              deleted_at TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE pending_uploads (
              document_id TEXT PRIMARY KEY,
              filename TEXT NOT NULL,
              mime_type TEXT,
              bytes_b64 TEXT NOT NULL,
              created_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE review_drafts (
              record_id TEXT PRIMARY KEY,
              json TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE local_dose_logs (
              dose_key TEXT PRIMARY KEY,
              medication_id TEXT NOT NULL,
              taken_date TEXT NOT NULL,
              taken_at TEXT NOT NULL
            )
          ''');
        },
      );
      return _db;
    } catch (_) {
      return null;
    }
  }

  Future<String?> getMeta(String key) async {
    final db = await _database();
    if (db == null) return _memMeta[key];
    final rows =
        await db.query('sync_meta', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setMeta(String key, String value) async {
    final db = await _database();
    if (db == null) {
      _memMeta[key] = value;
      return;
    }
    await db.insert(
      'sync_meta',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveProfile(Map<String, dynamic> profile) async {
    final db = await _database();
    if (db == null) {
      _memProfile = Map<String, dynamic>.from(profile);
      return;
    }
    await db.delete('cached_profile');
    await db.insert(
      'cached_profile',
      {
        'id': profile['id']?.toString() ?? 'me',
        'json': jsonEncode(profile),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, dynamic>?> getProfile() async {
    final db = await _database();
    if (db == null) return _memProfile;
    final rows = await db.query('cached_profile', limit: 1);
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(
      jsonDecode(rows.first['json'] as String) as Map,
    );
  }

  Future<void> upsertDocuments(List<Map<String, dynamic>> docs) async {
    final db = await _database();
    if (db == null) {
      for (final doc in docs) {
        final id = doc['id']?.toString();
        if (id == null) continue;
        if (doc['deleted_at'] != null) {
          _memDocuments.remove(id);
        } else {
          _memDocuments[id] = Map<String, dynamic>.from(doc);
        }
      }
      return;
    }
    final batch = db.batch();
    for (final doc in docs) {
      final id = doc['id']?.toString();
      if (id == null) continue;
      batch.insert(
        'cached_documents',
        {
          'id': id,
          'json': jsonEncode(doc),
          'updated_at': doc['updated_at']?.toString(),
          'deleted_at': doc['deleted_at']?.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> getDocuments() async {
    final db = await _database();
    if (db == null) return _memDocuments.values.toList();
    final rows = await db.query(
      'cached_documents',
      where: 'deleted_at IS NULL',
    );
    return rows
        .map((r) =>
            Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map))
        .toList();
  }

  Future<void> upsertRecords(List<Map<String, dynamic>> records) async {
    final db = await _database();
    if (db == null) {
      for (final rec in records) {
        final id = rec['id']?.toString();
        if (id == null) continue;
        if (rec['deleted_at'] != null) {
          _memRecords.remove(id);
        } else {
          _memRecords[id] = Map<String, dynamic>.from(rec);
        }
      }
      return;
    }
    final batch = db.batch();
    for (final rec in records) {
      final id = rec['id']?.toString();
      final docId = rec['document_id']?.toString();
      if (id == null || docId == null) continue;
      batch.insert(
        'cached_records',
        {
          'id': id,
          'document_id': docId,
          'json': jsonEncode(rec),
          'updated_at': rec['updated_at']?.toString(),
          'deleted_at': rec['deleted_at']?.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<Map<String, dynamic>?> getRecordByDocument(String documentId) async {
    final db = await _database();
    if (db == null) {
      for (final rec in _memRecords.values) {
        if (rec['document_id']?.toString() == documentId) return rec;
      }
      return null;
    }
    final rows = await db.query(
      'cached_records',
      where: 'document_id = ? AND deleted_at IS NULL',
      whereArgs: [documentId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(
      jsonDecode(rows.first['json'] as String) as Map,
    );
  }

  Future<void> upsertMedications(List<Map<String, dynamic>> meds) async {
    final db = await _database();
    if (db == null) {
      for (final med in meds) {
        final id = med['id']?.toString();
        if (id == null) continue;
        if (med['deleted_at'] != null) {
          _memMedications.remove(id);
        } else {
          _memMedications[id] = Map<String, dynamic>.from(med);
        }
      }
      return;
    }
    final batch = db.batch();
    for (final med in meds) {
      final id = med['id']?.toString();
      if (id == null) continue;
      batch.insert(
        'cached_medications',
        {
          'id': id,
          'record_id': med['record_id']?.toString() ?? '',
          'json': jsonEncode(med),
          'updated_at': med['updated_at']?.toString(),
          'deleted_at': med['deleted_at']?.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> getMedications() async {
    final db = await _database();
    if (db == null) return _memMedications.values.toList();
    final rows = await db.query(
      'cached_medications',
      where: 'deleted_at IS NULL',
    );
    return rows
        .map((r) =>
            Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map))
        .toList();
  }

  Future<void> upsertReminders(List<Map<String, dynamic>> reminders) async {
    final db = await _database();
    if (db == null) {
      for (final rem in reminders) {
        final id = rem['id']?.toString();
        if (id == null) continue;
        if (rem['deleted_at'] != null) {
          _memReminders.remove(id);
        } else {
          _memReminders[id] = Map<String, dynamic>.from(rem);
        }
      }
      return;
    }
    final batch = db.batch();
    for (final rem in reminders) {
      final id = rem['id']?.toString();
      if (id == null) continue;
      batch.insert(
        'local_reminders',
        {
          'id': id,
          'medication_id': rem['medication_id']?.toString() ?? '',
          'json': jsonEncode(rem),
          'updated_at': rem['updated_at']?.toString(),
          'deleted_at': rem['deleted_at']?.toString(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<Map<String, dynamic>>> getReminders() async {
    final db = await _database();
    if (db == null) return _memReminders.values.toList();
    final rows = await db.query(
      'local_reminders',
      where: 'deleted_at IS NULL',
    );
    return rows
        .map((r) =>
            Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map))
        .toList();
  }

  Future<void> queuePendingUpload({
    required String documentId,
    required String filename,
    String? mimeType,
    required Uint8List bytes,
  }) async {
    final db = await _database();
    if (db == null) return;
    await db.insert(
      'pending_uploads',
      {
        'document_id': documentId,
        'filename': filename,
        'mime_type': mimeType,
        'bytes_b64': base64Encode(bytes),
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> getPendingUploads() async {
    final db = await _database();
    if (db == null) return const [];
    return db.query('pending_uploads', orderBy: 'created_at ASC');
  }

  Future<void> removePendingUpload(String documentId) async {
    final db = await _database();
    if (db == null) return;
    await db.delete(
      'pending_uploads',
      where: 'document_id = ?',
      whereArgs: [documentId],
    );
  }

  Future<void> saveReviewDraft(
    String recordId,
    Map<String, dynamic> draftJson,
  ) async {
    final db = await _database();
    if (db == null) {
      _memDrafts[recordId] = Map<String, dynamic>.from(draftJson);
      return;
    }
    await db.insert(
      'review_drafts',
      {
        'record_id': recordId,
        'json': jsonEncode(draftJson),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, dynamic>?> getReviewDraft(String recordId) async {
    final db = await _database();
    if (db == null) return _memDrafts[recordId];
    final rows = await db.query(
      'review_drafts',
      where: 'record_id = ?',
      whereArgs: [recordId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(
      jsonDecode(rows.first['json'] as String) as Map,
    );
  }

  Future<void> deleteReviewDraft(String recordId) async {
    final db = await _database();
    if (db == null) {
      _memDrafts.remove(recordId);
      return;
    }
    await db.delete(
      'review_drafts',
      where: 'record_id = ?',
      whereArgs: [recordId],
    );
  }

  String _doseKey(String medicationId, DateTime day) {
    final dateStr =
        '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    return '$medicationId:$dateStr';
  }

  Future<bool> isMedicationTakenToday(String medicationId) async {
    final now = DateTime.now();
    final key = _doseKey(medicationId, now);
    final db = await _database();
    if (db == null) return _memDoseLogs.contains(key);
    final rows = await db.query(
      'local_dose_logs',
      where: 'dose_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> setMedicationTakenToday(
    String medicationId,
    bool taken,
  ) async {
    final now = DateTime.now();
    final key = _doseKey(medicationId, now);
    final dateStr =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final db = await _database();
    if (db == null) {
      if (taken) {
        _memDoseLogs.add(key);
      } else {
        _memDoseLogs.remove(key);
      }
      return;
    }
    if (taken) {
      await db.insert(
        'local_dose_logs',
        {
          'dose_key': key,
          'medication_id': medicationId,
          'taken_date': dateStr,
          'taken_at': now.toUtc().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } else {
      await db.delete(
        'local_dose_logs',
        where: 'dose_key = ?',
        whereArgs: [key],
      );
    }
  }

  Future<void> clearAll() async {
    _memMeta.clear();
    _memProfile = null;
    _memDocuments.clear();
    _memRecords.clear();
    _memMedications.clear();
    _memReminders.clear();
    _memDrafts.clear();
    _memDoseLogs.clear();

    final db = await _database();
    if (db == null) return;
    for (final table in const [
      'sync_meta',
      'cached_profile',
      'cached_documents',
      'cached_records',
      'cached_medications',
      'local_reminders',
      'pending_uploads',
      'review_drafts',
      'local_dose_logs',
    ]) {
      await db.delete(table);
    }
  }
}
