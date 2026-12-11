import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_notes.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/journey_complete_screen.dart';
import 'package:bible_study/screens/settings_screen.dart';
import 'package:bible_study/screens/study_screen.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:bible_study/widgets/study_note_field.dart';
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

  group('Android Auto Backup manifest check', () {
    test('AndroidManifest explicitly enables android:allowBackup="true"', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android:allowBackup="true"'));
    });
  });

  group('Private notes (device-local)', () {
    testWidgets(
      'notes are optional (Continue and Mark as done work without writing) and empty/whitespace notes are never saved',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-notes-opt',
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
        await progress.loadForUser('uid-notes-opt');
        await settings.initialize(
          onReminderTap: () {},
          remainingActiveDays: 10,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: StudyScreen(
              study: studies[1],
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

        // Advance through every step without touching any note line.
        for (var i = 0; i < 7; i++) {
          final soWhatBtn = find.byKey(const Key('so_what_continue_button'));
          final btn = soWhatBtn.evaluate().isNotEmpty
              ? soWhatBtn
              : find.byKey(const Key('study_continue_button'));
          await tester.ensureVisible(btn);
          await tester.tap(btn);
          await tester.pumpAndSettle();
        }

        // All 4 journal lines show as closed ruled prompts, no TextFields yet.
        expect(find.byType(TextField), findsNothing);
        expect(find.byKey(const Key('note_prompt_2_say')), findsOneWidget);
        expect(find.byKey(const Key('note_prompt_2_mean')), findsOneWidget);
        expect(
          find.byKey(const Key('note_prompt_2_so_what_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('note_prompt_2_so_what_2')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('mark_as_done_button')), findsOneWidget);

        // Open one note, type only spaces, wait past debounce -> must NOT be stored.
        await tester.ensureVisible(find.byKey(const Key('note_prompt_2_say')));
        await tester.tap(find.byKey(const Key('note_prompt_2_say')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('note_input_2_say')),
          '   \n  ',
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        expect(settings.hasAnyNotes, isFalse);
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getKeys().where(
            (k) => k.startsWith(LocalSettingsController.studyNoteKeyPrefix),
          ),
          isEmpty,
        );
      },
    );

    testWidgets(
      'tapping journal line opens growing multiline box for long paragraphs, enforces 5,000 char limit, saves and reloads, and shows on completed studies',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-notes-grow',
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
        await progress.loadForUser('uid-notes-grow');
        await settings.initialize(
          onReminderTap: () {},
          remainingActiveDays: 10,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: StudyScreen(
              study: studies[1],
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

        // Advance to What does it say? (3 taps: Pray->Intro->Read->Say).
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.byKey(const Key('study_continue_button')));
          await tester.pumpAndSettle();
        }

        await tester.ensureVisible(find.byKey(const Key('note_prompt_2_say')));
        await tester.tap(find.byKey(const Key('note_prompt_2_say')));
        await tester.pumpAndSettle();

        final inputFinder = find.byKey(const Key('note_input_2_say'));
        expect(inputFinder, findsOneWidget);
        expect(find.text(StudyNoteField.privacyCaption), findsOneWidget);

        final field = tester.widget<TextField>(inputFinder);
        expect(field.maxLines, isNull);
        expect(field.maxLength, 5000);

        final initialHeight = tester.getSize(inputFinder).height;
        final longParagraphs = [
          'First paragraph reflecting on John the Baptist pointing away from himself to Jesus.',
          'Second paragraph noticing how clearly John identifies Jesus as the Lamb of God who takes away the sin of the world.',
          'Third paragraph thinking about how to respond with humility and trust throughout the week ahead.',
          'Fourth paragraph praying that I would point others to Christ rather than myself.',
        ].join('\n\n');

        await tester.enterText(inputFinder, longParagraphs);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        expect(tester.getSize(inputFinder).height, greaterThan(initialHeight));
        expect(tester.takeException(), isNull);
        expect(settings.noteFor(2, StudyQuestionKey.say), longParagraphs);

        // Enforce 5,000 character limit.
        final overLimit = 'a' * 5250;
        await tester.enterText(inputFinder, overLimit);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(settings.noteFor(2, StudyQuestionKey.say).length, 5000);

        // Save a readable note and reload into a fresh LocalSettingsController.
        await tester.enterText(inputFinder, longParagraphs);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        final reloadedSettings = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        addTearDown(reloadedSettings.dispose);
        await reloadedSettings.initialize(
          onReminderTap: () {},
          remainingActiveDays: 10,
        );
        expect(
          reloadedSettings.noteFor(2, StudyQuestionKey.say),
          longParagraphs,
        );

        // Also save a note on completed Day 1 and confirm completed study shows it.
        await reloadedSettings.saveNote(
          1,
          StudyQuestionKey.mean,
          'Jesus is the eternal Word made flesh.',
        );
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: StudyScreen(
              study: studies[0],
              progressController: progress,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              feedbackRepository: FakeFeedbackRepository(),
              settingsController: reloadedSettings,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('note_saved_1_mean')), findsOneWidget);
        expect(
          find.text('Jesus is the eternal Word made flesh.'),
          findsOneWidget,
        );

        // Open editor on Day 1: Done button appears, tapping Done saves & unfocuses/closes editor.
        await tester.ensureVisible(find.byKey(const Key('note_saved_1_mean')));
        await tester.tap(find.byKey(const Key('note_saved_1_mean')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('note_input_1_mean')), findsOneWidget);
        expect(find.byKey(const Key('note_done_1_mean')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('note_input_1_mean')),
          'Edited note saved via Done button.',
        );
        await tester.ensureVisible(find.byKey(const Key('note_done_1_mean')));
        await tester.tap(find.byKey(const Key('note_done_1_mean')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('note_input_1_mean')), findsNothing);
        expect(find.byKey(const Key('note_saved_1_mean')), findsOneWidget);
        expect(
          reloadedSettings.noteFor(1, StudyQuestionKey.mean),
          'Edited note saved via Done button.',
        );

        // Reopen editor and tap outside -> closes editor, unfocuses, and keeps autosaved text.
        await tester.ensureVisible(find.byKey(const Key('note_saved_1_mean')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('note_saved_1_mean')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('note_input_1_mean')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('note_input_1_mean')),
          'Saved after tapping outside.',
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('note_input_1_mean')), findsNothing);
        expect(
          reloadedSettings.noteFor(1, StudyQuestionKey.mean),
          'Saved after tapping outside.',
        );
      },
    );

    testWidgets(
      'Copy my notes works from Settings (More) and Day 25 ending, handles empty state, keeps notes on change group, and deletes them on account deletion',
      (WidgetTester tester) async {
        final sharedPayloads = <String>[];
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-notes-life',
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
        final auth = FakeAuthService(
          user: const AuthUser(
            uid: 'uid-notes-life',
            displayName: 'Hannah',
            email: 'hannah@example.test',
          ),
        );
        final consent = FakeConsentRepository(
          policyVersion: '1.0',
          initialRecords: {
            'uid-notes-life': UserConsentRecord(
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
            studyRepository: studyRepository,
            authService: auth,
            consentRepository: consent,
            membershipRepository: repo,
            feedbackRepository: FakeFeedbackRepository(),
            progressController: progress,
            settingsController: settings,
            appSharer: (text) async => sharedPayloads.add(text),
          ),
        );
        await tester.pumpAndSettle();

        // Go to Settings -> More -> Copy my notes (no notes yet).
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Settings'),
          ),
        );
        await tester.pumpAndSettle();

        final copyNotesBtn = find.byKey(
          const Key('settings_copy_notes_button'),
        );
        await tester.scrollUntilVisible(copyNotesBtn, 300);
        await tester.pumpAndSettle();
        expect(find.text(SettingsScreen.notesBackupNotice), findsOneWidget);

        await tester.tap(copyNotesBtn);
        await tester.pumpAndSettle();
        expect(sharedPayloads, isEmpty);
        expect(find.text(SettingsScreen.noNotesMessage), findsOneWidget);

        // Add notes on Day 1 and Day 3 (Day 2 left empty).
        await settings.saveNote(
          1,
          StudyQuestionKey.say,
          'Light shines in darkness.',
        );
        await settings.saveNote(
          3,
          StudyQuestionKey.soWhat2,
          'Invite a friend to come and see.',
        );
        await tester.pumpAndSettle();

        await tester.tap(copyNotesBtn);
        await tester.pumpAndSettle();

        expect(sharedPayloads.length, 1);
        final exported = sharedPayloads.single;
        expect(exported, contains('Day 1: ${studies[0].title}'));
        expect(exported, contains(studies[0].passage));
        expect(exported, contains(studies[0].whatDoesItSay));
        expect(exported, contains('Light shines in darkness.'));
        expect(exported, contains('Day 3: ${studies[2].title}'));
        expect(exported, contains(studies[2].soWhat[1]));
        expect(exported, contains('Invite a friend to come and see.'));
        expect(exported, isNot(contains('Day 2:')));

        // Changing group keeps all notes intact.
        expect(await progress.leaveGroup(), isTrue);
        await tester.pumpAndSettle();
        expect(
          settings.noteFor(1, StudyQuestionKey.say),
          'Light shines in darkness.',
        );
        expect(
          settings.noteFor(3, StudyQuestionKey.soWhat2),
          'Invite a friend to come and see.',
        );

        // Day 25 ending screen "Copy my notes" exports the same plain text.
        final journeyPayloads = <String>[];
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
              notesSharer: (text) async => journeyPayloads.add(text),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final journeyCopyBtn = find.byKey(
          const Key('journey_copy_notes_button'),
        );
        await tester.scrollUntilVisible(journeyCopyBtn, 300);
        await tester.tap(journeyCopyBtn);
        await tester.pumpAndSettle();
        expect(journeyPayloads, [exported]);

        // Deleting account in-app deletes all private notes from memory and SharedPreferences.
        // Rejoin first so we reach Settings -> Delete my account and data.
        expect(
          await progress.joinGroupWithCode('pilot-1.valid-secret'),
          isTrue,
        );
        progress.consumeJoinWelcome();

        await tester.pumpWidget(
          BibleStudyApp(
            key: UniqueKey(),
            studyRepository: studyRepository,
            authService: auth,
            consentRepository: consent,
            membershipRepository: repo,
            feedbackRepository: FakeFeedbackRepository(),
            progressController: progress,
            settingsController: settings,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Settings'),
          ),
        );
        await tester.pumpAndSettle();

        final deleteBtn = find.byKey(
          const Key('settings_delete_account_button'),
        );
        await tester.scrollUntilVisible(deleteBtn, 300);
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('confirm_delete_account_button')),
        );
        await tester.pumpAndSettle();

        expect(settings.hasAnyNotes, isFalse);
        expect(settings.noteFor(1, StudyQuestionKey.say), isEmpty);
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getKeys().where(
            (k) => k.startsWith(LocalSettingsController.studyNoteKeyPrefix),
          ),
          isEmpty,
        );
      },
    );
  });

  group('Share a question', () {
    testWidgets(
      'shows Share this question button beside every question, previews exact formats without links, shares chosen text, and remembers & highlights last choice',
      (WidgetTester tester) async {
        final sharedTexts = <String>[];
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-share-q',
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
        await progress.loadForUser('uid-share-q');
        await settings.initialize(
          onReminderTap: () {},
          remainingActiveDays: 10,
        );

        final study1 = studies[0];
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: StudyScreen(
              study: study1,
              progressController: progress,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              feedbackRepository: FakeFeedbackRepository(),
              settingsController: settings,
              textSharer: (text) async => sharedTexts.add(text),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Completed Day 1 renders all 4 questions -> 4 share icons with "Share this question" label.
        expect(find.bySemanticsLabel('Share this question'), findsNWidgets(4));
        expect(find.byKey(const Key('share_question_say')), findsOneWidget);
        expect(find.byKey(const Key('share_question_mean')), findsOneWidget);
        expect(
          find.byKey(const Key('share_question_so_what_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('share_question_so_what_2')),
          findsOneWidget,
        );

        // Tap share icon on "What does it say?".
        await tester.ensureVisible(find.byKey(const Key('share_question_say')));
        await tester.tap(find.byKey(const Key('share_question_say')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('share_question_sheet')), findsOneWidget);
        expect(find.text('Share this question'), findsOneWidget);

        final q = study1.whatDoesItSay;
        final p = study1.passage;
        expect(find.text('$q\n$p'), findsOneWidget);
        expect(find.text('What do you think?\n$q\n$p'), findsOneWidget);
        expect(
          find.text("I'd love your thoughts on this one:\n$q ($p)"),
          findsOneWidget,
        );

        // Choose "Ask what they think".
        await tester.tap(
          find.byKey(const Key('share_question_option_ask_what_they_think')),
        );
        await tester.pumpAndSettle();

        expect(sharedTexts, ['What do you think?\n$q\n$p']);
        expect(sharedTexts.single, isNot(contains('http')));
        expect(
          settings.lastShareQuestionStyle,
          QuestionShareStyle.askWhatTheyThink,
        );

        // Reopen on So what? Q1 -> "Ask what they think" is highlighted (primaryContainer).
        await tester.ensureVisible(
          find.byKey(const Key('share_question_so_what_1')),
        );
        await tester.tap(find.byKey(const Key('share_question_so_what_1')));
        await tester.pumpAndSettle();

        final highlightedCard = find.byKey(
          const Key('share_question_option_ask_what_they_think'),
        );
        final unhighlightedCard = find.byKey(
          const Key('share_question_option_just_question'),
        );
        final sheetCtx = tester.element(highlightedCard);
        final palette = AppTheme.paletteOf(sheetCtx);
        expect(
          tester
              .widget<Material>(
                find.descendant(
                  of: highlightedCard,
                  matching: find.byType(Material),
                ),
              )
              .color,
          palette.primaryContainer,
        );
        expect(
          tester
              .widget<Material>(
                find.descendant(
                  of: unhighlightedCard,
                  matching: find.byType(Material),
                ),
              )
              .color,
          isNot(palette.primaryContainer),
        );

        // Choose "Ask for their thoughts" -> exact format with parentheses around passage.
        await tester.tap(
          find.byKey(const Key('share_question_option_ask_for_thoughts')),
        );
        await tester.pumpAndSettle();
        expect(
          sharedTexts.last,
          "I'd love your thoughts on this one:\n${study1.soWhat[0]} ($p)",
        );
        expect(
          settings.lastShareQuestionStyle,
          QuestionShareStyle.askForThoughts,
        );
      },
    );
  });
}
