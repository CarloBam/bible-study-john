import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/app_settings.dart';

/// Computes bounded local reminder timestamps starting from [now] at
/// [hour]:[minute] and stopping strictly before [closesAtDate] (or after
/// [maxDays] upcoming occurrences, refreshed on launch/resume).
List<tz.TZDateTime> computeReminderOccurrences({
  required tz.TZDateTime now,
  required int hour,
  required int minute,
  required DateTime closesAtDate,
  int maxDays = 30,
}) {
  if (maxDays <= 0) {
    return const [];
  }

  final closureBoundary = DateTime(
    closesAtDate.year,
    closesAtDate.month,
    closesAtDate.day,
  );

  var candidate = tz.TZDateTime(
    now.location,
    now.year,
    now.month,
    now.day,
    hour,
    minute,
  );
  if (!candidate.isAfter(now)) {
    candidate = tz.TZDateTime(
      now.location,
      now.year,
      now.month,
      now.day + 1,
      hour,
      minute,
    );
  }

  final occurrences = <tz.TZDateTime>[];
  for (var i = 0; i < maxDays; i++) {
    final occurrence = tz.TZDateTime(
      now.location,
      candidate.year,
      candidate.month,
      candidate.day + i,
      hour,
      minute,
    );
    final occurrenceDate = DateTime(
      occurrence.year,
      occurrence.month,
      occurrence.day,
    );
    if (!occurrenceDate.isBefore(closureBoundary)) {
      break;
    }
    occurrences.add(occurrence);
  }
  return List<tz.TZDateTime>.unmodifiable(occurrences);
}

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

/// Android-only device-local inexact reminder implementation backed by
/// `flutter_local_notifications`.
class AndroidLocalReminderService implements ReminderService {
  AndroidLocalReminderService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String channelId = 'daily_study_reminder';
  static const String channelName = 'Daily study reminder';
  static const String channelDescription =
      'Daily reminder to read your Bible Study: John study';
  static const String openTodayPayload = 'open_today';
  static const MethodChannel _appSettingsChannel = MethodChannel(
    'com.kovalabs.biblestudy/app_settings',
  );

  static const int baseNotificationId = 1000;
  static const int maxScheduledDays = 30;

  static bool _timeZonesInitialized = false;

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> initialize({required VoidCallback onReminderTap}) async {
    if (!isSupported) {
      return false;
    }
    _ensureTimeZonesInitialized();

    if (!_initialized) {
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const settings = InitializationSettings(android: androidSettings);
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          if (response.payload == null ||
              response.payload!.isEmpty ||
              response.payload == openTodayPayload) {
            onReminderTap();
          }
        },
      );
      _initialized = true;
    }

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    return launchDetails?.didNotificationLaunchApp ?? false;
  }

  @override
  Future<bool> requestPermission() async {
    if (!isSupported) {
      return false;
    }
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin == null) {
      return false;
    }
    final granted = await androidPlugin.requestNotificationsPermission();
    if (granted != null) {
      return granted;
    }
    return await areNotificationsEnabled();
  }

  @override
  Future<bool> areNotificationsEnabled() async {
    if (!isSupported) {
      return false;
    }
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await androidPlugin?.areNotificationsEnabled() ?? false;
  }

  @override
  Future<void> openNotificationSettings() async {
    if (!isSupported) {
      return;
    }
    try {
      await _plugin.openAppNotificationSettings();
    } catch (_) {
      // Ignore if platform settings cannot be opened.
    }
  }

  @override
  Future<void> openAppSettings() async {
    if (!isSupported) {
      return;
    }
    try {
      await _appSettingsChannel.invokeMethod<bool>('openAppSettings');
    } catch (_) {
      await openNotificationSettings();
    }
  }

  @override
  Future<String> getCurrentTimeZone() async {
    if (!isSupported) {
      return 'Africa/Johannesburg';
    }
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      return info.identifier;
    } catch (_) {
      return 'Africa/Johannesburg';
    }
  }

  @override
  Future<void> scheduleDailyReminders({
    required ReminderTime time,
    required int remainingActiveDays,
  }) async {
    if (!isSupported) {
      return;
    }
    _ensureTimeZonesInitialized();

    // Always clear previous reminder schedules first so time changes cleanly
    // replace old alarms.
    await cancelReminders();

    if (remainingActiveDays <= 0) {
      return;
    }

    final location = await _resolveLocalLocation();
    tz.setLocalLocation(location);
    final now = tz.TZDateTime.now(location);
    final closesAtDate = DateTime(
      now.year,
      now.month,
      now.day + remainingActiveDays,
    );

    final occurrences = computeReminderOccurrences(
      now: now,
      hour: time.hour,
      minute: time.minute,
      closesAtDate: closesAtDate,
      maxDays: maxScheduledDays,
    );

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    for (var i = 0; i < occurrences.length; i++) {
      await _plugin.zonedSchedule(
        id: baseNotificationId + i,
        title: 'Bible Study: John',
        body: "Time for today's study in the Gospel of John.",
        scheduledDate: occurrences[i],
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: openTodayPayload,
      );
    }
  }

  @override
  Future<void> cancelReminders() async {
    if (!isSupported) {
      return;
    }
    for (var i = 0; i < maxScheduledDays; i++) {
      await _plugin.cancel(id: baseNotificationId + i);
    }
  }

  static void _ensureTimeZonesInitialized() {
    if (!_timeZonesInitialized) {
      tz_data.initializeTimeZones();
      _timeZonesInitialized = true;
    }
  }

  Future<tz.Location> _resolveLocalLocation() async {
    final name = await getCurrentTimeZone();
    try {
      return tz.getLocation(name);
    } catch (_) {
      try {
        return tz.getLocation('Africa/Johannesburg');
      } catch (_) {
        return tz.UTC;
      }
    }
  }
}
