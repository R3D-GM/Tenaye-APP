import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/prescription_record.dart';
import '../../services/app_preferences.dart';
import '../../services/health_api_service.dart';
import '../../services/pdf_export_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/document_card.dart';
import '../../widgets/app_bar_logo.dart';

/// A confirmed prescription or lab report: its details plus a plain-language
/// "What this means" box that fetches English or Amharic explanations
/// from the backend.
class ConfirmedRecordScreen extends StatefulWidget {
  final PrescriptionRecord record;
  final HealthApiService? api;

  const ConfirmedRecordScreen({
    super.key,
    required this.record,
    this.api,
  });

  @override
  State<ConfirmedRecordScreen> createState() => _ConfirmedRecordScreenState();
}

class _ConfirmedRecordScreenState extends State<ConfirmedRecordScreen> {
  late final HealthApiService _api = widget.api ?? HealthApiService();
  late String _language = AppPreferences.language; // 'en' or 'am'
  final Map<String, String> _explanations = {};
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadExplanation(_language);
  }

  Future<void> _loadExplanation(String language) async {
    final recordId = widget.record.recordId;
    if (recordId == null || recordId.isEmpty) {
      setState(() {
        _error = 'No record ID available to load an explanation.';
      });
      return;
    }
    if (_explanations.containsKey(language)) {
      setState(() {
        _language = language;
        _error = null;
      });
      return;
    }
    setState(() {
      _language = language;
      _loading = true;
      _error = null;
    });
    try {
      final text = await _api.getExplanation(recordId, language);
      if (!mounted) return;
      setState(() {
        _explanations[language] = text;
        _loading = false;
      });
    } on HealthApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final who = record.facility.isNotEmpty
        ? ' · ${record.facility}'
        : (record.doctor.isNotEmpty ? ' · ${record.doctor}' : '');
    final confirmedJson = record.confirmedJson;
    final medList = confirmedJson?['medications'] is List
        ? confirmedJson!['medications'] as List
        : const [];
    final rawLabTests = confirmedJson?['test_results'];
    final testResults = rawLabTests is List
        ? rawLabTests
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : record.testResults;
    final rawConditions = confirmedJson?['conditions'];
    final conditions = rawConditions is List
        ? rawConditions
            .map((e) => e?.toString().trim() ?? '')
            .where((e) => e.isNotEmpty)
            .toList()
        : record.conditions;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Export / Share PDF',
            icon: const Icon(Icons.share_outlined),
            onPressed: () async {
              try {
                await PdfExportService.sharePrescriptionRecord(
                  record: record,
                  explanation: _explanations[_language],
                );
              } catch (error) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Could not export PDF: $error')),
                );
              }
            },
          ),
          const AppBarLogo(),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            // Title + status
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    record.displayName,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: RecordStatusChip(confirmed: true),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Confirmed on ${record.dateLabel}$who',
              style:
                  const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 18),

            // Details card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Column(
                children: record.isLabReport
                    ? [
                        _detailRow(
                          'Type',
                          const Text('Lab report', style: _valueStyle),
                        ),
                        if (record.labName.isNotEmpty ||
                            record.facility.isNotEmpty) ...[
                          const Divider(height: 1, color: AppColors.cardBorder),
                          _detailRow(
                            'Laboratory',
                            Text(
                              record.labName.isNotEmpty
                                  ? record.labName
                                  : record.facility,
                              style: _valueStyle,
                            ),
                          ),
                        ],
                        if (record.sampleDate.isNotEmpty) ...[
                          const Divider(height: 1, color: AppColors.cardBorder),
                          _detailRow(
                            'Sample date',
                            Text(record.sampleDate, style: _valueStyle),
                          ),
                        ],
                        const Divider(height: 1, color: AppColors.cardBorder),
                        _detailRow(
                          'Tests',
                          Text(
                            testResults.length == 1
                                ? '1 test result'
                                : '${testResults.length} test results',
                            style: _valueStyle,
                          ),
                        ),
                        const Divider(height: 1, color: AppColors.cardBorder),
                        _detailRow(
                          'Source',
                          record.documentId != null
                              ? InkWell(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => _SourceDocumentScreen(
                                        documentId: record.documentId!,
                                        filename: record.originalFilename ??
                                            'Original document',
                                        api: _api,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    record.originalFilename ?? 'View document',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.accent,
                                    ),
                                  ),
                                )
                              : Text(
                                  record.originalFilename ??
                                      'Uploaded lab report',
                                  style: _valueStyle,
                                ),
                        ),
                      ]
                    : [
                        _detailRow(
                          'Frequency',
                          Text(
                            record.frequency.isEmpty ? '—' : record.frequency,
                            style: _valueStyle,
                          ),
                        ),
                        const Divider(height: 1, color: AppColors.cardBorder),
                        _detailRow(
                          'Duration',
                          Text(
                            record.duration.isEmpty ? '—' : record.duration,
                            style: _valueStyle,
                          ),
                        ),
                        if (record.instructions.isNotEmpty) ...[
                          const Divider(height: 1, color: AppColors.cardBorder),
                          _detailRow(
                            'Instructions',
                            Text(record.instructions, style: _valueStyle),
                          ),
                        ],
                        if (medList.length > 1) ...[
                          const Divider(height: 1, color: AppColors.cardBorder),
                          _detailRow(
                            'Medications',
                            Text('${medList.length} confirmed',
                                style: _valueStyle),
                          ),
                        ],
                        const Divider(height: 1, color: AppColors.cardBorder),
                        _detailRow(
                          'Source',
                          record.documentId != null
                              ? InkWell(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => _SourceDocumentScreen(
                                        documentId: record.documentId!,
                                        filename: record.originalFilename ??
                                            'Original document',
                                        api: _api,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    record.originalFilename ?? 'View document',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.accent,
                                    ),
                                  ),
                                )
                              : Text(
                                  record.originalFilename ??
                                      'Uploaded prescription',
                                  style: _valueStyle,
                                ),
                        ),
                      ],
              ),
            ),
            if (record.isLabReport) ...[
              const SizedBox(height: 22),
              const Text(
                'TEST RESULTS',
                style: TextStyle(
                  fontSize: 12,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              if (testResults.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.cardBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: const Text(
                    'No test result rows were saved for this report.',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                )
              else
                for (final test in testResults) _buildTestResultCard(test),
            ],
            if (conditions.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text(
                'CONFIRMED CONDITIONS',
                style: TextStyle(
                  fontSize: 12,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final condition in conditions)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        condition,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.accentDark,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),

            // "What this means" + EN / AM switch
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'WHAT THIS MEANS',
                    style: TextStyle(
                      fontSize: 12,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                _languageButton('en', 'EN'),
                _languageButton('am', 'AM'),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: _loading
                  ? const Row(
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.accent,
                          ),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Loading plain-language explanation…',
                            style: TextStyle(
                              fontSize: 14,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    )
                  : _error != null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _error!,
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () => _loadExplanation(_language),
                              child: const Text('Try again'),
                            ),
                          ],
                        )
                      : Text(
                          _explanations[_language] ?? '',
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.5,
                            color: AppColors.textPrimary,
                          ),
                        ),
            ),
            const SizedBox(height: 12),
            Text(
              _language == 'am'
                  ? 'ይህ አጠቃላይ መረጃ እንጂ የሕክምና ምክር አይደለም። ሁልጊዜ የሐኪምዎን መመሪያ ይከተሉ።'
                  : 'This is general information, not medical advice. Always follow your doctor\'s instructions.',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  static const TextStyle _valueStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  Widget _buildTestResultCard(Map<String, dynamic> test) {
    final name = test['test_name']?.toString().trim() ?? 'Test';
    final value = test['value']?.toString().trim() ?? '';
    final unit = test['unit']?.toString().trim() ?? '';
    final range = test['reference_range']?.toString().trim() ?? '';
    final status = test['status']?.toString().trim() ?? '';
    final uncertainty = test['uncertainty']?.toString().trim() ?? '';
    final displayValue = [value, unit].where((p) => p.isNotEmpty).join(' ');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (status.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.warningBackground,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    status,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.warningText,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            displayValue.isEmpty ? '—' : displayValue,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.accentDark,
            ),
          ),
          if (range.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Reference range: $range',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (uncertainty.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Note: $uncertainty',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _detailRow(String label, Widget value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style:
                  const TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
          ),
          Expanded(child: Align(alignment: Alignment.centerLeft, child: value)),
        ],
      ),
    );
  }

  Widget _languageButton(String code, String label) {
    final selected = _language == code;
    return InkWell(
      onTap: () => _loadExplanation(code),
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.accent : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}

class _SourceDocumentScreen extends StatefulWidget {
  const _SourceDocumentScreen({
    required this.documentId,
    required this.filename,
    required this.api,
  });

  final String documentId;
  final String filename;
  final HealthApiService api;

  @override
  State<_SourceDocumentScreen> createState() => _SourceDocumentScreenState();
}

class _SourceDocumentScreenState extends State<_SourceDocumentScreen> {
  late final Future<Uint8List> _bytesFuture =
      widget.api.getDocumentFileBytes(widget.documentId);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:
          AppBar(title: Text(widget.filename), actions: const [AppBarLogo()]),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: FutureBuilder<Uint8List>(
            future: _bytesFuture,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'Could not load document image: ${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: AppColors.accent),
                );
              }
              if (widget.filename.toLowerCase().endsWith('.pdf')) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.picture_as_pdf_outlined,
                          size: 48,
                          color: AppColors.textMuted,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'PDF preview is not available in-app yet. '
                          'Use the share button to export the summary PDF.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: InteractiveViewer(
                    child: Image.memory(
                      snapshot.data!,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
