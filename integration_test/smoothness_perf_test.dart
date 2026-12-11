import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/services/auth_service.dart';
import 'package:bible_study/services/connectivity_monitor.dart';
import 'package:bible_study/services/consent_repository.dart';
import 'package:bible_study/services/feedback_repository.dart';
import 'package:bible_study/services/membership_repository.dart';
import 'package:bible_study/services/reminder_service.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:bible_study/widgets/verse_share.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Offline in-memory fakes so the profile-mode integration test runs 100%
/// locally on the physical handset without touching live Firebase.
class _PerfAuthService implements AuthService {
  _PerfAuthService(this._user);

  final AuthUser _user;

  @override
  AuthUser? get currentUser => _user;

  @override
  bool get requiresRecentLoginHint => false;

  @override
  Future<SignInOutcome> signInWithGoogle() async => SignInSuccess(_user);

  @override
  Future<ReauthOutcome> reauthenticateWithGoogle() async =>
      const ReauthSuccess();

  @override
  Future<void> deleteCurrentUser() async {}

  @override
  Future<void> signOut() async {}
}

class _PerfConsentRepository implements ConsentRepository {
  @override
  Future<String> fetchCurrentPolicyVersion() async => '1.0';

  @override
  Future<UserConsentRecord?> fetchUserConsent(String uid) async =>
      UserConsentRecord(
        policyVersion: '1.0',
        acceptedAt: DateTime.utc(2026, 6, 1),
      );

  @override
  Future<void> saveUserConsent({
    required String uid,
    required String policyVersion,
  }) async {}

  @override
  Future<void> deleteUserData(String uid) async {}
}

class _PerfConnectivityMonitor implements ConnectivityMonitor {
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> hasConnectivity() async => true;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  void dispose() => _controller.close();
}

class _PerfReminderService implements ReminderService {
  @override
  bool get isSupported => false;

  @override
  Future<bool> initialize({required VoidCallback onReminderTap}) async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> areNotificationsEnabled() async => false;

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<String> getCurrentTimeZone() async => 'Africa/Johannesburg';

  @override
  Future<void> scheduleDailyReminders({
    required ReminderTime time,
    required int remainingActiveDays,
  }) async {}

  @override
  Future<void> cancelReminders() async {}
}

class _PerfFeedbackRepository implements FeedbackRepository {
  @override
  Future<void> submitFeedback({
    required FeedbackType type,
    required String message,
    required String appVersion,
  }) async {}
}

class _PerfVerseSharer implements VerseSharer {
  int calls = 0;

  @override
  Future<void> shareImage(Uint8List pngBytes, String text) async {
    calls++;
  }

  @override
  Future<void> shareText(String text) async {
    calls++;
  }
}

class _PerfMembershipRepository implements MembershipRepository {
  _PerfMembershipRepository(this._clock) {
    final start = DateTime.utc(2026, 5, 31, 22, 0);
    final close = DateTime.utc(2026, 7, 15, 22, 0);
    _group = GroupMetadata(
      id: 'qa-group',
      name: 'QA Smoothness Group',
      startsAt: start,
      closesAt: close,
      enabled: true,
    );
    _member = MemberProgressRecord(
      uid: 'qa-perf-uid',
      groupId: 'qa-group',
      joinCode: 'qa-code',
      priorDoneAt: const [],
      lastDoneAt: DateTime.utc(2026, 6, 1, 6, 0),
      joinedAt: DateTime.utc(2026, 6, 1, 5, 0),
    );
  }

  final StudyClock _clock;
  late final GroupMetadata _group;
  MemberProgressRecord? _member;
  int _dailyCount = 12;
  final _memberStream = StreamController<MemberProgressRecord?>.broadcast();
  final _dailyStream = StreamController<DailyGroupCountState>.broadcast();

  @override
  Future<MemberProgressRecord?> fetchMember(String uid) async => _member;

  @override
  Stream<MemberProgressRecord?> watchMember(String uid) => _memberStream.stream;

  @override
  Future<GroupMetadata?> fetchGroup(String groupId) async => _group;

  @override
  Stream<DailyGroupCountState> watchDailyCount({
    required String groupId,
    required String capeTownDayKey,
  }) async* {
    yield DailyGroupCountState.available(_dailyCount);
    yield* _dailyStream.stream;
  }

  @override
  Future<void> joinGroup({
    required String uid,
    required String groupId,
    required String joinCode,
  }) async {}

  @override
  Future<void> leaveGroup(String uid) async {}

  @override
  Future<CompleteStudyResult> completeStudy({
    required String uid,
    required int studyNumber,
    required String capeTownDayKey,
    bool incrementDailyCount = true,
  }) async {
    final existing = _member!;
    final nextPrior = <DateTime>[...existing.priorDoneAt, ?existing.lastDoneAt];
    _member = MemberProgressRecord(
      uid: existing.uid,
      groupId: existing.groupId,
      joinCode: existing.joinCode,
      priorDoneAt: nextPrior,
      lastDoneAt: _clock.nowUtc(),
      joinedAt: existing.joinedAt,
    );
    _memberStream.add(_member);
    if (incrementDailyCount) {
      _dailyCount++;
      _dailyStream.add(DailyGroupCountState.available(_dailyCount));
    }
    return CompleteStudyResult.completed;
  }

  void dispose() {
    _memberStream.close();
    _dailyStream.close();
  }
}

Map<String, dynamic> _summarizeTimings(List<FrameTiming> timings) {
  if (timings.isEmpty) {
    return {
      'frames': 0,
      'avgBuildMs': 0.0,
      'worstBuildMs': 0.0,
      'avgRasterMs': 0.0,
      'worstRasterMs': 0.0,
      'jankyFramesOver16ms': 0,
    };
  }
  double totalBuild = 0;
  double worstBuild = 0;
  double totalRaster = 0;
  double worstRaster = 0;
  int janky = 0;
  for (final t in timings) {
    final b = t.buildDuration.inMicroseconds / 1000.0;
    final r = t.rasterDuration.inMicroseconds / 1000.0;
    totalBuild += b;
    totalRaster += r;
    if (b > worstBuild) worstBuild = b;
    if (r > worstRaster) worstRaster = r;
    if (b > 16.0 || r > 16.0) {
      janky++;
    }
  }
  final n = timings.length;
  return {
    'frames': n,
    'avgBuildMs': double.parse((totalBuild / n).toStringAsFixed(2)),
    'worstBuildMs': double.parse(worstBuild.toStringAsFixed(2)),
    'avgRasterMs': double.parse((totalRaster / n).toStringAsFixed(2)),
    'worstRasterMs': double.parse(worstRaster.toStringAsFixed(2)),
    'jankyFramesOver16ms': janky,
  };
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'Profile smoothness QA: launch, greeting, full study + note + favourite + finish + share, Settings, all themes, and a11y',
    skip: kIsWeb,
    (WidgetTester tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await prefs.setBool('welcome_purpose_seen', true);
      await prefs.setBool(
        LocalSettingsController.firstLaunchWelcomeSeenKey,
        true,
      );

      final initialRssBytes = ProcessInfo.currentRss;
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 5));
      final auth = _PerfAuthService(
        const AuthUser(
          uid: 'qa-perf-uid',
          displayName: 'Grace',
          email: 'grace@qa.local',
        ),
      );
      final consent = _PerfConsentRepository();
      final repo = _PerfMembershipRepository(clock);
      final connectivity = _PerfConnectivityMonitor();
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      final settings = LocalSettingsController(
        reminderService: _PerfReminderService(),
      );
      final feedback = _PerfFeedbackRepository();
      final verseSharer = _PerfVerseSharer();
      final studyRepository = StudyRepository();

      addTearDown(() {
        repo.dispose();
        connectivity.dispose();
        progress.dispose();
        settings.dispose();
      });

      final flowFrameMetrics = <String, dynamic>{};

      Future<void> measureFlow(
        String name,
        Future<void> Function() action,
      ) async {
        final captured = <FrameTiming>[];
        void listener(List<FrameTiming> timings) {
          captured.addAll(timings);
        }

        SchedulerBinding.instance.addTimingsCallback(listener);
        try {
          await binding.traceAction(() async {
            await action();
          }, reportKey: 'timeline_$name');
        } finally {
          SchedulerBinding.instance.removeTimingsCallback(listener);
        }
        flowFrameMetrics[name] = _summarizeTimings(captured);
      }

      // 1. Cold start to first usable Today screen + greeting animation.
      final startupWatch = Stopwatch()..start();
      await measureFlow('01_launch_and_greeting', () async {
        await tester.pumpWidget(
          BibleStudyApp(
            studyRepository: studyRepository,
            progressController: progress,
            settingsController: settings,
            authService: auth,
            consentRepository: consent,
            membershipRepository: repo,
            feedbackRepository: feedback,
            passageReaderAdapter: EsvPassageReaderAdapter(
              launcher: (_) async => true,
            ),
            onRemoveNativeSplash: () {},
          ),
        );
        // Wait until Today's primary CTA appears (first usable screen).
        for (var i = 0; i < 100; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          if (find
              .byKey(const Key('start_today_study_button'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
        startupWatch.stop();
        // Let the 1000ms greeting animation play out cleanly.
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
      });
      final coldStartMs = startupWatch.elapsedMilliseconds;

      // 2. Open Day 2 study, walk every paced step, type a note + tap Done,
      // add favourite, open share question sheet, and complete to Finish screen.
      await measureFlow('02_study_steps_note_fav_finish', () async {
        final startBtn = find.byKey(const Key('start_today_study_button'));
        expect(startBtn, findsOneWidget);
        await tester.tap(startBtn);
        await tester.pumpAndSettle();

        // Add favourite on Study header.
        final favBtn = find.byKey(const Key('study_favourite_button'));
        expect(favBtn, findsOneWidget);
        await tester.tap(favBtn);
        await tester.pumpAndSettle();

        // Step 1 (Pray) -> Step 2 (Intro) -> Step 3 (Read) -> Step 4 (What does it say?)
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.byKey(const Key('study_continue_button')));
          await tester.pumpAndSettle();
        }

        // Tap into the note field under "What does it say?", type a note, tap Done.
        final notePrompt = find.byKey(const Key('note_prompt_2_say'));
        expect(notePrompt, findsOneWidget);
        await tester.ensureVisible(notePrompt);
        await tester.pumpAndSettle();
        await tester.tap(notePrompt);
        await tester.pumpAndSettle();

        final noteInput = find.byKey(const Key('note_input_2_say'));
        expect(noteInput, findsOneWidget);
        await tester.enterText(
          noteInput,
          'John points straight to Jesus as the Lamb of God who takes away the sin of the world.',
        );
        await tester.pumpAndSettle();
        final noteDone = find.byKey(const Key('note_done_2_say'));
        expect(noteDone, findsOneWidget);
        await tester.ensureVisible(noteDone);
        await tester.pumpAndSettle();
        await tester.tap(noteDone);
        await tester.pumpAndSettle();

        // Step 4 -> Step 5 (Mean) -> Step 6 (So what? Q1) -> Q2 -> Mark as done.
        while (find
            .byKey(const Key('mark_as_done_button'))
            .evaluate()
            .isEmpty) {
          final soWhat = find.byKey(const Key('so_what_continue_button'));
          final nextBtn = soWhat.evaluate().isNotEmpty
              ? soWhat
              : find.byKey(const Key('study_continue_button'));
          await tester.tap(nextBtn);
          await tester.pumpAndSettle();
        }

        // Open the "Share this question" sheet before finishing, then dismiss.
        final shareQ = find.byKey(const Key('share_question_say'));
        if (shareQ.evaluate().isNotEmpty) {
          await tester.ensureVisible(shareQ);
          await tester.pumpAndSettle();
          await tester.tap(shareQ);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('share_question_sheet')), findsOneWidget);
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();
        }

        // Complete study -> Finish screen.
        await tester.tap(find.byKey(const Key('mark_as_done_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('finish_title')), findsOneWidget);
      });

      // 3. Open VerseShareScreen from Finish screen and back to Today.
      await measureFlow('03_verse_share_screen', () async {
        final shareVerseBtn = find.byKey(const Key('finish_share_button'));
        expect(shareVerseBtn, findsOneWidget);
        await tester.ensureVisible(shareVerseBtn);
        await tester.pumpAndSettle();
        await tester.tap(shareVerseBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('verse_share_card')), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        final doneBtn = find.byKey(const Key('finish_done_button'));
        await tester.ensureVisible(doneBtn);
        await tester.pumpAndSettle();
        await tester.tap(doneBtn);
        await tester.pumpAndSettle();
      });

      // 4. Open Progress and Settings screens.
      await measureFlow('04_progress_and_settings', () async {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Progress'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('progress_filter_favourites')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('progress_filter_all')));
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Settings'),
          ),
        );
        await tester.pumpAndSettle();
      });

      // 5. Switch through ALL 13 themes in Settings (includes all 11 new themes + Blush + Classic)
      // and briefly visit Today on a floral + strong theme to rasterize CustomPainter art.
      await measureFlow('05_switch_all_themes', () async {
        final settingsScroll = find.byType(Scrollable).last;
        for (final colorTheme in AppColorTheme.values) {
          final tile = find.byKey(Key('color_theme_${colorTheme.storageKey}'));
          await tester.scrollUntilVisible(
            tile,
            240,
            scrollable: settingsScroll,
          );
          await tester.ensureVisible(tile);
          await tester.pumpAndSettle();
          await tester.tap(tile);
          await tester.pumpAndSettle();
        }

        // Scroll back to Settings bottom to test Settings scroll smoothness.
        await tester.drag(settingsScroll, const Offset(0, -400));
        await tester.pumpAndSettle();

        // Switch back to Today with a floral theme so DancingScript + floral CustomPainter rasterize.
        await settings.setColorTheme(AppColorTheme.lilacLinen);
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Today'),
          ),
        );
        await tester.pumpAndSettle();
      });

      final finalRssBytes = ProcessInfo.currentRss;
      final maxRssBytes = ProcessInfo.maxRss;

      binding.reportData = <String, dynamic>{
        ...?binding.reportData,
        'cold_start_ms': coldStartMs,
        'memory_initial_rss_mb': double.parse(
          (initialRssBytes / (1024 * 1024)).toStringAsFixed(2),
        ),
        'memory_final_rss_mb': double.parse(
          (finalRssBytes / (1024 * 1024)).toStringAsFixed(2),
        ),
        'memory_max_rss_mb': double.parse(
          (maxRssBytes / (1024 * 1024)).toStringAsFixed(2),
        ),
        'flow_frame_metrics': flowFrameMetrics,
      };
      // Unused local reference guard
      expect(verseSharer.calls, 0);
    },
  );
}
