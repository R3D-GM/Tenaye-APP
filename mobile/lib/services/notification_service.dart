
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'notification_service_stub.dart'
    if (dart.library.html) 'notification_service_web.dart'
    as web_notifications;

import '../models/reminder_time.dart';

/// Schedules medication reminders on Android, iOS and web.
///
/// Mobile uses flutter_local_notifications.
/// Web uses browser notifications and timers while the tab is open.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const _enabledPrefsKey = 'tenaye.notifications_enabled';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    if (kIsWeb) {
      await web_notifications.WebReminderNotifications.instance.initialize();
      _initialized = true;
      return;
    }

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
    } catch (error) {
      debugPrint('Notification initialization failed: $error');
    }
  }

  /// Requests browser permission.
  /// Call this directly from a user action, such as pressing Save.
  Future<bool> requestBrowserPermission() async {
    if (!kIsWeb) return true;

    return web_notifications.WebReminderNotifications.instance
        .requestPermission();
  }

  Future<bool> isNotificationsEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_enabledPrefsKey) ?? true;
    } catch (error) {
      debugPrint('Could not read notification preference: $error');
      return true;
    }
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledPrefsKey, enabled);

      if (!enabled && _initialized) {
        if (kIsWeb) {
          web_notifications.WebReminderNotifications.instance.cancelAll();
        } else {
          await _plugin.cancelAll();
        }
      }
    } catch (error) {
      debugPrint('Could not update notification preference: $error');
    }
  }

  Future<void> syncReminders({
    required List<Map<String, dynamic>> medications,
    required List<Map<String, dynamic>> reminders,
  }) async {
    if (!_initialized) {
      debugPrint('Notifications are not initialized.');
      return;
    }

    if (!await isNotificationsEnabled()) {
      if (kIsWeb) {
        web_notifications.WebReminderNotifications.instance.cancelAll();
      } else {
        await _plugin.cancelAll();
      }
      return;
    }

    if (kIsWeb) {
      await web_notifications.WebReminderNotifications.instance.syncReminders(
        medications: medications,
        reminders: reminders,
      );
      return;
    }

    try {
      await _plugin.cancelAll();

      final medicationNames = <String, String>{
        for (final medication in medications)
          if (medication['id'] != null)
            medication['id'].toString():
                medication['name']?.toString() ?? 'Medication',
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

        final medicationName =
            medicationNames[reminder['medication_id']?.toString()] ??
                'Medication';

        final parsed = ReminderTime.fromJson(reminder);

        final timezoneName =
            reminder['timezone']?.toString() ?? 'Africa/Addis_Ababa';

        final location = _resolveLocation(timezoneName);

        for (final day in parsed.repeatDays) {
          final notificationId = Object.hash(id, day) & 0x7fffffff;

          final scheduled = _nextInstanceOfWeekdayTime(
            location,
            day,
            parsed.time.hour,
            parsed.time.minute,
          );

          try {
            await _plugin.zonedSchedule(
              notificationId,
              'Medication reminder',
              'Time to take $medicationName',
              scheduled,
              details,
              androidScheduleMode:
                  AndroidScheduleMode.exactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
              matchDateTimeComponents:
                  DateTimeComponents.dayOfWeekAndTime,
            );
          } catch (error) {
            debugPrint(
              'Exact notification scheduling failed: $error',
            );

            await _plugin.zonedSchedule(
              notificationId,
              'Medication reminder',
              'Time to take $medicationName',
              scheduled,
              details,
              androidScheduleMode:
                  AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
              matchDateTimeComponents:
                  DateTimeComponents.dayOfWeekAndTime,
            );
          }
        }
      }
    } catch (error) {
      debugPrint('Could not synchronize reminders: $error');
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
