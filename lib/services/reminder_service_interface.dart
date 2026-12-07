import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';

/// Abstraction over device-local daily reminder scheduling so tests and
/// unsupported platforms (such as web) remain cleanly isolated.
abstract interface class ReminderService {
  bool get isSupported;

  /// Initializes the local notification plugin and returns `true` if the app
  /// was launched from a reminder notification tap.
  Future<bool> initialize({required VoidCallback onReminderTap});

  Future<bool> requestPermission();

  Future<bool> areNotificationsEnabled();

  Future<void> openNotificationSettings();

  /// Opens this app's Android App Info screen (where Autostart and Battery
  /// saver settings live on many Android phones, such as Xiaomi, Samsung and Huawei).
  Future<void> openAppSettings();

  Future<String> getCurrentTimeZone();

  /// Replaces any previously scheduled reminders with a bounded series of
  /// inexact local daily reminders up to [remainingActiveDays] ahead.
  Future<void> scheduleDailyReminders({
    required ReminderTime time,
    required int remainingActiveDays,
  });

  /// Cancels all scheduled study reminders.
  Future<void> cancelReminders();
}
