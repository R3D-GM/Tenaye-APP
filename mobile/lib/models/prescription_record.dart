/// One prescription record, shown in Documents and on the record screens.
class PrescriptionRecord {
  final String? recordId;
  final String? documentId;
  final String? originalFilename;
  final String? recordStatus; // pending_review, confirmed, rejected
  final String? documentStatus; // uploaded, processing, processed, failed
  final String medicationName;
  final String dosage;
  final String frequency;
  final String duration;
  final String instructions;
  final String doctor;
  final String facility;
  final String dateLabel; // for example "Nov 20"
  final bool confirmed;
  final Map<String, dynamic>? rawJson;
  final Map<String, dynamic>? confirmedJson;

  const PrescriptionRecord({
    this.recordId,
    this.documentId,
    this.originalFilename,
    this.recordStatus,
    this.documentStatus,
    required this.medicationName,
    required this.dosage,
    required this.frequency,
    required this.duration,
    this.instructions = '',
    required this.doctor,
    required this.facility,
    required this.dateLabel,
    required this.confirmed,
    this.rawJson,
    this.confirmedJson,
  });

  /// "Amoxicillin 500mg"
  String get displayName {
    if (medicationName.isEmpty) {
      return originalFilename ?? 'Prescription';
    }
    return dosage.isEmpty ? medicationName : '$medicationName $dosage';
  }

  /// "Prescription — Nov 20"
  String get title => 'Prescription — $dateLabel';

  /// "Dr. Alemu · St. Paul's Hospital"
  String get doctorLine {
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

    final recordStatus = record?['status']?.toString();
    final facility = (record?['hospital_name'] ?? payload['hospital_name'])
            ?.toString()
            .trim() ??
        '';
    final dateSource = (record?['confirmed_at'] ??
            record?['diagnosis_date'] ??
            document['created_at'])
        ?.toString();

    return PrescriptionRecord(
      recordId: record?['id']?.toString(),
      documentId: document['id']?.toString(),
      originalFilename: document['original_filename']?.toString(),
      recordStatus: recordStatus,
      documentStatus: document['status']?.toString(),
      medicationName: firstMed['name']?.toString().trim() ?? '',
      dosage: firstMed['dosage']?.toString().trim() ?? '',
      frequency: firstMed['frequency']?.toString().trim() ?? '',
      duration: firstMed['duration']?.toString().trim() ?? '',
      instructions: firstMed['instructions']?.toString().trim() ?? '',
      doctor: payload['doctor_name']?.toString().trim() ?? '',
      facility: facility,
      dateLabel: formatDateLabel(dateSource),
      confirmed: recordStatus == 'confirmed',
      rawJson: rawJson,
      confirmedJson: confirmedJson,
    );
  }
}
