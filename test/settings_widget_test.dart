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
    SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});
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
    'Settings shows 3 text sizes (Medium default 15/17, Small 13/15, Large 19/21), updates live preview, and persists',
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

      // Verify the three levels in order and that legacy Extra small / Extra large are gone.
      expect(find.text('Extra small'), findsNothing);
      expect(find.text('Small'), findsOneWidget);
      expect(find.text('Medium'), findsOneWidget);
      expect(find.text('Large'), findsOneWidget);
      expect(find.text('Extra large'), findsNothing);

      final initialPreview = tester.widget<Text>(
        find.byKey(const Key('text_size_preview_sentence')),
      );
      expect(
        initialPreview.style?.fontSize,
        AppTextSize.medium.readingFontSize,
      );

      // Select Small -> preview updates to 15 lp reading.
      final smallFinder = find.byKey(const Key('text_size_option_small'));
      await tester.scrollUntilVisible(smallFinder, 200);
      await tester.tap(smallFinder);
      await tester.pumpAndSettle();

      final smallPreview = tester.widget<Text>(
        find.byKey(const Key('text_size_preview_sentence')),
      );
      expect(smallPreview.style?.fontSize, 15.0);

      // Switch to Large and verify preview updates immediately.
      final largeFinder = find.byKey(const Key('text_size_option_large'));
      await tester.scrollUntilVisible(largeFinder, 200);
      expect(tester.getSize(largeFinder).height, greaterThanOrEqualTo(48));
      await tester.tap(largeFinder);
      await tester.pumpAndSettle();

      final updatedPreview = tester.widget<Text>(
        find.byKey(const Key('text_size_preview_sentence')),
      );
      expect(updatedPreview.style?.fontSize, AppTextSize.large.readingFontSize);

      // Switch to Today and verify app-wide reading text scaled up.
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      final todayIntro = tester.widget<Text>(
        find.text('What do you think it costs to forgive someone?'),
      );
      expect(todayIntro.style?.fontSize, AppTextSize.large.readingFontSize);

      // Simulate restart with a brand-new controller and verify Large is restored.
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

      expect(restoredSettings.textSize, AppTextSize.large);
      final restoredIntro = tester.widget<Text>(
        find.text('What do you think it costs to forgive someone?'),
      );
      expect(restoredIntro.style?.fontSize, AppTextSize.large.readingFontSize);
    },
  );

  testWidgets(
    'Daily reminder handles denial, enable + time pick, replacement, battery note, and notification tap to Today',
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
      expect(
        tester.widget<Text>(find.byKey(const Key('reminder_time_label'))).data,
        '08:30',
      );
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

      expect(
        tester.widget<Text>(find.byKey(const Key('reminder_time_label'))).data,
        '06:15',
      );
      expect(
        service.scheduledCalls.last.time,
        const ReminderTime(hour: 6, minute: 15),
      );

      // Autostart / battery guidance lives behind
      // "Reminders not arriving?" and offers an Open app settings button.
      final helpRow = find.byKey(const Key('reminders_help_row'));
      await tester.scrollUntilVisible(helpRow, 200);
      await tester.pumpAndSettle();
      await tester.tap(helpRow);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('battery_guidance_notice')), findsOneWidget);
      expect(find.textContaining('Autostart'), findsOneWidget);
      expect(find.textContaining('No restrictions'), findsOneWidget);
      final openAppSettingsButton = find.byKey(
        const Key('open_app_settings_button'),
      );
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
      expect(find.text('Pray'), findsOneWidget);

      service.simulateNotificationTap();
      await tester.pumpAndSettle();
      expect(find.text('Pray'), findsNothing);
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

      // About section shows the required Crossway ESV notice.
      final esvNotice = find.textContaining('English Standard Version®');
      await tester.scrollUntilVisible(esvNotice, 250);
      expect(esvNotice, findsOneWidget);
      expect(find.textContaining('Crossway'), findsOneWidget);
      expect(find.textContaining('WEB'), findsNothing);
    },
  );

  testWidgets(
    'Large text size + 200% system scaling on small handset renders without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({
        'welcome_purpose_seen': true,
        LocalSettingsController.textSizeKey: AppTextSize.large.storageKey,
        LocalSettingsController.textSizeSchemaVersionKey:
            LocalSettingsController.currentTextSizeSchemaVersion,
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
