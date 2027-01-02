import 'package:flutter/material.dart';

import '../../services/health_api_service.dart';
import '../../services/local_db.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_bar_logo.dart';

/// Opened from the review screen when the document is not valid.
class NotAPrescriptionScreen extends StatefulWidget {
  final String? recordId;
  final HealthApiService? api;
  final VoidCallback? onComplete;
  final bool isLabReport;

  const NotAPrescriptionScreen({
    super.key,
    this.recordId,
    this.api,
    this.onComplete,
    this.isLabReport = false,
  });

  @override
  State<NotAPrescriptionScreen> createState() => _NotAPrescriptionScreenState();
}

class _NotAPrescriptionScreenState extends State<NotAPrescriptionScreen> {
  final TextEditingController _reason = TextEditingController();
  late final HealthApiService _api = widget.api ?? HealthApiService();
  bool _rejecting = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _reject() async {
    final recordId = widget.recordId;
    if (recordId == null || recordId.isEmpty) {
      if (!mounted) return;
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      navigator.pop();
      navigator.pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No backend record ID found for this item.'),
        ),
      );
      return;
    }

    setState(() {
      _rejecting = true;
      _error = null;
    });
    try {
      await _api.rejectRecord(recordId);
      await LocalDb.instance.deleteReviewDraft(recordId);
      if (!mounted) return;
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      widget.onComplete?.call();
      navigator.pop(); // this screen
      navigator.pop(); // the review screen
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.isLabReport
                ? 'Record rejected. Please upload the correct lab report.'
                : 'Record rejected. Please upload the correct prescription.',
          ),
        ),
      );
    } on HealthApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _rejecting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(
            widget.isLabReport ? 'Not a lab report?' : 'Not a prescription?',
          ),
          actions: const [AppBarLogo()]),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isLabReport
                    ? 'If this document isn\'t a lab report, let us know so we can ask you to upload the correct one. It won\'t be added to your medical history.'
                    : 'If this document isn\'t a prescription, let us know so we can ask you to upload the correct one. It won\'t be added to your medical history.',
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _reason,
                minLines: 4,
                maxLines: 6,
                style:
                    const TextStyle(fontSize: 15, color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'What\'s wrong? (optional — not stored yet)',
                  hintStyle: const TextStyle(color: AppColors.textMuted),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.all(14),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.cardBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        const BorderSide(color: AppColors.accent, width: 1.5),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _rejecting ? null : _reject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                    side: const BorderSide(color: Color(0xFFE7C9C9)),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _rejecting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text(
                          'Reject this record',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _rejecting ? null : () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Go back',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
