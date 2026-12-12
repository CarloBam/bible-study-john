import 'dart:io';

import 'package:bible_study/content/purpose_verse.dart';
import 'package:bible_study/main.dart';
import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/group_joined_welcome_screen.dart';
import 'package:bible_study/screens/journey_complete_screen.dart';
import 'package:bible_study/screens/study_screen.dart';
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

Future<void> _revealAllGuidedSteps(WidgetTester tester) async {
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
  late List<Study> studies;

  setUpAll(() async {
    studies = await testRepository.loadStudies();
  });

  group('Shared JOHN_20_31 constant and Day 25 JSON data', () {
    test('JOHN_20_31 has exact ESV text, reference, and no em dashes', () {
      expect(
        JOHN_20_31.text,
        'but these are written so that you may believe that Jesus is the Christ, '
        'the Son of God, and that by believing you may have life in his name.',
      );
      expect(JOHN_20_31.ref, 'John 20:31');
      expect(JOHN_20_31.referenceLabel, 'John 20:31 · ESV');
      expect(JOHN_20_31.text.contains('—'), isFalse);
    });

    test('before_reading is present only on Day 25 and targets John 20', () {
      for (final study in studies) {
        if (study.study == 25) {
          expect(study.beforeReading, isNotNull);
          expect(study.beforeReading!.title, 'Read first: John 20');
          expect(
            study.beforeReading!.text,
            'Between yesterday and today, Jesus rose from the dead. '
            'John 20 tells of the empty tomb, and of Thomas coming to believe.',
          );
          expect(study.beforeReading!.passage, 'John 20');
        } else {
          expect(
            study.beforeReading,
            isNull,
            reason: 'Day ${study.study} should not have before_reading',
          );
        }
      }
    });
  });

  group('Task 1: One-time combined Welcome screen', () {
    testWidgets(
      'new member joins group -> sees one combined Welcome screen -> Start Day 1 opens Day 1 -> never shown again',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        const account = AuthUser(
          uid: 'uid-welcome-new',
          displayName: 'New Reader',
          email: 'new@example.com',
        );
        final auth = FakeAuthService(user: account);
        final consent = FakeConsentRepository(
          policyVersion: '1.0',
          initialRecords: {
            'uid-welcome-new': UserConsentRecord(
              policyVersion: '1.0',
              acceptedAt: DateTime.utc(2026, 6, 3),
            ),
          },
        );
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-welcome-new',
          includeMember: false,
          clock: clock,
        );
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
            studyRepository: testRepository,
            progressController: progress,
            settingsController: settings,
            authService: auth,
            consentRepository: consent,
            passageReaderAdapter: EsvPassageReaderAdapter(
              launcher: (_) async => true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Joins group first -> does NOT see welcome before joining.
        expect(
          find.byKey(const Key('group_joined_welcome_screen')),
          findsNothing,
        );
        await tester.enterText(
          find.byKey(const Key('invite_code_field')),
          'pilot-1.valid-secret',
        );
        await tester.tap(find.byKey(const Key('join_group_button')));
        await tester.pumpAndSettle();

        // First arrival shows ONE combined welcome screen ("You're in" + John 20:31 + "Start Day 1").
        expect(find.byKey(const Key('purpose_welcome_screen')), findsNothing);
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
        expect(find.text(JOHN_20_31.text), findsOneWidget);
        expect(find.text('John 20:31 · ESV'), findsOneWidget);
        expect(
          find.text(
            "Over 25 days, you'll read what John saw, so you can decide what you believe about Jesus.",
          ),
          findsOneWidget,
        );
        expect(find.text('Begin'), findsNothing);

        final startDay1Btn = find.byKey(
          const Key('group_joined_start_day1_button'),
        );
        expect(startDay1Btn, findsOneWidget);
        await tester.ensureVisible(startDay1Btn);
        await tester.tap(startDay1Btn);
        await tester.pumpAndSettle();
        expect(find.text('Day 1 of 25'), findsOneWidget);

        // Returning from Day 1 lands on Today and stores welcome_purpose_seen = true.
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('group_joined_welcome_screen')),
          findsNothing,
        );
        expect(
          tester.widget<Text>(find.byKey(const Key('today_day_label'))).data,
          'Day 1 of 25',
        );
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool(GroupJoinedWelcomeScreen.seenPrefKey), isTrue);

        // Reopening the app never shows the welcome screen again.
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
            key: UniqueKey(),
            studyRepository: testRepository,
            progressController: progress2,
            settingsController: settings2,
            authService: auth,
            consentRepository: consent,
            passageReaderAdapter: EsvPassageReaderAdapter(
              launcher: (_) async => true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('group_joined_welcome_screen')),
          findsNothing,
        );
        expect(
          tester.widget<Text>(find.byKey(const Key('today_day_label'))).data,
          'Day 1 of 25',
        );
      },
    );

    testWidgets(
      'existing member already in a group sees combined Welcome once on first open of this version',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        const account = AuthUser(
          uid: 'uid-existing',
          displayName: 'Existing Reader',
          email: 'existing@example.com',
        );
        final auth = FakeAuthService(user: account);
        final consent = FakeConsentRepository(
          policyVersion: '1.0',
          initialRecords: {
            'uid-existing': UserConsentRecord(
              policyVersion: '1.0',
              acceptedAt: DateTime.utc(2026, 6, 1),
            ),
          },
        );
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-existing',
          completedCount: 1,
          clock: clock,
        );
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
            studyRepository: testRepository,
            progressController: progress,
            settingsController: settings,
            authService: auth,
            consentRepository: consent,
            passageReaderAdapter: EsvPassageReaderAdapter(
              launcher: (_) async => true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('group_joined_welcome_screen')),
          findsOneWidget,
        );
        expect(find.text(JOHN_20_31.text), findsOneWidget);
        final startBtn = find.byKey(
          const Key('group_joined_start_day1_button'),
        );
        await tester.ensureVisible(startBtn);
        await tester.tap(startBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('group_joined_welcome_screen')),
          findsNothing,
        );
        expect(find.text('Day 2 of 25'), findsOneWidget);
      },
    );
  });

  group('Task 2: Day 25 John 20 before-reading card', () {
    testWidgets(
      'shows John 20 card before Pray only on Day 25, opens John 20 without incrementing helper counter, and does not affect pacing',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final launchedUris = <Uri>[];
        final adapter = EsvPassageReaderAdapter(
          launcher: (uri) async {
            launchedUris.add(uri);
            return true;
          },
        );
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 25));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-day25',
          completedCount: 24,
          clock: clock,
        );
        final connectivity = FakeConnectivityMonitor();
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: connectivity,
          scheduleMidnightTimer: false,
        );
        addTearDown(repo.dispose);
        addTearDown(connectivity.dispose);
        addTearDown(progress.dispose);
        await progress.loadForUser('uid-day25');

        // 1. Day 24 has no before-reading card.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: StudyScreen(
              study: studies[23],
              progressController: progress,
              passageReaderAdapter: adapter,
              feedbackRepository: FakeFeedbackRepository(),
              allStudies: studies,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('study_before_reading_card')),
          findsNothing,
        );

        // 2. Day 25 shows the John 20 card directly before Pray.
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: StudyScreen(
              study: studies[24],
              progressController: progress,
              passageReaderAdapter: adapter,
              feedbackRepository: FakeFeedbackRepository(),
              allStudies: studies,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final cardFinder = find.byKey(const Key('study_before_reading_card'));
        expect(cardFinder, findsOneWidget);
        expect(find.text('Read first: John 20'), findsOneWidget);
        expect(
          find.text(
            'Between yesterday and today, Jesus rose from the dead. '
            'John 20 tells of the empty tomb, and of Thomas coming to believe.',
          ),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(cardFinder).dy,
          lessThan(tester.getTopLeft(find.text('Pray')).dy),
        );

        // Tapping "Read John 20 on ESV.org" opens John 20 without incrementing esvOpenCountKey.
        final btn = find.byKey(const Key('study_before_reading_button'));
        expect(find.text('Read John 20 on ESV.org'), findsOneWidget);
        await tester.ensureVisible(btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();
        expect(launchedUris, [Uri.parse('https://www.esv.org/John+20/')]);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(PassageReaderSection.esvOpenCountKey), isNull);

        // Pacing is unaffected: Continue still starts at step 1 (Pray -> Intro).
        expect(find.text('Intro'), findsNothing);
        final continueBtn = find.byKey(const Key('study_continue_button'));
        await tester.scrollUntilVisible(continueBtn, 300);
        await tester.tap(continueBtn);
        await tester.pumpAndSettle();
        expect(find.text('Intro'), findsOneWidget);
      },
    );
  });

  group('Task 3: JourneyCompleteScreen and Progress row', () {
    testWidgets(
      'Day 25 completion routes to JourneyCompleteScreen with 25 verse rows, Share opens VerseShareScreen, John 20 button works, and Progress row appears only at 25/25',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});
        final launchedUris = <Uri>[];
        final adapter = EsvPassageReaderAdapter(
          launcher: (uri) async {
            launchedUris.add(uri);
            return true;
          },
        );
        const account = AuthUser(
          uid: 'uid-finale',
          displayName: 'Finale Reader',
          email: 'finale@example.com',
        );
        final auth = FakeAuthService(user: account);
        final consent = FakeConsentRepository(
          policyVersion: '1.0',
          initialRecords: {
            'uid-finale': UserConsentRecord(
              policyVersion: '1.0',
              acceptedAt: DateTime.utc(2026, 6, 1),
            ),
          },
        );
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 25));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-finale',
          completedCount: 24,
          clock: clock,
        );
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
            studyRepository: testRepository,
            progressController: progress,
            settingsController: settings,
            authService: auth,
            consentRepository: consent,
            passageReaderAdapter: adapter,
          ),
        );
        await tester.pumpAndSettle();

        // At 24 of 25 completed, Progress does NOT show "Journey complete".
        await tester.tap(find.text('Progress'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('progress_journey_complete_row')),
          findsNothing,
        );

        // Return to Today, open Day 25, walk through, and tap Mark as done.
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Today'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('start_today_study_button')),
        );
        await tester.tap(find.byKey(const Key('start_today_study_button')));
        await tester.pumpAndSettle();

        await _revealAllGuidedSteps(tester);
        final markDone = find.byKey(const Key('mark_as_done_button'));
        await tester.scrollUntilVisible(markDone, 300);
        await tester.tap(markDone);
        await tester.pumpAndSettle();

        // Routed to JourneyCompleteScreen instead of StudyFinishScreen!
        expect(
          find.byKey(const Key('journey_complete_screen')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('finish_title')), findsNothing);
        expect(find.text("You've read through John."), findsOneWidget);
        expect(find.text(JOHN_20_31.text), findsOneWidget);
        expect(find.text('John 20:31 · ESV'), findsOneWidget);
        expect(
          find.text(
            "This is why John wrote it, and now you've seen it for yourself.",
          ),
          findsOneWidget,
        );
        expect(find.text('Your 25 verses'), findsOneWidget);

        // Single page-level scroll (no nested ListView/SingleChildScrollView).
        expect(find.byType(Scrollable), findsOneWidget);

        // Verify all 25 verse rows exist in the tree.
        for (var day = 1; day <= 25; day++) {
          expect(
            find.byKey(Key('journey_verse_row_$day')),
            findsOneWidget,
            reason: 'Missing verse row for Day $day',
          );
        }

        // Verify the Day 25 ending order:
        // John 20 -> John 21:25 -> Thank you -> Start a group -> Your 25 verses -> Done.
        final john20Btn = find.byKey(const Key('journey_john20_button'));
        final closingVerse = find.byKey(
          const Key('journey_closing_verse_card'),
        );
        final thankYou = find.byKey(const Key('journey_thank_you_card'));
        final startGroup = find.byKey(const Key('journey_start_group_card'));
        final versesHeading = find.text('Your 25 verses');
        final doneBtn = find.byKey(const Key('journey_done_button'));

        expect(
          tester.getTopLeft(john20Btn).dy,
          lessThan(tester.getTopLeft(closingVerse).dy),
        );
        expect(
          tester.getTopLeft(closingVerse).dy,
          lessThan(tester.getTopLeft(thankYou).dy),
        );
        expect(
          tester.getTopLeft(thankYou).dy,
          lessThan(tester.getTopLeft(startGroup).dy),
        );
        expect(
          tester.getTopLeft(startGroup).dy,
          lessThan(tester.getTopLeft(versesHeading).dy),
        );
        expect(
          tester.getTopLeft(versesHeading).dy,
          lessThan(tester.getTopLeft(doneBtn).dy),
        );

        // Scroll to the John 20 card and tap its button -> opens John 20.
        await tester.scrollUntilVisible(john20Btn, 300);
        expect(find.text("If you haven't yet, read John 20"), findsOneWidget);
        await tester.tap(john20Btn);
        await tester.pumpAndSettle();
        expect(launchedUris, [Uri.parse('https://www.esv.org/John+20/')]);

        // Scroll down to "Your 25 verses" at the end and tap Share on Day 1 -> opens VerseShareScreen.
        final shareDay1 = find.byKey(const Key('journey_verse_share_1'));
        await tester.scrollUntilVisible(shareDay1, 400);
        await tester.tap(shareDay1);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('verse_share_card')), findsOneWidget);
        expect(find.text('John 1:14 · ESV'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Tap Done at the very bottom -> returns to Today (now showing All 25 studies completed).
        await tester.scrollUntilVisible(doneBtn, 600);
        await tester.tap(doneBtn);
        await tester.pumpAndSettle();
        expect(find.text('All 25 studies completed'), findsOneWidget);

        // Progress now shows "Journey complete" row and tapping it reopens JourneyCompleteScreen.
        await tester.tap(find.text('Progress'));
        await tester.pumpAndSettle();
        final journeyRow = find.byKey(
          const Key('progress_journey_complete_row'),
        );
        expect(journeyRow, findsOneWidget);
        expect(find.text('Journey complete'), findsOneWidget);
        await tester.ensureVisible(journeyRow);
        await tester.tap(journeyRow);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('journey_complete_screen')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Day 25 saved offline also routes to JourneyCompleteScreen with offline note',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 25));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-day25-offline',
          completedCount: 24,
          clock: clock,
        );
        final connectivity = FakeConnectivityMonitor(initialOnline: false);
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: connectivity,
          scheduleMidnightTimer: false,
          scheduleSyncTimer: false,
        );
        addTearDown(repo.dispose);
        addTearDown(connectivity.dispose);
        addTearDown(progress.dispose);
        await progress.loadForUser('uid-day25-offline');

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: StudyScreen(
              study: studies[24],
              progressController: progress,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              feedbackRepository: FakeFeedbackRepository(),
              allStudies: studies,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await _revealAllGuidedSteps(tester);
        final markDone = find.byKey(const Key('mark_as_done_button'));
        await tester.scrollUntilVisible(markDone, 300);
        await tester.tap(markDone);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('journey_complete_screen')),
          findsOneWidget,
        );
        expect(
          find.text(
            "Saved on this phone. It will sync when you're back online.",
          ),
          findsOneWidget,
        );

        await progress.clearForSignOut();
      },
    );
  });

  group('Accessibility: Large text and 200% scale on small handset', () {
    testWidgets(
      'PurposeWelcomeScreen and JourneyCompleteScreen render without overflow in light and dark mode at Large text + 200% scale',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final adapter = EsvPassageReaderAdapter(launcher: (_) async => true);

        for (final (label, theme) in [
          ('blush', AppTheme.light(textSize: AppTextSize.large)),
          (
            'shepherds_navy',
            AppTheme.light(
              textSize: AppTextSize.large,
              colorTheme: AppColorTheme.shepherdsNavy,
            ),
          ),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey<String>('welcome_$label'),
              theme: theme,
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: GroupJoinedWelcomeScreen(
                  groupId: 'Testers',
                  groupName: 'Testers',
                  onStartDay1: () {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Welcome $label');

          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey<String>('journey_$label'),
              theme: theme,
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: JourneyCompleteScreen(
                  studies: studies,
                  passageReaderAdapter: adapter,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Journey $label');
          expect(
            find.byKey(const Key('journey_closing_verse_card')),
            findsOneWidget,
          );
          expect(
            find.text(JourneyCompleteScreen.closingVerseText),
            findsOneWidget,
          );
          expect(find.text('John 21:25 · ESV'), findsOneWidget);
          expect(
            find.byKey(const Key('journey_thank_you_card')),
            findsOneWidget,
          );
          expect(find.text('Thank you'), findsOneWidget);
          expect(
            find.text(JourneyCompleteScreen.thankYouMessage),
            findsOneWidget,
          );
        }
      },
    );
  });
}
