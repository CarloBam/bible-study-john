import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/services/legal_links.dart';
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

  testWidgets(
    'Full auth & consent flow: combined Welcome + Sign in (cancel/retry) -> separate explicit Consent (plain-language summary, no Analytics, offline Privacy/Terms fallbacks, unticked checkbox) -> Today',
    (WidgetTester tester) async {
      const accountA = AuthUser(
        uid: 'uid-a',
        displayName: 'Reader One',
        email: 'one@example.com',
      );
      final authService = FakeAuthService(nextOutcome: const SignInCancelled());
      final consentRepo = FakeConsentRepository(policyVersion: '1.0');
      final reminderService = FakeReminderService(supported: true);
      final settings = LocalSettingsController(
        reminderService: reminderService,
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final membershipRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-a',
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

      // Simulate offline device so Consent Privacy/Terms open in-app fallbacks.
      final offlineLegalLauncher = LegalLinkLauncher(
        reachabilityChecker: (_) async => false,
        launcher: (_) async => false,
      );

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
          legalLinkLauncher: offlineLegalLauncher,
        ),
      );
      await tester.pumpAndSettle();

      // Fresh signed-out launch starts directly on combined Welcome + Sign in
      // (no separate "Get started" step).
      expect(find.byKey(const Key('sign_in_screen')), findsOneWidget);
      expect(
        find.byKey(const Key('first_launch_welcome_icon')),
        findsOneWidget,
      );
      expect(find.text('Welcome to Bible Study: John'), findsOneWidget);
      expect(
        find.text(
          "Thank you for joining. Over 25 days you'll pray, read and reflect through the Gospel of John, one short study at a time.",
        ),
        findsOneWidget,
      );
      expect(find.text('Get started'), findsNothing);

      // Cancel Google sign-in -> stays on Sign-in with clear message and no consent writes.
      final googleButton = find.byKey(const Key('google_sign_in_button'));
      expect(find.text('Sign in with Google'), findsOneWidget);
      await tester.ensureVisible(googleButton);
      await tester.tap(googleButton);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sign_in_cancelled_notice')), findsOneWidget);
      expect(consentRepo.savedWrites, isEmpty);

      // Succeed Google sign-in -> advances to separate explicit Consent screen.
      authService.nextOutcome = const SignInSuccess(accountA);
      await tester.ensureVisible(googleButton);
      await tester.tap(googleButton);
      await tester.pumpAndSettle();

      // Moves to Consent screen with softened tone, plain-language summary, and no Analytics.
      expect(find.text('A quick note on your privacy'), findsOneWidget);
      expect(
        find.text(
          "We keep this simple. Here's exactly what the app stores, and nothing more.",
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Google name and email'), findsOneWidget);
      expect(find.textContaining('study completion times'), findsOneWidget);
      expect(find.textContaining('No Analytics'), findsOneWidget);

      // Privacy Policy offline fallback opens and returns cleanly.
      await tester.ensureVisible(
        find.byKey(const Key('consent_privacy_button')),
      );
      await tester.tap(find.byKey(const Key('consent_privacy_button')));
      await tester.pumpAndSettle();
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(
        find.textContaining('https://bible-study-john.web.app/privacy'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Analytics is not used in this version'),
        findsOneWidget,
      );
      expect(find.textContaining(publicSupportEmail), findsWidgets);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Terms of Use offline fallback opens and returns cleanly.
      await tester.ensureVisible(find.byKey(const Key('consent_terms_button')));
      await tester.tap(find.byKey(const Key('consent_terms_button')));
      await tester.pumpAndSettle();
      expect(find.text('Terms of Use'), findsOneWidget);
      expect(
        find.textContaining('https://bible-study-john.web.app/terms'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Study questions provided for your church group, used with permission.',
        ),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Checkbox is initially unticked and Continue is disabled.
      final continueFinder = find.byKey(const Key('consent_continue_button'));
      await tester.scrollUntilVisible(continueFinder, 250);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNull);

      // Tick "I'm 18 or older and agree" -> Continue becomes enabled.
      final checkboxFinder = find.byKey(const Key('consent_checkbox'));
      await tester.ensureVisible(checkboxFinder);
      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNotNull);

      // Continue writes users/uid-a and lands on Today.
      await tester.ensureVisible(continueFinder);
      await tester.tap(continueFinder);
      await tester.pumpAndSettle();

      expect(consentRepo.savedWrites, [(uid: 'uid-a', policyVersion: '1.0')]);
      expect(find.text('Day 3 of 25'), findsOneWidget);
      expect(find.text("Start today's study"), findsOneWidget);
    },
  );

  testWidgets(
    'Sign out clears progress and cancels reminders, and Account B gets fresh unticked Consent',
    (WidgetTester tester) async {
      const accountA = AuthUser(
        uid: 'uid-a',
        displayName: 'Account A',
        email: 'a@example.com',
      );
      const accountB = AuthUser(
        uid: 'uid-b',
        displayName: 'Account B',
        email: 'b@example.com',
      );
      final authService = FakeAuthService(
        user: accountA,
        nextOutcome: const SignInSuccess(accountB),
      );
      final consentRepo = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-a': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 1),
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
        uid: 'uid-a',
        clock: clock,
      );
      // Account B is in the same group with 0 completions.
      membershipRepo.members['uid-b'] = const MemberProgressRecord(
        uid: 'uid-b',
        groupId: 'pilot-1',
        joinCode: 'valid-secret',
        priorDoneAt: [],
        lastDoneAt: null,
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
              const TimeOfDay(hour: 8, minute: 0),
        ),
      );
      await tester.pumpAndSettle();

      // Account A completes Day 2 (progress becomes 2) and enables reminder.
      await progress.markStudyDone(2);
      await tester.pumpAndSettle();
      expect(progress.completedCount, 2);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      final reminderSwitch = find.byKey(const Key('daily_reminder_switch'));
      await tester.scrollUntilVisible(reminderSwitch, 250);
      await tester.pumpAndSettle();
      await tester.tap(reminderSwitch);
      await tester.pumpAndSettle();
      expect(settings.reminderEnabled, isTrue);

      // Sign out from Settings.
      final signOutButton = find.byKey(const Key('settings_sign_out_button'));
      await tester.scrollUntilVisible(signOutButton, 250);
      await tester.pumpAndSettle();
      await tester.tap(signOutButton);
      await tester.pumpAndSettle();

      // Progress cleared, reminders cancelled & disabled, back on combined
      // Welcome + Sign-in screen.
      expect(progress.completedCount, 0);
      expect(settings.reminderEnabled, isFalse);
      expect(reminderService.cancelCalls, greaterThanOrEqualTo(1));
      expect(find.byKey(const Key('sign_in_screen')), findsOneWidget);

      // Account B signs in -> gets fresh unticked Consent screen -> agrees ->
      // starts cleanly on Today with Day 1 and reminders off.
      await tester.tap(find.byKey(const Key('google_sign_in_button')));
      await tester.pumpAndSettle();
      expect(find.text('A quick note on your privacy'), findsOneWidget);

      final continueButton = find.byKey(const Key('consent_continue_button'));
      await tester.scrollUntilVisible(continueButton, 250);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);

      await tester.ensureVisible(find.byKey(const Key('consent_checkbox')));
      await tester.tap(find.byKey(const Key('consent_checkbox')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton);
      await tester.pumpAndSettle();

      expect(find.text('Day 3 of 25'), findsOneWidget);
      expect(find.text('Day 1 of 25'), findsOneWidget);
      expect(settings.reminderEnabled, isFalse);
      expect(consentRepo.records['uid-b']?.policyVersion, '1.0');
    },
  );

  testWidgets(
    'Policy version change re-prompts signed-in user with unticked checkbox',
    (WidgetTester tester) async {
      const accountA = AuthUser(uid: 'uid-a', email: 'a@example.com');
      final authService = FakeAuthService(user: accountA);
      final consentRepo = FakeConsentRepository(
        policyVersion: '2.0',
        initialRecords: {
          'uid-a': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 1),
          ),
        },
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final membershipRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-a',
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
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('policy_updated_banner')), findsOneWidget);
      expect(find.text('Updated Privacy Policy & Terms'), findsOneWidget);

      final continueFinder = find.byKey(const Key('consent_continue_button'));
      await tester.scrollUntilVisible(continueFinder, 250);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNull);

      await tester.ensureVisible(find.byKey(const Key('consent_checkbox')));
      await tester.tap(find.byKey(const Key('consent_checkbox')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(continueFinder);
      await tester.tap(continueFinder);
      await tester.pumpAndSettle();

      expect(consentRepo.records['uid-a']?.policyVersion, '2.0');
      expect(find.text('Day 3 of 25'), findsOneWidget);
    },
  );

  testWidgets(
    'Consent and Sign-in handle 200% text scaling on 320x568 without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const accountA = AuthUser(uid: 'uid-a', email: 'a@example.com');
      final authService = FakeAuthService(
        nextOutcome: const SignInSuccess(accountA),
      );
      final consentRepo = FakeConsentRepository(policyVersion: '1.0');
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final membershipRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-a',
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
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(2.0),
          ),
          child: BibleStudyApp(
            studyRepository: testRepository,
            progressController: progress,
            settingsController: settings,
            authService: authService,
            consentRepository: consentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Combined Welcome + Sign-in screen renders cleanly at 200% scale on 320x568.
      expect(find.byKey(const Key('sign_in_screen')), findsOneWidget);
      final signInFinder = find.byKey(const Key('google_sign_in_button'));
      await tester.scrollUntilVisible(signInFinder, 200);
      await tester.tap(signInFinder);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Explicit Consent screen renders cleanly at 200% scale on 320x568.
      expect(find.text('A quick note on your privacy'), findsOneWidget);
      final checkboxFinder = find.byKey(const Key('consent_checkbox'));
      await tester.scrollUntilVisible(checkboxFinder, 200);
      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();

      final continueFinder = find.byKey(const Key('consent_continue_button'));
      await tester.scrollUntilVisible(continueFinder, 200);
      await tester.tap(continueFinder);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Combined Welcome + Sign in has no separate Get started step and transitions directly to explicit Consent',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});

      const account = AuthUser(
        uid: 'uid-welcome',
        displayName: 'Welcome Reader',
        email: 'welcome@example.com',
      );
      final authService1 = FakeAuthService(
        nextOutcome: const SignInSuccess(account),
      );
      final consentRepo1 = FakeConsentRepository(policyVersion: '1.0');
      final settings1 = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo1 = FakeMembershipRepository.day3Sample(
        uid: 'uid-welcome',
        clock: clock,
      );
      final progress1 = StudyProgressController(
        repository: repo1,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      addTearDown(settings1.dispose);
      addTearDown(progress1.dispose);
      addTearDown(repo1.dispose);

      // First launch shows the warm welcome intro and Sign in with Google on one screen.
      await tester.pumpWidget(
        BibleStudyApp(
          key: const ValueKey<String>('launch_1'),
          studyRepository: testRepository,
          progressController: progress1,
          settingsController: settings1,
          authService: authService1,
          consentRepository: consentRepo1,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sign_in_screen')), findsOneWidget);
      expect(
        find.byKey(const Key('first_launch_welcome_icon')),
        findsOneWidget,
      );
      expect(find.text('Welcome to Bible Study: John'), findsOneWidget);
      expect(
        find.text(
          "Thank you for joining. Over 25 days you'll pray, read and reflect through the Gospel of John, one short study at a time.",
        ),
        findsOneWidget,
      );
      expect(find.text('Get started'), findsNothing);
      expect(find.text('A quick note on your privacy'), findsNothing);

      // Tapping Sign in with Google moves straight to the explicit Consent screen.
      await tester.tap(find.byKey(const Key('google_sign_in_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sign_in_screen')), findsNothing);
      expect(find.text('A quick note on your privacy'), findsOneWidget);
      expect(
        find.text(
          "We keep this simple. Here's exactly what the app stores, and nothing more.",
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Sign-in screen shows privacy note with tappable Privacy Policy and Terms of Use links',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});

      final authService = FakeAuthService();
      final consentRepo = FakeConsentRepository(policyVersion: '1.0');
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-links',
        clock: clock,
      );
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      addTearDown(settings.dispose);
      addTearDown(progress.dispose);
      addTearDown(repo.dispose);

      // Offline launcher so tapping opens the in-app PolicyDocumentScreen fallback.
      final offlineLauncher = LegalLinkLauncher(
        reachabilityChecker: (_) async => false,
        launcher: (_) async => false,
      );

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: progress,
          settingsController: settings,
          authService: authService,
          consentRepository: consentRepo,
          legalLinkLauncher: offlineLauncher,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sign_in_screen')), findsOneWidget);
      expect(find.byKey(const Key('sign_in_privacy_note')), findsOneWidget);
      expect(
        find.textContaining("Next, you'll review and agree to our"),
        findsOneWidget,
      );
      expect(find.byKey(const Key('sign_in_privacy_link')), findsOneWidget);
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.byKey(const Key('sign_in_terms_link')), findsOneWidget);
      expect(find.text('Terms of Use'), findsOneWidget);

      // Tap Privacy Policy -> opens Privacy Policy document and returns cleanly.
      await tester.ensureVisible(find.byKey(const Key('sign_in_privacy_link')));
      await tester.tap(find.byKey(const Key('sign_in_privacy_link')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('https://bible-study-john.web.app/privacy'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Tap Terms of Use -> opens Terms of Use document and returns cleanly.
      await tester.ensureVisible(find.byKey(const Key('sign_in_terms_link')));
      await tester.tap(find.byKey(const Key('sign_in_terms_link')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('https://bible-study-john.web.app/terms'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sign_in_screen')), findsOneWidget);
    },
  );
}
