import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_consent_test.dart';
import 'local_settings_test.dart';
import 'study_progress_test.dart';

class _LocalFileAssetBundle extends CachingAssetBundle {
  _LocalFileAssetBundle()
    : _json = File(StudyRepository.defaultAssetPath).readAsStringSync();

  final String _json;

  @override
  Future<ByteData> load(String key) async {
    throw UnimplementedError('Unused: $key');
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    return _json;
  }
}

void main() {
  final testRepository = StudyRepository(bundle: _LocalFileAssetBundle());

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  FakeAuthService makeSignedInAuth() {
    return FakeAuthService(
      user: const AuthUser(
        uid: 'test-uid',
        displayName: 'Test Reader',
        email: 'reader@example.com',
      ),
    );
  }

  FakeConsentRepository makeAcceptedConsentRepo() {
    return FakeConsentRepository(
      policyVersion: '1.0',
      initialRecords: {
        'test-uid': UserConsentRecord(
          policyVersion: '1.0',
          acceptedAt: DateTime.utc(2026, 6, 1),
        ),
      },
    );
  }

  StudyProgressController makeDay3Progress() {
    final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
    final repo = FakeMembershipRepository.day3Sample(
      uid: 'test-uid',
      clock: clock,
    );
    addTearDown(repo.dispose);
    final controller = StudyProgressController(
      repository: repo,
      clock: clock,
      scheduleMidnightTimer: false,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  testWidgets(
    'Settings shows 5 text sizes (Medium default, Extra small 16/18), updates live preview, and persists',
    (WidgetTester tester) async {
      final service = FakeReminderService(supported: true);
      final settings = LocalSettingsController(reminderService: service);
      final progress = makeDay3Progress();
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: progress,
          settingsController: settings,
          authService: makeSignedInAuth(),
          consentRepository: makeAcceptedConsentRepo(),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      // Verify all five levels in order and Medium as default.
      expect(find.text('Extra small'), findsOneWidget);
      expect(find.text('Small'), findsOneWidget);
      expect(find.text('Medium'), findsOneWidget);
      expect(find.text('Large'), findsOneWidget);
      expect(find.text('Extra large'), findsOneWidget);

      final initialPreview = tester.widget<Text>(
        find.byKey(const Key('text_size_preview_sentence')),
      );
      expect(
        initialPreview.style?.fontSize,
        AppTextSize.medium.readingFontSize,
      );

      // Select Extra small -> preview updates to 18 lp reading.
      final extraSmallFinder = find.byKey(
        const Key('text_size_option_extraSmall'),
      );
      await tester.scrollUntilVisible(extraSmallFinder, 200);
      await tester.tap(extraSmallFinder);
      await tester.pumpAndSettle();

      final extraSmallPreview = tester.widget<Text>(
        find.byKey(const Key('text_size_preview_sentence')),
      );
      expect(extraSmallPreview.style?.fontSize, 18.0);

      // Switch to Extra large and verify preview updates immediately.
      final extraLargeFinder = find.byKey(
        const Key('text_size_option_extraLarge'),
      );
      await tester.scrollUntilVisible(extraLargeFinder, 200);
      expect(tester.getSize(extraLargeFinder).height, greaterThanOrEqualTo(48));
      await tester.tap(extraLargeFinder);
      await tester.pumpAndSettle();

      final updatedPreview = tester.widget<Text>(
        find.byKey(const Key('text_size_preview_sentence')),
      );
      expect(
        updatedPreview.style?.fontSize,
        AppTextSize.extraLarge.readingFontSize,
      );

      // Switch to Today and verify app-wide reading text scaled up.
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      final todayIntro = tester.widget<Text>(
        find.text('What do you think it costs to forgive someone?'),
      );
      expect(
        todayIntro.style?.fontSize,
        AppTextSize.extraLarge.readingFontSize,
      );

      // Simulate restart with a brand-new controller and verify Extra large is restored.
      final restoredSettings = LocalSettingsController(
        reminderService: FakeReminderService(supported: true),
      );
      final restoredProgress = makeDay3Progress();
      addTearDown(restoredSettings.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          key: UniqueKey(),
          studyRepository: testRepository,
          progressController: restoredProgress,
          settingsController: restoredSettings,
          authService: makeSignedInAuth(),
          consentRepository: makeAcceptedConsentRepo(),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(restoredSettings.textSize, AppTextSize.extraLarge);
      final restoredIntro = tester.widget<Text>(
        find.text('What do you think it costs to forgive someone?'),
      );
      expect(
        restoredIntro.style?.fontSize,
        AppTextSize.extraLarge.readingFontSize,
      );
    },
  );

  testWidgets(
    'Daily reminder handles denial, enable + time pick, replacement, Xiaomi note, and notification tap to Today',
    (WidgetTester tester) async {
      final service = FakeReminderService(
        supported: true,
        permissionGrantResult: false,
        notificationsEnabled: false,
      );
      final settings = LocalSettingsController(reminderService: service);
      final progress = makeDay3Progress();
      addTearDown(settings.dispose);

      TimeOfDay? nextPickedTime = const TimeOfDay(hour: 8, minute: 30);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: progress,
          settingsController: settings,
          authService: makeSignedInAuth(),
          consentRepository: makeAcceptedConsentRepo(),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
          timePickerBuilder: (context, initial) async => nextPickedTime,
        ),
      );
      await tester.pumpAndSettle();

      // Open Settings.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      final reminderSwitch = find.byKey(const Key('daily_reminder_switch'));
      await tester.scrollUntilVisible(reminderSwitch, 250);
      await tester.pumpAndSettle();

      // Off by default.
      expect(settings.reminderEnabled, isFalse);

      // Attempt to enable while permission denied -> stays off and shows explanation.
      await tester.tap(reminderSwitch);
      await tester.pumpAndSettle();

      expect(settings.reminderEnabled, isFalse);
      expect(
        find.byKey(const Key('reminder_permission_denied_notice')),
        findsOneWidget,
      );

      // App remains fully usable even after denial.
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('The Lamb of God'), findsOneWidget);

      // Return to Settings, grant permission, enable and pick 08:30.
      service.permissionGrantResult = true;
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(reminderSwitch, 250);
      await tester.pumpAndSettle();

      await tester.tap(reminderSwitch);
      await tester.pumpAndSettle();

      expect(settings.reminderEnabled, isTrue);
      expect(find.text('Reminder time: 08:30'), findsOneWidget);
      expect(
        service.scheduledCalls.last.time,
        const ReminderTime(hour: 8, minute: 30),
      );

      // Change time to 06:15 -> replaces reminder.
      nextPickedTime = const TimeOfDay(hour: 6, minute: 15);
      final changeTimeButton = find.byKey(
        const Key('change_reminder_time_button'),
      );
      await tester.scrollUntilVisible(changeTimeButton, 200);
      await tester.pumpAndSettle();
      await tester.tap(changeTimeButton);
      await tester.pumpAndSettle();

      expect(find.text('Reminder time: 06:15'), findsOneWidget);
      expect(
        service.scheduledCalls.last.time,
        const ReminderTime(hour: 6, minute: 15),
      );

      // Xiaomi Autostart / Battery saver guidance + Open app settings button.
      expect(
        find.byKey(const Key('xiaomi_battery_guidance_notice')),
        findsOneWidget,
      );
      expect(find.textContaining('Autostart'), findsOneWidget);
      expect(find.textContaining('No restrictions'), findsOneWidget);
      final openAppSettingsButton = find.byKey(
        const Key('open_app_settings_button'),
      );
      await tester.scrollUntilVisible(openAppSettingsButton, 200);
      await tester.pumpAndSettle();
      await tester.tap(openAppSettingsButton);
      await tester.pumpAndSettle();
      expect(service.openAppSettingsCalls, 1);

      // Tapping notification while on Settings routes back to Today.
      service.simulateNotificationTap();
      await tester.pumpAndSettle();

      expect(find.text('Group day 3 of 25'), findsOneWidget);
      expect(find.text('The Lamb of God'), findsOneWidget);

      // Even from inside a pushed StudyScreen, tapping notification returns to Today.
      await tester.ensureVisible(
        find.byKey(const Key('start_today_study_button')),
      );
      await tester.tap(find.byKey(const Key('start_today_study_button')));
      await tester.pumpAndSettle();
      expect(find.text('Read on ESV.org'), findsOneWidget);

      service.simulateNotificationTap();
      await tester.pumpAndSettle();
      expect(find.text('Read on ESV.org'), findsNothing);
      expect(find.text("Start today's study"), findsOneWidget);
    },
  );

  testWidgets(
    'Hides reminder controls when platform does not support them (web)',
    (WidgetTester tester) async {
      final service = FakeReminderService(supported: false);
      final settings = LocalSettingsController(reminderService: service);
      final progress = makeDay3Progress();
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: progress,
          settingsController: settings,
          authService: makeSignedInAuth(),
          consentRepository: makeAcceptedConsentRepo(),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('text_size_section')), findsOneWidget);
      expect(find.byKey(const Key('daily_reminder_section')), findsNothing);
      expect(find.text('Daily reminder'), findsNothing);
    },
  );

  testWidgets(
    'Extra large text size + 200% system scaling on small handset renders without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        LocalSettingsController.textSizeKey: AppTextSize.extraLarge.storageKey,
        LocalSettingsController.reminderEnabledKey: true,
      });

      final service = FakeReminderService(supported: true);
      final settings = LocalSettingsController(reminderService: service);
      final progress = makeDay3Progress();
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(2.0),
          ),
          child: BibleStudyApp(
            studyRepository: testRepository,
            progressController: progress,
            settingsController: settings,
            authService: makeSignedInAuth(),
            consentRepository: makeAcceptedConsentRepo(),
            passageReaderAdapter: EsvPassageReaderAdapter(
              launcher: (_) async => true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
