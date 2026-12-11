import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/study_finish_screen.dart';
import 'package:bible_study/services/app_config_repository.dart';
import 'package:bible_study/services/feedback_repository.dart';
import 'package:bible_study/services/membership_repository.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:bible_study/widgets/verse_share.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_consent_test.dart';
import 'local_settings_test.dart';
import 'study_progress_test.dart';

class _LocalStudyBundle extends CachingAssetBundle {
  _LocalStudyBundle()
    : _json = File(StudyRepository.defaultAssetPath).readAsStringSync();

  final String _json;

  @override
  Future<ByteData> load(String key) async =>
      throw UnimplementedError('Unused: $key');

  @override
  Future<String> loadString(String key, {bool cache = true}) async => _json;
}

class _NullAppConfigRepository implements AppConfigRepository {
  @override
  Future<RemoteAppConfig?> fetchAppConfig() async => null;
}

class _NoopFeedbackRepository implements FeedbackRepository {
  @override
  Future<void> submitFeedback({
    required FeedbackType type,
    required String message,
    required String appVersion,
  }) async {}
}

class _FakeVerseSharer extends VerseSharer {
  Uint8List? lastImage;
  String? lastImageText;
  String? lastTextOnly;

  @override
  Future<void> shareImage(Uint8List png, String text) async {
    lastImage = png;
    lastImageText = text;
  }

  @override
  Future<void> shareText(String text) async {
    lastTextOnly = text;
  }
}

void main() {
  final studyRepo = StudyRepository(bundle: _LocalStudyBundle());

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'welcome_purpose_seen': true,
      LocalSettingsController.firstLaunchWelcomeSeenKey: true,
    });
  });

  group('GroupMetadata.allDaysOpen parsing', () {
    final startsAt = DateTime.utc(2026, 6, 1);
    final closesAt = DateTime.utc(2026, 7, 15);

    test('parses allDaysOpen true, false, and missing (defaults to false)', () {
      final openGroup = FirestoreMembershipRepository.parseGroup('review-1', {
        'name': 'Reviewers',
        'startsAt': startsAt,
        'closesAt': closesAt,
        'enabled': true,
        'allDaysOpen': true,
      });
      expect(openGroup, isNotNull);
      expect(openGroup!.allDaysOpen, isTrue);

      final closedFlagGroup = FirestoreMembershipRepository.parseGroup(
        'normal-1',
        {
          'name': 'Church Group',
          'startsAt': startsAt,
          'closesAt': closesAt,
          'enabled': true,
          'allDaysOpen': false,
        },
      );
      expect(closedFlagGroup, isNotNull);
      expect(closedFlagGroup!.allDaysOpen, isFalse);

      final missingFlagGroup = FirestoreMembershipRepository.parseGroup(
        'legacy-1',
        {
          'name': 'Legacy Group',
          'startsAt': startsAt,
          'closesAt': closesAt,
          'enabled': true,
        },
      );
      expect(missingFlagGroup, isNotNull);
      expect(missingFlagGroup!.allDaysOpen, isFalse);
    });
  });

  group('Per-group allDaysOpen review mode UI and completion rules', () {
    Future<void> pumpAppForGroup(
      WidgetTester tester, {
      required GroupMetadata group,
      required StudyProgressController progress,
      required LocalSettingsController settings,
      VerseSharer verseSharer = const SystemVerseSharer(),
    }) async {
      await tester.pumpWidget(
        BibleStudyApp(
          key: ValueKey<String>('app_${group.id}_${group.allDaysOpen}'),
          studyRepository: studyRepo,
          progressController: progress,
          settingsController: settings,
          authService: FakeAuthService(
            user: const AuthUser(
              uid: 'uid-reviewer',
              displayName: 'Reviewer',
              email: 'reviewer@example.com',
            ),
          ),
          consentRepository: FakeConsentRepository(
            policyVersion: '1.0',
            initialRecords: {
              'uid-reviewer': UserConsentRecord(
                policyVersion: '1.0',
                acceptedAt: DateTime.utc(2026, 6, 1),
              ),
            },
          ),
          feedbackRepository: _NoopFeedbackRepository(),
          appConfigRepository: _NullAppConfigRepository(),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
          onRemoveNativeSplash: () {},
          verseSharer: verseSharer,
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> revealAllGuidedSteps(WidgetTester tester) async {
      for (var step = 0; step < 7; step++) {
        final soWhatBtn = find.byKey(const Key('so_what_continue_button'));
        final continueBtn = soWhatBtn.evaluate().isNotEmpty
            ? soWhatBtn
            : find.byKey(const Key('study_continue_button'));
        await tester.ensureVisible(continueBtn);
        await tester.tap(continueBtn);
        await tester.pumpAndSettle();
      }
    }

    testWidgets(
      'allDaysOpen == true previews future day endings (including Day 25) with working Share and zero writes, while today marks done for real',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 1)); // Day 1
        final group = GroupMetadata(
          id: 'review-1',
          name: 'Reviewers',
          startsAt: DateTime.utc(2026, 5, 31, 22, 0),
          closesAt: DateTime.utc(2026, 7, 15, 22, 0),
          allDaysOpen: true,
        );
        final repo = FakeMembershipRepository(
          serverClock: clock,
          groups: {'review-1': group},
          invites: {
            'rev-code': FakeInvite(
              groupId: 'review-1',
              enabled: true,
              expiresAt: DateTime.utc(2026, 7, 1),
            ),
          },
          members: {
            'uid-reviewer': MemberProgressRecord(
              uid: 'uid-reviewer',
              groupId: 'review-1',
              joinCode: 'rev-code',
              priorDoneAt: const [],
              lastDoneAt: null,
              joinedAt: clock.nowUtc(),
            ),
          },
          dailyCounts: {'review-1/2026-06-01': 2},
        );
        final connectivity = FakeConnectivityMonitor();
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: connectivity,
          scheduleMidnightTimer: false,
        );
        final reminderService = FakeReminderService(supported: true);
        final settings = LocalSettingsController(
          reminderService: reminderService,
        );
        final sharer = _FakeVerseSharer();
        addTearDown(repo.dispose);
        addTearDown(connectivity.dispose);
        addTearDown(progress.dispose);
        addTearDown(settings.dispose);

        await pumpAppForGroup(
          tester,
          group: group,
          progress: progress,
          settings: settings,
          verseSharer: sharer,
        );

        expect(progress.allLessonsOpenForReading, isTrue);
        expect(progress.isReviewGroup, isTrue);
        expect(progress.canMarkDone(1), isTrue);
        expect(progress.canMarkDone(10), isFalse);
        expect(progress.canMarkDone(25), isFalse);

        final initialScheduleCalls = reminderService.scheduledCalls.length;
        final initialCancelCalls = reminderService.cancelCalls;

        // Open Progress tab -> Review mode banner is visible.
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Progress'),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('preview_all_lessons_banner')),
          findsOneWidget,
        );
        expect(
          find.text(
            "Review mode: every day is open for reading. Only today's study can be marked done.",
          ),
          findsOneWidget,
        );

        // 1. Future Day 10 opens for reading and shows "See the ending" (not "Mark as done").
        await tester.tap(find.byKey(const Key('study_tile_10')));
        await tester.pumpAndSettle();
        expect(find.text('Day 10 of 25'), findsOneWidget);

        await revealAllGuidedSteps(tester);
        expect(find.byKey(const Key('mark_as_done_button')), findsNothing);
        final previewBtn = find.byKey(const Key('preview_ending_button'));
        await tester.scrollUntilVisible(previewBtn, 300);
        await tester.ensureVisible(previewBtn);
        await tester.pumpAndSettle();
        expect(previewBtn, findsOneWidget);
        expect(find.text('See the ending'), findsOneWidget);

        // Tap "See the ending" -> opens full StudyFinishScreen with preview note, verse card, Up next, and working Share (no progress bar/line).
        expect(
          find.descendant(
            of: find.byKey(const Key('study_bottom_action_bar')),
            matching: previewBtn,
          ),
          findsOneWidget,
        );
        await tester.tap(previewBtn);
        await tester.pumpAndSettle();

        expect(find.text('Day 10 done'), findsOneWidget);
        expect(find.byKey(const Key('finish_preview_note')), findsOneWidget);
        expect(find.text(StudyFinishScreen.previewMessage), findsOneWidget);
        expect(find.byKey(const Key('finish_progress_bar')), findsNothing);
        expect(find.byKey(const Key('finish_progress_text')), findsNothing);
        expect(
          find.byKey(const Key('finish_reminder_offer_card')),
          findsNothing,
        );
        expect(find.byKey(const Key('carry_verse_card')), findsOneWidget);
        expect(find.byKey(const Key('finish_up_next')), findsOneWidget);

        // Share works from the preview ending.
        final shareBtn = find.byKey(const Key('finish_share_button'));
        await tester.ensureVisible(shareBtn);
        await tester.tap(shareBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('verse_share_card')), findsOneWidget);

        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('verse_share_image_button')));
          for (var i = 0; i < 20 && sharer.lastImage == null; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump();
          }
        });
        await tester.pumpAndSettle();

        expect(sharer.lastImage, isNotNull);
        expect(sharer.lastImageText, contains('Day 10'));
        expect(sharer.lastImageText, contains('John 6:35 (ESV)'));

        // Return from Share screen -> tap Done -> back on Progress.
        await tester.pageBack();
        await tester.pumpAndSettle();
        final doneBtn = find.byKey(const Key('finish_done_button'));
        await tester.ensureVisible(doneBtn);
        await tester.tap(doneBtn);
        await tester.pumpAndSettle();

        // 2. Future Day 25 shows "See the ending" -> opens JourneyCompleteScreen with preview note.
        final tile25 = find.byKey(const Key('study_tile_25'));
        await tester.scrollUntilVisible(tile25, 300);
        await tester.ensureVisible(tile25);
        await tester.tap(tile25);
        await tester.pumpAndSettle();
        expect(find.text('Day 25 of 25'), findsOneWidget);

        await revealAllGuidedSteps(tester);
        expect(find.byKey(const Key('mark_as_done_button')), findsNothing);
        await tester.scrollUntilVisible(previewBtn, 300);
        await tester.ensureVisible(previewBtn);
        await tester.pumpAndSettle();
        await tester.tap(previewBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('journey_complete_screen')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('journey_preview_note')), findsOneWidget);
        expect(find.text(StudyFinishScreen.previewMessage), findsOneWidget);
        expect(find.byKey(const Key('journey_verse_row_1')), findsOneWidget);

        final journeyDone = find.byKey(const Key('journey_done_button'));
        await tester.scrollUntilVisible(journeyDone, 600);
        await tester.ensureVisible(journeyDone);
        await tester.tap(journeyDone);
        await tester.pumpAndSettle();

        // Verify NOTHING was written to Firestore, progress, daily count, or reminders.
        expect(repo.completeStudyCalls, isEmpty);
        expect(progress.completedCount, 0);
        expect(repo.members['uid-reviewer']?.completedCount, 0);
        expect(repo.dailyCounts['review-1/2026-06-01'], 2);
        expect(reminderService.scheduledCalls.length, initialScheduleCalls);
        expect(reminderService.cancelCalls, initialCancelCalls);
        expect(
          await progress.markStudyDone(10),
          MarkStudyDoneResult.notAllowed,
        );

        // 3. Today's study (Day 1) still shows "Mark as done" and marks done for real (no preview note).
        final tile1 = find.byKey(const Key('study_tile_1'));
        await tester.scrollUntilVisible(tile1, -300);
        await tester.ensureVisible(tile1);
        await tester.tap(tile1);
        await tester.pumpAndSettle();

        await revealAllGuidedSteps(tester);
        expect(find.byKey(const Key('preview_ending_button')), findsNothing);
        final markDone = find.byKey(const Key('mark_as_done_button'));
        await tester.scrollUntilVisible(markDone, 300);
        await tester.ensureVisible(markDone);
        await tester.pumpAndSettle();
        expect(markDone, findsOneWidget);

        await tester.tap(markDone);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('finish_title')), findsOneWidget);
        expect(find.byKey(const Key('finish_progress_bar')), findsOneWidget);
        expect(find.text('1 of 25 done. 24 to go.'), findsOneWidget);
        expect(
          find.byKey(const Key('finish_reminder_offer_card')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('finish_preview_note')), findsNothing);
        expect(find.text(StudyFinishScreen.previewMessage), findsNothing);
        expect(repo.completeStudyCalls.length, 1);
        expect(repo.completeStudyCalls.single.studyNumber, 1);
        expect(progress.completedCount, 1);
        expect(repo.dailyCounts['review-1/2026-06-01'], 3);
      },
    );

    testWidgets(
      'allDaysOpen == false and missing allDaysOpen hide the banner and keep future days locked',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 1)); // Day 1
        final startsAt = DateTime.utc(2026, 5, 31, 22, 0);
        final closesAt = DateTime.utc(2026, 7, 15, 22, 0);

        final groups = [
          // Explicit allDaysOpen: false
          FirestoreMembershipRepository.parseGroup('explicit-false', {
            'name': 'Explicit False Group',
            'startsAt': startsAt,
            'closesAt': closesAt,
            'enabled': true,
            'allDaysOpen': false,
          })!,
          // Missing allDaysOpen field
          FirestoreMembershipRepository.parseGroup('missing-field', {
            'name': 'Missing Field Group',
            'startsAt': startsAt,
            'closesAt': closesAt,
            'enabled': true,
          })!,
        ];

        for (final group in groups) {
          final repo = FakeMembershipRepository(
            serverClock: clock,
            groups: {group.id: group},
            invites: {
              'code': FakeInvite(
                groupId: group.id,
                enabled: true,
                expiresAt: DateTime.utc(2026, 7, 1),
              ),
            },
            members: {
              'uid-reviewer': MemberProgressRecord(
                uid: 'uid-reviewer',
                groupId: group.id,
                joinCode: 'code',
                priorDoneAt: const [],
                lastDoneAt: null,
                joinedAt: clock.nowUtc(),
              ),
            },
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

          await pumpAppForGroup(
            tester,
            group: group,
            progress: progress,
            settings: settings,
          );

          expect(progress.allLessonsOpenForReading, isFalse);
          expect(progress.isReviewGroup, isFalse);

          await tester.tap(
            find.descendant(
              of: find.byType(NavigationBar),
              matching: find.text('Progress'),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('preview_all_lessons_banner')),
            findsNothing,
          );

          // Tapping locked Day 10 stays on Progress and shows the unlock SnackBar.
          await tester.tap(find.byKey(const Key('study_tile_10')));
          await tester.pumpAndSettle();
          expect(find.text('Day 10 unlocks on day 10.'), findsOneWidget);
          expect(find.text('Day 10 of 25'), findsNothing);
        }
      },
    );
  });
}
