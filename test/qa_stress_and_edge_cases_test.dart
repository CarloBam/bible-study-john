import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:bible_study/main.dart';
import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/auth_consent_controller.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_notes.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/join_group_screen.dart';
import 'package:bible_study/screens/journey_complete_screen.dart';
import 'package:bible_study/screens/progress_screen.dart';
import 'package:bible_study/screens/settings_screen.dart';
import 'package:bible_study/screens/study_finish_screen.dart';
import 'package:bible_study/screens/study_screen.dart';
import 'package:bible_study/screens/today_screen.dart';
import 'package:bible_study/services/membership_repository.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:bible_study/widgets/share_question_sheet.dart';
import 'package:bible_study/widgets/verse_share.dart';
import 'package:firebase_core/firebase_core.dart';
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

class _MutableInstantClock implements StudyClock {
  _MutableInstantClock(this._nowUtc);

  DateTime _nowUtc;

  void advance(Duration delta) {
    _nowUtc = _nowUtc.add(delta);
  }

  @override
  DateTime nowUtc() => _nowUtc;

  @override
  DateTime todayCapeTown() => toCapeTownDate(_nowUtc);
}

class _DelayedMembershipRepository extends FakeMembershipRepository {
  _DelayedMembershipRepository({
    super.groups,
    super.invites,
    super.serverClock,
  });

  Completer<void>? joinGate;
  Completer<void>? completionGate;
  int joinCalls = 0;
  int completeCalls = 0;

  @override
  Future<void> joinGroup({
    required String uid,
    required String groupId,
    required String joinCode,
  }) async {
    joinCalls++;
    if (joinGate != null) {
      await joinGate!.future;
    }
    return super.joinGroup(uid: uid, groupId: groupId, joinCode: joinCode);
  }

  @override
  Future<CompleteStudyResult> completeStudy({
    required String uid,
    required int studyNumber,
    required String capeTownDayKey,
    bool incrementDailyCount = true,
  }) async {
    completeCalls++;
    if (completionGate != null) {
      await completionGate!.future;
    }
    return super.completeStudy(
      uid: uid,
      studyNumber: studyNumber,
      capeTownDayKey: capeTownDayKey,
      incrementDailyCount: incrementDailyCount,
    );
  }
}

class _DelayedVerseSharer implements VerseSharer {
  Completer<void>? gate;
  int imageCalls = 0;
  int textCalls = 0;

  @override
  Future<void> shareImage(Uint8List pngBytes, String text) async {
    imageCalls++;
    if (gate != null) {
      await gate!.future;
    }
  }

  @override
  Future<void> shareText(String text) async {
    textCalls++;
  }
}

Future<void> _advanceToMarkDone(WidgetTester tester) async {
  for (
    var i = 0;
    i < 8 && find.byKey(const Key('mark_as_done_button')).evaluate().isEmpty;
    i++
  ) {
    final soWhat = find.byKey(const Key('so_what_continue_button'));
    final btn = soWhat.evaluate().isNotEmpty
        ? soWhat
        : find.byKey(const Key('study_continue_button'));
    if (btn.evaluate().isEmpty) {
      break;
    }
    await tester.tap(btn);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 260));
  }
}

void main() {
  final studyRepo = StudyRepository(bundle: _LocalFileAssetBundle());
  late List<Study> studies;

  setUpAll(() async {
    studies = await studyRepo.loadStudies();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'welcome_purpose_seen': true,
      LocalSettingsController.firstLaunchWelcomeSeenKey: true,
    });
  });

  group('QA Part 3 #13: Rapid double-tap safety', () {
    testWidgets(
      'rapid double taps on Join, Continue, Mark as done, and Share do not double-submit or crash',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 5));
        final repo = _DelayedMembershipRepository(
          serverClock: clock,
          groups: {
            'pilot-1': GroupMetadata(
              id: 'pilot-1',
              name: 'QA Group',
              startsAt: DateTime.utc(2026, 5, 31, 22, 0),
              closesAt: DateTime.utc(2026, 7, 1, 22, 0),
              enabled: true,
            ),
          },
          invites: {
            'qa-code': FakeInvite(
              groupId: 'pilot-1',
              enabled: true,
              expiresAt: DateTime.utc(2026, 7, 1, 22, 0),
            ),
          },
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
        final authController = AuthConsentController(
          authService: FakeAuthService(
            user: const AuthUser(
              uid: 'uid-tap',
              displayName: 'Tap Tester',
              email: 'tap@example.com',
            ),
          ),
          consentRepository: FakeConsentRepository(
            policyVersion: '1.0',
            initialRecords: {
              'uid-tap': UserConsentRecord(
                policyVersion: '1.0',
                acceptedAt: DateTime.utc(2026, 6, 1),
              ),
            },
          ),
        );
        addTearDown(() {
          repo.dispose();
          connectivity.dispose();
          progress.dispose();
          settings.dispose();
          authController.dispose();
        });
        await settings.initialize(
          onReminderTap: () {},
          remainingActiveDays: 20,
        );
        await authController.initialize();
        await progress.loadForUser('uid-tap');

        // 1. Rapid double-tap on Join -> only 1 joinGroup call.
        repo.joinGate = Completer<void>();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: JoinGroupScreen(
              progressController: progress,
              authConsentController: authController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('invite_code_field')),
          'pilot-1.qa-code',
        );
        await tester.pump();
        final joinBtn = find.byKey(const Key('join_group_button'));
        await tester.tap(joinBtn);
        await tester.pump(const Duration(milliseconds: 20));
        await tester.tap(joinBtn, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 20));
        expect(repo.joinCalls, 1);

        repo.joinGate!.complete();
        repo.joinGate = null;
        await tester.pumpAndSettle();
        expect(progress.status, MembershipLoadStatus.ready);

        // 2. Rapid double-tap on Continue -> 250ms cooldown blocks the second tap
        // so it advances only 1 step (Pray -> Intro, Read stays hidden).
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
              settingsController: settings,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final continueBtn = find.byKey(const Key('study_continue_button'));
        await tester.tap(continueBtn);
        await tester.pump(const Duration(milliseconds: 20));
        await tester.tap(continueBtn);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Intro'), findsOneWidget);
        expect(find.text('Read'), findsNothing);

        // After the 250ms cooldown expires, the next tap reveals Read.
        await tester.pump(const Duration(milliseconds: 260));
        await tester.tap(continueBtn);
        await tester.pumpAndSettle();
        expect(find.text('Read'), findsOneWidget);

        // Advance to What does it say? and verify ShareQuestionButton's _sheetOpen
        // guard prevents opening two sheets if triggered twice before dismissal.
        await tester.pump(const Duration(milliseconds: 260));
        await tester.tap(continueBtn);
        await tester.pumpAndSettle();
        final shareQ = find.byKey(const Key('share_question_say'));
        await tester.ensureVisible(shareQ);
        await tester.tap(shareQ);
        await tester.pump();
        unawaited(
          showShareQuestionSheet(
            tester.element(shareQ),
            question: studies[0].whatDoesItSay,
            passage: studies[0].passage,
            settingsController: settings,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('share_question_sheet')), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('share_question_sheet')), findsNothing);

        await _advanceToMarkDone(tester);

        // 3. Rapid double-tap on Mark as done while async write is in flight -> only 1 completeStudy call.
        repo.completionGate = Completer<void>();
        final doneBtn = find.byKey(const Key('mark_as_done_button'));
        await tester.tap(doneBtn);
        await tester.pump(const Duration(milliseconds: 20));
        await tester.tap(doneBtn, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 20));
        expect(repo.completeCalls, 1);

        repo.completionGate!.complete();
        repo.completionGate = null;
        await tester.pumpAndSettle();
        expect(progress.completedCount, 1);
        expect(find.byKey(const Key('finish_title')), findsOneWidget);

        // 4. Rapid double-tap on VerseShareScreen Share button -> only 1 share call.
        final sharer = _DelayedVerseSharer();
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: VerseShareScreen(study: studies[0], sharer: sharer),
          ),
        );
        await tester.pumpAndSettle();

        final shareBtn = find.byKey(const Key('verse_share_image_button'));
        await tester.runAsync(() async {
          sharer.gate = Completer<void>();
          await tester.tap(shareBtn);
          await tester.pump(const Duration(milliseconds: 20));
          await tester.tap(shareBtn, warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 20));
          // Allow RepaintBoundary.toImage + shareImage to start.
          await Future<void>.delayed(const Duration(milliseconds: 150));
          sharer.gate!.complete();
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();
        expect(sharer.imageCalls + sharer.textCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('QA Part 3 #14: Offline mid-study then reconnect', () {
    testWidgets(
      'going offline mid-study queues completion locally and syncs once on reconnect with zero loss or duplication',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-offline-qa',
          completedCount: 1,
          clock: clock,
        );
        final connectivity = FakeConnectivityMonitor(initialOnline: true);
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: connectivity,
          scheduleMidnightTimer: false,
          scheduleSyncTimer: false,
        );
        final settings = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        addTearDown(() {
          repo.dispose();
          connectivity.dispose();
          progress.dispose();
          settings.dispose();
        });
        await settings.initialize(
          onReminderTap: () {},
          remainingActiveDays: 20,
        );
        await progress.loadForUser('uid-offline-qa');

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

        // Advance mid-way online, then switch to airplane mode.
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.byKey(const Key('study_continue_button')));
          await tester.pumpAndSettle();
        }
        connectivity.setOnline(false);
        await tester.pump();

        await _advanceToMarkDone(tester);
        await tester.tap(find.byKey(const Key('mark_as_done_button')));
        await tester.pumpAndSettle();

        // Queued locally without loss; finish screen explains offline save.
        expect(find.byKey(const Key('finish_title')), findsOneWidget);
        expect(find.text(StudyFinishScreen.offlineMessage), findsOneWidget);
        expect(progress.completedCount, 2);
        expect(progress.hasPendingCompletions, isTrue);
        expect(repo.members['uid-offline-qa']!.completedCount, 1);

        // Reconnect -> flushes outbox exactly once; zero duplication on repeat sync.
        connectivity.setOnline(true);
        await tester.pumpAndSettle();

        expect(progress.hasPendingCompletions, isFalse);
        expect(progress.completedCount, 2);
        expect(repo.members['uid-offline-qa']!.completedCount, 2);
        expect(repo.completeStudyCalls.length, 1);

        await progress.syncPendingCompletions();
        expect(progress.completedCount, 2);
        expect(repo.members['uid-offline-qa']!.completedCount, 2);
        expect(repo.completeStudyCalls.length, 1);
      },
    );
  });

  group('QA Part 3 #15: Big data (5,000-char notes, 200 favourites in prefs, 25/25 completed)', () {
    testWidgets(
      'handles 5,000-char notes, 200 favourite entries in prefs, and all 25 days completed with fast load and clean scrolling',
      (WidgetTester tester) async {
        final longNote = List<String>.filled(500, 'Grace1234 ').join();
        expect(longNote.length, maxStudyNoteLength);

        final oversizedPrefs = <String, Object>{
          'welcome_purpose_seen': true,
          LocalSettingsController.firstLaunchWelcomeSeenKey: true,
          LocalSettingsController.favouriteStudiesKey: [
            for (var i = 1; i <= 200; i++) '$i',
          ],
          for (var day = 1; day <= 25; day++)
            '${LocalSettingsController.studyNoteKeyPrefix}${day}_say': longNote,
        };
        SharedPreferences.setMockInitialValues(oversizedPrefs);

        final sw = Stopwatch()..start();
        final settings = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        await settings.initialize(onReminderTap: () {}, remainingActiveDays: 1);
        sw.stop();

        // Out-of-range favourite IDs (26..200) are cleanly ignored; all 25 valid favourites loaded.
        expect(settings.favouriteStudies.length, 25);
        expect(settings.noteFor(1, StudyQuestionKey.say).length, 5000);
        expect(settings.noteFor(25, StudyQuestionKey.say).length, 5000);
        expect(sw.elapsedMilliseconds, lessThan(1000));

        final clock = FixedStudyClock(DateTime.utc(2026, 6, 25));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-bigdata',
          completedCount: 25,
          clock: clock,
        );
        final connectivity = FakeConnectivityMonitor(initialOnline: true);
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: connectivity,
          scheduleMidnightTimer: false,
          scheduleSyncTimer: false,
        );
        addTearDown(() {
          repo.dispose();
          connectivity.dispose();
          progress.dispose();
          settings.dispose();
        });
        await progress.loadForUser('uid-bigdata');

        // 1. Completed StudyScreen with 5,000-char note renders and scrolls cleanly.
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
              allStudies: studies,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.drag(
          find.byKey(const PageStorageKey<String>('study_scroll_1')),
          const Offset(0, -1200),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 2. ProgressScreen with 25/25 done + 25 favourites scrolls cleanly.
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: Scaffold(
              body: ProgressScreen(
                studies: studies,
                progressController: progress,
                settingsController: settings,
                onOpenStudy: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('progress_filter_favourites')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('progress_favourite_item_1')),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('progress_favourite_item_25')),
          400,
        );
        expect(tester.takeException(), isNull);

        // 3. JourneyCompleteScreen with 25 favourites + 25 verses scrolls end-to-end cleanly.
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
              feedbackRepository: FakeFeedbackRepository(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('journey_done_button')),
          800,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('QA Part 3 #16: Midnight rollover, foreign timezone, Welcome back, and Halfway', () {
    testWidgets(
      'Cape Town 23:59:59 -> 00:00:01 unlocks next day regardless of UTC/foreign timezone, triggers Welcome back after 3+ days, and shows Halfway on Day 13',
      (WidgetTester tester) async {
        // 2026-06-01 23:59:59 SAST == 2026-06-01 21:59:59 UTC (14:59:59 US Pacific).
        final clock = _MutableInstantClock(
          DateTime.utc(2026, 6, 1, 21, 59, 59),
        );
        final repo = FakeMembershipRepository(
          serverClock: clock,
          groups: {
            'pilot-1': GroupMetadata(
              id: 'pilot-1',
              name: 'Time Group',
              startsAt: DateTime.utc(
                2026,
                5,
                31,
                22,
                0,
              ), // 2026-06-01 00:00 SAST
              closesAt: DateTime.utc(2026, 7, 1, 22, 0),
              enabled: true,
            ),
          },
          members: {
            'uid-time': MemberProgressRecord(
              uid: 'uid-time',
              groupId: 'pilot-1',
              joinCode: 'valid',
              priorDoneAt: const [],
              lastDoneAt: null,
              joinedAt: DateTime.utc(2026, 6, 1, 6, 0),
            ),
          },
        );
        final connectivity = FakeConnectivityMonitor(initialOnline: true);
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: connectivity,
          scheduleMidnightTimer: false,
          scheduleSyncTimer: false,
        );
        addTearDown(() {
          repo.dispose();
          connectivity.dispose();
          progress.dispose();
        });
        await progress.loadForUser('uid-time');

        expect(formatCapeTownDayKey(progress.today), '2026-06-01');
        expect(progress.unlockedCount, 1);
        expect(await progress.markStudyDone(1), MarkStudyDoneResult.completed);
        expect(progress.streak.currentStreak, 1);
        expect(progress.unlockedCount, 1);

        // Advance 2 seconds -> 2026-06-02 00:00:01 SAST (still June 1 in UTC / US timezones).
        clock.advance(const Duration(seconds: 2));
        progress.refreshForCurrentDate();
        expect(formatCapeTownDayKey(progress.today), '2026-06-02');
        expect(progress.unlockedCount, 2);
        expect(progress.nextStudyNumber, 2);
        expect(await progress.markStudyDone(2), MarkStudyDoneResult.completed);
        expect(progress.streak.currentStreak, 2);

        // Advance 4 days -> Welcome back card appears on Today for Day 3.
        clock.advance(const Duration(days: 4));
        progress.refreshForCurrentDate();
        expect(progress.showWelcomeBackCard, isTrue);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: TodayScreen(
                studies: studies,
                progressController: progress,
                onOpenStudy: (_) {},
                onOpenProgress: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('today_welcome_back_card')),
          findsOneWidget,
        );
        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Continue with Day 3'), findsOneWidget);

        // Complete Days 3 through 12, then verify Day 13 finish screen shows Halfway.
        clock.advance(const Duration(days: 12));
        progress.refreshForCurrentDate();
        for (var d = 3; d <= 12; d++) {
          expect(
            await progress.markStudyDone(d),
            MarkStudyDoneResult.completed,
          );
        }

        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: StudyScreen(
              study: studies[12], // Day 13
              nextStudy: studies[13],
              progressController: progress,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              feedbackRepository: FakeFeedbackRepository(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _advanceToMarkDone(tester);
        await tester.tap(find.byKey(const Key('mark_as_done_button')));
        await tester.pumpAndSettle();

        expect(find.text('Halfway through John'), findsOneWidget);
        expect(
          find.text("13 of 25 done. You're more than halfway there."),
          findsOneWidget,
        );
      },
    );
  });

  group('QA Part 3 #17: Group disabled or expired mid-study', () {
    testWidgets(
      'disabling or closing the group mid-study shows a clear message instead of crashing, while expiring the invite does not break an existing member',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 5));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-midstudy',
          completedCount: 1,
          clock: clock,
        );
        final connectivity = FakeConnectivityMonitor(initialOnline: true);
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: connectivity,
          scheduleMidnightTimer: false,
          scheduleSyncTimer: false,
        );
        addTearDown(() {
          repo.dispose();
          connectivity.dispose();
          progress.dispose();
        });
        await progress.loadForUser('uid-midstudy');

        // 1. Invite expires/disables mid-study -> existing member still completes Day 2.
        repo.invites['valid-secret'] = FakeInvite(
          groupId: 'pilot-1',
          enabled: false,
          expiresAt: DateTime.utc(2026, 6, 1),
        );
        expect(await progress.markStudyDone(2), MarkStudyDoneResult.completed);

        // 2. Open Day 3 while group is active, then operator disables group mid-study.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: StudyScreen(
              study: studies[2],
              progressController: progress,
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
              feedbackRepository: FakeFeedbackRepository(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _advanceToMarkDone(tester);

        // Simulate Firestore rules rejecting completion because group.enabled == false.
        final existing = repo.groups['pilot-1']!;
        repo.groups['pilot-1'] = GroupMetadata(
          id: existing.id,
          name: existing.name,
          startsAt: existing.startsAt,
          closesAt: existing.closesAt,
          enabled: false,
        );
        repo.completeError = StateError('permission-denied: group disabled');
        await tester.tap(find.byKey(const Key('mark_as_done_button')));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.text(
            'This study group has closed. Your progress so far is still here.',
          ),
          findsOneWidget,
        );
        expect(progress.isCompleted(3), isFalse);

        // 3. Reload while group is active, then close it (closesAt passes) mid-study -> clear closed message, no crash.
        repo.completeError = null;
        repo.groups['pilot-1'] = existing;
        await tester.runAsync(() => progress.loadForUser('uid-midstudy'));
        await tester.pumpAndSettle();
        repo.groups['pilot-1'] = GroupMetadata(
          id: existing.id,
          name: existing.name,
          startsAt: existing.startsAt,
          closesAt: clock.nowUtc().subtract(const Duration(minutes: 1)),
          enabled: true,
        );

        await tester.tap(find.byKey(const Key('mark_as_done_button')));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.text(
            'This study group has closed. Your progress so far is still here.',
          ),
          findsOneWidget,
        );
        expect(progress.isCompleted(3), isFalse);

        // 4. Non-closed generic error while group is open still shows the generic message.
        repo.groups['pilot-1'] = existing;
        await tester.runAsync(() => progress.loadForUser('uid-midstudy'));
        await tester.pumpAndSettle();
        repo.completeError = StateError('unexpected-server-error');
        await tester.tap(find.byKey(const Key('mark_as_done_button')));
        await tester.pumpAndSettle();

        expect(
          find.text(
            "Couldn't save this study. Please try again later, or send feedback from Settings.",
          ),
          findsOneWidget,
        );
        expect(progress.isCompleted(3), isFalse);
      },
    );
  });

  group(
    'QA Part 2 #11: Font scale 2.0 + Remove animations across core screens',
    () {
      testWidgets(
        'Today, Study, Finish, Progress, Settings, and JourneyComplete render at 2.0 scale with disableAnimations=true without overflow and skip animations',
        (WidgetTester tester) async {
          tester.view.physicalSize = const Size(360, 640);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final clock = FixedStudyClock(DateTime.utc(2026, 6, 5));
          final repo = FakeMembershipRepository.day3Sample(
            uid: 'uid-a11y-qa',
            completedCount: 3,
            clock: clock,
          );
          final connectivity = FakeConnectivityMonitor(initialOnline: true);
          final progress = StudyProgressController(
            repository: repo,
            clock: clock,
            connectivityMonitor: connectivity,
            scheduleMidnightTimer: false,
            scheduleSyncTimer: false,
          );
          final settings = LocalSettingsController(
            reminderService: FakeReminderService(supported: false),
          );
          final authController = AuthConsentController(
            authService: FakeAuthService(
              user: const AuthUser(
                uid: 'uid-a11y-qa',
                displayName: 'Grace',
                email: 'grace@example.com',
              ),
            ),
            consentRepository: FakeConsentRepository(
              policyVersion: '1.0',
              initialRecords: {
                'uid-a11y-qa': UserConsentRecord(
                  policyVersion: '1.0',
                  acceptedAt: DateTime.utc(2026, 6, 1),
                ),
              },
            ),
          );
          addTearDown(() {
            repo.dispose();
            connectivity.dispose();
            progress.dispose();
            settings.dispose();
            authController.dispose();
          });
          await settings.initialize(
            onReminderTap: () {},
            remainingActiveDays: 20,
          );
          await settings.setTextSize(AppTextSize.large);
          await settings.setColorTheme(AppColorTheme.lilacLinen);
          await authController.initialize();
          await progress.loadForUser('uid-a11y-qa');

          Widget wrapA11y(Widget child, String tag) {
            return MaterialApp(
              key: ValueKey<String>(tag),
              theme: AppTheme.light(
                textSize: AppTextSize.large,
                colorTheme: AppColorTheme.lilacLinen,
              ),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 640),
                  textScaler: TextScaler.linear(2.0),
                  disableAnimations: true,
                ),
                child: child,
              ),
            );
          }

          // 1. Today -> greeting animation skipped, zero overflow.
          await tester.pumpWidget(
            wrapA11y(
              Scaffold(
                body: TodayScreen(
                  studies: studies,
                  progressController: progress,
                  settingsController: settings,
                  onOpenStudy: (_) {},
                  onOpenProgress: () {},
                  firstName: 'Grace',
                ),
              ),
              'a11y_today',
            ),
          );
          await tester.pump();
          expect(
            find.byKey(const Key('today_greeting_ink_mask')),
            findsNothing,
          );
          expect(find.byKey(const Key('today_greeting_rise')), findsNothing);
          expect(tester.takeException(), isNull);

          // 2. Study -> paced sections appear with zero FadeTransition, zero overflow.
          await tester.pumpWidget(
            wrapA11y(
              StudyScreen(
                study: studies[3],
                progressController: progress,
                passageReaderAdapter: EsvPassageReaderAdapter(
                  launcher: (_) async => true,
                ),
                feedbackRepository: FakeFeedbackRepository(),
                settingsController: settings,
              ),
              'a11y_study',
            ),
          );
          await tester.pump();
          expect(
            find.descendant(
              of: find.byKey(const ValueKey<String>('study_section_pray')),
              matching: find.byType(FadeTransition),
            ),
            findsNothing,
          );
          await _advanceToMarkDone(tester);
          expect(tester.takeException(), isNull);

          // 3. Finish screen
          await tester.pumpWidget(
            wrapA11y(
              StudyFinishScreen(
                study: studies[3],
                nextStudy: studies[4],
                completedCount: 4,
                settingsController: settings,
              ),
              'a11y_finish',
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // 4. Progress screen
          await tester.pumpWidget(
            wrapA11y(
              Scaffold(
                body: ProgressScreen(
                  studies: studies,
                  progressController: progress,
                  settingsController: settings,
                  onOpenStudy: (_) {},
                ),
              ),
              'a11y_progress',
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // 5. Settings screen
          await tester.pumpWidget(
            wrapA11y(
              Scaffold(
                body: SettingsScreen(
                  settingsController: settings,
                  authConsentController: authController,
                  progressController: progress,
                  feedbackRepository: FakeFeedbackRepository(),
                  studies: studies,
                ),
              ),
              'a11y_settings',
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // 6. JourneyCompleteScreen
          await tester.pumpWidget(
            wrapA11y(
              JourneyCompleteScreen(
                studies: studies,
                passageReaderAdapter: EsvPassageReaderAdapter(
                  launcher: (_) async => true,
                ),
                settingsController: settings,
                feedbackRepository: FakeFeedbackRepository(),
              ),
              'a11y_journey',
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    },
  );

  group('QA Fixes: contention retry/fallback, RepaintBoundary, and themeAnimationDuration', () {
    test('runWithContentionRetry retries up to 4 times with 100-800ms jitter and succeeds when contention clears', () async {
      final delays = <int>[];
      final flags = <bool>[];
      var calls = 0;

      final result = await FirestoreMembershipRepository.runWithContentionRetry(
        incrementDailyCount: true,
        random: math.Random(42),
        delay: (d) async => delays.add(d.inMilliseconds),
        attempt: ({required bool incrementDailyCount}) async {
          flags.add(incrementDailyCount);
          calls++;
          if (calls == 1) {
            throw FirebaseException(plugin: 'cloud_firestore', code: 'aborted');
          }
          if (calls == 2) {
            throw FirebaseException(
              plugin: 'cloud_firestore',
              code: 'failed-precondition',
            );
          }
          return CompleteStudyResult.completed;
        },
      );

      expect(result, CompleteStudyResult.completed);
      expect(flags, [true, true, true]);
      expect(delays.length, 2);
      for (final ms in delays) {
        expect(ms, inInclusiveRange(100, 800));
      }
    });

    test('runWithContentionRetry falls back to member-only completion (incrementDailyCount: false) after 4 outer retries still contend', () async {
      final delays = <int>[];
      final flags = <bool>[];

      final result = await FirestoreMembershipRepository.runWithContentionRetry(
        incrementDailyCount: true,
        random: math.Random(7),
        delay: (d) async => delays.add(d.inMilliseconds),
        attempt: ({required bool incrementDailyCount}) async {
          flags.add(incrementDailyCount);
          if (incrementDailyCount) {
            throw FirebaseException(plugin: 'cloud_firestore', code: 'aborted');
          }
          return CompleteStudyResult.completed;
        },
      );

      expect(result, CompleteStudyResult.completed);
      // 1 initial + 4 retries with counter, then 1 member-only fallback.
      expect(flags, [true, true, true, true, true, false]);
      expect(delays.length, 4);
      for (final ms in delays) {
        expect(ms, inInclusiveRange(100, 800));
      }
    });

    test('runWithContentionRetry rethrows non-contention errors immediately without retrying', () async {
      var calls = 0;
      await expectLater(
        () => FirestoreMembershipRepository.runWithContentionRetry(
          incrementDailyCount: true,
          delay: (_) async {},
          attempt: ({required bool incrementDailyCount}) async {
            calls++;
            throw FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            );
          },
        ),
        throwsA(isA<FirebaseException>()),
      );
      expect(calls, 1);
    });

    testWidgets(
      'MaterialApp uses 150ms themeAnimationDuration and TodayHeaderArt is wrapped in RepaintBoundary',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-theme-perf',
          clock: clock,
        );
        final connectivity = FakeConnectivityMonitor(initialOnline: true);
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: connectivity,
          scheduleMidnightTimer: false,
          scheduleSyncTimer: false,
        );
        final settings = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        addTearDown(() {
          repo.dispose();
          connectivity.dispose();
          progress.dispose();
          settings.dispose();
        });

        await tester.pumpWidget(
          BibleStudyApp(
            studyRepository: studyRepo,
            progressController: progress,
            settingsController: settings,
            authService: FakeAuthService(
              user: const AuthUser(
                uid: 'uid-theme-perf',
                displayName: 'Perf Tester',
                email: 'perf@example.com',
              ),
            ),
            consentRepository: FakeConsentRepository(
              policyVersion: '1.0',
              initialRecords: {
                'uid-theme-perf': UserConsentRecord(
                  policyVersion: '1.0',
                  acceptedAt: DateTime.utc(2026, 6, 1),
                ),
              },
            ),
            passageReaderAdapter: EsvPassageReaderAdapter(
              launcher: (_) async => true,
            ),
            onRemoveNativeSplash: () {},
          ),
        );
        await tester.pumpAndSettle();

        final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(app.themeAnimationDuration, const Duration(milliseconds: 150));

        final artFinder = find.byKey(const Key('today_header_art'));
        expect(artFinder, findsOneWidget);
        expect(
          find.ancestor(of: artFinder, matching: find.byType(RepaintBoundary)),
          findsWidgets,
        );
      },
    );
  });
}
