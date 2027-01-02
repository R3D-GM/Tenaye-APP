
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
  static const _askedExactAlarmsPrefsKey = 'tenaye.asked_exact_alarms';
  static const _channelId = 'tenaye_medication_reminders';
  static const _channelName = 'Medication Reminders';
  static const _channelDescription = 'Daily reminders to take your medications';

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

      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );

      _initialized = true;
    } catch (error) {
      debugPrint('Notification initialization failed: $error');
    }
  }

  /// Requests notification permission (and exact alarms on Android once)
  /// from a user action such as pressing Save.
  Future<bool> requestPermissions() async {
    if (kIsWeb) {
      return requestBrowserPermission();
    }

    if (!_initialized) {
      await init();
    }

    if (!_initialized) return false;

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) return true;

    try {
      var enabled = await androidImpl.areNotificationsEnabled() ?? true;
      if (!enabled) {
        enabled = await androidImpl.requestNotificationsPermission() ?? false;
      }

      if (enabled) {
        final canExact =
            await androidImpl.canScheduleExactNotifications() ?? true;
        if (!canExact) {
          final prefs = await SharedPreferences.getInstance();
          final alreadyAsked =
              prefs.getBool(_askedExactAlarmsPrefsKey) ?? false;
          if (!alreadyAsked) {
            await prefs.setBool(_askedExactAlarmsPrefsKey, true);
            await androidImpl.requestExactAlarmsPermission();
          }
        }
      }

      return enabled;
    } catch (error) {
      debugPrint('Could not request notification permissions: $error');
      return false;
    }
  }

  Future<bool> canScheduleExactAlarms() async {
    if (kIsWeb) return true;
    if (!_initialized) {
      await init();
    }
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) return true;
    return await androidImpl.canScheduleExactNotifications() ?? true;
  }

  /// Displays an immediate test notification so the user can confirm
  /// Android notifications and channel settings are working.
  Future<bool> showTestNotification() async {
    if (kIsWeb) return false;
    if (!_initialized) {
      await init();
    }
    if (!_initialized) return false;
    final granted = await requestPermissions();
    if (!granted) return false;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
      ),
      iOS: DarwinNotificationDetails(),
    );
    await _plugin.show(
      999001,
      'Tenaye test reminder',
      'Notifications are working on this phone.',
      details,
    );
    return true;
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
      await init();
    }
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

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final notificationsAllowed =
          await androidImpl?.areNotificationsEnabled() ?? true;
      final canScheduleExact =
          await androidImpl?.canScheduleExactNotifications() ?? true;
      final preferredMode = canScheduleExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
      debugPrint(
        'Syncing ${reminders.length} reminder(s): '
        'notificationsAllowed=$notificationsAllowed, '
        'canScheduleExact=$canScheduleExact, mode=$preferredMode',
      );

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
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

        for (final day in parsed.repeatDays) {
          final notificationId = Object.hash(id, day) & 0x7fffffff;

          final scheduled = _nextScheduledDateTime(
            timezoneName,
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
              androidScheduleMode: preferredMode,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
              matchDateTimeComponents:
                  DateTimeComponents.dayOfWeekAndTime,
            );
            debugPrint(
              'Scheduled reminder "$medicationName" (id=$notificationId) '
              'for $scheduled [$preferredMode]',
            );
          } catch (error) {
            debugPrint(
              'Notification scheduling failed with $preferredMode: $error',
            );

            if (preferredMode !=
                AndroidScheduleMode.inexactAllowWhileIdle) {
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
      }
    } catch (error) {
      debugPrint('Could not synchronize reminders: $error');
    }
  }

  tz.TZDateTime _nextScheduledDateTime(
    String timezoneName,
    int weekday,
    int hour,
    int minute,
  ) {
    final location = _resolveLocation(timezoneName);
    final deviceNow = DateTime.now();
    final locationNow = tz.TZDateTime.from(deviceNow.toUtc(), location);

    // If the configured timezone matches the device's current UTC offset
    // (e.g. Africa/Addis_Ababa on a phone set to EAT), schedule directly
    // in that timezone. Otherwise, honor the phone's local wall-clock time.
    if (locationNow.timeZoneOffset == deviceNow.timeZoneOffset) {
      return _nextInstanceOfWeekdayTime(location, weekday, hour, minute);
    }

    var localScheduled = DateTime(
      deviceNow.year,
      deviceNow.month,
      deviceNow.day,
      hour,
      minute,
    );

    while (localScheduled.weekday != weekday ||
        !localScheduled.isAfter(deviceNow)) {
      localScheduled = localScheduled.add(const Duration(days: 1));
    }

    return tz.TZDateTime.from(localScheduled.toUtc(), tz.UTC);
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
