
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../models/reminder_time.dart';
import '../../services/health_api_service.dart';
import '../../services/local_db.dart';
import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_bar_logo.dart';

/// Edit the reminder times of one medication: switch each on or off,
/// remove it, or add a new time. Save syncs changes with the backend
/// and schedules notifications on supported platforms.
class EditRemindersScreen extends StatefulWidget {
  final String? medicationId;
  final String medicationName;
  final List<ReminderTime> initial;
  final HealthApiService? api;

  const EditRemindersScreen({
    super.key,
    this.medicationId,
    required this.medicationName,
    required this.initial,
    this.api,
  });

  @override
  State<EditRemindersScreen> createState() =>
      _EditRemindersScreenState();
}

class _EditRemindersScreenState extends State<EditRemindersScreen> {
  late final HealthApiService _api =
      widget.api ?? HealthApiService();

  late List<ReminderTime> _items;

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.initial);
  }

  int _minutes(TimeOfDay time) =>
      time.hour * 60 + time.minute;

  Future<void> _addTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 12, minute: 0),
    );

    if (picked == null || !mounted) return;

    if (_items.any(
      (item) => _minutes(item.time) == _minutes(picked),
    )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('That time is already in the list.'),
        ),
      );
      return;
    }

    setState(() {
      _items.add(ReminderTime(picked));

      _items.sort(
        (a, b) =>
            _minutes(a.time).compareTo(_minutes(b.time)),
      );
    });
  }

  Future<void> _save() async {
    if (_saving) return;

    final medicationId = widget.medicationId;

    if (medicationId == null || medicationId.isEmpty) {
      Navigator.pop(context, _items);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      // Request notification permission directly from the Save tap so
      // Android prompts cleanly and browsers accept the user gesture.
      final hasEnabledReminder =
          _items.any((item) => item.enabled);

      bool notificationPermissionGranted = true;

      if (hasEnabledReminder) {
        notificationPermissionGranted =
            await NotificationService.instance.requestPermissions();
      }

      final initialById = <String, ReminderTime>{
        for (final item in widget.initial)
          if (item.id != null) item.id!: item,
      };

      final currentIds = <String>{
        for (final item in _items)
          if (item.id != null) item.id!,
      };

      // Delete reminders that were removed.
      for (final removedId in initialById.keys
          .where((id) => !currentIds.contains(id))) {
        await _api.deleteReminder(removedId);
      }

      // Create new reminders and update changed reminders.
      final savedItems = <ReminderTime>[];

      for (final item in _items) {
        if (item.id == null) {
          final created = await _api.createReminder(
            medicationId: medicationId,
            timeOfDay: item.toApiTime(),
            timezone: 'Africa/Addis_Ababa',
            repeatDays: item.repeatDays,
            isEnabled: item.enabled,
          );

          savedItems.add(ReminderTime.fromJson(created));
        } else {
          final original = initialById[item.id!];

          if (original == null ||
              original.enabled != item.enabled ||
              original.toApiTime() != item.toApiTime()) {
            final updated = await _api.updateReminder(
              reminderId: item.id!,
              timeOfDay: item.toApiTime(),
              isEnabled: item.enabled,
            );

            savedItems.add(ReminderTime.fromJson(updated));
          } else {
            savedItems.add(item);
          }
        }
      }

      savedItems.sort(
        (a, b) =>
            _minutes(a.time).compareTo(_minutes(b.time)),
      );

      // Retrieve the latest medication and reminder data.
      final allMeds = await _api.listMedications();
      final allReminders = await _api.listReminders();

      // Update the local database.
      await LocalDb.instance.upsertMedications(allMeds);
      await LocalDb.instance.upsertReminders(allReminders);

      // Synchronize notifications.
      await NotificationService.instance.syncReminders(
        medications: allMeds,
        reminders: allReminders,
      );

      if (!mounted) return;

      final exactAlarmsAllowed =
          await NotificationService.instance.canScheduleExactAlarms();

      if (!mounted) return;

      if (hasEnabledReminder && !notificationPermissionGranted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              kIsWeb
                  ? 'Reminder saved, but browser notifications are '
                      'not enabled. Allow notifications in your browser '
                      'settings to receive reminders.'
                  : 'Reminder saved, but notifications are turned off. '
                      'Allow notifications for Tenaye in Settings to '
                      'receive reminders.',
            ),
          ),
        );
      } else if (!kIsWeb && hasEnabledReminder && !exactAlarmsAllowed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Reminder saved, but Alarms & reminders is turned off. '
              'Enable it for Tenaye in Settings so reminders fire on time.',
            ),
          ),
        );
      }

      Navigator.pop(context, savedItems);
    } on HealthApiException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'Could not save reminders: $error';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit reminders'),
        actions: const [AppBarLogo()],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              widget.medicationName,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),

            const SizedBox(height: 14),

            if (_items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No reminder times yet.',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textMuted,
                  ),
                ),
              ),

            for (int i = 0; i < _items.length; i++)
              _buildRow(i),

            const SizedBox(height: 4),

            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _saving ? null : _addTime,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                  ),
                ),
                child: const Text(
                  '+ Add reminder time',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  color: Colors.redAccent,
                ),
              ),
            ],

            const SizedBox(height: 14),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Save',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
            if (!kIsWeb) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: _saving
                      ? null
                      : () async {
                          final ok = await NotificationService.instance
                              .showTestNotification();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Test notification sent.'
                                    : 'Notifications are disabled. Allow them '
                                        'for Tenaye in Android Settings.',
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.notifications_active_outlined,
                      size: 18),
                  label: const Text('Send test notification'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.accent,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRow(int index) {
    final item = _items[index];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.cardBorder,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              item.time.format(context),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: item.enabled
                    ? AppColors.textPrimary
                    : AppColors.textMuted,
              ),
            ),
          ),

          IconButton(
            tooltip: 'Remove',
            onPressed: _saving
                ? null
                : () => setState(
                      () => _items.removeAt(index),
                    ),
            icon: const Icon(
              Icons.delete_outline,
              size: 20,
              color: AppColors.textMuted,
            ),
          ),

          Switch(
            value: item.enabled,
            activeColor: AppColors.accent,
            onChanged: _saving
                ? null
                : (value) => setState(
                      () => _items[index] =
                          item.copyWith(enabled: value),
                    ),
          ),
        ],
      ),
    );
  }
}
