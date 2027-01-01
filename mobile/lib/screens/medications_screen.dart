import 'package:flutter/material.dart';

import '../models/reminder_time.dart';
import '../services/health_api_service.dart';
import '../services/local_db.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/medication_card.dart';
import 'medications/medication_detail_screen.dart';

class MedicationsScreen extends StatefulWidget {
  const MedicationsScreen({
    super.key,
    this.api,
    this.onGoToDocuments,
    this.embedded = false,
    this.onCount,
  });

  final HealthApiService? api;

  /// Called by the empty state's "Go to Documents" button.
  final VoidCallback? onGoToDocuments;

  /// True inside My Care, where the screen already has a header.
  final bool embedded;

  /// Tells My Care how many medicines were loaded.
  final ValueChanged<int>? onCount;

  @override
  State<MedicationsScreen> createState() => _MedicationsScreenState();
}

class _MedicationsScreenState extends State<MedicationsScreen> {
  late final HealthApiService _api = widget.api ?? HealthApiService();
  List<Map<String, dynamic>> _medications = [];
  List<Map<String, dynamic>> _reminders = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.listMedications(),
        _api.listReminders(),
      ]);
      await LocalDb.instance.upsertMedications(results[0]);
      await LocalDb.instance.upsertReminders(results[1]);
      await NotificationService.instance.syncReminders(
        medications: results[0],
        reminders: results[1],
      );
      if (!mounted) return;
      setState(() {
        _medications = results[0];
        _reminders = results[1];
        _loading = false;
      });
      widget.onCount?.call(_medications.length);
    } on HealthApiException catch (error) {
      final cachedMeds = await LocalDb.instance.getMedications();
      final cachedRems = await LocalDb.instance.getReminders();
      if (!mounted) return;
      if (cachedMeds.isNotEmpty) {
        setState(() {
          _medications = cachedMeds;
          _reminders = cachedRems;
          _loading = false;
        });
        widget.onCount?.call(_medications.length);
      } else {
        setState(() {
          _error = error.message;
          _loading = false;
        });
      }
    }
  }

  List<ReminderTime> _remindersFor(String medicationId) {
    final list = _reminders
        .where((r) => r['medication_id']?.toString() == medicationId)
        .map(ReminderTime.fromJson)
        .toList();
    list.sort((a, b) => (a.time.hour * 60 + a.time.minute)
        .compareTo(b.time.hour * 60 + b.time.minute));
    return list;
  }

  String? _nextTimeLabel(BuildContext context, List<ReminderTime> reminders) {
    final enabled = reminders.where((r) => r.enabled).toList();
    if (enabled.isEmpty) return null;
    final now = TimeOfDay.now();
    final nowMinutes = now.hour * 60 + now.minute;
    final upcoming = enabled.firstWhere(
      (r) => r.time.hour * 60 + r.time.minute >= nowMinutes,
      orElse: () => enabled.first,
    );
    return upcoming.time.format(context);
  }

  @override
  Widget build(BuildContext context) {
    final content = _loading
        ? const Center(
            child: CircularProgressIndicator(color: AppColors.accent),
          )
        : _error != null
            ? _buildErrorState()
            : _medications.isEmpty
                ? _buildEmptyState(context)
                : _buildMedicationList();

    if (widget.embedded) return content;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Medications',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: _load,
                    icon: const Icon(Icons.refresh,
                        color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }

  Widget _buildMedicationList() {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
        itemCount: _medications.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final med = _medications[index];
          final medId = med['id']?.toString() ?? '';
          final name = med['name']?.toString() ?? 'Medication';
          final dosage = med['dosage']?.toString().trim() ?? '';
          final frequency = med['frequency']?.toString().trim() ?? '';
          final duration = med['duration']?.toString().trim() ?? '';
          final instructions = med['instructions']?.toString().trim() ?? '';
          final displayName = dosage.isEmpty ? name : '$name $dosage';
          final reminders = _remindersFor(medId);

          return MedicationCard(
            name: displayName,
            frequency:
                frequency.isEmpty ? 'From confirmed prescription' : frequency,
            nextTimeLabel: _nextTimeLabel(context, reminders),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MedicationDetailScreen(
                    medicationId: medId,
                    name: displayName,
                    frequency: frequency,
                    duration: duration,
                    instructions: instructions,
                    reminders: reminders,
                    api: _api,
                    onRemindersChanged: _load,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined,
                size: 44, color: AppColors.textMuted),
            const SizedBox(height: 14),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _load,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 30,
              backgroundColor: AppColors.accentSoft,
              child: Icon(Icons.medication_outlined,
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
                onPressed: widget.onGoToDocuments,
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
