import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/services/reminder_service.dart';
import 'package:bible_study/services/reminder_service_mobile.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class FakeReminderService implements ReminderService {
  FakeReminderService({
    this.supported = true,
    this.permissionGrantResult = true,
    this.notificationsEnabled = true,
    this.launchedFromReminder = false,
    this.timeZone = 'Africa/Johannesburg',
  });

  final bool supported;
  bool permissionGrantResult;
  bool notificationsEnabled;
  bool launchedFromReminder;
  String timeZone;

  VoidCallback? _onReminderTap;
  int initializeCalls = 0;
  int requestPermissionCalls = 0;
  int cancelCalls = 0;
  int openSettingsCalls = 0;
  int openAppSettingsCalls = 0;
  final List<({ReminderTime time, int remainingActiveDays})> scheduledCalls =
      [];

  @override
  bool get isSupported => supported;

  @override
  Future<bool> initialize({required VoidCallback onReminderTap}) async {
    initializeCalls++;
    _onReminderTap = onReminderTap;
    return launchedFromReminder;
  }

  void simulateNotificationTap() {
    _onReminderTap?.call();
  }

  @override
  Future<bool> requestPermission() async {
    requestPermissionCalls++;
    notificationsEnabled = permissionGrantResult;
    return permissionGrantResult;
  }

  @override
  Future<bool> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<void> openNotificationSettings() async {
    openSettingsCalls++;
  }

  @override
  Future<void> openAppSettings() async {
    openAppSettingsCalls++;
  }

  @override
  Future<String> getCurrentTimeZone() async => timeZone;

  @override
  Future<void> scheduleDailyReminders({
    required ReminderTime time,
    required int remainingActiveDays,
  }) async {
    scheduledCalls.add((time: time, remainingActiveDays: remainingActiveDays));
  }

  @override
  Future<void> cancelReminders() async {
    cancelCalls++;
  }
}

void main() {
  setUpAll(() {
    tz_data.initializeTimeZones();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AppTextSize', () {
    test('has 3 strictly increasing whole-number levels (Small 13/15, Medium 15/17 default, Large 19/21)', () {
      expect(AppTextSize.values.length, 3);
      expect(AppTextSize.values.map((e) => e.label).toList(), [
        'Small',
        'Medium',
        'Large',
      ]);

      expect(AppTextSize.small.bodyFontSize, 13.0);
      expect(AppTextSize.small.readingFontSize, 15.0);
      expect(AppTextSize.small.passageReferenceFontSize, 17.0);
      expect(AppTextSize.small.headlineMediumSize, 21.0);
      expect(AppTextSize.small.headlineSmallSize, 17.0);
      expect(AppTextSize.small.titleLargeSize, 16.0);
      expect(AppTextSize.small.titleMediumSize, 15.0);

      expect(AppTextSize.medium.bodyFontSize, 15.0);
      expect(AppTextSize.medium.readingFontSize, 17.0);
      expect(AppTextSize.medium.passageReferenceFontSize, 19.0);
      expect(AppTextSize.medium.headlineMediumSize, 23.0);
      expect(AppTextSize.medium.headlineSmallSize, 19.0);
      expect(AppTextSize.medium.titleLargeSize, 18.0);
      expect(AppTextSize.medium.titleMediumSize, 17.0);

      expect(AppTextSize.large.bodyFontSize, 19.0);
      expect(AppTextSize.large.readingFontSize, 21.0);
      expect(AppTextSize.large.passageReferenceFontSize, 23.0);
      expect(AppTextSize.large.headlineMediumSize, 27.0);
      expect(AppTextSize.large.headlineSmallSize, 23.0);
      expect(AppTextSize.large.titleLargeSize, 22.0);
      expect(AppTextSize.large.titleMediumSize, 20.0);

      expect(AppTextSize.defaultSize, AppTextSize.medium);

      for (final size in AppTextSize.values) {
        expect(size.bodyFontSize % 1, 0);
        expect(size.readingFontSize % 1, 0);
        expect(size.passageReferenceFontSize % 1, 0);
        expect(size.headlineMediumSize % 1, 0);
        expect(size.headlineSmallSize % 1, 0);
        expect(size.titleLargeSize % 1, 0);
        expect(size.titleMediumSize % 1, 0);
      }

      for (var i = 1; i < AppTextSize.values.length; i++) {
        expect(
          AppTextSize.values[i].bodyFontSize,
          greaterThan(AppTextSize.values[i - 1].bodyFontSize),
        );
        expect(
          AppTextSize.values[i].readingFontSize,
          greaterThan(AppTextSize.values[i - 1].readingFontSize),
        );
      }

      expect(AppTextSize.fromStorageKey('small'), AppTextSize.small);
      expect(AppTextSize.fromStorageKey('medium'), AppTextSize.medium);
      expect(AppTextSize.fromStorageKey('large'), AppTextSize.large);
      expect(AppTextSize.fromStorageKey('extraSmall'), AppTextSize.medium);
      expect(AppTextSize.fromStorageKey('extraLarge'), AppTextSize.large);
      expect(AppTextSize.fromStorageKey('unknown'), AppTextSize.medium);
      expect(AppTextSize.fromStorageKey(null), AppTextSize.medium);
    });
  });

  group('computeReminderOccurrences', () {
    test(
      'starts today if time is ahead and stops strictly before closesAt',
      () {
        final location = tz.getLocation('Africa/Johannesburg');
        final now = tz.TZDateTime(location, 2026, 6, 3, 6, 30);
        final occurrences = computeReminderOccurrences(
          now: now,
          hour: 7,
          minute: 0,
          closesAtDate: DateTime(2026, 6, 6),
        );

        expect(occurrences.length, 3);
        expect(occurrences[0], tz.TZDateTime(location, 2026, 6, 3, 7, 0));
        expect(occurrences[1], tz.TZDateTime(location, 2026, 6, 4, 7, 0));
        expect(occurrences[2], tz.TZDateTime(location, 2026, 6, 5, 7, 0));
      },
    );

    test('advances to tomorrow when chosen time has already passed today', () {
      final location = tz.getLocation('Africa/Johannesburg');
      final now = tz.TZDateTime(location, 2026, 6, 3, 7, 0);
      final occurrences = computeReminderOccurrences(
        now: now,
        hour: 7,
        minute: 0,
        closesAtDate: DateTime(2026, 6, 6),
      );

      expect(occurrences.length, 2);
      expect(occurrences[0], tz.TZDateTime(location, 2026, 6, 4, 7, 0));
      expect(occurrences[1], tz.TZDateTime(location, 2026, 6, 5, 7, 0));
    });

    test('returns empty list when already on or after closesAt', () {
      final location = tz.getLocation('Africa/Johannesburg');
      final now = tz.TZDateTime(location, 2026, 6, 6, 6, 0);
      final occurrences = computeReminderOccurrences(
        now: now,
        hour: 7,
        minute: 0,
        closesAtDate: DateTime(2026, 6, 6),
      );

      expect(occurrences, isEmpty);
    });
  });

  group('LocalSettingsController', () {
    test('persists text size and restores it on restart', () async {
      final first = LocalSettingsController(
        reminderService: FakeReminderService(),
      );
      addTearDown(first.dispose);

      await first.initialize(onReminderTap: () {}, remainingActiveDays: 42);
      expect(first.textSize, AppTextSize.medium);
      expect(first.reminderEnabled, isFalse);
      expect(first.reminderTime, const ReminderTime(hour: 7, minute: 0));

      await first.setTextSize(AppTextSize.small);
      expect(first.textSize, AppTextSize.small);

      final restored = LocalSettingsController(
        reminderService: FakeReminderService(),
      );
      addTearDown(restored.dispose);
      await restored.initialize(onReminderTap: () {}, remainingActiveDays: 42);
      expect(restored.textSize, AppTextSize.small);
    });

    test('migrates all 5 legacy text size keys once without re-migrating on subsequent restarts', () async {
      final expectedMappings = <String, AppTextSize>{
        'extraSmall': AppTextSize.medium,
        'small': AppTextSize.medium,
        'medium': AppTextSize.large,
        'large': AppTextSize.large,
        'extraLarge': AppTextSize.large,
      };

      for (final entry in expectedMappings.entries) {
        SharedPreferences.setMockInitialValues({
          LocalSettingsController.textSizeKey: entry.key,
        });

        final migrated = LocalSettingsController(
          reminderService: FakeReminderService(),
        );
        await migrated.initialize(
          onReminderTap: () {},
          remainingActiveDays: 42,
        );
        expect(
          migrated.textSize,
          entry.value,
          reason: 'Legacy ${entry.key} should migrate to ${entry.value}',
        );
        migrated.dispose();

        // A second restart must preserve the migrated value without migrating again.
        final secondBoot = LocalSettingsController(
          reminderService: FakeReminderService(),
        );
        await secondBoot.initialize(
          onReminderTap: () {},
          remainingActiveDays: 42,
        );
        expect(
          secondBoot.textSize,
          entry.value,
          reason:
              'Second boot after migrating ${entry.key} must stay ${entry.value}',
        );
        secondBoot.dispose();
      }
    });

    test(
      'handles enable, time change replacement, timezone change, and disable',
      () async {
        final service = FakeReminderService(
          permissionGrantResult: true,
          notificationsEnabled: true,
          timeZone: 'Africa/Johannesburg',
        );
        final controller = LocalSettingsController(reminderService: service);
        addTearDown(controller.dispose);

        await controller.initialize(
          onReminderTap: () {},
          remainingActiveDays: 42,
        );

        // Enable at default 07:00.
        final result = await controller.setReminderEnabled(
          true,
          remainingActiveDays: 42,
        );
        expect(result, ReminderEnableResult.enabled);
        expect(controller.reminderEnabled, isTrue);
        expect(service.scheduledCalls.length, 1);
        expect(
          service.scheduledCalls.last.time,
          const ReminderTime(hour: 7, minute: 0),
        );

        // Changing time replaces schedule.
        await controller.setReminderTime(
          const ReminderTime(hour: 8, minute: 30),
          remainingActiveDays: 42,
        );
        expect(service.scheduledCalls.length, 2);
        expect(
          service.scheduledCalls.last.time,
          const ReminderTime(hour: 8, minute: 30),
        );

        // Same timezone on resume does not re-schedule redundantly.
        await controller.refreshOnResume(remainingActiveDays: 42);
        expect(service.scheduledCalls.length, 2);

        // Changed timezone on resume re-schedules in new timezone.
        service.timeZone = 'Europe/London';
        await controller.refreshOnResume(remainingActiveDays: 42);
        expect(service.scheduledCalls.length, 3);

        // Restores enabled state and time across app restart.
        final restartedService = FakeReminderService(
          notificationsEnabled: true,
          timeZone: 'Europe/London',
        );
        final restarted = LocalSettingsController(
          reminderService: restartedService,
        );
        addTearDown(restarted.dispose);
        await restarted.initialize(
          onReminderTap: () {},
          remainingActiveDays: 42,
        );
        expect(restarted.reminderEnabled, isTrue);
        expect(restarted.reminderTime, const ReminderTime(hour: 8, minute: 30));
        expect(restartedService.scheduledCalls.length, 1);

        // Disable cancels reminders and persists false.
        await restarted.setReminderEnabled(false, remainingActiveDays: 42);
        expect(restarted.reminderEnabled, isFalse);
        expect(restartedService.cancelCalls, 1);
      },
    );

    test(
      'handles permission denial cleanly without enabling reminder',
      () async {
        final service = FakeReminderService(
          permissionGrantResult: false,
          notificationsEnabled: false,
        );
        final controller = LocalSettingsController(reminderService: service);
        addTearDown(controller.dispose);

        await controller.initialize(
          onReminderTap: () {},
          remainingActiveDays: 42,
        );

        final result = await controller.setReminderEnabled(
          true,
          remainingActiveDays: 42,
        );
        expect(result, ReminderEnableResult.permissionDenied);
        expect(controller.reminderEnabled, isFalse);
        expect(controller.permissionDenied, isTrue);
        expect(service.scheduledCalls, isEmpty);
      },
    );

    test('cancels active reminders when group has closed', () async {
      SharedPreferences.setMockInitialValues({
        LocalSettingsController.reminderEnabledKey: true,
        LocalSettingsController.reminderHourKey: 7,
        LocalSettingsController.reminderMinuteKey: 0,
      });
      final service = FakeReminderService(notificationsEnabled: true);
      final controller = LocalSettingsController(reminderService: service);
      addTearDown(controller.dispose);

      await controller.initialize(onReminderTap: () {}, remainingActiveDays: 0);

      expect(service.cancelCalls, 1);
      expect(service.scheduledCalls, isEmpty);
    });
  });
}
