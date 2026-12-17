import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/medication_card.dart';

/// Medications — UI ONLY.
///
/// Medications only ever come from confirmed prescriptions (no manual
/// "add medication" entry in this app), so the empty state points the
/// user back to Documents instead of offering an add button.
class MedicationsScreen extends StatelessWidget {
  const MedicationsScreen({super.key});

  static const List<_MockMedication> _mockMedications = [
    _MockMedication(
      name: 'Amoxicillin 500mg',
      frequency: 'Twice a day',
      nextTimeLabel: '2:00 PM',
    ),
    _MockMedication(
      name: 'Ibuprofen 200mg',
      frequency: 'As needed',
      nextTimeLabel: null,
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
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.medication_outlined, size: 40, color: AppColors.textMuted),
            const SizedBox(height: 14),
            const Text(
              'No medications yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Confirmed prescriptions will show up here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 18),
            OutlinedButton(
              onPressed: () {}, // TODO: navigate to the Documents tab
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.accent,
                side: const BorderSide(color: AppColors.accent),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Go to Documents'),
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
  final String? nextTimeLabel;

  const _MockMedication({
    required this.name,
    required this.frequency,
    required this.nextTimeLabel,
  });
}