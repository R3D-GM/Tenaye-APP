
import 'dart:async';
import 'dart:html' as html;

import '../models/reminder_time.dart';

/// Browser notification implementation for Tenaye.
///
/// Notifications work while the browser tab remains open.
/// Browser timers may be delayed when the tab is inactive or the computer
/// is asleep.
class WebReminderNotifications {
  WebReminderNotifications._();

  static final WebReminderNotifications instance =
      WebReminderNotifications._();

  final Map<String, Timer> _timers = {};

  Future<void> initialize() async {
    // Browser permission is requested when the user presses Save.
  }

  /// Requests permission to display browser notifications.
  Future<bool> requestPermission() async {
    try {
      if (!html.Notification.supported) {
        return false;
      }

      if (html.Notification.permission == 'granted') {
        return true;
      }

      if (html.Notification.permission == 'denied') {
        return false;
      }

      final result = await html.Notification.requestPermission();

      return result == 'granted';
    } catch (error) {
      print('Browser notification permission error: $error');
      return false;
    }
  }

  /// Cancels old timers and schedules the current enabled reminders.
  Future<void> syncReminders({
    required List<Map<String, dynamic>> medications,
    required List<Map<String, dynamic>> reminders,
  }) async {
    cancelAll();

    if (!html.Notification.supported ||
        html.Notification.permission != 'granted') {
      return;
    }

    final medicationNames = <String, String>{
      for (final medication in medications)
        if (medication['id'] != null)
          medication['id'].toString():
              medication['name']?.toString() ?? 'Medication',
    };

    for (final reminder in reminders) {
      if (reminder['is_enabled'] == false ||
          reminder['id'] == null) {
        continue;
      }

      final parsed = ReminderTime.fromJson(reminder);

      final medicationName =
          medicationNames[reminder['medication_id']?.toString()] ??
              'Medication';

      for (final weekday in parsed.repeatDays) {
        final key = '${reminder['id']}-$weekday';

        _scheduleNext(
          key: key,
          weekday: weekday,
          hour: parsed.time.hour,
          minute: parsed.time.minute,
          medicationName: medicationName,
        );
      }
    }
  }

  /// Schedules the next occurrence of a reminder.
  /// After it fires, schedules the following week's occurrence.
  void _scheduleNext({
    required String key,
    required int weekday,
    required int hour,
    required int minute,
    required String medicationName,
  }) {
    final now = DateTime.now();

    var next = DateTime(
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    while (next.weekday != weekday || !next.isAfter(now)) {
      next = next.add(const Duration(days: 1));
    }

    final delay = next.difference(now);

    _timers[key] = Timer(delay, () {
      if (html.Notification.permission == 'granted') {
        try {
          html.Notification(
            'Medication reminder',
            body: 'Time to take $medicationName',
            tag: 'tenaye-$key',
          );
        } catch (error) {
          print('Could not display browser notification: $error');
        }
      }

      // Schedule the next weekly occurrence.
      _scheduleNext(
        key: key,
        weekday: weekday,
        hour: hour,
        minute: minute,
        medicationName: medicationName,
      );
    });
  }

  /// Cancels all scheduled browser timers.
  void cancelAll() {
    for (final timer in _timers.values) {
      timer.cancel();
    }

    _timers.clear();
  }
}
