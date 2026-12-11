import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/progress_screen.dart';
import 'package:bible_study/screens/today_screen.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:bible_study/widgets/skeleton_placeholders.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_consent_test.dart';
import 'local_settings_test.dart';
import 'study_progress_test.dart';

/// Deterministic [AssetBundle] backed by the real `assets/studies/john_studies.json`
/// file so widget tests exercise actual study wording without wall-clock flakiness.
class _LocalFileAssetBundle extends CachingAssetBundle {
  _LocalFileAssetBundle()
    : _json = File(StudyRepository.defaultAssetPath).readAsStringSync();

  final String _json;

  @override
  Future<ByteData> load(String key) async {
    throw UnimplementedError('Unused in study loader tests: $key');
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    if (key == StudyRepository.defaultAssetPath) {
      return _json;
    }
    throw FlutterError('Unexpected asset key: $key');
  }
}

void main() {
  final testRepository = StudyRepository(bundle: _LocalFileAssetBundle());

  setUp(() {
    SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});
  });

  LocalSettingsController makeSettingsController() {
    final settings = LocalSettingsController(
      reminderService: FakeReminderService(supported: false),
    );
    addTearDown(settings.dispose);
    return settings;
  }

  FakeAuthService makeSignedInAuth() {
    return FakeAuthService(
      user: const AuthUser(
        uid: 'test-uid',
        displayName: 'Test Reader',
        email: 'reader@example.com',
      ),
    );
  }

  FakeConsentRepository makeAcceptedConsentRepo() {
    return FakeConsentRepository(
      policyVersion: '1.0',
      initialRecords: {
        'test-uid': UserConsentRecord(
          policyVersion: '1.0',
          acceptedAt: DateTime.utc(2026, 6, 1),
        ),
      },
    );
  }

  StudyProgressController makeDay3Progress({
    int completedCount = 1,
    DateTime? clockDate,
  }) {
    final clock = FixedStudyClock(clockDate ?? DateTime.utc(2026, 6, 3));
    final repo = FakeMembershipRepository.day3Sample(
      uid: 'test-uid',
      completedCount: completedCount,
      clock: clock,
    );
    addTearDown(repo.dispose);
    final connectivity = FakeConnectivityMonitor();
    addTearDown(connectivity.dispose);
    final controller = StudyProgressController(
      repository: repo,
      clock: clock,
      connectivityMonitor: connectivity,
      scheduleMidnightTimer: false,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  testWidgets('Loads john_studies.json through default rootBundle asset', (
    WidgetTester tester,
  ) async {
    final studies = await tester.runAsync(
      () => const StudyRepository().loadStudies(),
    );
    expect(studies, isNotNull);
    expect(studies!.length, 25);
  });

  testWidgets(
    'Today, Study section order, ESV launch/retry, and Mark as done flow',
    (WidgetTester tester) async {
      final launchedUris = <Uri>[];
      var shouldSucceed = false;

      final adapter = EsvPassageReaderAdapter(
        launcher: (uri) async {
          launchedUris.add(uri);
          return shouldSucceed;
        },
      );
      final controller = makeDay3Progress();

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: controller,
          settingsController: makeSettingsController(),
          authService: makeSignedInAuth(),
          consentRepository: makeAcceptedConsentRepo(),
          passageReaderAdapter: adapter,
        ),
      );
      await tester.pumpAndSettle();

      // Today distinguishes group day 3 from next study (Day 2).
      expect(find.text('Day 3 of 25'), findsOneWidget);
      expect(find.text('Day 2 of 25'), findsOneWidget);
      expect(find.text('The Lamb of God'), findsOneWidget);
      expect(find.text('John 1:29–34'), findsOneWidget);
      expect(
        find.text('What do you think it costs to forgive someone?'),
        findsOneWidget,
      );
      expect(find.text("Start today's study"), findsOneWidget);

      // Verify primary button meets >= 48dp touch target.
      final startSize = tester.getSize(
        find.byKey(const Key('start_today_study_button')),
      );
      expect(startSize.height, greaterThanOrEqualTo(48));

      // Open Study 2.
      await tester.tap(find.byKey(const Key('start_today_study_button')));
      await tester.pumpAndSettle();

      // Verify zero written answer inputs.
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(EditableText), findsNothing);

      // Walk through the guided-pace Continue steps (including the in-card
      // So what? Continue) so all sections and Mark as done are revealed.
      Future<void> revealAllGuidedSteps() async {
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

      await revealAllGuidedSteps();

      // Verify exact Study section order:
      // Pray -> Intro -> Read -> What does it say? -> What does it mean?
      // -> So what? (both questions) -> Mark as done.
      final prayY = tester.getTopLeft(find.text('Pray')).dy;
      final introY = tester.getTopLeft(find.text('Intro')).dy;
      final readY = tester.getTopLeft(find.text('Read')).dy;
      final todaysReadingY = tester
          .getTopLeft(find.byKey(const Key('todays_reading_card')))
          .dy;
      final esvButtonY = tester.getTopLeft(find.text('Read John 1:29–34')).dy;
      final sayY = tester.getTopLeft(find.text('What does it say?')).dy;
      final meanY = tester.getTopLeft(find.text('What does it mean?')).dy;
      final soWhatY = tester.getTopLeft(find.text('So what?')).dy;
      final soWhat1Y = tester
          .getTopLeft(find.text('What does this show us about why Jesus came?'))
          .dy;
      final soWhat2Y = tester
          .getTopLeft(find.text('What should you do with your own sin?'))
          .dy;

      expect(prayY, lessThan(introY));
      expect(introY, lessThan(readY));
      expect(readY, lessThan(todaysReadingY));
      expect(todaysReadingY, lessThan(esvButtonY));
      expect(esvButtonY, lessThan(sayY));
      expect(sayY, lessThan(meanY));
      expect(meanY, lessThan(soWhatY));
      expect(soWhatY, lessThan(soWhat1Y));
      expect(soWhat1Y, lessThan(soWhat2Y));

      // Verify reading text size >= minimum reading size.
      final introWidget = tester.widget<Text>(
        find.text('What do you think it costs to forgive someone?'),
      );
      expect(
        introWidget.style?.fontSize,
        greaterThanOrEqualTo(AppTheme.readingFontSize),
      );

      // Inline return helper is shown under "Read John 1:29–34" on first opens.
      expect(find.byKey(const Key('esv_return_helper_text')), findsOneWidget);

      // First ESV launch fails -> inline error + Retry shown (no blocking dialog).
      await tester.scrollUntilVisible(find.text('Read John 1:29–34'), -300);
      await tester.ensureVisible(find.text('Read John 1:29–34'));
      await tester.tap(find.text('Read John 1:29–34'));
      await tester.pumpAndSettle();

      expect(launchedUris, [Uri.parse('https://www.esv.org/John+1:29-34/')]);
      expect(find.text('Retry'), findsOneWidget);

      // Retry succeeds immediately and clears error.
      shouldSucceed = true;
      await tester.ensureVisible(find.text('Retry'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(launchedUris.length, 2);
      expect(find.text('Retry'), findsNothing);

      // Scroll to Mark as done and verify it sits below both So what? questions.
      final markDoneFinder = find.byKey(const Key('mark_as_done_button'));
      await tester.scrollUntilVisible(markDoneFinder, 300);
      await tester.pumpAndSettle();

      final markDoneY = tester.getTopLeft(markDoneFinder).dy;
      expect(
        markDoneY,
        greaterThan(tester.getTopLeft(find.text('So what?')).dy),
      );
      expect(tester.getSize(markDoneFinder).height, greaterThanOrEqualTo(48));

      // Mark Day 2 done -> returns to Today, which advances to Day 3.
      await tester.tap(markDoneFinder);
      await tester.pumpAndSettle();
      // Close the calm finish screen.
      expect(find.byKey(const Key('finish_title')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('finish_done_button')));
      await tester.tap(find.byKey(const Key('finish_done_button')));
      await tester.pumpAndSettle();

      expect(find.text('Day 3 of 25'), findsWidgets);
      expect(find.text('Come and See'), findsOneWidget);
      expect(find.text('John 1:35–51'), findsOneWidget);

      // Complete Day 3 -> Today enters caught-up state.
      await tester.ensureVisible(
        find.byKey(const Key('start_today_study_button')),
      );
      await tester.tap(find.byKey(const Key('start_today_study_button')));
      await tester.pumpAndSettle();
      await revealAllGuidedSteps();
      await tester.scrollUntilVisible(markDoneFinder, 300);
      await tester.pumpAndSettle();
      await tester.tap(markDoneFinder);
      await tester.pumpAndSettle();
      // Close the calm finish screen.
      expect(find.byKey(const Key('finish_title')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('finish_done_button')));
      await tester.tap(find.byKey(const Key('finish_done_button')));
      await tester.pumpAndSettle();

      expect(find.text('All caught up for today'), findsOneWidget);
    },
  );

  testWidgets(
    'Progress shows 25 labelled tiles, reread, order check, and Back',
    (WidgetTester tester) async {
      final controller = makeDay3Progress();

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: controller,
          settingsController: makeSettingsController(),
          authService: makeSignedInAuth(),
          consentRepository: makeAcceptedConsentRepo(),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Progress tab.
      await tester.tap(find.text('Progress'));
      await tester.pumpAndSettle();

      // Verify all 25 tiles exist and first 4 tile states are labelled.
      expect(find.byKey(const Key('study_tile_1')), findsOneWidget);
      expect(find.byKey(const Key('study_tile_2')), findsOneWidget);
      expect(find.byKey(const Key('study_tile_3')), findsOneWidget);
      expect(find.byKey(const Key('study_tile_4')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('study_tile_25')),
        400,
      );
      expect(find.byKey(const Key('study_tile_25')), findsOneWidget);

      // Scroll back to top of Progress.
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, 4000),
      );
      await tester.pumpAndSettle();

      expect(find.text('Done'), findsOneWidget);
      expect(find.text('Missed'), findsOneWidget);
      expect(find.text('Today'), findsWidgets);
      expect(find.text('Locked'), findsWidgets);

      // Tapping Study 3 while Study 2 is incomplete enforces order.
      await tester.ensureVisible(find.byKey(const Key('study_tile_3')));
      await tester.tap(find.byKey(const Key('study_tile_3')));
      await tester.pumpAndSettle();
      expect(find.text('Finish Day 2 first to stay in order.'), findsOneWidget);

      // Tapping Study 1 opens reread mode without Mark as done button.
      await tester.ensureVisible(find.byKey(const Key('study_tile_1')));
      await tester.tap(find.byKey(const Key('study_tile_1')));
      await tester.pumpAndSettle();
      expect(find.text('The Word Became a Man'), findsOneWidget);
      expect(find.text('Completed, reading again'), findsOneWidget);
      expect(find.byKey(const Key('mark_as_done_button')), findsNothing);

      // Back button returns cleanly to Progress tab.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('All 25 studies'), findsOneWidget);

      // Settings shows source credit.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      final creditFinder = find.text(
        'Study questions provided for your church group, used with permission.',
      );
      await tester.scrollUntilVisible(creditFinder, 300);
      expect(creditFinder, findsOneWidget);
    },
  );

  testWidgets('Renders beforeStart, complete, and closed states on Today', (
    WidgetTester tester,
  ) async {
    final beforeStart = makeDay3Progress(
      completedCount: 0,
      clockDate: DateTime.utc(2026, 5, 28),
    );
    await tester.pumpWidget(
      BibleStudyApp(
        studyRepository: testRepository,
        progressController: beforeStart,
        settingsController: makeSettingsController(),
        authService: makeSignedInAuth(),
        consentRepository: makeAcceptedConsentRepo(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Study starts soon'), findsOneWidget);

    final complete = makeDay3Progress(
      completedCount: 25,
      clockDate: DateTime.utc(2026, 6, 25),
    );
    await tester.pumpWidget(
      BibleStudyApp(
        key: UniqueKey(),
        studyRepository: testRepository,
        progressController: complete,
        settingsController: makeSettingsController(),
        authService: makeSignedInAuth(),
        consentRepository: makeAcceptedConsentRepo(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('All 25 studies completed'), findsOneWidget);

    final closed = makeDay3Progress(
      completedCount: 12,
      clockDate: DateTime.utc(2026, 7, 20),
    );
    await tester.pumpWidget(
      BibleStudyApp(
        key: UniqueKey(),
        studyRepository: testRepository,
        progressController: closed,
        settingsController: makeSettingsController(),
        authService: makeSignedInAuth(),
        consentRepository: makeAcceptedConsentRepo(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Study group closed'), findsOneWidget);
  });

  testWidgets('Handles 200% text scaling on a small handset without overflow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = makeDay3Progress();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 568),
          textScaler: TextScaler.linear(2.0),
        ),
        child: BibleStudyApp(
          studyRepository: testRepository,
          progressController: controller,
          settingsController: makeSettingsController(),
          authService: makeSignedInAuth(),
          consentRepository: makeAcceptedConsentRepo(),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Navigate to Study screen at 200% scale.
    await tester.scrollUntilVisible(
      find.byKey(const Key('start_today_study_button')),
      200,
    );
    await tester.tap(find.byKey(const Key('start_today_study_button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // Navigate to Progress at 200% scale.
    await tester.tap(find.text('Progress'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Navigate to Settings at 200% scale.
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'SplashFadeOverlay removes native splash after first frame, fades out over 500ms, and removes immediately when reduce motion is on',
    (WidgetTester tester) async {
      // 1. Animations enabled: overlay renders #FBF1D3 + 288x288 icon, removes
      // native splash on first frame, and fades out over 500 ms ease-out.
      var nativeSplashRemovedCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: SplashFadeOverlay(
            onRemoveNativeSplash: () => nativeSplashRemovedCalls++,
            child: const Scaffold(body: Center(child: Text('First screen'))),
          ),
        ),
      );

      expect(nativeSplashRemovedCalls, 1);
      final overlayBox = tester.widget<ColoredBox>(
        find.byKey(const Key('splash_fade_overlay')),
      );
      expect(overlayBox.color, const Color(0xFFFBF1D3));
      final icon = tester.widget<Image>(
        find.byKey(const Key('splash_fade_icon')),
      );
      expect(icon.width, 288.0);
      expect(icon.height, 288.0);

      // Start the animation ticker on the next frame, then advance 250 ms mid-fade.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final fadeWidget = tester.widget<FadeTransition>(
        find.byKey(const Key('splash_fade_transition')),
      );
      expect(fadeWidget.opacity.value, greaterThan(0.0));
      expect(fadeWidget.opacity.value, lessThan(1.0));

      // After 500 ms: overlay is completely removed from the widget tree.
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('splash_fade_overlay')), findsNothing);
      expect(find.text('First screen'), findsOneWidget);

      // 2. Reduce motion / disable animations ON: removes immediately with no fade.
      var reduceMotionRemovedCalls = 0;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(412, 915),
            disableAnimations: true,
          ),
          child: MaterialApp(
            home: SplashFadeOverlay(
              onRemoveNativeSplash: () => reduceMotionRemovedCalls++,
              child: const Scaffold(
                body: Center(child: Text('Instant screen')),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(reduceMotionRemovedCalls, 1);
      expect(find.byKey(const Key('splash_fade_overlay')), findsNothing);
      expect(find.text('Instant screen'), findsOneWidget);
    },
  );

  testWidgets(
    'Today group name chip truncates very long group names to 1 line with ellipsis without overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const longGroupName =
          'Cape Town Southern Suburbs Evening Gospel of John Community Bible Study Group 2026';
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'test-uid',
        completedCount: 1,
        clock: clock,
      );
      final existingGroup = repo.groups['pilot-1']!;
      repo.groups['pilot-1'] = GroupMetadata(
        id: existingGroup.id,
        name: longGroupName,
        startsAt: existingGroup.startsAt,
        closesAt: existingGroup.closesAt,
        enabled: true,
      );
      final connectivity = FakeConnectivityMonitor();
      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
      );
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: testRepository,
          progressController: controller,
          settingsController: makeSettingsController(),
          authService: makeSignedInAuth(),
          consentRepository: makeAcceptedConsentRepo(),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final chipText = tester.widget<Text>(
        find.byKey(const Key('today_group_name_text')),
      );
      expect(chipText.data, longGroupName);
      expect(chipText.maxLines, 1);
      expect(chipText.overflow, TextOverflow.ellipsis);
    },
  );

  testWidgets(
    'Today and Progress show themed skeleton placeholders while loading and skip shimmer when reduce motion is on',
    (WidgetTester tester) async {
      final studies = await testRepository.loadStudies();
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-skeleton',
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor();
      final loadingController = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
      );
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(loadingController.dispose);

      // 1. Today skeleton with shimmer enabled (animations ON): renders TodayLoadingSkeleton, no spinner.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: TodayScreen(
              studies: studies,
              progressController: loadingController,
              onOpenStudy: (_) {},
              onOpenProgress: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('today_loading_skeleton')), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(tester.binding.hasScheduledFrame, isTrue);

      // 2. Today skeleton with reduce motion ON: skips shimmer so pumpAndSettle completes cleanly.
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(412, 915),
            disableAnimations: true,
          ),
          child: MaterialApp(
            theme: AppTheme.light(colorTheme: AppColorTheme.shepherdsNavy),
            home: Scaffold(
              body: TodayScreen(
                studies: studies,
                progressController: loadingController,
                onOpenStudy: (_) {},
                onOpenProgress: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('today_loading_skeleton')), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      // 3. Progress skeleton with shimmer enabled, then with reduce motion ON.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ProgressScreen(
              studies: studies,
              progressController: loadingController,
              onOpenStudy: (_) {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.byKey(const Key('progress_loading_skeleton')),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(SkeletonBox), findsWidgets);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            disableAnimations: true,
          ),
          child: MaterialApp(
            theme: AppTheme.light(colorTheme: AppColorTheme.shepherdsNavy),
            home: Scaffold(
              body: ProgressScreen(
                studies: studies,
                progressController: loadingController,
                onOpenStudy: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('progress_loading_skeleton')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Welcome back card is hidden under 3 days, shown after 3+ days away at top of Today, and disappears after tapping Continue or finishing a study',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});

      // 1. Last completion was 2 days ago (June 1 -> June 3) -> hidden.
      final clock2Days = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo2Days = FakeMembershipRepository.day3Sample(
        uid: 'uid-wb-2',
        completedCount: 1,
        clock: clock2Days,
      );
      final progress2Days = StudyProgressController(
        repository: repo2Days,
        clock: clock2Days,
        scheduleMidnightTimer: false,
      );
      addTearDown(repo2Days.dispose);
      addTearDown(progress2Days.dispose);
      await progress2Days.loadForUser('uid-wb-2');

      final studies = await testRepository.loadStudies();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: TodayScreen(
              studies: studies,
              progressController: progress2Days,
              onOpenStudy: (_) {},
              onOpenProgress: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('today_welcome_back_card')), findsNothing);

      // 2. Last completion was 3 days ago (June 1 -> June 4) -> shown at top of Today!
      final clock3Days = FixedStudyClock(DateTime.utc(2026, 6, 4));
      final repo3Days = FakeMembershipRepository.day3Sample(
        uid: 'uid-wb-3',
        completedCount: 1,
        clock: clock3Days,
      );
      final progress3Days = StudyProgressController(
        repository: repo3Days,
        clock: clock3Days,
        scheduleMidnightTimer: false,
      );
      addTearDown(repo3Days.dispose);
      addTearDown(progress3Days.dispose);
      await progress3Days.loadForUser('uid-wb-3');

      Study? openedStudy;
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.light(),
          home: Scaffold(
            body: TodayScreen(
              studies: studies,
              progressController: progress3Days,
              onOpenStudy: (s) => openedStudy = s,
              onOpenProgress: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final wbCard = find.byKey(const Key('today_welcome_back_card'));
      expect(wbCard, findsOneWidget);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(
        find.text(
          'Grace covers the days you missed. Pick up where you left off.',
        ),
        findsOneWidget,
      );
      expect(find.text('Continue with Day 2'), findsOneWidget);

      // Appears above the main active study card.
      final wbBottom = tester.getBottomLeft(wbCard).dy;
      final startBtnTop = tester
          .getTopLeft(find.byKey(const Key('start_today_study_button')))
          .dy;
      expect(wbBottom, lessThan(startBtnTop));

      // Tapping "Continue with Day 2" opens Day 2 and dismisses the card for this return.
      await tester.tap(find.byKey(const Key('today_welcome_back_button')));
      await tester.pumpAndSettle();
      expect(openedStudy?.study, 2);
      expect(wbCard, findsNothing);

      // 3. Finishing a study also clears the card without tapping its button.
      final repoFinish = FakeMembershipRepository.day3Sample(
        uid: 'uid-wb-finish',
        completedCount: 1,
        clock: clock3Days,
      );
      final connectivityFinish = FakeConnectivityMonitor(initialOnline: true);
      final progressFinish = StudyProgressController(
        repository: repoFinish,
        clock: clock3Days,
        connectivityMonitor: connectivityFinish,
        scheduleMidnightTimer: false,
      );
      addTearDown(repoFinish.dispose);
      addTearDown(connectivityFinish.dispose);
      addTearDown(progressFinish.dispose);
      await progressFinish.loadForUser('uid-wb-finish');
      expect(progressFinish.showWelcomeBackCard, isTrue);

      await progressFinish.markStudyDone(2);
      expect(progressFinish.showWelcomeBackCard, isFalse);
    },
  );
}
