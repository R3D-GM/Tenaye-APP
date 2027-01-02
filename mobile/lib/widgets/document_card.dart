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
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.92),
            AppColors.accentSoft.withValues(alpha: 0.55),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.90),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.iconBubble,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    record.isLabReport
                        ? Icons.science_outlined
                        : Icons.description_outlined,
                    size: 22,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 12),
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
                const Icon(Icons.chevron_right_rounded,
                    color: AppColors.textMuted),
              ],
            ),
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
