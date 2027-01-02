/// One medical record (prescription or lab report), shown in Documents
/// and on the record screens.
class PrescriptionRecord {
  final String? recordId;
  final String? documentId;
  final String? originalFilename;
  final String documentType; // 'prescription' or 'lab_report'
  final String? recordStatus; // pending_review, confirmed, rejected
  final String? documentStatus; // uploaded, processing, processed, failed
  final String medicationName;
  final String dosage;
  final String frequency;
  final String duration;
  final String instructions;
  final String doctor;
  final String facility;
  final String labName;
  final String sampleDate;
  final List<Map<String, dynamic>> testResults;
  final List<String> conditions;
  final String dateLabel; // for example "Nov 20"
  final bool confirmed;
  final Map<String, dynamic>? rawJson;
  final Map<String, dynamic>? confirmedJson;

  const PrescriptionRecord({
    this.recordId,
    this.documentId,
    this.originalFilename,
    this.documentType = 'prescription',
    this.recordStatus,
    this.documentStatus,
    required this.medicationName,
    required this.dosage,
    required this.frequency,
    required this.duration,
    this.instructions = '',
    required this.doctor,
    required this.facility,
    this.labName = '',
    this.sampleDate = '',
    this.testResults = const [],
    this.conditions = const [],
    required this.dateLabel,
    required this.confirmed,
    this.rawJson,
    this.confirmedJson,
  });

  bool get isLabReport => documentType == 'lab_report';

  /// "Amoxicillin 500mg" for prescriptions, or lab/facility name for lab reports.
  String get displayName {
    if (isLabReport) {
      if (labName.isNotEmpty) return labName;
      if (facility.isNotEmpty) return facility;
      return originalFilename ?? 'Lab report';
    }
    if (medicationName.isEmpty) {
      return originalFilename ?? 'Prescription';
    }
    return dosage.isEmpty ? medicationName : '$medicationName $dosage';
  }

  /// "Prescription — Nov 20" or "Lab report — Nov 20"
  String get title =>
      isLabReport ? 'Lab report — $dateLabel' : 'Prescription — $dateLabel';

  /// "Dr. Alemu · St. Paul's Hospital" or "St. Paul's Lab · 4 test results"
  String get doctorLine {
    if (isLabReport) {
      final place = labName.isNotEmpty ? labName : facility;
      final count = testResults.length;
      final countLabel = count == 0
          ? ''
          : (count == 1 ? '1 test result' : '$count test results');
      if (place.isEmpty && countLabel.isEmpty) {
        return originalFilename ?? 'Uploaded lab report';
      }
      if (place.isEmpty) return countLabel;
      if (countLabel.isEmpty) return place;
      return '$place · $countLabel';
    }
    if (doctor.isEmpty && facility.isEmpty) {
      return originalFilename ?? 'Uploaded prescription';
    }
    if (doctor.isEmpty) return facility;
    if (facility.isEmpty) return doctor;
    return '$doctor · $facility';
  }

  bool get isRejected => recordStatus == 'rejected';
  bool get isPendingReview => recordStatus == 'pending_review';

  static String formatDateLabel(String? iso) {
    final parsed = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
    final date = parsed ?? DateTime.now();
    const months = [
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
    return '${months[date.month - 1]} ${date.day}';
  }

  /// Today's date as "Dec 21"
  static String todayLabel() => formatDateLabel(null);

  factory PrescriptionRecord.fromDocumentAndRecord({
    required Map<String, dynamic> document,
    Map<String, dynamic>? record,
  }) {
    final confirmedJson = record?['confirmed_json'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(record!['confirmed_json'] as Map)
        : null;
    final rawJson = record?['raw_json'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(record!['raw_json'] as Map)
        : null;
    final payload = confirmedJson ?? rawJson ?? const <String, dynamic>{};
    final meds = payload['medications'] is List
        ? payload['medications'] as List
        : const [];
    final firstMed = meds.isNotEmpty && meds.first is Map
        ? Map<String, dynamic>.from(meds.first as Map)
        : const <String, dynamic>{};

    final documentType = (record?['document_type'] ??
            document['document_type'] ??
            payload['document_type'] ??
            'prescription')
        .toString();
    final recordStatus = record?['status']?.toString();
    final rawLabName =
        (payload['lab_name'] ?? payload['laboratory'])?.toString().trim() ?? '';
    final facility = (record?['hospital_name'] ??
            payload['hospital_name'] ??
            (documentType == 'lab_report' ? rawLabName : null))
        ?.toString()
        .trim() ??
        '';
    final labName = rawLabName.isNotEmpty
        ? rawLabName
        : (documentType == 'lab_report' ? facility : '');
    final sampleDate = payload['sample_date']?.toString().trim() ?? '';
    final rawTests = payload['test_results'];
    final testResults = rawTests is List
        ? rawTests
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList()
        : const <Map<String, dynamic>>[];
    final rawConditions = payload['conditions'];
    final conditions = rawConditions is List
        ? rawConditions
            .map((item) => item?.toString().trim() ?? '')
            .where((item) => item.isNotEmpty)
            .toList()
        : const <String>[];
    final dateSource = (record?['confirmed_at'] ??
            record?['diagnosis_date'] ??
            (documentType == 'lab_report' && sampleDate.isNotEmpty
                ? sampleDate
                : null) ??
            document['created_at'])
        ?.toString();

    return PrescriptionRecord(
      recordId: record?['id']?.toString(),
      documentId: document['id']?.toString(),
      originalFilename: document['original_filename']?.toString(),
      documentType: documentType,
      recordStatus: recordStatus,
      documentStatus: document['status']?.toString(),
      medicationName: firstMed['name']?.toString().trim() ?? '',
      dosage: firstMed['dosage']?.toString().trim() ?? '',
      frequency: firstMed['frequency']?.toString().trim() ?? '',
      duration: firstMed['duration']?.toString().trim() ?? '',
      instructions: firstMed['instructions']?.toString().trim() ?? '',
      doctor: payload['doctor_name']?.toString().trim() ?? '',
      facility: facility,
      labName: labName,
      sampleDate: sampleDate,
      testResults: testResults,
      conditions: conditions,
      dateLabel: formatDateLabel(dateSource),
      confirmed: recordStatus == 'confirmed',
      rawJson: rawJson,
      confirmedJson: confirmedJson,
    );
  }
}
