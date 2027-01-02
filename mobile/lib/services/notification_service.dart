import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/reminder_time.dart';

/// Schedules local phone notifications for enabled medication reminders.
/// Completely free and works offline; safely no-ops on web and in tests.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();
  static const _enabledPrefsKey = 'tenaye.notifications_enabled';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (kIsWeb || _initialized) return;
    try {
      tz_data.initializeTimeZones();
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings();
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );
      await _plugin.initialize(settings);
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
      await androidImpl?.requestExactAlarmsPermission();
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          'tenaye_medication_reminders',
          'Medication Reminders',
          description: 'Daily reminders to take your medications',
          importance: Importance.high,
        ),
      );
      _initialized = true;
    } catch (_) {
      // Ignore initialization failures in headless test environments.
    }
  }

  Future<bool> isNotificationsEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_enabledPrefsKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledPrefsKey, enabled);
      if (!enabled && !kIsWeb && _initialized) {
        await _plugin.cancelAll();
      }
    } catch (_) {}
  }

  Future<void> syncReminders({
    required List<Map<String, dynamic>> medications,
    required List<Map<String, dynamic>> reminders,
  }) async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancelAll();
      if (!await isNotificationsEnabled()) return;

      final medNames = <String, String>{
        for (final med in medications)
          if (med['id'] != null)
            med['id'].toString(): med['name']?.toString() ?? 'Medication',
      };

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'tenaye_medication_reminders',
          'Medication Reminders',
          channelDescription: 'Daily reminders to take your medications',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

      for (final reminder in reminders) {
        if (reminder['is_enabled'] == false) continue;
        final id = reminder['id']?.toString();
        if (id == null) continue;
        final medName =
            medNames[reminder['medication_id']?.toString()] ?? 'Medication';
        final parsed = ReminderTime.fromJson(reminder);
        final tzName = reminder['timezone']?.toString() ?? 'Africa/Addis_Ababa';
        final location = _resolveLocation(tzName);

        for (final day in parsed.repeatDays) {
          final notifId = Object.hash(id, day) & 0x7fffffff;
          final scheduled = _nextInstanceOfWeekdayTime(
            location,
            day,
            parsed.time.hour,
            parsed.time.minute,
          );
          try {
            await _plugin.zonedSchedule(
              notifId,
              'Medication reminder',
              'Time to take $medName',
              scheduled,
              details,
              androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
              matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            );
          } catch (_) {
            await _plugin.zonedSchedule(
              notifId,
              'Medication reminder',
              'Time to take $medName',
              scheduled,
              details,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
              matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
            );
          }
        }
      }
    } catch (_) {
      // Ignore scheduling errors on unsupported platforms.
    }
  }

  tz.Location _resolveLocation(String name) {
    try {
      return tz.getLocation(name);
    } catch (_) {
      return tz.UTC;
    }
  }

  tz.TZDateTime _nextInstanceOfWeekdayTime(
    tz.Location location,
    int weekday,
    int hour,
    int minute,
  ) {
    final now = tz.TZDateTime.now(location);
    var scheduled = tz.TZDateTime(
      location,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    while (scheduled.weekday != weekday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
