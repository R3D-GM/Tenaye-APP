import 'package:flutter/material.dart';

import '../../models/prescription_record.dart';
import '../../services/health_api_service.dart';
import '../../services/local_db.dart';
import '../../theme/app_theme.dart';
import 'confirmed_record_screen.dart';
import 'not_a_prescription_screen.dart';
import '../../widgets/app_bar_logo.dart';

/// "Review and confirm": the person checks every field the app read
/// from the prescription or lab report and can edit any of them.
/// Nothing is saved until they tap "Confirm record".
class ReviewConfirmScreen extends StatefulWidget {
  final PrescriptionRecord? initial;
  final HealthApiService? api;
  final VoidCallback? onComplete;

  const ReviewConfirmScreen({
    super.key,
    this.initial,
    this.api,
    this.onComplete,
  });

  @override
  State<ReviewConfirmScreen> createState() => _ReviewConfirmScreenState();
}

class _ReviewConfirmScreenState extends State<ReviewConfirmScreen> {
  late final HealthApiService _api = widget.api ?? HealthApiService();
  late final bool _isLabReport = widget.initial?.isLabReport ?? false;
  late TextEditingController _facility;
  late TextEditingController _sampleDate;
  late List<Map<String, TextEditingController>> _medications;
  late List<Map<String, TextEditingController>> _testResults;
  late List<TextEditingController> _conditions;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final raw = initial?.rawJson ?? const <String, dynamic>{};
    _facility = TextEditingController(
      text: _isLabReport
          ? ((initial?.labName.isNotEmpty ?? false)
              ? initial!.labName
              : (initial?.facility ??
                  raw['lab_name']?.toString() ??
                  raw['laboratory']?.toString() ??
                  raw['hospital_name']?.toString() ??
                  ''))
          : (initial?.facility ?? raw['hospital_name']?.toString() ?? ''),
    );
    _sampleDate = TextEditingController(
      text: (initial?.sampleDate.isNotEmpty ?? false)
          ? initial!.sampleDate
          : (raw['sample_date']?.toString() ?? ''),
    );

    if (_isLabReport) {
      _medications = [];
      final extractedTests = raw['test_results'];
      if (extractedTests is List && extractedTests.isNotEmpty) {
        _testResults = extractedTests
            .map(
              (item) => _newTestResult(
                item is Map ? Map<String, dynamic>.from(item) : const {},
              ),
            )
            .toList();
      } else if (initial != null && initial.testResults.isNotEmpty) {
        _testResults =
            initial.testResults.map((item) => _newTestResult(item)).toList();
      } else {
        _testResults = [_newTestResult(const {})];
      }
    } else {
      _testResults = [];
      final extracted = raw['medications'];
      if (extracted is List && extracted.isNotEmpty) {
        _medications = extracted
            .map(
              (item) => _newMedication(
                item is Map ? Map<String, dynamic>.from(item) : const {},
              ),
            )
            .toList();
      } else {
        _medications = [
          _newMedication({
            'name': initial?.medicationName ?? '',
            'dosage': initial?.dosage ?? '',
            'frequency': initial?.frequency ?? '',
            'duration': initial?.duration ?? '',
            'instructions': initial?.instructions ?? '',
          }),
        ];
      }
    }
    final rawConditions = raw['conditions'];
    final extractedConditions = rawConditions is List
        ? rawConditions
            .map((c) => c?.toString().trim() ?? '')
            .where((c) => c.isNotEmpty)
            .toList()
        : (initial?.conditions ?? const <String>[]);
    _conditions = extractedConditions
        .map((condition) => TextEditingController(text: condition))
        .toList();
    _loadDraft();
  }

  Future<void> _loadDraft() async {
    final recordId = widget.initial?.recordId;
    if (recordId == null || recordId.isEmpty) return;
    final draft = await LocalDb.instance.getReviewDraft(recordId);
    if (draft == null || !mounted) return;
    setState(() {
      if (draft['hospital_name'] != null) {
        _facility.text = draft['hospital_name'].toString();
      }
      if (_isLabReport) {
        if (draft['sample_date'] != null) {
          _sampleDate.text = draft['sample_date'].toString();
        }
        final tests = draft['test_results'];
        if (tests is List && tests.isNotEmpty) {
          for (final test in _testResults) {
            for (final controller in test.values) {
              controller.dispose();
            }
          }
          _testResults = tests
              .map(
                (item) => _newTestResult(
                  item is Map ? Map<String, dynamic>.from(item) : const {},
                ),
              )
              .toList();
        }
      } else {
        final meds = draft['medications'];
        if (meds is List && meds.isNotEmpty) {
          for (final med in _medications) {
            for (final controller in med.values) {
              controller.dispose();
            }
          }
          _medications = meds
              .map(
                (item) => _newMedication(
                  item is Map ? Map<String, dynamic>.from(item) : const {},
                ),
              )
              .toList();
        }
      }
      final draftConditions = draft['conditions'];
      if (draftConditions is List) {
        for (final controller in _conditions) {
          controller.dispose();
        }
        _conditions = draftConditions
            .map((c) => TextEditingController(text: c?.toString() ?? ''))
            .toList();
      }
    });
  }

  void _saveDraft() {
    final recordId = widget.initial?.recordId;
    if (recordId == null || recordId.isEmpty) return;
    final conditionDraft = _conditions.map((c) => c.text).toList();
    if (_isLabReport) {
      LocalDb.instance.saveReviewDraft(recordId, {
        'hospital_name': _facility.text,
        'sample_date': _sampleDate.text,
        'conditions': conditionDraft,
        'test_results': _testResults
            .map((t) => {for (final e in t.entries) e.key: e.value.text})
            .toList(),
      });
    } else {
      LocalDb.instance.saveReviewDraft(recordId, {
        'hospital_name': _facility.text,
        'conditions': conditionDraft,
        'medications': _medications
            .map((m) => {for (final e in m.entries) e.key: e.value.text})
            .toList(),
      });
    }
  }

  Map<String, TextEditingController> _newMedication(
    Map<String, dynamic> values,
  ) =>
      {
        'name': TextEditingController(text: values['name']?.toString() ?? ''),
        'dosage':
            TextEditingController(text: values['dosage']?.toString() ?? ''),
        'frequency':
            TextEditingController(text: values['frequency']?.toString() ?? ''),
        'duration':
            TextEditingController(text: values['duration']?.toString() ?? ''),
        'instructions': TextEditingController(
            text: values['instructions']?.toString() ?? ''),
      };

  Map<String, TextEditingController> _newTestResult(
    Map<String, dynamic> values,
  ) =>
      {
        'test_name':
            TextEditingController(text: values['test_name']?.toString() ?? ''),
        'value':
            TextEditingController(text: values['value']?.toString() ?? ''),
        'unit': TextEditingController(text: values['unit']?.toString() ?? ''),
        'reference_range': TextEditingController(
            text: values['reference_range']?.toString() ?? ''),
        'status':
            TextEditingController(text: values['status']?.toString() ?? ''),
        'uncertainty': TextEditingController(
            text: values['uncertainty']?.toString() ?? ''),
      };

  @override
  void dispose() {
    _facility.dispose();
    _sampleDate.dispose();
    for (final med in _medications) {
      for (final controller in med.values) {
        controller.dispose();
      }
    }
    for (final test in _testResults) {
      for (final controller in test.values) {
        controller.dispose();
      }
    }
    for (final controller in _conditions) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _nullable(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _confirm() async {
    if (_saving) return;
    if (_isLabReport) {
      if (_testResults.any((test) => test['test_name']!.text.trim().isEmpty)) {
        setState(() => _error = 'Please enter a test name for each row.');
        return;
      }
    } else if (_medications.any((med) => med['name']!.text.trim().isEmpty)) {
      setState(() => _error = 'Please enter a medication name for each row.');
      return;
    }

    final recordId = widget.initial?.recordId;
    if (recordId == null || recordId.isEmpty) {
      setState(
          () => _error = 'Missing record ID. Please re-open the document.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final medsPayload = _isLabReport
        ? const <Map<String, dynamic>>[]
        : _medications
            .map(
              (med) => {
                'name': med['name']!.text.trim(),
                'dosage': _nullable(med['dosage']!.text),
                'frequency': _nullable(med['frequency']!.text),
                'duration': _nullable(med['duration']!.text),
                'instructions': _nullable(med['instructions']!.text),
              },
            )
            .toList();

    final testsPayload = _isLabReport
        ? _testResults
            .map(
              (test) => <String, dynamic>{
                'test_name': test['test_name']!.text.trim(),
                'value': _nullable(test['value']!.text),
                'unit': _nullable(test['unit']!.text),
                'reference_range': _nullable(test['reference_range']!.text),
                'status': _nullable(test['status']!.text),
                'uncertainty': _nullable(test['uncertainty']!.text),
              },
            )
            .toList()
        : const <Map<String, dynamic>>[];

    final conditionsPayload = _conditions
        .map((c) => c.text.trim())
        .where((c) => c.isNotEmpty)
        .toList();

    final confirmedJson = _isLabReport
        ? <String, dynamic>{
            ...?widget.initial?.rawJson,
            'document_type': 'lab_report',
            'hospital_name': _nullable(_facility.text),
            'lab_name': _nullable(_facility.text),
            'sample_date': _nullable(_sampleDate.text),
            'test_results': testsPayload,
            'conditions': conditionsPayload,
          }
        : <String, dynamic>{
            ...?widget.initial?.rawJson,
            'document_type':
                widget.initial?.rawJson?['document_type']?.toString() ??
                    'prescription',
            'hospital_name': _nullable(_facility.text),
            'medications': medsPayload,
            'conditions': conditionsPayload,
          };

    try {
      final saved = await _api.confirmRecord(recordId, confirmedJson);
      await LocalDb.instance.deleteReviewDraft(recordId);
      if (!mounted) return;
      final savedConfirmedJson =
          saved['confirmed_json'] is Map<String, dynamic>
              ? Map<String, dynamic>.from(saved['confirmed_json'] as Map)
              : confirmedJson;
      final confirmedRecord = _isLabReport
          ? PrescriptionRecord(
              recordId: saved['id']?.toString() ?? recordId,
              documentId: saved['document_id']?.toString() ??
                  widget.initial?.documentId,
              originalFilename: widget.initial?.originalFilename,
              documentType: 'lab_report',
              recordStatus: 'confirmed',
              documentStatus: 'processed',
              medicationName: '',
              dosage: '',
              frequency: '',
              duration: '',
              doctor: widget.initial?.doctor ?? '',
              facility: _facility.text.trim(),
              labName: _facility.text.trim(),
              sampleDate: _sampleDate.text.trim(),
              testResults: testsPayload,
              conditions: conditionsPayload,
              dateLabel: PrescriptionRecord.formatDateLabel(
                saved['confirmed_at']?.toString(),
              ),
              confirmed: true,
              rawJson: widget.initial?.rawJson,
              confirmedJson: savedConfirmedJson,
            )
          : PrescriptionRecord(
              recordId: saved['id']?.toString() ?? recordId,
              documentId: saved['document_id']?.toString() ??
                  widget.initial?.documentId,
              originalFilename: widget.initial?.originalFilename,
              documentType: 'prescription',
              recordStatus: 'confirmed',
              documentStatus: 'processed',
              medicationName: medsPayload.first['name'] ?? '',
              dosage: medsPayload.first['dosage'] ?? '',
              frequency: medsPayload.first['frequency'] ?? '',
              duration: medsPayload.first['duration'] ?? '',
              instructions: medsPayload.first['instructions'] ?? '',
              doctor: widget.initial?.doctor ?? '',
              facility: _facility.text.trim(),
              conditions: conditionsPayload,
              dateLabel: PrescriptionRecord.formatDateLabel(
                saved['confirmed_at']?.toString(),
              ),
              confirmed: true,
              rawJson: widget.initial?.rawJson,
              confirmedJson: savedConfirmedJson,
            );
      widget.onComplete?.call();
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ConfirmedRecordScreen(
            record: confirmedRecord,
            api: _api,
          ),
        ),
      );
    } on HealthApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('Review and confirm'),
          actions: const [AppBarLogo()]),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Note
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline,
                        size: 20, color: AppColors.accentDark),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Check every field before confirming. Nothing is saved to your record until you confirm.',
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.4,
                          color: AppColors.accentDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              _buildField(
                _isLabReport
                    ? 'Lab or hospital name (optional)'
                    : 'Hospital or clinic (optional)',
                _facility,
              ),

              if (_isLabReport) ...[
                _buildField('Sample date (optional)', _sampleDate),
                for (var i = 0; i < _testResults.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8, top: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _testResults.length == 1
                                ? 'Test result'
                                : 'Test result ${i + 1}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (_testResults.length > 1)
                          IconButton(
                            tooltip: 'Remove test result',
                            onPressed: () {
                              setState(() {
                                for (final controller
                                    in _testResults.removeAt(i).values) {
                                  controller.dispose();
                                }
                              });
                              _saveDraft();
                            },
                            icon: const Icon(
                              Icons.delete_outline,
                              color: AppColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  _buildField('Test name', _testResults[i]['test_name']!),
                  _buildField('Value', _testResults[i]['value']!),
                  _buildField('Unit (optional)', _testResults[i]['unit']!),
                  _buildField(
                    'Reference range (optional)',
                    _testResults[i]['reference_range']!,
                  ),
                  _buildField('Status (optional)', _testResults[i]['status']!),
                  _buildField(
                    'Uncertainty / note (optional)',
                    _testResults[i]['uncertainty']!,
                  ),
                ],
                TextButton.icon(
                  onPressed: () {
                    setState(
                      () => _testResults.add(_newTestResult(const {})),
                    );
                    _saveDraft();
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Add another test result'),
                  style:
                      TextButton.styleFrom(foregroundColor: AppColors.accent),
                ),
              ] else ...[
                for (var i = 0; i < _medications.length; i++) ...[
                  if (_medications.length > 1 || i == 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8, top: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _medications.length == 1
                                  ? 'Medication'
                                  : 'Medication ${i + 1}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          if (_medications.length > 1)
                            IconButton(
                              tooltip: 'Remove medication',
                              onPressed: () {
                                setState(() {
                                  for (final controller
                                      in _medications.removeAt(i).values) {
                                    controller.dispose();
                                  }
                                });
                                _saveDraft();
                              },
                              icon: const Icon(
                                Icons.delete_outline,
                                color: AppColors.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  _buildField('Medication name', _medications[i]['name']!),
                  _buildField('Dosage', _medications[i]['dosage']!),
                  _buildField('Frequency', _medications[i]['frequency']!),
                  _buildField('Duration', _medications[i]['duration']!),
                  _buildField('Instructions (optional)',
                      _medications[i]['instructions']!),
                ],
                TextButton.icon(
                  onPressed: () {
                    setState(
                      () => _medications.add(_newMedication(const {})),
                    );
                    _saveDraft();
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Add another medication'),
                  style:
                      TextButton.styleFrom(foregroundColor: AppColors.accent),
                ),
              ],

              const SizedBox(height: 12),
              const Text(
                'Conditions written on this document',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Only keep or add a condition if it is stated on the document or confirmed by your doctor. Confirmed conditions are added to My Care.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < _conditions.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _conditions[i],
                          onChanged: (_) => _saveDraft(),
                          style: const TextStyle(
                              fontSize: 15, color: AppColors.textPrimary),
                          decoration: InputDecoration(
                            hintText: 'e.g. Iron deficiency',
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                  color: AppColors.cardBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                  color: AppColors.accent, width: 1.5),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove condition',
                        onPressed: () {
                          setState(() => _conditions.removeAt(i).dispose());
                          _saveDraft();
                        },
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              TextButton.icon(
                onPressed: () {
                  setState(() => _conditions.add(TextEditingController()));
                  _saveDraft();
                },
                icon: const Icon(Icons.add),
                label: const Text('Add condition'),
                style: TextButton.styleFrom(foregroundColor: AppColors.accent),
              ),

              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Colors.redAccent)),
              ],
              const SizedBox(height: 10),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _confirm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Confirm record',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: TextButton(
                  onPressed: _saving
                      ? null
                      : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => NotAPrescriptionScreen(
                                recordId: widget.initial?.recordId,
                                api: _api,
                                onComplete: widget.onComplete,
                                isLabReport: _isLabReport,
                              ),
                            ),
                          ),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary),
                  child: Text(
                    _isLabReport ? 'Not a lab report?' : 'Not a prescription?',
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField(String label, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            onChanged: (_) => _saveDraft(),
            style: const TextStyle(fontSize: 16, color: AppColors.textPrimary),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              suffixIcon: const Icon(Icons.edit_outlined,
                  size: 20, color: AppColors.textMuted),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
        ],
      ),
    );
  }
}
