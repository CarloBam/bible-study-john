import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/journey_complete_screen.dart';
import 'package:bible_study/screens/progress_screen.dart';
import 'package:bible_study/screens/study_finish_screen.dart';
import 'package:bible_study/screens/study_screen.dart';
import 'package:bible_study/services/app_config_repository.dart';
import 'package:bible_study/services/feedback_repository.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_consent_test.dart';
import 'feedback_widget_test.dart';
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

class _FixedAppConfigRepository implements AppConfigRepository {
  const _FixedAppConfigRepository(this.config);

  final RemoteAppConfig? config;

  @override
  Future<RemoteAppConfig?> fetchAppConfig() async => config;
}

void main() {
  final studyRepository = StudyRepository(bundle: _LocalFileAssetBundle());
  late List<Study> studies;

  setUpAll(() async {
    studies = await studyRepository.loadStudies();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'welcome_purpose_seen': true,
      LocalSettingsController.firstLaunchWelcomeSeenKey: true,
    });
  });

  group('1.0.8 version and RemoteAppConfig shareUrl', () {
    test('app version and build number match 1.0.8+9', () {
      expect(currentAppVersion, '1.0.8+9');
      expect(currentAppBuildNumber, 9);
    });

    test(
      'RemoteAppConfig parses shareUrl and falls back to default join URL',
      () {
        expect(
          RemoteAppConfig.empty.effectiveShareUrl,
          'https://bible-study-john.web.app/join',
        );
        final withCustom = RemoteAppConfig.fromMap({
          'shareUrl': 'https://example.org/join-john',
        });
        expect(withCustom.effectiveShareUrl, 'https://example.org/join-john');

        final withInvalid = RemoteAppConfig.fromMap({
          'shareUrl': 'javascript:alert(1)',
        });
        expect(
          withInvalid.effectiveShareUrl,
          'https://bible-study-john.web.app/join',
        );
      },
    );
  });

  group('1.0.8 Task 1: Paced So what? card', () {
    testWidgets(
      'shows only Q1 first with pinned bottom Continue, fades Q2 in (skipped with reduce motion), then continues as normal; completed studies show both immediately',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-sowhat',
          completedCount: 1,
          clock: clock,
        );
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: FakeConnectivityMonitor(initialOnline: true),
          scheduleMidnightTimer: false,
        );
        final settings = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        addTearDown(() {
          repo.dispose();
          progress.dispose();
          settings.dispose();
        });
        await progress.loadForUser('uid-sowhat');
        await settings.initialize(
          onReminderTap: () {},
          remainingActiveDays: 10,
        );

        final study2 = studies[1];

        // 1. Unfinished study with motion enabled.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: StudyScreen(
              study: study2,
              progressController: progress,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              feedbackRepository: FakeFeedbackRepository(),
              settingsController: settings,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Advance through Pray -> Intro -> Read -> Say -> Mean -> So what (5 taps).
        for (var i = 0; i < 5; i++) {
          await tester.tap(find.byKey(const Key('study_continue_button')));
          await tester.pumpAndSettle();
        }

        // Only Q1 is shown; Q2 is hidden; pinned bottom Continue uses so_what_continue_button
        // inside study_bottom_action_bar (never inside the scrollable card).
        final barFinder = find.byKey(const Key('study_bottom_action_bar'));
        final scrollFinder = find.byKey(
          const PageStorageKey<String>('study_scroll_2'),
        );
        final soWhatContinue = find.byKey(const Key('so_what_continue_button'));
        expect(find.text(study2.soWhat[0]), findsOneWidget);
        expect(find.text(study2.soWhat[1]), findsNothing);
        expect(soWhatContinue, findsOneWidget);
        expect(
          find.descendant(of: barFinder, matching: soWhatContinue),
          findsOneWidget,
        );
        expect(
          find.descendant(of: scrollFinder, matching: soWhatContinue),
          findsNothing,
        );
        expect(find.byKey(const Key('study_continue_button')), findsNothing);

        // Tap pinned Continue -> Q2 fades in using FadeTransition, then bottom Continue returns.
        await tester.tap(soWhatContinue);
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text(study2.soWhat[1]), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('study_so_what_question_2')),
            matching: find.byType(FadeTransition),
          ),
          findsOneWidget,
        );
        expect(soWhatContinue, findsNothing);
        expect(
          find.descendant(
            of: barFinder,
            matching: find.byKey(const Key('study_continue_button')),
          ),
          findsOneWidget,
        );

        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('study_continue_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('mark_as_done_button')), findsOneWidget);

        // 2. Reduce motion ON -> Q2 appears immediately with no FadeTransition.
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: StudyScreen(
                study: study2,
                progressController: progress,
                passageReaderAdapter: EsvPassageReaderAdapter(
                  launcher: (_) async => true,
                ),
                feedbackRepository: FakeFeedbackRepository(),
                settingsController: settings,
              ),
            ),
          ),
        );
        await tester.pump();
        for (var i = 0; i < 5; i++) {
          await tester.tap(find.byKey(const Key('study_continue_button')));
          await tester.pump(const Duration(milliseconds: 260));
        }
        expect(
          find.descendant(of: barFinder, matching: soWhatContinue),
          findsOneWidget,
        );
        await tester.tap(soWhatContinue);
        await tester.pump();
        expect(find.text(study2.soWhat[1]), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('study_so_what_question_2')),
            matching: find.byType(FadeTransition),
          ),
          findsNothing,
        );

        // 3. Completed study (Day 1) shows both questions immediately with no Continue button.
        final study1 = studies[0];
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: StudyScreen(
              study: study1,
              progressController: progress,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              feedbackRepository: FakeFeedbackRepository(),
              settingsController: settings,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(study1.soWhat[0]), findsOneWidget);
        expect(find.text(study1.soWhat[1]), findsOneWidget);
        expect(soWhatContinue, findsNothing);
      },
    );
  });

  group('1.0.8 Task 2: Device-local Favourites across Study, Finish, Progress, and Day 25', () {
    testWidgets(
      'heart button on Study header & Finish screen persists in SharedPreferences, filters in Progress, and links from Day 25 only when non-empty',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-fav',
          completedCount: 2,
          clock: clock,
        );
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: FakeConnectivityMonitor(initialOnline: true),
          scheduleMidnightTimer: false,
        );
        final settings = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        addTearDown(() {
          repo.dispose();
          progress.dispose();
          settings.dispose();
        });
        await progress.loadForUser('uid-fav');
        await settings.initialize(
          onReminderTap: () {},
          remainingActiveDays: 10,
        );

        // 1. StudyScreen header heart button has "Save as favourite" semantics and saves to SharedPreferences.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: StudyScreen(
              study: studies[0],
              progressController: progress,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              feedbackRepository: FakeFeedbackRepository(),
              settingsController: settings,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Save as favourite'), findsOneWidget);
        expect(settings.isFavourite(1), isFalse);

        await tester.tap(find.byKey(const Key('study_favourite_button')));
        await tester.pumpAndSettle();
        expect(settings.isFavourite(1), isTrue);

        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getStringList(LocalSettingsController.favouriteStudiesKey),
          ['1'],
        );

        // 2. Finish screen also has the heart button with "Save as favourite" semantics.
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: StudyFinishScreen(
              study: studies[1],
              completedCount: 2,
              settingsController: settings,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Save as favourite'), findsOneWidget);
        await tester.tap(find.byKey(const Key('finish_favourite_button')));
        await tester.pumpAndSettle();
        expect(settings.favouriteStudies, [1, 2]);

        // Reloading a fresh LocalSettingsController restores saved favourites.
        final reloaded = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        addTearDown(reloaded.dispose);
        await reloaded.initialize(
          onReminderTap: () {},
          remainingActiveDays: 10,
        );
        expect(reloaded.favouriteStudies, [1, 2]);

        // 3. Progress screen Favourites filter shows only hearted days and opens tapped study.
        Study? openedFromProgress;
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: Scaffold(
              body: ProgressScreen(
                studies: studies,
                progressController: progress,
                settingsController: settings,
                onOpenStudy: (s) => openedFromProgress = s,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('progress_filter_favourites')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('progress_favourites_list')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('progress_favourite_item_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('progress_favourite_item_2')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('progress_favourite_item_3')),
          findsNothing,
        );

        await tester.tap(find.byKey(const Key('progress_favourite_item_2')));
        await tester.pumpAndSettle();
        expect(openedFromProgress?.study, 2);

        // 4. Day 25 JourneyCompleteScreen shows "Your favourite days" with working links when non-empty.
        Study? openedFromJourney;
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: JourneyCompleteScreen(
              studies: studies,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              settingsController: settings,
              onOpenStudy: (s) => openedFromJourney = s,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Your favourite days'), findsOneWidget);
        expect(
          find.byKey(const Key('journey_favourites_section')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('journey_favourite_row_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('journey_favourite_row_2')),
          findsOneWidget,
        );

        await tester.ensureVisible(
          find.byKey(const Key('journey_favourite_row_1')),
        );
        await tester.tap(find.byKey(const Key('journey_favourite_row_1')));
        await tester.pumpAndSettle();
        expect(openedFromJourney?.study, 1);

        // Removing all favourites hides "Your favourite days" completely.
        await settings.toggleFavourite(1);
        await settings.toggleFavourite(2);
        await tester.pumpAndSettle();
        expect(find.text('Your favourite days'), findsNothing);
        expect(
          find.byKey(const Key('journey_favourites_section')),
          findsNothing,
        );
      },
    );
  });

  group('1.0.8 Task 3: Day 25 quiet options under Thank you', () {
    testWidgets(
      'What should we study next? submits allowed FeedbackType.idea with Next study vote prefix for preset and Something else',
      (WidgetTester tester) async {
        final feedbackRepo = FakeFeedbackRepository();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: JourneyCompleteScreen(
              studies: studies,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              feedbackRepository: feedbackRepo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Scroll to the next-study card beneath Thank you.
        final card = find.byKey(const Key('journey_next_study_card'));
        await tester.scrollUntilVisible(card, 300);
        await tester.pumpAndSettle();

        expect(find.text('What should we study next?'), findsOneWidget);
        for (final label in [
          'Hebrews',
          '1 John',
          'Mark',
          'Psalms',
          'Acts',
          'Something else',
        ]) {
          expect(find.text(label), findsOneWidget);
        }

        // Choosing "Something else" reveals free text input and requires non-empty text.
        await tester.ensureVisible(
          find.byKey(const Key('next_study_choice_something_else')),
        );
        await tester.tap(
          find.byKey(const Key('next_study_choice_something_else')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('next_study_custom_field')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.byKey(const Key('next_study_send_button')),
              )
              .onPressed,
          isNull,
        );

        await tester.enterText(
          find.byKey(const Key('next_study_custom_field')),
          'Romans',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('next_study_send_button')),
        );
        await tester.tap(find.byKey(const Key('next_study_send_button')));
        await tester.pumpAndSettle();

        expect(feedbackRepo.submissions.length, 1);
        expect(feedbackRepo.submissions.single.type, FeedbackType.idea);
        expect(
          feedbackRepo.submissions.single.message,
          'Next study vote: Romans',
        );
        expect(feedbackRepo.submissions.single.appVersion, '1.0.8+9');
        expect(
          find.byKey(const Key('next_study_vote_confirmed')),
          findsOneWidget,
        );

        // Fresh screen testing a preset choice (Hebrews).
        final feedbackRepo2 = FakeFeedbackRepository();
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: JourneyCompleteScreen(
              studies: studies,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              feedbackRepository: feedbackRepo2,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('next_study_choice_hebrews')),
          300,
        );
        await tester.tap(find.byKey(const Key('next_study_choice_hebrews')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('next_study_send_button')),
        );
        await tester.tap(find.byKey(const Key('next_study_send_button')));
        await tester.pumpAndSettle();

        expect(feedbackRepo2.submissions.single.type, FeedbackType.idea);
        expect(
          feedbackRepo2.submissions.single.message,
          'Next study vote: Hebrews',
        );
      },
    );

    testWidgets(
      'Start a group with friends launches mailto URI and shows copyable email fallback when no email app is available',
      (WidgetTester tester) async {
        final launchedUris = <Uri>[];
        var shouldSucceed = true;
        String? copiedClipboardText;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<Object?, Object?>;
                copiedClipboardText = args['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: JourneyCompleteScreen(
              studies: studies,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              mailtoLauncher: (uri) async {
                launchedUris.add(uri);
                return shouldSucceed;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final startBtn = find.byKey(const Key('journey_start_group_button'));
        await tester.scrollUntilVisible(startBtn, 300);
        await tester.pumpAndSettle();

        expect(
          find.text(JourneyCompleteScreen.startGroupHelperText),
          findsOneWidget,
        );

        await tester.tap(startBtn);
        await tester.pumpAndSettle();

        expect(launchedUris.length, 1);
        final uri = launchedUris.single;
        expect(uri.scheme, 'mailto');
        expect(uri.path, 'kovalabs.apps@gmail.com');
        expect(uri.queryParameters['subject'], 'Start a group with friends');
        expect(
          uri.queryParameters['body'],
          "Hi, I'd like to start a Bible Study: John group with some friends.",
        );
        expect(find.byKey(const Key('journey_email_fallback')), findsNothing);

        // Now simulate no email app installed -> shows fallback address + Copy button.
        shouldSucceed = false;
        await tester.tap(startBtn);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('journey_email_fallback')), findsOneWidget);
        expect(find.text('kovalabs.apps@gmail.com'), findsOneWidget);

        final copyBtn = find.byKey(const Key('journey_copy_email_button'));
        await tester.ensureVisible(copyBtn);
        await tester.tap(copyBtn);
        await tester.pumpAndSettle();

        expect(copiedClipboardText, 'kovalabs.apps@gmail.com');
        expect(find.text('Email address copied.'), findsOneWidget);
      },
    );
  });

  group('1.0.8 Task 4: Settings More -> Share the app', () {
    Future<List<String>> openSettingsAndShare(
      WidgetTester tester, {
      RemoteAppConfig? config,
    }) async {
      final sharedMessages = <String>[];
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-share',
        clock: clock,
      );
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: FakeConnectivityMonitor(initialOnline: true),
        scheduleMidnightTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      final auth = FakeAuthService(
        user: const AuthUser(
          uid: 'uid-share',
          displayName: 'Grace',
          email: 'grace@example.test',
        ),
      );
      final consent = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-share': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 1),
          ),
        },
      );
      addTearDown(() {
        repo.dispose();
        progress.dispose();
        settings.dispose();
      });

      await tester.pumpWidget(
        BibleStudyApp(
          key: UniqueKey(),
          studyRepository: studyRepository,
          authService: auth,
          consentRepository: consent,
          membershipRepository: repo,
          feedbackRepository: FakeFeedbackRepository(),
          appConfigRepository: _FixedAppConfigRepository(config),
          progressController: progress,
          settingsController: settings,
          appSharer: (text) async => sharedMessages.add(text),
        ),
      );
      await tester.pumpAndSettle();

      // Confirm no "Share the app" prompt appears on Today.
      expect(find.text('Share the app'), findsNothing);

      // Navigate to Settings -> scroll to More -> Share the app.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Settings'),
        ),
      );
      await tester.pumpAndSettle();

      final shareBtn = find.byKey(const Key('settings_share_app_button'));
      await tester.scrollUntilVisible(shareBtn, 300);
      await tester.pumpAndSettle();

      expect(find.text('MORE'), findsOneWidget);
      expect(find.byKey(const Key('more_section')), findsOneWidget);
      expect(find.text('Share the app'), findsOneWidget);

      await tester.tap(shareBtn);
      await tester.pumpAndSettle();
      return sharedMessages;
    }

    testWidgets('uses config/app shareUrl when provided', (
      WidgetTester tester,
    ) async {
      final shared = await openSettingsAndShare(
        tester,
        config: const RemoteAppConfig(
          shareUrl: 'https://example.org/john-invite',
        ),
      );
      expect(shared, [
        "I've been doing a 25-day Bible study on the Gospel of John. You can join here: https://example.org/john-invite",
      ]);
    });

    testWidgets(
      'falls back to default join URL when config/app shareUrl is absent',
      (WidgetTester tester) async {
        final shared = await openSettingsAndShare(tester, config: null);
        expect(shared, [
          "I've been doing a 25-day Bible study on the Gospel of John. You can join here: https://bible-study-john.web.app/join",
        ]);
      },
    );
  });
}
