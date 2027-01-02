import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/prescription_record.dart';
import '../../services/health_api_service.dart';
import '../../services/local_db.dart';
import '../../theme/app_theme.dart';
import 'review_confirm_screen.dart';
import 'unreadable_document_screen.dart';

/// "Reading your prescription" loading screen.
/// Uploads the selected image bytes, runs OCR + extraction on the backend,
/// and opens Review & Confirm (or UnreadableDocumentScreen on failure).
class ReadingPrescriptionScreen extends StatefulWidget {
  final XFile image;
  final VoidCallback onRetake;
  final HealthApiService? api;
  final VoidCallback? onComplete;

  const ReadingPrescriptionScreen({
    super.key,
    required this.image,
    required this.onRetake,
    this.api,
    this.onComplete,
  });

  @override
  State<ReadingPrescriptionScreen> createState() =>
      _ReadingPrescriptionScreenState();
}

class _ReadingPrescriptionScreenState extends State<ReadingPrescriptionScreen> {
  late final HealthApiService _api = widget.api ?? HealthApiService();
  String? _error;
  String _stageTitle = 'Uploading your document…';
  String _stageSubtitle = 'Sending photo securely (Step 1 of 3)';
  double _progress = 0.25;

  @override
  void initState() {
    super.initState();
    _process();
  }

  String _newUuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> _process() async {
    final documentId = _newUuid();
    final bytes = await widget.image.readAsBytes();
    final filename =
        widget.image.name.isEmpty ? 'document.jpg' : widget.image.name;
    try {
      setState(() {
        _stageTitle = 'Uploading your document…';
        _stageSubtitle = 'Sending photo securely (Step 1 of 3)';
        _progress = 0.25;
      });
      await _api.uploadDocument(
        documentId: documentId,
        bytes: bytes,
        filename: filename,
        mimeType: widget.image.mimeType,
      );
      if (!mounted) return;
      setState(() {
        _stageTitle = 'Reading document text…';
        _stageSubtitle = 'Extracting details with AI (Step 2 of 3)';
        _progress = 0.65;
      });
      final document = await _api.processDocument(documentId);
      if (!mounted) return;
      final docType = document['document_type']?.toString();
      if (document['status'] != 'processed' ||
          (docType != 'prescription' && docType != 'lab_report')) {
        await Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => UnreadableDocumentScreen(onRetake: widget.onRetake),
          ),
        );
        return;
      }
      setState(() {
        _stageTitle = 'Preparing review…';
        _stageSubtitle = 'Loading extracted fields (Step 3 of 3)';
        _progress = 0.9;
      });
      final recordJson = await _api.getRecordByDocument(documentId);
      if (!mounted) return;
      final record = PrescriptionRecord.fromDocumentAndRecord(
        document: document,
        record: recordJson,
      );
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ReviewConfirmScreen(
            initial: record,
            api: _api,
            onComplete: widget.onComplete,
          ),
        ),
      );
    } on HealthApiException catch (error) {
      if (error.isTimeout) {
        if (mounted) {
          setState(
            () => _error =
                'Document processing is taking longer than expected. It may still finish in the background — check Documents in a minute, or try again.',
          );
        }
        return;
      }
      if (error.statusCode == null) {
        await LocalDb.instance.queuePendingUpload(
          documentId: documentId,
          filename: filename,
          mimeType: widget.image.mimeType,
          bytes: bytes,
        );
        widget.onComplete?.call();
        if (mounted) {
          setState(
            () => _error =
                'You appear to be offline. This document was queued and will upload when you sync.',
          );
        }
        return;
      }
      if (mounted) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not process this image. Check your connection and try again.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: _error == null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 56,
                        height: 56,
                        child: CircularProgressIndicator(
                          strokeWidth: 4,
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Text(
                        _stageTitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _stageSubtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 18),
                      LinearProgressIndicator(
                        value: _progress,
                        color: AppColors.accent,
                        backgroundColor: AppColors.accentSoft,
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline,
                          size: 44, color: Colors.redAccent),
                      const SizedBox(height: 16),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: () {
                          setState(() => _error = null);
                          _process();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Try again'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Go back'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
