import 'package:flutter/material.dart';
import '../../models/prescription_record.dart';
import '../../models/reminder_time.dart';
import '../../theme/app_theme.dart';
import '../prescription/confirmed_record_screen.dart';
import 'edit_reminders_screen.dart';

/// One medication: how to take it, its reminder times, and where it came from.
class MedicationDetailScreen extends StatefulWidget {
  final String name;
  final String frequency;
  final String duration;
  final List<ReminderTime> reminders;
  final PrescriptionRecord? sourceRecord;

  const MedicationDetailScreen({
    super.key,
    required this.name,
    required this.frequency,
    required this.duration,
    required this.reminders,
    this.sourceRecord,
  });

  @override
  State<MedicationDetailScreen> createState() => _MedicationDetailScreenState();
}

class _MedicationDetailScreenState extends State<MedicationDetailScreen> {
  late List<ReminderTime> _reminders;

  @override
  void initState() {
    super.initState();
    _reminders = List.of(widget.reminders);
  }

  Future<void> _editReminders() async {
    final result = await Navigator.push<List<ReminderTime>>(
      context,
      MaterialPageRoute(
        builder: (_) => EditRemindersScreen(
          medicationName: widget.name,
          initial: _reminders,
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _reminders = result);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Reminders saved (UI only for now)')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = [widget.frequency, widget.duration]
        .where((part) => part.isNotEmpty)
        .join(' · ');
    final source = widget.sourceRecord;

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              widget.name,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(
                  fontSize: 14, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 18),

            // Reminders
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'REMINDERS',
                    style: TextStyle(
                      fontSize: 12,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_reminders.isEmpty)
                    const Text(
                      'No reminders set',
                      style: TextStyle(
                          fontSize: 14, color: AppColors.textSecondary),
                    )
                  else
                    for (final item in _reminders)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          item.enabled
                              ? item.time.format(context)
                              : '${item.time.format(context)}  ·  Off',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: item.enabled
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Where it came from
            if (source != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'From prescription · ${source.dateLabel}',
                      style: const TextStyle(
                          fontSize: 13, color: AppColors.textSecondary),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ConfirmedRecordScreen(record: source),
                      ),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Text(
                        'View',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 18),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _editReminders,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  side: const BorderSide(color: AppColors.cardBorder),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text(
                  'Edit reminders',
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