import 'dart:async';
import 'dart:io';

import 'package:bible_study/content/purpose_verse.dart';
import 'package:bible_study/main.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/group_joined_welcome_screen.dart';
import 'package:bible_study/services/install_referrer_service.dart';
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
  Future<String> loadString(String key, {bool cache = true}) async => _json;
}

class _StubReferrerService implements InstallReferrerService {
  _StubReferrerService(this.rawReferrer);

  final String? rawReferrer;

  @override
  Future<String?> readRawReferrer() async => rawReferrer;
}

void main() {
  final studyRepository = StudyRepository(bundle: _LocalFileAssetBundle());

  FakeMembershipRepository buildTestersRepo({
    required StudyClock clock,
    MemberProgressRecord? existingMember,
  }) {
    return FakeMembershipRepository(
      serverClock: clock,
      groups: {
        'Testers': GroupMetadata(
          id: 'Testers',
          name: 'Testers',
          startsAt: DateTime.utc(2026, 5, 31, 22),
          closesAt: DateTime.utc(2026, 7, 31, 22),
          enabled: true,
        ),
      },
      invites: {
        'GRACE25': FakeInvite(
          groupId: 'Testers',
          enabled: true,
          expiresAt: DateTime.utc(2026, 7, 31, 22),
        ),
      },
      members: existingMember == null
          ? null
          : {existingMember.uid: existingMember},
    );
  }

  testWidgets(
    'new user with Play install referrer: sign in -> agree -> auto-join -> merged welcome (Start Day 1) -> Day 1',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      const account = AuthUser(
        uid: 'uid-new-ref',
        displayName: 'Volunteer Tester',
        email: 'tester@example.com',
      );
      final authService = FakeAuthService(
        nextOutcome: const SignInSuccess(account),
      );
      final consentRepo = FakeConsentRepository(policyVersion: '1.0');
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3, 10));
      final repo = buildTestersRepo(clock: clock);
      final joinGate = Completer<void>();
      repo.joinCompleter = joinGate;
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(repo.dispose);
      addTearDown(progress.dispose);
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: studyRepository,
          progressController: progress,
          settingsController: settings,
          authService: authService,
          consentRepository: consentRepo,
          installReferrerService: _StubReferrerService(
            'invite=Testers.GRACE25',
          ),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: Combined Welcome + Sign in (no separate "Get started" screen).
      expect(find.byKey(const Key('sign_in_screen')), findsOneWidget);
      expect(find.text('Welcome to Bible Study: John'), findsOneWidget);
      expect(find.text('Sign in with Google'), findsOneWidget);
      expect(find.text('Get started'), findsNothing);

      await tester.tap(find.byKey(const Key('google_sign_in_button')));
      await tester.pumpAndSettle();

      // Step 2: Separate explicit Consent screen.
      expect(find.text('A quick note on your privacy'), findsOneWidget);
      expect(repo.joinGroupCalls, 0);

      final checkbox = find.byKey(const Key('consent_checkbox'));
      await tester.scrollUntilVisible(checkbox, 250);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();

      final continueBtn = find.byKey(const Key('consent_continue_button'));
      await tester.scrollUntilVisible(continueBtn, 250);
      await tester.tap(continueBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Step 3: Auto-join shows "Joining John Study Group..." instead of JoinGroupScreen.
      expect(
        find.byKey(const Key('auto_joining_group_screen')),
        findsOneWidget,
      );
      expect(find.text('Joining John Study Group...'), findsOneWidget);
      expect(find.text('Enter your invite code'), findsNothing);
      expect(repo.joinGroupCalls, 1);

      // Complete the auto-join -> lands on ONE merged welcome screen.
      joinGate.complete();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('group_joined_welcome_screen')),
        findsOneWidget,
      );
      expect(find.text("You're in"), findsOneWidget);
      expect(
        find.text('Welcome to Testers. Day 1 is ready when you are.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('group_joined_tester_note')), findsOneWidget);
      expect(find.text(JOHN_20_31.text), findsOneWidget);
      expect(find.text('John 20:31 · ESV'), findsOneWidget);
      expect(find.text('Begin'), findsNothing);

      // Step 4: Tap "Start Day 1" -> opens Day 1 directly.
      final startDay1 = find.byKey(const Key('group_joined_start_day1_button'));
      await tester.scrollUntilVisible(startDay1, 250);
      await tester.tap(startDay1);
      await tester.pumpAndSettle();

      expect(find.text('Day 1 of 25'), findsOneWidget);

      // Returning back lands on Today and marks welcome_purpose_seen = true.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('group_joined_welcome_screen')),
        findsNothing,
      );
      expect(find.text('Testers'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(GroupJoinedWelcomeScreen.seenPrefKey), isTrue);
      expect(prefs.getString(InstallReferrerStore.inviteCodePrefKey), isNull);
    },
  );

  testWidgets(
    'new user without referrer: sign in -> agree -> normal Join your group screen (never auto-joins)',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      const account = AuthUser(
        uid: 'uid-no-ref',
        displayName: 'Organic Reader',
        email: 'organic@example.com',
      );
      final authService = FakeAuthService(
        nextOutcome: const SignInSuccess(account),
      );
      final consentRepo = FakeConsentRepository(policyVersion: '1.0');
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3, 10));
      final repo = buildTestersRepo(clock: clock);
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(repo.dispose);
      addTearDown(progress.dispose);
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: studyRepository,
          progressController: progress,
          settingsController: settings,
          authService: authService,
          consentRepository: consentRepo,
          installReferrerService: _StubReferrerService(null),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('google_sign_in_button')));
      await tester.pumpAndSettle();

      final checkbox = find.byKey(const Key('consent_checkbox'));
      await tester.scrollUntilVisible(checkbox, 250);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();

      final continueBtn = find.byKey(const Key('consent_continue_button'));
      await tester.scrollUntilVisible(continueBtn, 250);
      await tester.tap(continueBtn);
      await tester.pumpAndSettle();

      // Must see the normal Join your group screen with an empty code field and zero auto-join calls.
      expect(find.text('Enter your invite code'), findsOneWidget);
      expect(find.byKey(const Key('auto_joining_group_screen')), findsNothing);
      expect(repo.joinGroupCalls, 0);
      final field = tester.widget<TextField>(
        find.byKey(const Key('invite_code_field')),
      );
      expect(field.controller?.text, isEmpty);
    },
  );

  testWidgets(
    'auto-join failure falls back to normal Join your group screen with code pre-filled and error shown',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      const account = AuthUser(
        uid: 'uid-bad-ref',
        displayName: 'Fallback Reader',
        email: 'fallback@example.com',
      );
      final authService = FakeAuthService(
        nextOutcome: const SignInSuccess(account),
      );
      final consentRepo = FakeConsentRepository(policyVersion: '1.0');
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3, 10));
      final repo = buildTestersRepo(clock: clock);
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(repo.dispose);
      addTearDown(progress.dispose);
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: studyRepository,
          progressController: progress,
          settingsController: settings,
          authService: authService,
          consentRepository: consentRepo,
          installReferrerService: _StubReferrerService(
            'invite=Testers.WRONG99',
          ),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('google_sign_in_button')));
      await tester.pumpAndSettle();

      final checkbox = find.byKey(const Key('consent_checkbox'));
      await tester.scrollUntilVisible(checkbox, 250);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();

      final continueBtn = find.byKey(const Key('consent_continue_button'));
      await tester.scrollUntilVisible(continueBtn, 250);
      await tester.tap(continueBtn);
      await tester.pumpAndSettle();

      // Auto-join tried once and failed -> falls back to JoinGroupScreen with
      // the referrer code pre-filled and the error notice visible.
      expect(repo.joinGroupCalls, 1);
      expect(find.byKey(const Key('auto_joining_group_screen')), findsNothing);
      expect(find.text('Enter your invite code'), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const Key('invite_code_field')),
      );
      expect(field.controller?.text, 'Testers.WRONG99');
      expect(find.byKey(const Key('join_group_error_notice')), findsOneWidget);
      expect(
        find.text(StudyProgressController.genericInviteError),
        findsOneWidget,
      );

      // User can correct the code and join normally.
      await tester.enterText(
        find.byKey(const Key('invite_code_field')),
        'Testers.GRACE25',
      );
      await tester.tap(find.byKey(const Key('join_group_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('group_joined_welcome_screen')),
        findsOneWidget,
      );
      expect(progress.member?.groupId, 'Testers');
    },
  );

  testWidgets(
    'returning user goes straight to Today without seeing sign-in, consent, join, or welcome',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        GroupJoinedWelcomeScreen.seenPrefKey: true,
      });
      const account = AuthUser(
        uid: 'uid-returning',
        displayName: 'Returning Reader',
        email: 'returning@example.com',
      );
      final authService = FakeAuthService(user: account);
      final consentRepo = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-returning': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 1),
          ),
        },
      );
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3, 10));
      final repo = buildTestersRepo(
        clock: clock,
        existingMember: MemberProgressRecord(
          uid: 'uid-returning',
          groupId: 'Testers',
          joinCode: 'GRACE25',
          priorDoneAt: const [],
          lastDoneAt: DateTime.utc(2026, 6, 1, 8),
          joinedAt: DateTime.utc(2026, 6, 1, 6),
        ),
      );
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(repo.dispose);
      addTearDown(progress.dispose);
      addTearDown(settings.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: studyRepository,
          progressController: progress,
          settingsController: settings,
          authService: authService,
          consentRepository: consentRepo,
          installReferrerService: _StubReferrerService(
            'invite=Testers.GRACE25',
          ),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sign_in_screen')), findsNothing);
      expect(find.text('A quick note on your privacy'), findsNothing);
      expect(find.text('Enter your invite code'), findsNothing);
      expect(
        find.byKey(const Key('group_joined_welcome_screen')),
        findsNothing,
      );
      expect(find.byKey(const Key('today_day_label')), findsOneWidget);
      expect(repo.joinGroupCalls, 0);
    },
  );
}
