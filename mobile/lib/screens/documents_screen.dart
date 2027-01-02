import 'package:flutter/material.dart';

import '../models/prescription_record.dart';
import '../services/document_delete_service.dart';
import '../services/health_api_service.dart';
import '../services/local_db.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/document_card.dart';
import '../widgets/green_header.dart';
import 'prescription/add_prescription_sheet.dart';
import 'prescription/confirmed_record_screen.dart';
import 'prescription/review_confirm_screen.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key, this.api});

  final HealthApiService? api;

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  late final HealthApiService _api = widget.api ?? HealthApiService();
  List<PrescriptionRecord> _documents = [];
  int _pendingUploadsCount = 0;
  bool _loading = true;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final pending = await LocalDb.instance.getPendingUploads();
    try {
      final result = await _api.listDocuments();
      final rawDocs =
          (result['documents'] as List).cast<Map<String, dynamic>>();
      await LocalDb.instance.upsertDocuments(rawDocs);
      final cachedRecords = <Map<String, dynamic>>[];
      final records = await Future.wait(
        rawDocs.map((doc) async {
          Map<String, dynamic>? recordJson;
          if (doc['status'] == 'processed') {
            try {
              recordJson = await _api.getRecordByDocument(doc['id'].toString());
              cachedRecords.add(recordJson);
            } on HealthApiException {
              recordJson = null;
            }
          }
          return PrescriptionRecord.fromDocumentAndRecord(
            document: doc,
            record: recordJson,
          );
        }),
      );
      if (cachedRecords.isNotEmpty) {
        await LocalDb.instance.upsertRecords(cachedRecords);
      }
      if (!mounted) return;
      setState(() {
        _documents = records;
        _pendingUploadsCount = pending.length;
        _loading = false;
      });
    } on HealthApiException catch (error) {
      final cachedDocs = await LocalDb.instance.getDocuments();
      if (cachedDocs.isNotEmpty) {
        final records = await Future.wait(
          cachedDocs.map((doc) async {
            final recordJson = await LocalDb.instance
                .getRecordByDocument(doc['id'].toString());
            return PrescriptionRecord.fromDocumentAndRecord(
              document: doc,
              record: recordJson,
            );
          }),
        );
        if (!mounted) return;
        setState(() {
          _documents = records;
          _pendingUploadsCount = pending.length;
          _loading = false;
        });
        return;
      }
      if (!mounted) return;
      setState(() {
        _pendingUploadsCount = pending.length;
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _syncPending() async {
    try {
      await SyncService.instance.syncNow(_api);
      await _load();
    } on HealthApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  List<PrescriptionRecord> get _filtered {
    if (_query.isEmpty) return _documents;
    return _documents.where((doc) {
      final text =
          '${doc.title} ${doc.doctorLine} ${doc.displayName} ${doc.labName} ${doc.originalFilename ?? ''}'
              .toLowerCase();
      return text.contains(_query);
    }).toList();
  }

  Future<void> _upload() async {
    await showAddPrescriptionSheet(
      context,
      api: _api,
      onComplete: () {
        if (mounted) _load();
      },
    );
  }

  Future<void> _confirmDelete(PrescriptionRecord record) async {
    final documentId = record.documentId;
    if (documentId == null) return;

    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this document?'),
        content: const Text(
          'The file, its results, its medicines and their reminders '
          'will be removed. You cannot undo this.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await deleteDocumentEverywhere(documentId, _api);
      if (!mounted) return;
      await _load();
      messenger.showSnackBar(
        const SnackBar(content: Text('Document deleted.')),
      );
    } catch (error) {
      debugPrint('Delete failed: $error');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete. Please try again.')),
      );
    }
  }

  Future<void> _retryProcessing(String documentId) async {
    try {
      final doc = await _api.processDocument(documentId);
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            doc['status'] == 'processed'
                ? 'Document processed. Tap it to review and confirm.'
                : 'Could not read this document as a prescription or lab report.',
          ),
        ),
      );
    } on HealthApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    }
  }

  void _openRecord(PrescriptionRecord record) {
    if (record.confirmed) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ConfirmedRecordScreen(record: record, api: _api),
        ),
      );
      return;
    }

    if (record.isPendingReview && record.recordId != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReviewConfirmScreen(
            initial: record,
            api: _api,
            onComplete: _load,
          ),
        ),
      );
      return;
    }

    if (record.isRejected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This record was rejected during review.'),
        ),
      );
      return;
    }

    final documentId = record.documentId;
    if (documentId == null) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                record.originalFilename ?? record.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                record.documentStatus == 'failed'
                    ? 'This file could not be read automatically. You can try processing it again or upload a clearer photo.'
                    : 'This document has not been processed yet.',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _retryProcessing(documentId);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Process document'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasDocuments = _documents.isNotEmpty;

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GreenHeader(
            title: 'Documents',
            subtitle: hasDocuments
                ? '${_documents.length} saved in your wallet'
                : 'Keep your medical papers safe',
            child: Row(
              children: [
                Expanded(
                  child: hasDocuments
                      ? TextFormField(
                          initialValue: _query,
                          onChanged: (value) => setState(
                              () => _query = value.trim().toLowerCase()),
                          style: const TextStyle(
                              fontSize: 15, color: AppColors.textPrimary),
                          decoration: InputDecoration(
                            hintText: 'Search documents',
                            hintStyle:
                                const TextStyle(color: AppColors.textMuted),
                            prefixIcon: const Icon(Icons.search,
                                color: AppColors.accent),
                            isDense: true,
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _load,
                  icon: const Icon(Icons.refresh, color: Colors.white),
                ),
                IconButton(
                  tooltip: 'Upload document',
                  onPressed: _upload,
                  icon: const Icon(Icons.add_circle,
                      size: 34, color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_pendingUploadsCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.warningBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.warningBorder),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_upload_outlined,
                        color: AppColors.warningIcon),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '$_pendingUploadsCount queued offline upload(s)',
                        style: const TextStyle(color: AppColors.warningText),
                      ),
                    ),
                    TextButton(
                      onPressed: _syncPending,
                      child: const Text('Sync now'),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.accent),
                  )
                : _error != null
                    ? _buildErrorState()
                    : !hasDocuments
                        ? _buildEmptyState()
                        : _buildList(),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_filtered.isEmpty) {
      return const Center(
        child: Text(
          'No documents match your search.',
          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(
            16, 0, 6, 20 + MediaQuery.paddingOf(context).bottom),
        itemCount: _filtered.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final record = _filtered[index];
          return Row(
            children: [
              Expanded(
                child: DocumentCard(
                  record: record,
                  onTap: () => _openRecord(record),
                ),
              ),
              IconButton(
                tooltip: 'Delete',
                onPressed: () => _confirmDelete(record),
                icon: const Icon(Icons.delete_outline,
                    color: AppColors.textMuted),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined,
                size: 44, color: AppColors.textMuted),
            const SizedBox(height: 14),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _load,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 30,
              backgroundColor: AppColors.accentSoft,
              child: Icon(Icons.description_outlined,
                  size: 30, color: AppColors.accent),
            ),
            const SizedBox(height: 18),
            const Text(
              'No documents yet',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Upload a prescription or lab result to get started.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _upload,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text(
                  '+ Upload document',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
