import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/auth_consent_controller.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/join_group_screen.dart';
import 'package:bible_study/services/pending_completion_store.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:firebase_core/firebase_core.dart';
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

Future<void> _revealAllGuidedStudySteps(WidgetTester tester) async {
  for (var step = 0; step < 7; step++) {
    final soWhatBtn = find.byKey(const Key('so_what_continue_button'));
    final continueBtn = soWhatBtn.evaluate().isNotEmpty
        ? soWhatBtn
        : find.byKey(const Key('study_continue_button'));
    await tester.ensureVisible(continueBtn);
    await tester.pump();
    await tester.tap(continueBtn);
    await tester.pumpAndSettle();
  }
}

void main() {
  final testRepository = StudyRepository(bundle: _LocalFileAssetBundle());

  setUp(() {
    SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});
  });

  testWidgets(
    'M4 flow: Join group (generic error on invalid/expired/disabled, valid join), late catch-up streak, and Settings account deletion',
    (WidgetTester tester) async {
      const account = AuthUser(
        uid: 'uid-m4',
        displayName: 'Pilot Member',
        email: 'pilot@example.com',
      );
      final authService = FakeAuthService(user: account);
      final consentRepo = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-m4': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 3),
          ),
        },
      );
      final reminderService = FakeReminderService(
        supported: true,
        permissionGrantResult: true,
        notificationsEnabled: true,
      );
      final settings = LocalSettingsController(
        reminderService: reminderService,
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final membershipRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-m4',
        includeMember: false,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor();
      final progress = StudyProgressController(
        repository: membershipRepo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
      );
      addTearDown(connectivity.dispose);
      addTearDown(settings.dispose);
      addTearDown(progress.dispose);
      addTearDown(membershipRepo.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: progress,
          settingsController: settings,
          authService: authService,
          consentRepository: consentRepo,
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
          timePickerBuilder: (_, initial) async =>
              const TimeOfDay(hour: 7, minute: 0),
        ),
      );
      await tester.pumpAndSettle();

      // Lands on Join Group screen because members/uid-m4 does not exist yet.
      expect(find.text('Enter your invite code'), findsOneWidget);

      // Invalid, expired, and disabled codes all show one generic error.
      for (final badCode in [
        'bad-code',
        'pilot-1.expired-secret',
        'pilot-1.disabled-secret',
      ]) {
        await tester.enterText(
          find.byKey(const Key('invite_code_field')),
          badCode,
        );
        await tester.tap(find.byKey(const Key('join_group_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('join_group_error_notice')),
          findsOneWidget,
        );
        expect(
          find.text(StudyProgressController.genericInviteError),
          findsOneWidget,
        );
      }

      // Valid pasteable groupId.secret joins group and shows the one-time
      // "You're in" welcome screen first, with a button that opens Day 1.
      await tester.enterText(
        find.byKey(const Key('invite_code_field')),
        'pilot-1.valid-secret',
      );
      await tester.tap(find.byKey(const Key('join_group_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('group_joined_welcome_screen')),
        findsOneWidget,
      );
      expect(find.text("You're in"), findsOneWidget);
      expect(
        find.text(
          'Welcome to Church Group Pilot. Day 1 is ready when you are.',
        ),
        findsOneWidget,
      );
      final startDay1Btn = find.byKey(
        const Key('group_joined_start_day1_button'),
      );
      expect(startDay1Btn, findsOneWidget);
      expect(find.text('Start Day 1'), findsOneWidget);

      await tester.tap(startDay1Btn);
      await tester.pumpAndSettle();

      // Opens Day 1 directly; going back lands on Today and never shows "You're in" again.
      expect(find.text('Day 1 of 25'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('group_joined_welcome_screen')),
        findsNothing,
      );
      expect(find.text('Church Group Pilot'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('today_day_label'))).data,
        'Day 1 of 25',
      );
      expect(find.text('Day 1 of 25'), findsWidgets);
      expect(find.textContaining('catch up'), findsNothing);
      expect(find.bySemanticsLabel('Streak: 0 days'), findsOneWidget);

      // Complete Day 1 -> Streak becomes 1 day, Today shows caught up for today.
      await tester.ensureVisible(
        find.byKey(const Key('start_today_study_button')),
      );
      await tester.tap(find.byKey(const Key('start_today_study_button')));
      await tester.pumpAndSettle();
      await _revealAllGuidedStudySteps(tester);
      final markDone = find.byKey(const Key('mark_as_done_button'));
      await tester.scrollUntilVisible(markDone, 300);
      await tester.tap(markDone);
      await tester.pumpAndSettle();
      // Close the calm finish screen.
      expect(find.byKey(const Key('finish_title')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('finish_done_button')));
      await tester.tap(find.byKey(const Key('finish_done_button')));
      await tester.pumpAndSettle();

      expect(find.text('All caught up for today'), findsOneWidget);
      expect(find.bySemanticsLabel('Streak: 1 day'), findsOneWidget);
      expect(
        find.bySemanticsLabel('1 of 25 studies completed'),
        findsOneWidget,
      );

      // Turn on reminder, then tap "Delete my account and data" in Settings.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      final reminderSwitch = find.byKey(const Key('daily_reminder_switch'));
      await tester.scrollUntilVisible(reminderSwitch, 250);
      await tester.tap(reminderSwitch);
      await tester.pumpAndSettle();
      expect(settings.reminderEnabled, isTrue);

      final deleteButton = find.byKey(
        const Key('settings_delete_account_button'),
      );
      await tester.scrollUntilVisible(deleteButton, 250);
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();

      // Confirm deletion in dialog.
      expect(
        find.text(
          'This permanently deletes your progress and your sign-in. '
          'You can rejoin later with an invite code.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('confirm_delete_account_button')));
      await tester.pumpAndSettle();

      // Verifies Firestore docs + Auth user deleted, reminders cancelled, signed out,
      // and returned cleanly to the sign-in flow with confirmation notice.
      expect(consentRepo.deletedUids, ['uid-m4']);
      expect(authService.deleteCalls, 1);
      expect(settings.reminderEnabled, isFalse);
      expect(reminderService.cancelCalls, greaterThanOrEqualTo(1));
      expect(authService.signOutCalls, 1);
      expect(find.text('A quick note on your privacy'), findsOneWidget);
      expect(find.byKey(const Key('account_deleted_notice')), findsOneWidget);
      expect(
        find.text('Your account and data have been deleted.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'M5 Today live group counter: confirmed missing 0, live increments, same-day catch-up stays flat, unavailable on error, and midnight switch',
    (WidgetTester tester) async {
      const account = AuthUser(
        uid: 'uid-m5',
        displayName: 'Counter Member',
        email: 'counter@example.com',
      );
      final authService = FakeAuthService(user: account);
      final consentRepo = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-m5': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 3),
          ),
        },
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final membershipRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-m5',
        completedCount: 0,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor();
      final progress = StudyProgressController(
        repository: membershipRepo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
      );
      addTearDown(connectivity.dispose);
      addTearDown(settings.dispose);
      addTearDown(progress.dispose);
      addTearDown(membershipRepo.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: progress,
          settingsController: settings,
          authService: authService,
          consentRepository: consentRepo,
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Confirmed missing counter doc shows 0 people.
      expect(
        find.bySemanticsLabel('0 people from your group studied today'),
        findsOneWidget,
      );

      // Complete Day 1 -> counter atomically becomes 1 person.
      await tester.ensureVisible(
        find.byKey(const Key('start_today_study_button')),
      );
      await tester.tap(find.byKey(const Key('start_today_study_button')));
      await tester.pumpAndSettle();
      await _revealAllGuidedStudySteps(tester);
      final markDone = find.byKey(const Key('mark_as_done_button'));
      await tester.scrollUntilVisible(markDone, 300);
      await tester.tap(markDone);
      await tester.pumpAndSettle();
      // Close the calm finish screen.
      expect(find.byKey(const Key('finish_title')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('finish_done_button')));
      await tester.tap(find.byKey(const Key('finish_done_button')));
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('1 person from your group studied today'),
        findsOneWidget,
      );

      // Complete Day 2 catch-up on same Cape Town date -> counter stays 1!
      await tester.ensureVisible(
        find.byKey(const Key('start_today_study_button')),
      );
      await tester.tap(find.byKey(const Key('start_today_study_button')));
      await tester.pumpAndSettle();
      await _revealAllGuidedStudySteps(tester);
      await tester.scrollUntilVisible(markDone, 300);
      await tester.tap(markDone);
      await tester.pumpAndSettle();
      // Close the calm finish screen.
      expect(find.byKey(const Key('finish_title')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('finish_done_button')));
      await tester.tap(find.byKey(const Key('finish_done_button')));
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('1 person from your group studied today'),
        findsOneWidget,
      );

      // Peer completes their first study today -> Today updates live to 2 people.
      membershipRepo.pushDailyCountState(
        'pilot-1',
        '2026-06-03',
        const DailyGroupCountState.available(2),
      );
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('2 people from your group studied today'),
        findsOneWidget,
      );

      // Offline/permission error displays "Count unavailable" (never 0).
      membershipRepo.pushDailyCountError('pilot-1', '2026-06-03');
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Count unavailable'), findsOneWidget);
      expect(
        find.bySemanticsLabel('0 people from your group studied today'),
        findsNothing,
      );

      // Cape Town midnight rollover switches to 2026-06-04 and recovers to confirmed missing 0.
      clock.setDate(DateTime.utc(2026, 6, 4));
      progress.refreshForCurrentDate();
      await tester.pumpAndSettle();
      expect(progress.activeDailyCountKey, '2026-06-04');
      expect(
        find.bySemanticsLabel('0 people from your group studied today'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Offline completion shows saved-on-phone SnackBar, updates Today, surfaces permission-denied sync notice with Try again, and clears pending on account deletion',
    (WidgetTester tester) async {
      const account = AuthUser(
        uid: 'uid-offline-ui',
        displayName: 'Offline Member',
        email: 'offline@example.com',
      );
      final authService = FakeAuthService(user: account);
      final consentRepo = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-offline-ui': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 3),
          ),
        },
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final membershipRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-offline-ui',
        completedCount: 1,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: false);
      final progress = StudyProgressController(
        repository: membershipRepo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(settings.dispose);
      addTearDown(progress.dispose);
      addTearDown(membershipRepo.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: progress,
          settingsController: settings,
          authService: authService,
          consentRepository: consentRepo,
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Day 2 and mark done while offline.
      await tester.ensureVisible(
        find.byKey(const Key('start_today_study_button')),
      );
      await tester.tap(find.byKey(const Key('start_today_study_button')));
      await tester.pumpAndSettle();
      await _revealAllGuidedStudySteps(tester);
      final markDone = find.byKey(const Key('mark_as_done_button'));
      await tester.scrollUntilVisible(markDone, 300);
      await tester.tap(markDone);
      await tester.pumpAndSettle();

      // Offline confirmation SnackBar shown and Today updates immediately to Day 3.
      expect(
        find.text("Saved on this phone. It will sync when you're back online."),
        findsOneWidget,
      );
      // Close the calm finish screen.
      expect(find.byKey(const Key('finish_title')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('finish_done_button')));
      await tester.tap(find.byKey(const Key('finish_done_button')));
      await tester.pumpAndSettle();
      expect(find.text('Day 3 of 25'), findsWidgets);
      expect(
        find.bySemanticsLabel('2 of 25 studies completed'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('today_sync_error_notice')), findsNothing);

      // Connectivity returns, but Firestore rejects sync with permission-denied.
      membershipRepo.completeError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Rejected by rules',
      );
      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      // Today shows compact sync-error notice with Try again and Settings feedback hint.
      expect(find.byKey(const Key('today_sync_error_notice')), findsOneWidget);
      expect(find.text("Some progress couldn't sync"), findsOneWidget);
      expect(
        find.textContaining('send feedback from Settings'),
        findsOneWidget,
      );
      final retryButton = find.byKey(const Key('today_sync_retry_button'));
      expect(retryButton, findsOneWidget);
      expect(tester.getSize(retryButton).height, greaterThanOrEqualTo(48));

      // Clear server error and tap Try again -> sync succeeds and notice disappears!
      membershipRepo.completeError = null;
      await tester.ensureVisible(retryButton);
      await tester.tap(retryButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('today_sync_error_notice')), findsNothing);
      expect(membershipRepo.members['uid-offline-ui']?.completedCount, 2);

      // Queue Day 3 offline, then attempt deletion while offline -> blocked cleanly with Retry,
      // then reconnect and tap Retry -> succeeds and clears pending completions!
      connectivity.setOnline(false, emit: false);
      expect(await progress.markStudyDone(3), MarkStudyDoneResult.savedOffline);
      final store = PendingCompletionStore();
      expect(
        (await store.loadForUid('uid-offline-ui')).map((p) => p.studyNumber),
        [3],
      );

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      final deleteButton = find.byKey(
        const Key('settings_delete_account_button'),
      );
      await tester.scrollUntilVisible(deleteButton, 250);
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_account_button')));
      await tester.pumpAndSettle();

      // Offline failure keeps user signed in, touches no Firestore docs, and offers Retry.
      expect(consentRepo.deletedUids, isEmpty);
      expect(authService.deleteCalls, 0);
      expect(
        find.text(
          'You appear to be offline. Connect to the internet and try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);

      // Reconnect (without emitting background sync so pending item stays queued) and tap Retry.
      connectivity.setOnline(true, emit: false);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(consentRepo.deletedUids, ['uid-offline-ui']);
      expect(authService.deleteCalls, 1);
      expect(await store.loadForUid('uid-offline-ui'), isEmpty);
      expect(progress.pendingCompletions, isEmpty);
      expect(find.byKey(const Key('account_deleted_notice')), findsOneWidget);
    },
  );

  testWidgets(
    'Account deletion widget test: requires-recent-login triggers Google re-auth and retries once',
    (WidgetTester tester) async {
      const account = AuthUser(
        uid: 'uid-reauth',
        displayName: 'Reauth Member',
        email: 'reauth@example.com',
      );
      final authService = FakeAuthService(
        user: account,
        requireReauthOnceOnDelete: true,
        nextReauthOutcome: const ReauthSuccess(),
      );
      final consentRepo = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-reauth': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 3),
          ),
        },
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final membershipRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-reauth',
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: true);
      final progress = StudyProgressController(
        repository: membershipRepo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(settings.dispose);
      addTearDown(progress.dispose);
      addTearDown(membershipRepo.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: progress,
          settingsController: settings,
          authService: authService,
          consentRepository: consentRepo,
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      final deleteButton = find.byKey(
        const Key('settings_delete_account_button'),
      );
      await tester.scrollUntilVisible(deleteButton, 250);
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_account_button')));
      await tester.pumpAndSettle();

      expect(consentRepo.deletedUids, ['uid-reauth']);
      expect(authService.reauthCalls, 1);
      expect(authService.deleteCalls, 2);
      expect(authService.signOutCalls, 1);
      expect(find.text('A quick note on your privacy'), findsOneWidget);
      expect(find.byKey(const Key('account_deleted_notice')), findsOneWidget);
    },
  );

  testWidgets(
    'JoinGroupScreen confirms before discarding a typed invite code on back navigation',
    (WidgetTester tester) async {
      final authService = FakeAuthService(
        user: const AuthUser(uid: 'uid-join-back'),
      );
      final consentRepo = FakeConsentRepository(policyVersion: '1.0');
      final authController = AuthConsentController(
        authService: authService,
        consentRepository: consentRepo,
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-join-back',
        includeMember: false,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor();
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(authController.dispose);
      addTearDown(progress.dispose);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open_join_host'),
                  onPressed: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => JoinGroupScreen(
                          progressController: progress,
                          authConsentController: authController,
                        ),
                      ),
                    );
                  },
                  child: const Text('Open join'),
                ),
              ),
            ),
          ),
        ),
      );

      // 1. Empty invite code pops immediately without asking.
      await tester.tap(find.byKey(const Key('open_join_host')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard your invite code?'), findsNothing);
      expect(find.byKey(const Key('open_join_host')), findsOneWidget);

      // 2. Typed invite code asks confirmation on back.
      await tester.tap(find.byKey(const Key('open_join_host')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('invite_code_field')),
        'pilot-1.partial',
      );
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard your invite code?'), findsOneWidget);
      expect(find.text('Keep editing'), findsOneWidget);
      expect(find.text('Discard'), findsOneWidget);

      // Keep editing keeps the typed code.
      await tester.tap(
        find.byKey(const Key('discard_join_code_keep_editing_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('pilot-1.partial'), findsOneWidget);

      // Pressing back again and tapping Discard pops cleanly.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('discard_join_code_confirm_button')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('open_join_host')), findsOneWidget);
    },
  );
}
