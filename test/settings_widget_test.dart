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

      expect(find.text('Day 3 of 25'), findsOneWidget);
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

  testWidgets(
    'Show group activity defaults on, hides count and cancels listener when off, persists across restart, and restores when turned back on',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});

      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'test-uid',
        clock: clock,
      )..dailyCounts['pilot-1/2026-06-03'] = 4;
      final connectivity = FakeConnectivityMonitor();
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(progress.dispose);
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          key: const ValueKey<String>('group_activity_1'),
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

      // Default is ON: Today shows "studied today" and daily count listener is active.
      expect(settings.showGroupActivity, isTrue);
      expect(find.byKey(const Key('today_group_count_card')), findsOneWidget);
      expect(find.text('studied today'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(repo.activeDailyCountListeners, 1);

      // Go to Settings -> toggle "Show group activity" OFF.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      final toggle = find.byKey(const Key('show_group_activity_switch'));
      await tester.scrollUntilVisible(toggle, 250);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(find.text('Show group activity'), findsOneWidget);
      expect(
        find.text('Shows how many people in your group studied today.'),
        findsOneWidget,
      );
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);

      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(settings.showGroupActivity, isFalse);
      expect(repo.activeDailyCountListeners, 0);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(LocalSettingsController.showGroupActivityKey),
        isFalse,
      );

      // Today hides the group count completely.
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('today_group_count_card')), findsNothing);
      expect(find.text('studied today'), findsNothing);

      // Completions still count normally in Firestore even while hidden.
      expect(await progress.markStudyDone(2), MarkStudyDoneResult.completed);
      expect(repo.dailyCounts['pilot-1/2026-06-03'], 5);
      expect(repo.activeDailyCountListeners, 0);

      // Restart with saved OFF preference: never subscribes to daily count (zero reads).
      repo.watchedDailyKeys.clear();
      final progress2 = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
      );
      final settings2 = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(progress2.dispose);
      addTearDown(settings2.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          key: const ValueKey<String>('group_activity_2'),
          studyRepository: testRepository,
          progressController: progress2,
          settingsController: settings2,
          authService: makeSignedInAuth(),
          consentRepository: makeAcceptedConsentRepo(),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(settings2.showGroupActivity, isFalse);
      expect(repo.watchedDailyKeys, isEmpty);
      expect(repo.activeDailyCountListeners, 0);
      expect(find.byKey(const Key('today_group_count_card')), findsNothing);

      // Turn back ON in Settings -> listener resumes and Today shows count (5).
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      final toggle2 = find.byKey(const Key('show_group_activity_switch'));
      await tester.scrollUntilVisible(toggle2, 250);
      await tester.ensureVisible(toggle2);
      await tester.pumpAndSettle();
      await tester.tap(toggle2);
      await tester.pumpAndSettle();

      expect(settings2.showGroupActivity, isTrue);
      expect(repo.activeDailyCountListeners, 1);

      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('today_group_count_card')), findsOneWidget);
      expect(find.text('studied today'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
    },
  );

  testWidgets(
    'Change group shows current group name, handles Cancel, offline/error failure without losing membership, and Confirm -> JoinGroupScreen -> new group Day 1',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});

      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'test-uid',
        completedCount: 2,
        clock: clock,
      );
      repo.groups['new-group'] = GroupMetadata(
        id: 'new-group',
        name: 'New Church Group',
        startsAt: DateTime.utc(2026, 5, 31, 22, 0),
        closesAt: DateTime.utc(2026, 7, 15, 22, 0),
      );
      repo.invites['new-secret'] = FakeInvite(
        groupId: 'new-group',
        enabled: true,
        expiresAt: DateTime.utc(2026, 7, 1),
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: true);
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(progress.dispose);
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

      final changeGroupRow = find.byKey(
        const Key('settings_change_group_button'),
      );
      await tester.scrollUntilVisible(changeGroupRow, 250);
      await tester.ensureVisible(changeGroupRow);
      await tester.pumpAndSettle();

      expect(find.text('Change group'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('settings_current_group_name')))
            .data,
        'Church Group Pilot',
      );
      expect(
        find.text('Join a different study group with a new code.'),
        findsOneWidget,
      );

      // 1. Cancel keeps membership intact.
      await tester.tap(changeGroupRow);
      await tester.pumpAndSettle();
      expect(find.text('Change group?'), findsOneWidget);
      expect(
        find.text(
          "You'll leave Church Group Pilot and your progress will start again at Day 1 in your new group. You'll need a code from the new group's leader.",
        ),
        findsOneWidget,
      );
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Leave and enter code'), findsOneWidget);

      await tester.tap(find.byKey(const Key('cancel_change_group_button')));
      await tester.pumpAndSettle();
      expect(repo.leaveGroupCalls, 0);
      expect(progress.status, MembershipLoadStatus.ready);
      expect(progress.completedCount, 2);

      // 2. Offline failure shows a friendly message and preserves membership.
      connectivity.setOnline(false);
      await tester.tap(changeGroupRow);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_change_group_button')));
      await tester.pumpAndSettle();

      expect(repo.leaveGroupCalls, 0);
      expect(progress.status, MembershipLoadStatus.ready);
      expect(progress.completedCount, 2);
      expect(find.textContaining('offline'), findsOneWidget);

      // 3. Repository delete error shows a friendly message and preserves membership.
      connectivity.setOnline(true);
      repo.leaveError = StateError('server-error');
      await tester.tap(changeGroupRow);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_change_group_button')));
      await tester.pumpAndSettle();

      expect(repo.leaveGroupCalls, 1);
      expect(progress.status, MembershipLoadStatus.ready);
      expect(progress.completedCount, 2);
      expect(find.textContaining('Could not leave your group'), findsOneWidget);

      // 4. Confirm when online deletes members/{uid} and opens JoinGroupScreen.
      repo.leaveError = null;
      await tester.tap(changeGroupRow);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_change_group_button')));
      await tester.pumpAndSettle();

      expect(repo.leaveGroupCalls, 2);
      expect(repo.members.containsKey('test-uid'), isFalse);
      expect(progress.status, MembershipLoadStatus.needsGroup);
      expect(progress.isBusy, isFalse);
      expect(find.text('Enter your invite code'), findsOneWidget);

      // Joining the new group starts cleanly at personal Day 1.
      await tester.enterText(
        find.byKey(const Key('invite_code_field')),
        'new-group.new-secret',
      );
      await tester.ensureVisible(find.byKey(const Key('join_group_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('join_group_button')));
      await tester.pumpAndSettle();

      expect(progress.status, MembershipLoadStatus.ready);
      expect(
        find.byKey(const Key('group_joined_welcome_screen')),
        findsOneWidget,
      );
      expect(
        find.text('Welcome to New Church Group. Day 1 is ready when you are.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('group_joined_start_day1_button')));
      await tester.pumpAndSettle();
      expect(find.text('Day 1 of 25'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('New Church Group'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('today_day_label'))).data,
        'Day 1 of 25',
      );
      expect(progress.completedCount, 0);
    },
  );

  testWidgets(
    'Count my studies in the group total defaults on, skips daily counter write when off, persists across restart, and still shows group total when Show group activity is on',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});

      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'test-uid',
        completedCount: 1,
        clock: clock,
      )..dailyCounts['pilot-1/2026-06-03'] = 4;
      final connectivity = FakeConnectivityMonitor(initialOnline: true);
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(progress.dispose);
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

      // Default ON.
      expect(settings.includeInGroupCount, isTrue);
      expect(progress.includeInGroupCount, isTrue);

      // Open Settings -> verify label, subtitle, and toggle OFF.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      final includeSwitch = find.byKey(
        const Key('include_in_group_count_switch'),
      );
      await tester.scrollUntilVisible(includeSwitch, 250);
      await tester.ensureVisible(includeSwitch);
      await tester.pumpAndSettle();

      expect(find.text('Count my studies in the group total'), findsOneWidget);
      expect(
        find.text(
          "Turn off to study privately. You'll still see the group total if Show group activity is on.",
        ),
        findsOneWidget,
      );
      expect(tester.widget<SwitchListTile>(includeSwitch).value, isTrue);

      await tester.tap(includeSwitch);
      await tester.pumpAndSettle();
      expect(settings.includeInGroupCount, isFalse);
      expect(progress.includeInGroupCount, isFalse);

      // Completing Study 2 saves progress but skips incrementing daily count (stays 4).
      final res = await progress.markStudyDone(2);
      expect(res, MarkStudyDoneResult.completed);
      expect(progress.completedCount, 2);
      expect(repo.completeStudyCalls.last.incrementDailyCount, isFalse);
      expect(repo.dailyCounts['pilot-1/2026-06-03'], 4);

      // Today still shows the group total (4) because Show group activity is ON.
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('today_group_count_card')), findsOneWidget);
      expect(find.text('4'), findsOneWidget);

      // Restarting app persists OFF state.
      final settings2 = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(settings2.dispose);
      await settings2.initialize(onReminderTap: () {}, remainingActiveDays: 10);
      expect(settings2.includeInGroupCount, isFalse);
    },
  );
}
