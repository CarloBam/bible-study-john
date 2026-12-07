import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';
import 'reminder_service_interface.dart';

/// Safe no-op [ReminderService] for web builds where `flutter_local_notifications`,
/// `timezone`, and `flutter_timezone` are not used.
class WebNoOpReminderService implements ReminderService {
  const WebNoOpReminderService();

  @override
  bool get isSupported => false;

  @override
  Future<bool> initialize({required VoidCallback onReminderTap}) async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> areNotificationsEnabled() async => false;

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<String> getCurrentTimeZone() async => 'Africa/Johannesburg';

  @override
  Future<void> scheduleDailyReminders({
    required ReminderTime time,
    required int remainingActiveDays,
  }) async {}

  @override
  Future<void> cancelReminders() async {}
}

ReminderService createDefaultReminderService() =>
    const WebNoOpReminderService();
