import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/services/app_config_repository.dart';
import 'package:bible_study/services/feedback_repository.dart';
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

class _FakeAppConfigRepository implements AppConfigRepository {
  _FakeAppConfigRepository({this.config, this.error});

  final RemoteAppConfig? config;
  final Object? error;

  @override
  Future<RemoteAppConfig?> fetchAppConfig() async {
    if (error != null) {
      throw error!;
    }
    return config;
  }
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

  group('Remote config (config/app) update gate and notices', () {
    BibleStudyApp buildTestApp({
      required StudyProgressController progress,
      required LocalSettingsController settings,
      required AppConfigRepository configRepo,
      int currentBuildNumber = currentAppBuildNumber,
      Future<bool> Function(Uri uri)? storeUrlLauncher,
      bool? showPlayStoreButtonOverride,
    }) {
      const user = AuthUser(
        uid: 'uid-config',
        displayName: 'Config Reader',
        email: 'config@example.com',
      );
      return BibleStudyApp(
        studyRepository: studyRepo,
        progressController: progress,
        settingsController: settings,
        authService: FakeAuthService(user: user),
        consentRepository: FakeConsentRepository(
          policyVersion: '1.0',
          initialRecords: {
            'uid-config': UserConsentRecord(
              policyVersion: '1.0',
              acceptedAt: DateTime.utc(2026, 6, 1),
            ),
          },
        ),
        feedbackRepository: _NoopFeedbackRepository(),
        appConfigRepository: configRepo,
        currentBuildNumber: currentBuildNumber,
        storeUrlLauncher: storeUrlLauncher,
        showPlayStoreButtonOverride: showPlayStoreButtonOverride,
        passageReaderAdapter: EsvPassageReaderAdapter(
          launcher: (_) async => true,
        ),
        onRemoveNativeSplash: () {},
      );
    }

    testWidgets(
      'below minVersionCode shows calm Please update screen with Play Store button on Android and without button on Web',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-config',
          clock: clock,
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

        final launchedUris = <Uri>[];
        final configRepo = _FakeAppConfigRepository(
          config: const RemoteAppConfig(minVersionCode: 10),
        );

        // Android: shows Play Store button and opens Play Store listing.
        await tester.pumpWidget(
          buildTestApp(
            progress: progress,
            settings: settings,
            configRepo: configRepo,
            currentBuildNumber: 4,
            showPlayStoreButtonOverride: true,
            storeUrlLauncher: (uri) async {
              launchedUris.add(uri);
              return true;
            },
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('update_required_screen')), findsOneWidget);
        expect(find.text('Please update'), findsOneWidget);
        final playBtn = find.byKey(const Key('update_play_store_button'));
        expect(playBtn, findsOneWidget);

        await tester.tap(playBtn);
        await tester.pumpAndSettle();
        expect(launchedUris, [playStoreListingUri]);

        // Web: shows the calm message without the Play Store button.
        final progressWeb = StudyProgressController(
          repository: repo,
          clock: clock,
          scheduleMidnightTimer: false,
        );
        final settingsWeb = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        addTearDown(progressWeb.dispose);
        addTearDown(settingsWeb.dispose);

        await tester.pumpWidget(
          buildTestApp(
            progress: progressWeb,
            settings: settingsWeb,
            configRepo: configRepo,
            currentBuildNumber: 4,
            showPlayStoreButtonOverride: false,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('update_required_screen')), findsOneWidget);
        expect(find.text('Please update'), findsOneWidget);
        expect(find.byKey(const Key('update_play_store_button')), findsNothing);
      },
    );

    testWidgets(
      'blocking notice shows full-screen noticeTitle and noticeMessage with no way past it',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-config',
          clock: clock,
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
          buildTestApp(
            progress: progress,
            settings: settings,
            configRepo: _FakeAppConfigRepository(
              config: const RemoteAppConfig(
                noticeActive: true,
                noticeTitle: 'Scheduled maintenance',
                noticeMessage: 'We are updating the study server. Please check back in an hour.',
                noticeBlocking: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('blocking_notice_screen')), findsOneWidget);
        expect(find.text('Scheduled maintenance'), findsOneWidget);
        expect(
          find.text(
            'We are updating the study server. Please check back in an hour.',
          ),
          findsOneWidget,
        );
        // No dismiss button or navigation bar past a blocking notice.
        expect(
          find.byKey(const Key('dismiss_remote_notice_button')),
          findsNothing,
        );
        expect(find.byType(NavigationBar), findsNothing);
      },
    );

    testWidgets(
      'non-blocking notice shows a dismissible banner on Today screen',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-config',
          clock: clock,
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
          buildTestApp(
            progress: progress,
            settings: settings,
            configRepo: _FakeAppConfigRepository(
              config: const RemoteAppConfig(
                noticeActive: true,
                noticeTitle: 'Sunday church gathering',
                noticeMessage: 'Join us after the service to chat about John.',
                noticeBlocking: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final banner = find.byKey(const Key('today_remote_notice_banner'));
        expect(banner, findsOneWidget);
        expect(find.text('Sunday church gathering'), findsOneWidget);
        expect(
          find.text('Join us after the service to chat about John.'),
          findsOneWidget,
        );
        // App works normally underneath.
        expect(find.text("Start today's study"), findsOneWidget);

        // Tapping dismiss hides the banner cleanly.
        await tester.tap(find.byKey(const Key('dismiss_remote_notice_button')));
        await tester.pumpAndSettle();
        expect(banner, findsNothing);
        expect(find.text("Start today's study"), findsOneWidget);
      },
    );

    testWidgets(
      'missing config or offline read error never blocks normal startup',
      (WidgetTester tester) async {
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-config',
          clock: clock,
        );

        for (final configRepo in [
          _FakeAppConfigRepository(config: null),
          _FakeAppConfigRepository(error: Exception('offline')),
        ]) {
          final progress = StudyProgressController(
            repository: repo,
            clock: clock,
            scheduleMidnightTimer: false,
          );
          final settings = LocalSettingsController(
            reminderService: FakeReminderService(supported: false),
          );
          addTearDown(progress.dispose);
          addTearDown(settings.dispose);

          await tester.pumpWidget(
            buildTestApp(
              progress: progress,
              settings: settings,
              configRepo: configRepo,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('update_required_screen')), findsNothing);
          expect(find.byKey(const Key('blocking_notice_screen')), findsNothing);
          expect(
            find.byKey(const Key('today_remote_notice_banner')),
            findsNothing,
          );
          expect(find.text("Start today's study"), findsOneWidget);
        }
      },
    );
  });

  group('Personal Day 1 for each member', () {
    test('member joining 7 days after startsAt sees Day 1 with nothing to catch up while existing member keeps Day 8 progress', () async {
      // Group starts 1 June; today is 8 June (7 days after startsAt = group day 8).
      final startsAt = DateTime.utc(2026, 5, 31, 22, 0); // 1 Jun 00:00 SAST
      final closesAt = DateTime.utc(2026, 7, 15, 22, 0); // 16 Jul 00:00 SAST
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 8));

      // Existing legacy member (no joinedAt) with 5 completed studies.
      final existingCompletions = [
        DateTime.utc(2026, 6, 1, 7, 0),
        DateTime.utc(2026, 6, 2, 7, 0),
        DateTime.utc(2026, 6, 3, 7, 0),
        DateTime.utc(2026, 6, 4, 7, 0),
        DateTime.utc(2026, 6, 5, 7, 0),
      ];

      final repo = FakeMembershipRepository(
        serverClock: clock,
        groups: {
          'church-1': GroupMetadata(
            id: 'church-1',
            name: 'Cape Town Church',
            startsAt: startsAt,
            closesAt: closesAt,
          ),
        },
        invites: {
          'open-invite': FakeInvite(
            groupId: 'church-1',
            enabled: true,
            expiresAt: DateTime.utc(2026, 7, 1),
          ),
        },
        members: {
          'uid-existing': MemberProgressRecord(
            uid: 'uid-existing',
            groupId: 'church-1',
            joinCode: 'open-invite',
            priorDoneAt: existingCompletions.sublist(0, 4),
            lastDoneAt: existingCompletions.last,
            joinedAt: null,
          ),
        },
      );
      addTearDown(repo.dispose);

      // 1. Late joiner joins on 8 June (7 days after startsAt).
      final lateController = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      addTearDown(lateController.dispose);

      await lateController.loadForUser('uid-late');
      expect(
        await lateController.joinGroupWithCode('church-1.open-invite'),
        isTrue,
      );

      expect(lateController.memberCalendarDay, 1);
      expect(lateController.unlockedCount, 1);
      expect(lateController.nextStudyNumber, 1);
      expect(lateController.catchUpCount, 0);
      expect(lateController.statusForStudy(1), StudyTileStatus.today);
      expect(lateController.statusForStudy(2), StudyTileStatus.locked);
      expect(lateController.statusForStudy(8), StudyTileStatus.locked);
      expect(
        await lateController.markStudyDone(2),
        MarkStudyDoneResult.notAllowed,
      );

      // Complete Day 1 -> caught up for today, streak 1.
      expect(
        await lateController.markStudyDone(1),
        MarkStudyDoneResult.completed,
      );
      expect(lateController.completedCount, 1);
      expect(lateController.streak.currentStreak, 1);
      expect(lateController.journeyState, StudyJourneyState.caughtUp);

      // 2. Existing member without joinedAt stays anchored to group startsAt
      // (Day 8) and keeps all 5 completed studies.
      final existingController = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      addTearDown(existingController.dispose);
      await existingController.loadForUser('uid-existing');

      expect(existingController.memberCalendarDay, 8);
      expect(existingController.completedCount, 5);
      expect(existingController.nextStudyNumber, 6);
      expect(existingController.catchUpCount, 2);
      expect(existingController.statusForStudy(5), StudyTileStatus.done);
      expect(existingController.statusForStudy(6), StudyTileStatus.missed);
      expect(existingController.statusForStudy(8), StudyTileStatus.today);
      expect(existingController.statusForStudy(9), StudyTileStatus.locked);
    });

    test('member joining before startsAt cannot start early, and closesAt still applies', () async {
      final startsAt = DateTime.utc(2026, 6, 9, 22, 0); // 10 Jun 00:00 SAST
      final closesAt = DateTime.utc(2026, 7, 9, 22, 0); // 10 Jul 00:00 SAST
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 5));

      final repo = FakeMembershipRepository(
        serverClock: clock,
        groups: {
          'upcoming-1': GroupMetadata(
            id: 'upcoming-1',
            name: 'Upcoming Group',
            startsAt: startsAt,
            closesAt: closesAt,
          ),
        },
        invites: {
          'early-secret': FakeInvite(
            groupId: 'upcoming-1',
            enabled: true,
            expiresAt: DateTime.utc(2026, 7, 1),
          ),
        },
      );
      addTearDown(repo.dispose);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      addTearDown(controller.dispose);

      await controller.loadForUser('uid-early');
      expect(
        await controller.joinGroupWithCode('upcoming-1.early-secret'),
        isTrue,
      );

      // Before startsAt: cannot start early even though joinedAt is 5 June.
      expect(controller.isBeforeStart, isTrue);
      expect(controller.memberCalendarDay, 0);
      expect(controller.unlockedCount, 0);
      expect(controller.journeyState, StudyJourneyState.beforeStart);

      // On startsAt (10 June): Day 1 unlocks.
      clock.setDate(DateTime.utc(2026, 6, 10));
      controller.refreshForCurrentDate();
      expect(controller.isBeforeStart, isFalse);
      expect(controller.memberCalendarDay, 1);
      expect(controller.nextStudyNumber, 1);

      // On closesAt (10 July): group closes even if studies remain.
      clock.setDate(DateTime.utc(2026, 7, 10));
      controller.refreshForCurrentDate();
      expect(controller.isClosed, isTrue);
      expect(controller.journeyState, StudyJourneyState.closed);
      expect(controller.nextStudyNumber, isNull);
    });

    testWidgets(
      'Today, Progress, and Finish screens show personal Day 1 for a late joiner with zero catch-up',
      (WidgetTester tester) async {
        final startsAt = DateTime.utc(2026, 5, 31, 22, 0); // 1 Jun 00:00 SAST
        final closesAt = DateTime.utc(2026, 7, 15, 22, 0); // 16 Jul 00:00 SAST
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 8)); // 7 days late

        final repo = FakeMembershipRepository(
          serverClock: clock,
          groups: {
            'church-1': GroupMetadata(
              id: 'church-1',
              name: 'Cape Town Church',
              startsAt: startsAt,
              closesAt: closesAt,
            ),
          },
          invites: {
            'open-invite': FakeInvite(
              groupId: 'church-1',
              enabled: true,
              expiresAt: DateTime.utc(2026, 7, 1),
            ),
          },
          members: {
            'uid-late-ui': MemberProgressRecord(
              uid: 'uid-late-ui',
              groupId: 'church-1',
              joinCode: 'open-invite',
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

        await tester.pumpWidget(
          BibleStudyApp(
            studyRepository: studyRepo,
            progressController: progress,
            settingsController: settings,
            authService: FakeAuthService(
              user: const AuthUser(
                uid: 'uid-late-ui',
                displayName: 'Late Reader',
                email: 'late@example.com',
              ),
            ),
            consentRepository: FakeConsentRepository(
              policyVersion: '1.0',
              initialRecords: {
                'uid-late-ui': UserConsentRecord(
                  policyVersion: '1.0',
                  acceptedAt: DateTime.utc(2026, 6, 8),
                ),
              },
            ),
            feedbackRepository: _NoopFeedbackRepository(),
            appConfigRepository: _FakeAppConfigRepository(config: null),
            passageReaderAdapter: EsvPassageReaderAdapter(
              launcher: (_) async => true,
            ),
            onRemoveNativeSplash: () {},
          ),
        );
        await tester.pumpAndSettle();

        // Today shows personal Day 1 of 25 and TODAY'S STUDY (no catch-up).
        expect(
          tester.widget<Text>(find.byKey(const Key('today_day_label'))).data,
          'Day 1 of 25',
        );
        expect(find.text("TODAY'S STUDY"), findsOneWidget);
        expect(find.textContaining('catch up'), findsNothing);

        // Progress shows Day 1 of 25, Tile 1 = Today, Tile 2 = Locked.
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Progress'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Day 1 of 25'), findsWidgets);
        expect(find.text('Ready today'), findsOneWidget);
        expect(find.text('Ready to catch up'), findsNothing);

        // Tapping locked Tile 2 shows personal day unlock snackbar.
        await tester.tap(find.byKey(const Key('study_tile_2')));
        await tester.pumpAndSettle();
        expect(find.text('Day 2 unlocks on day 2.'), findsOneWidget);
      },
    );
  });
}
