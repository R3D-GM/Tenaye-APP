
/// No-op implementation for platforms that are not web.
///
/// The conditional import in notification_service.dart selects this
/// implementation on mobile platforms.
class WebReminderNotifications {
  WebReminderNotifications._();

  static final WebReminderNotifications instance =
      WebReminderNotifications._();

  Future<void> initialize() async {}

  Future<bool> requestPermission() async => true;

  Future<void> syncReminders({
    required List<Map<String, dynamic>> medications,
    required List<Map<String, dynamic>> reminders,
  }) async {}

  void cancelAll() {}
}
