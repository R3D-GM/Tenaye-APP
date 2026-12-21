import 'package:flutter/material.dart';
import '../models/prescription_record.dart';
import '../theme/app_theme.dart';

/// One row in the Documents list.
class DocumentCard extends StatelessWidget {
  final PrescriptionRecord record;
  final VoidCallback onTap;

  const DocumentCard({super.key, required this.record, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardBackground,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.cardBorder),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      record.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      record.doctorLine,
                      style: const TextStyle(
                          fontSize: 12.5, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    RecordStatusChip(confirmed: record.confirmed),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small "Confirmed" / "Needs review" label.
class RecordStatusChip extends StatelessWidget {
  final bool confirmed;

  const RecordStatusChip({super.key, required this.confirmed});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: confirmed ? AppColors.accentSoft : AppColors.warningBackground,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        confirmed ? 'Confirmed' : 'Needs review',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: confirmed ? AppColors.accent : AppColors.warningText,
        ),
      ),
    );
  }
}