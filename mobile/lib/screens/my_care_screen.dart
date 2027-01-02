import 'package:flutter/material.dart';

import '../models/prescription_record.dart';
import '../services/app_preferences.dart';
import '../services/auth_service.dart';
import '../services/health_api_service.dart';
import '../services/local_db.dart';
import '../services/profile_service.dart';
import '../theme/app_theme.dart';
import '../widgets/green_header.dart';
import 'medications_screen.dart';
import 'prescription/confirmed_record_screen.dart';

String _t(String en, String am) => AppPreferences.language == 'am' ? am : en;

class _LabFinding {
  const _LabFinding({
    required this.record,
    required this.testName,
    required this.valueText,
    required this.referenceRange,
    required this.statusLabel,
    required this.isHighOrLow,
  });

  final PrescriptionRecord record;
  final String testName;
  final String valueText;
  final String referenceRange;
  final String statusLabel;
  final bool isHighOrLow;
}

class MyCareScreen extends StatefulWidget {
  const MyCareScreen({
    super.key,
    required this.api,
    required this.authService,
    this.onGoToDocuments,
    this.refreshKey = 0,
  });

  final HealthApiService api;
  final AuthService authService;
  final VoidCallback? onGoToDocuments;
  final int refreshKey;

  @override
  State<MyCareScreen> createState() => _MyCareScreenState();
}

class _MyCareScreenState extends State<MyCareScreen> {
  late final ProfileService _profiles =
      ProfileService(authService: widget.authService);
  List<String> _conditions = [];
  List<_LabFinding> _labFindings = [];
  List<PrescriptionRecord> _confirmedLabs = [];
  int? _medicineCount;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _loadConditions();
  }

  @override
  void didUpdateWidget(covariant MyCareScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshKey != oldWidget.refreshKey) {
      _loadConditions();
    }
  }

  static String _formatLabStatus(String raw) {
    final trimmed = raw.trim();
    switch (trimmed.toLowerCase()) {
      case 'h':
        return _t('High (H)', 'ከፍተኛ (H)');
      case 'l':
        return _t('Low (L)', 'ዝቅተኛ (L)');
      case 'hh':
        return _t('Very high (HH)', 'በጣም ከፍተኛ (HH)');
      case 'll':
        return _t('Very low (LL)', 'በጣም ዝቅተኛ (LL)');
      default:
        return trimmed;
    }
  }

  static bool _isNormalStatus(String raw) {
    const normalLabels = {
      '',
      'normal',
      'n',
      'within range',
      'within normal limits',
      'wnl',
      'negative',
      'neg',
      'ok',
    };
    return normalLabels.contains(raw.trim().toLowerCase());
  }

  Future<void> _loadConditions() async {
    List<String> mergedConditions = [];
    final findings = <_LabFinding>[];
    final confirmedLabs = <PrescriptionRecord>[];
    bool profileLoaded = false;

    try {
      final profile = await _profiles.getProfile();
      mergedConditions = List<String>.from(profile.conditions);
      profileLoaded = true;
    } catch (error) {
      debugPrint('Could not load conditions: $error');
    }

    try {
      final docsResult = await widget.api.listDocuments();
      final rawDocs =
          (docsResult['documents'] as List).cast<Map<String, dynamic>>();
      final labDocs = rawDocs
          .where((doc) =>
              doc['document_type'] == 'lab_report' &&
              doc['status'] == 'processed')
          .toList();

      final records = await Future.wait(
        labDocs.map((doc) async {
          Map<String, dynamic>? recordJson;
          try {
            recordJson =
                await widget.api.getRecordByDocument(doc['id'].toString());
          } on HealthApiException {
            recordJson = await LocalDb.instance
                .getRecordByDocument(doc['id'].toString());
          }
          if (recordJson == null || recordJson['status'] != 'confirmed') {
            return null;
          }
          return PrescriptionRecord.fromDocumentAndRecord(
            document: doc,
            record: recordJson,
          );
        }),
      );

      final seenConditions =
          mergedConditions.map((c) => c.trim().toLowerCase()).toSet();

      for (final record in records.whereType<PrescriptionRecord>()) {
        confirmedLabs.add(record);

        for (final condition in record.conditions) {
          final key = condition.trim().toLowerCase();
          if (key.isNotEmpty && seenConditions.add(key)) {
            mergedConditions.add(condition.trim());
          }
        }

        for (final test in record.testResults) {
          final rawStatus = test['status']?.toString().trim() ?? '';
          if (_isNormalStatus(rawStatus)) continue;
          final testName = test['test_name']?.toString().trim() ?? '';
          if (testName.isEmpty) continue;
          final value = test['value']?.toString().trim() ?? '';
          final unit = test['unit']?.toString().trim() ?? '';
          final range = test['reference_range']?.toString().trim() ?? '';
          findings.add(
            _LabFinding(
              record: record,
              testName: testName,
              valueText: [value, unit].where((p) => p.isNotEmpty).join(' '),
              referenceRange: range,
              statusLabel: _formatLabStatus(rawStatus),
              isHighOrLow: const {'h', 'l', 'hh', 'll'}
                  .contains(rawStatus.toLowerCase()),
            ),
          );
        }
      }
    } catch (error) {
      debugPrint('Could not load confirmed lab findings: $error');
    }

    if (!mounted) return;
    setState(() {
      _conditions = mergedConditions;
      _labFindings = findings;
      _confirmedLabs = confirmedLabs;
      _loading = false;
      _failed = !profileLoaded && mergedConditions.isEmpty && findings.isEmpty;
    });
  }

  @override
  Widget build(BuildContext context) {
    final totalConditionsCount = _conditions.length + _labFindings.length;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: Column(
          children: [
            GreenHeader(
              title: _t('My Care', 'የጤና ክትትል'),
              subtitle: _t('Your health, all in one place', 'ጤናዎ ሁሉ በአንድ ቦታ'),
              child: Row(
                children: [
                  _summary(Icons.medication_outlined,
                      _medicineCount?.toString(), _t('Medicines', 'መድኃኒቶች')),
                  const SizedBox(width: 12),
                  _summary(
                      Icons.monitor_heart_outlined,
                      _loading || _failed ? null : '$totalConditionsCount',
                      _t('Conditions', 'የጤና ሁኔታዎች')),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: TabBar(
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(11),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: AppColors.accentDark,
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                tabs: [
                  Tab(text: _t('Medicines', 'መድኃኒቶች')),
                  Tab(text: _t('Conditions', 'ሁኔታዎች')),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  MedicationsScreen(
                    api: widget.api,
                    onGoToDocuments: widget.onGoToDocuments,
                    embedded: true,
                    onCount: (count) {
                      if (mounted) setState(() => _medicineCount = count);
                    },
                  ),
                  _conditionsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(IconData icon, String? value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.accentSoft,
              child: Icon(icon, color: AppColors.accent, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value ?? '–',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _conditionsTab() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    }

    final isEmpty =
        _conditions.isEmpty && _labFindings.isEmpty && _confirmedLabs.isEmpty;
    final String? message = _failed
        ? _t('Could not load. Pull down to try again.',
            'መጫን አልተቻለም። እንደገና ለመሞከር ወደ ታች ይሳቡ።')
        : isEmpty
            ? _t('No recorded conditions yet.', 'እስካሁን የተመዘገበ የጤና ሁኔታ የለም።')
            : null;

    return RefreshIndicator(
      onRefresh: _loadConditions,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            )
          else ...[
            if (_conditions.isNotEmpty) ...[
              Text(
                _t('CONDITIONS', 'የጤና ሁኔታዎች'),
                style: const TextStyle(
                  fontSize: 12,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              for (final condition in _conditions)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: AppColors.brandGradient,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accent.withValues(alpha: 0.18),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: Color(0x33FFFFFF),
                        child: Icon(Icons.monitor_heart_outlined,
                            color: Colors.white),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              condition,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _t('From your profile & confirmed records',
                                  'ከመገለጫዎ እና ከተረጋገጡ መዝገቦች'),
                              style: const TextStyle(
                                  fontSize: 12.5, color: Color(0xCCFFFFFF)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            if (_labFindings.isNotEmpty) ...[
              SizedBox(height: _conditions.isNotEmpty ? 12 : 0),
              Text(
                _t('FROM CONFIRMED LAB REPORTS', 'ከተረጋገጡ የላብራቶሪ ውጤቶች'),
                style: const TextStyle(
                  fontSize: 12,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _t(
                  'Flagged directly on your lab reports — not a diagnosis. Ask your doctor to interpret these values.',
                  'በቀጥታ ከላብራቶሪ ውጤቶችዎ የተገለጹ ምልክቶች ናቸው — ምርመራ አይደሉም። ሐኪምዎን ያማክሩ።',
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 10),
              for (final finding in _labFindings) _labFindingCard(finding),
            ] else if (_confirmedLabs.isNotEmpty && _conditions.isEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _t(
                    'No flagged findings or stated conditions on your confirmed lab reports.',
                    'በተረጋገጡ የላብራቶሪ ውጤቶችዎ ላይ የተመለከተ የጤና ሁኔታ ወይም ልዩ ምልክት የለም።',
                  ),
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _labFindingCard(_LabFinding finding) {
    final sourceParts = [
      if (finding.record.labName.isNotEmpty)
        finding.record.labName
      else if (finding.record.facility.isNotEmpty)
        finding.record.facility,
      finding.record.dateLabel,
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ConfirmedRecordScreen(
                record: finding.record,
                api: widget.api,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.warningBackground,
                  child: Icon(
                    Icons.science_outlined,
                    size: 19,
                    color: AppColors.warningIcon,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              finding.testName,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.warningBackground,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              finding.statusLabel,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.warningText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (finding.valueText.isNotEmpty)
                        Text(
                          finding.referenceRange.isNotEmpty
                              ? '${finding.valueText}  ·  Ref: ${finding.referenceRange}'
                              : finding.valueText,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.accentDark,
                          ),
                        ),
                      const SizedBox(height: 3),
                      Text(
                        sourceParts,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
