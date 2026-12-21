/// One prescription record, shown in Documents and on the record screens.
/// UI only for now: later this is filled from the backend.
class PrescriptionRecord {
  final String medicationName;
  final String dosage;
  final String frequency;
  final String duration;
  final String doctor;
  final String facility;
  final String dateLabel; // for example "Nov 20"
  final bool confirmed;

  const PrescriptionRecord({
    required this.medicationName,
    required this.dosage,
    required this.frequency,
    required this.duration,
    required this.doctor,
    required this.facility,
    required this.dateLabel,
    required this.confirmed,
  });

  /// "Amoxicillin 500mg"
  String get displayName =>
      dosage.isEmpty ? medicationName : '$medicationName $dosage';

  /// "Prescription — Nov 20"
  String get title => 'Prescription — $dateLabel';

  /// "Dr. Alemu · St. Paul's Hospital"
  String get doctorLine {
    if (doctor.isEmpty) return facility;
    if (facility.isEmpty) return doctor;
    return '$doctor · $facility';
  }

  /// Today's date as "Dec 21"
  static String todayLabel() {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final now = DateTime.now();
    return '${months[now.month - 1]} ${now.day}';
  }
}