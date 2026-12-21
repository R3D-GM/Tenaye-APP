import 'package:flutter/material.dart';
import '../models/prescription_record.dart';
import '../theme/app_theme.dart';
import '../widgets/document_card.dart';
import 'prescription/add_prescription_sheet.dart';
import 'prescription/confirmed_record_screen.dart';
import 'prescription/review_confirm_screen.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  // TODO: replace with the real list from HealthApiService.listDocuments().
  // Make this list empty ([]) to preview the empty state.
  static const List<PrescriptionRecord> _documents = [
    PrescriptionRecord(
      medicationName: 'Amoxicillin',
      dosage: '500mg',
      frequency: 'Twice a day',
      duration: '7 days',
      doctor: 'Dr. Alemu',
      facility: 'St. Paul\'s Hospital',
      dateLabel: 'Nov 20',
      confirmed: false,
    ),
    PrescriptionRecord(
      medicationName: 'Ibuprofen',
      dosage: '200mg',
      frequency: 'As needed',
      duration: '',
      doctor: 'Dr. Fikru',
      facility: 'Bethzatha Clinic',
      dateLabel: 'Nov 2',
      confirmed: true,
    ),
    PrescriptionRecord(
      medicationName: 'Paracetamol',
      dosage: '500mg',
      frequency: 'Every 6 hours if needed',
      duration: '3 days',
      doctor: 'Dr. Alemu',
      facility: 'St. Paul\'s Hospital',
      dateLabel: 'Oct 14',
      confirmed: true,
    ),
  ];

  String _query = '';

  List<PrescriptionRecord> get _filtered {
    if (_query.isEmpty) return _documents;
    return _documents.where((doc) {
      final text =
          '${doc.title} ${doc.doctorLine} ${doc.displayName}'.toLowerCase();
      return text.contains(_query);
    }).toList();
  }

  void _openRecord(PrescriptionRecord record) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => record.confirmed
            ? ConfirmedRecordScreen(record: record)
            : ReviewConfirmScreen(initial: record),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasDocuments = _documents.isNotEmpty;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Documents',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (hasDocuments)
                    IconButton(
                      tooltip: 'Upload prescription',
                      onPressed: () => showAddPrescriptionSheet(context),
                      icon: const Icon(Icons.add_circle,
                          size: 30, color: AppColors.accent),
                    ),
                ],
              ),
            ),

            if (!hasDocuments)
              Expanded(child: _buildEmptyState())
            else ...[
              // Search
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: TextField(
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                  style: const TextStyle(
                      fontSize: 15, color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Search documents',
                    hintStyle: const TextStyle(color: AppColors.textMuted),
                    prefixIcon: const Icon(Icons.search,
                        color: AppColors.textMuted),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          const BorderSide(color: AppColors.cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                          color: AppColors.accent, width: 1.5),
                    ),
                  ),
                ),
              ),

              // List
              Expanded(
                child: _filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No documents match your search.',
                          style: TextStyle(
                              fontSize: 14, color: AppColors.textSecondary),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        itemCount: _filtered.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final record = _filtered[index];
                          return DocumentCard(
                            record: record,
                            onTap: () => _openRecord(record),
                          );
                        },
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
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
              child: const Icon(Icons.description_outlined,
                  size: 30, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 18),
            const Text(
              'No documents yet',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Upload your first prescription to get started.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => showAddPrescriptionSheet(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text(
                  '+ Upload prescription',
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