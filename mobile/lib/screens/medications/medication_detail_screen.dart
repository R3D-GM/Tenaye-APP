import 'package:flutter/material.dart';

import '../../models/prescription_record.dart';
import '../../models/reminder_time.dart';
import '../../services/health_api_service.dart';
import '../../services/local_db.dart';
import '../../theme/app_theme.dart';
import '../prescription/confirmed_record_screen.dart';
import 'edit_reminders_screen.dart';
import '../../widgets/app_bar_logo.dart';

/// One medication: how to take it, its reminder times, and where it came from.
class MedicationDetailScreen extends StatefulWidget {
  final String? medicationId;
  final String name;
  final String frequency;
  final String duration;
  final String instructions;
  final List<ReminderTime> reminders;
  final PrescriptionRecord? sourceRecord;
  final HealthApiService? api;
  final VoidCallback? onRemindersChanged;

  const MedicationDetailScreen({
    super.key,
    this.medicationId,
    required this.name,
    required this.frequency,
    required this.duration,
    this.instructions = '',
    required this.reminders,
    this.sourceRecord,
    this.api,
    this.onRemindersChanged,
  });

  @override
  State<MedicationDetailScreen> createState() => _MedicationDetailScreenState();
}

class _MedicationDetailScreenState extends State<MedicationDetailScreen> {
  late List<ReminderTime> _reminders;
  bool _takenToday = false;

  @override
  void initState() {
    super.initState();
    _reminders = List.of(widget.reminders);
    _loadTaken();
  }

  Future<void> _loadTaken() async {
    final medId = widget.medicationId;
    if (medId == null || medId.isEmpty) return;
    final taken = await LocalDb.instance.isMedicationTakenToday(medId);
    if (mounted) setState(() => _takenToday = taken);
  }

  Future<void> _toggleTaken(bool value) async {
    final medId = widget.medicationId;
    if (medId == null || medId.isEmpty) return;
    setState(() => _takenToday = value);
    await LocalDb.instance.setMedicationTakenToday(medId, value);
    widget.onRemindersChanged?.call();
  }

  Future<void> _editReminders() async {
    final result = await Navigator.push<List<ReminderTime>>(
      context,
      MaterialPageRoute(
        builder: (_) => EditRemindersScreen(
          medicationId: widget.medicationId,
          medicationName: widget.name,
          initial: _reminders,
          api: widget.api,
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _reminders = result);
    widget.onRemindersChanged?.call();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Reminders saved.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = [widget.frequency, widget.duration]
        .where((part) => part.isNotEmpty)
        .join(' · ');
    final source = widget.sourceRecord;

    return Scaffold(
      appBar: AppBar(actions: const [AppBarLogo()]),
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
              subtitle.isEmpty ? 'From confirmed prescription' : subtitle,
              style:
                  const TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
            if (widget.instructions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                widget.instructions,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 18),

            if (widget.medicationId != null && widget.medicationId!.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColors.cardBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: SwitchListTile(
                  title: const Text(
                    'Taken today',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  subtitle: const Text(
                    'Stored locally on this device',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  value: _takenToday,
                  activeColor: AppColors.accent,
                  onChanged: _toggleTaken,
                ),
              ),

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
                        builder: (_) => ConfirmedRecordScreen(
                          record: source,
                          api: widget.api,
                        ),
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
