import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/services/app_config_repository.dart';
import 'package:bible_study/services/feedback_repository.dart';
import 'package:bible_study/services/membership_repository.dart';
import 'package:bible_study/widgets/passage_reader.dart';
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
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'allDaysOpen == true shows Review mode banner, opens locked lessons for reading, and allows marking only today done',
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

        await pumpAppForGroup(
          tester,
          group: group,
          progress: progress,
          settings: settings,
        );

        expect(progress.allLessonsOpenForReading, isTrue);
        expect(progress.isReviewGroup, isTrue);
        expect(progress.canMarkDone(1), isTrue);
        expect(progress.canMarkDone(10), isFalse);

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

        // Tapping locked Day 10 opens it for reading!
        await tester.tap(find.byKey(const Key('study_tile_10')));
        await tester.pumpAndSettle();
        expect(find.text('Day 10 of 25'), findsOneWidget);

        // Reveal all guided steps -> readable, but NO Mark as done button.
        for (var step = 0; step < 6; step++) {
          final continueBtn = find.byKey(const Key('study_continue_button'));
          await tester.scrollUntilVisible(continueBtn, 300);
          await tester.ensureVisible(continueBtn);
          await tester.tap(continueBtn);
          await tester.pumpAndSettle();
        }
        expect(find.byKey(const Key('mark_as_done_button')), findsNothing);
        expect(
          await progress.markStudyDone(10),
          MarkStudyDoneResult.notAllowed,
        );

        // Return to Progress and open Day 1 (today's study) -> CAN be marked done.
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('study_tile_1')));
        await tester.pumpAndSettle();
        for (var step = 0; step < 6; step++) {
          final continueBtn = find.byKey(const Key('study_continue_button'));
          await tester.scrollUntilVisible(continueBtn, 300);
          await tester.ensureVisible(continueBtn);
          await tester.tap(continueBtn);
          await tester.pumpAndSettle();
        }
        final markDone = find.byKey(const Key('mark_as_done_button'));
        await tester.scrollUntilVisible(markDone, 300);
        await tester.ensureVisible(markDone);
        await tester.pumpAndSettle();
        expect(markDone, findsOneWidget);
        await tester.tap(markDone);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('finish_title')), findsOneWidget);
        expect(progress.completedCount, 1);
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
