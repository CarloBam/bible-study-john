import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/services/feedback_repository.dart';
import 'package:bible_study/services/legal_links.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_consent_test.dart';
import 'local_settings_test.dart';
import 'study_progress_test.dart';

class FakeFeedbackRepository implements FeedbackRepository {
  FakeFeedbackRepository({this.shouldFail = false});

  bool shouldFail;
  final List<({FeedbackType type, String message, String appVersion})>
  submissions = [];

  @override
  Future<void> submitFeedback({
    required FeedbackType type,
    required String message,
    required String appVersion,
  }) async {
    if (shouldFail) {
      throw StateError('offline');
    }
    submissions.add((type: type, message: message, appVersion: appVersion));
  }
}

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

  Widget buildApp({
    required FakeFeedbackRepository feedbackRepo,
    required StudyProgressController progress,
    required LocalSettingsController settings,
  }) {
    return BibleStudyApp(
      studyRepository: testRepository,
      progressController: progress,
      settingsController: settings,
      authService: FakeAuthService(
        user: const AuthUser(
          uid: 'uid-fb',
          displayName: 'Test User',
          email: 'test@example.com',
        ),
      ),
      consentRepository: FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-fb': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 1),
          ),
        },
      ),
      feedbackRepository: feedbackRepo,
      passageReaderAdapter: EsvPassageReaderAdapter(
        launcher: (_) async => true,
      ),
      legalLinkLauncher: LegalLinkLauncher(
        reachabilityChecker: (_) async => false,
        launcher: (_) async => false,
      ),
    );
  }

  testWidgets(
    'Settings -> Send feedback validates message, enforces 1000-char limit, handles offline retry, and confirms',
    (WidgetTester tester) async {
      final feedbackRepo = FakeFeedbackRepository(shouldFail: true);
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final membershipRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-fb',
        clock: clock,
      );
      final progress = StudyProgressController(
        repository: membershipRepo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(progress.dispose);
      addTearDown(settings.dispose);
      addTearDown(membershipRepo.dispose);

      await tester.pumpWidget(
        buildApp(
          feedbackRepo: feedbackRepo,
          progress: progress,
          settings: settings,
        ),
      );
      await tester.pumpAndSettle();

      // Open Settings -> Privacy Policy draft includes feedback sentence.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      final privacyBtn = find.byKey(const Key('settings_privacy_button'));
      await tester.scrollUntilVisible(privacyBtn, 250);
      await tester.tap(privacyBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('in-app feedback'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Open Send feedback from Settings.
      final sendFeedbackBtn = find.byKey(
        const Key('settings_send_feedback_button'),
      );
      await tester.scrollUntilVisible(sendFeedbackBtn, 250);
      await tester.tap(sendFeedbackBtn);
      await tester.pumpAndSettle();

      expect(find.text('Bug'), findsOneWidget);
      expect(find.text('Idea'), findsOneWidget);
      expect(find.text('Other'), findsOneWidget);
      expect(find.text('0 / 1000'), findsOneWidget);

      // Send button is disabled while message is blank or whitespace-only.
      final sendBtn = find.byKey(const Key('feedback_send_button'));
      await tester.ensureVisible(sendBtn);
      expect(tester.widget<FilledButton>(sendBtn).onPressed, isNull);

      await tester.ensureVisible(
        find.byKey(const Key('feedback_message_field')),
      );
      await tester.enterText(
        find.byKey(const Key('feedback_message_field')),
        '   ',
      );
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(sendBtn).onPressed, isNull);

      // Select "Idea" and enter >1000 chars -> enforced to 1000 chars.
      await tester.ensureVisible(find.byKey(const Key('feedback_type_idea')));
      await tester.tap(find.byKey(const Key('feedback_type_idea')));
      await tester.pumpAndSettle();

      final longText = 'x' * 1050;
      await tester.ensureVisible(
        find.byKey(const Key('feedback_message_field')),
      );
      await tester.enterText(
        find.byKey(const Key('feedback_message_field')),
        longText,
      );
      await tester.pumpAndSettle();
      expect(find.text('1000 / 1000'), findsOneWidget);

      // Enter a normal message -> first attempt fails -> Retry shown with text intact.
      const sampleMessage = 'A larger ESV button would be helpful.';
      await tester.enterText(
        find.byKey(const Key('feedback_message_field')),
        sampleMessage,
      );
      await tester.pumpAndSettle();
      expect(find.text('${sampleMessage.length} / 1000'), findsOneWidget);

      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('feedback_error_notice')), findsOneWidget);
      expect(find.byKey(const Key('feedback_retry_button')), findsOneWidget);
      expect(feedbackRepo.submissions, isEmpty);

      // Retry succeeds -> confirmation shown and exact anonymous fields recorded.
      feedbackRepo.shouldFail = false;
      final retryBtn = find.byKey(const Key('feedback_retry_button'));
      await tester.ensureVisible(retryBtn);
      await tester.tap(retryBtn);
      await tester.pumpAndSettle();

      expect(find.text('Thanks, your feedback was sent.'), findsOneWidget);
      expect(feedbackRepo.submissions.length, 1);
      expect(feedbackRepo.submissions.single.type, FeedbackType.idea);
      expect(
        feedbackRepo.submissions.single.message,
        'A larger ESV button would be helpful.',
      );
      expect(feedbackRepo.submissions.single.appVersion, currentAppVersion);

      await tester.tap(find.byKey(const Key('feedback_done_button')));
      await tester.pumpAndSettle();
      expect(find.text('Feedback'), findsOneWidget);
    },
  );

  testWidgets(
    'Study screen shows "Report a problem" link at bottom defaulting to Bug and returns cleanly',
    (WidgetTester tester) async {
      final feedbackRepo = FakeFeedbackRepository();
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final membershipRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-fb',
        clock: clock,
      );
      final progress = StudyProgressController(
        repository: membershipRepo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(progress.dispose);
      addTearDown(settings.dispose);
      addTearDown(membershipRepo.dispose);

      await tester.pumpWidget(
        buildApp(
          feedbackRepo: feedbackRepo,
          progress: progress,
          settings: settings,
        ),
      );
      await tester.pumpAndSettle();

      // Open Study 2 and walk through guided pace to reveal Mark as done.
      await tester.tap(find.byKey(const Key('start_today_study_button')));
      await tester.pumpAndSettle();
      for (var step = 0; step < 6; step++) {
        await tester.pump(const Duration(seconds: 8));
        await tester.pump();
        final continueBtn = find.byKey(const Key('study_continue_button'));
        await tester.scrollUntilVisible(continueBtn, 300);
        await tester.ensureVisible(continueBtn);
        await tester.pump();
        await tester.tap(continueBtn);
        await tester.pumpAndSettle();
      }

      final reportBtn = find.byKey(const Key('study_report_problem_button'));
      await tester.scrollUntilVisible(reportBtn, 300);
      await tester.pumpAndSettle();
      expect(find.text('Report a problem'), findsOneWidget);
      expect(tester.getSize(reportBtn).height, greaterThanOrEqualTo(48));

      // Verify it sits below Mark as done.
      final markDoneY = tester
          .getTopLeft(find.byKey(const Key('mark_as_done_button')))
          .dy;
      final reportY = tester.getTopLeft(reportBtn).dy;
      expect(reportY, greaterThan(markDoneY));

      await tester.tap(reportBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('feedback_message_field')),
        'Link opened slowly.',
      );
      await tester.pumpAndSettle();
      final sendBtn = find.byKey(const Key('feedback_send_button'));
      await tester.ensureVisible(sendBtn);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      expect(find.text('Thanks, your feedback was sent.'), findsOneWidget);
      expect(feedbackRepo.submissions.single.type, FeedbackType.bug);

      await tester.tap(find.byKey(const Key('feedback_done_button')));
      await tester.pumpAndSettle();
      expect(find.text('The Lamb of God'), findsOneWidget);
    },
  );
}
