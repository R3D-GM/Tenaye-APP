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
                    RecordStatusChip(
                      confirmed: record.confirmed,
                      rejected: record.isRejected,
                      documentStatus: record.documentStatus,
                    ),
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

/// Small "Confirmed" / "Needs review" / "Rejected" / "Processing" label.
class RecordStatusChip extends StatelessWidget {
  final bool confirmed;
  final bool rejected;
  final String? documentStatus;

  const RecordStatusChip({
    super.key,
    required this.confirmed,
    this.rejected = false,
    this.documentStatus,
  });

  @override
  Widget build(BuildContext context) {
    final String label;
    final Color bg;
    final Color fg;

    if (confirmed) {
      label = 'Confirmed';
      bg = AppColors.accentSoft;
      fg = AppColors.accent;
    } else if (rejected) {
      label = 'Rejected';
      bg = const Color(0xFFFDECEC);
      fg = Colors.red.shade700;
    } else if (documentStatus == 'failed') {
      label = 'Could not read';
      bg = const Color(0xFFFDECEC);
      fg = Colors.red.shade700;
    } else if (documentStatus == 'uploaded' || documentStatus == 'processing') {
      label = 'Not processed';
      bg = AppColors.iconBubble;
      fg = AppColors.textSecondary;
    } else {
      label = 'Needs review';
      bg = AppColors.warningBackground;
      fg = AppColors.warningText;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
