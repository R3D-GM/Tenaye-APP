import 'package:flutter/material.dart';

import '../models/prescription_record.dart';
import '../models/reminder_time.dart';
import '../theme/app_theme.dart';
import '../widgets/medication_card.dart';
import 'medications/medication_detail_screen.dart';

/// Medications: UI only.
///
/// Medications only ever come from confirmed prescriptions (no manual
/// "add medication" entry in this app), so the empty state points the
/// user back to Documents instead of offering an add button.
class MedicationsScreen extends StatelessWidget {
  const MedicationsScreen({super.key, this.onGoToDocuments});

  /// Called by the empty state's "Go to Documents" button.
  final VoidCallback? onGoToDocuments;

  // TODO: replace with HealthApiService.listMedications().
  // Make this list empty ([]) to preview the empty state.
  static const List<_MockMedication> _mockMedications = [
    _MockMedication(
      name: 'Amoxicillin 500mg',
      frequency: 'Twice a day',
      duration: '7 days',
      nextTimeLabel: '2:00 PM',
      reminders: [
        ReminderTime(TimeOfDay(hour: 8, minute: 0)),
        ReminderTime(TimeOfDay(hour: 20, minute: 0)),
      ],
      source: PrescriptionRecord(
        medicationName: 'Amoxicillin',
        dosage: '500mg',
        frequency: 'Twice a day',
        duration: '7 days',
        doctor: 'Dr. Alemu',
        facility: 'St. Paul\'s Hospital',
        dateLabel: 'Nov 20',
        confirmed: true,
      ),
    ),
    _MockMedication(
      name: 'Ibuprofen 200mg',
      frequency: 'As needed',
      duration: '',
      nextTimeLabel: null,
      reminders: [],
      source: PrescriptionRecord(
        medicationName: 'Ibuprofen',
        dosage: '200mg',
        frequency: 'As needed',
        duration: '',
        doctor: 'Dr. Fikru',
        facility: 'Bethzatha Clinic',
        dateLabel: 'Nov 2',
        confirmed: true,
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final bool hasMedications = _mockMedications.isNotEmpty;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Text(
                'Medications',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Expanded(
              child: hasMedications
                  ? _buildMedicationList()
                  : _buildEmptyState(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMedicationList() {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      itemCount: _mockMedications.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final med = _mockMedications[index];
        return MedicationCard(
          name: med.name,
          frequency: med.frequency,
          nextTimeLabel: med.nextTimeLabel,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => MedicationDetailScreen(
                  name: med.name,
                  frequency: med.frequency,
                  duration: med.duration,
                  reminders: med.reminders,
                  sourceRecord: med.source,
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: AppColors.iconBubble,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.medication_outlined,
                  size: 30, color: AppColors.accent),
            ),
            const SizedBox(height: 18),
            const Text(
              'No medications yet',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Confirmed prescriptions will show up here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13.5, color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onGoToDocuments,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text(
                  'Go to Documents',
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

class _MockMedication {
  final String name;
  final String frequency;
  final String duration;
  final String? nextTimeLabel;
  final List<ReminderTime> reminders;
  final PrescriptionRecord? source;

  const _MockMedication({
    required this.name,
    required this.frequency,
    required this.duration,
    required this.nextTimeLabel,
    required this.reminders,
    required this.source,
  });
}