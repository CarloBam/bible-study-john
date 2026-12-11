import 'dart:io';

import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/study_screen.dart';
import 'package:bible_study/services/feedback_repository.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'feedback_widget_test.dart';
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

Future<void> _tapContinue(WidgetTester tester) async {
  final soWhatBtn = find.byKey(const Key('so_what_continue_button'));
  final continueBtn = soWhatBtn.evaluate().isNotEmpty
      ? soWhatBtn
      : find.byKey(const Key('study_continue_button'));
  await tester.ensureVisible(continueBtn);
  await tester.pump();
  await tester.tap(continueBtn);
  await tester.pumpAndSettle();
}

void main() {
  late List<Study> studies;

  setUpAll(() async {
    studies = await StudyRepository(bundle: _LocalFileAssetBundle())
        .loadStudies();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<(StudyProgressController, FakeMembershipRepository)>
  makeReadyController({int completedCount = 1}) async {
    final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
    final repo = FakeMembershipRepository.day3Sample(
      uid: 'uid-pace',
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
    await controller.loadForUser('uid-pace');
    return (controller, repo);
  }

  Widget buildStudyHost({
    required Study study,
    required StudyProgressController controller,
    required PassageReaderAdapter adapter,
    required FeedbackRepository feedbackRepository,
    bool disableAnimations = false,
  }) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(412, 915),
          disableAnimations: disableAnimations,
        ),
        child: StudyScreen(
          study: study,
          progressController: controller,
          passageReaderAdapter: adapter,
          feedbackRepository: feedbackRepository,
        ),
      ),
    );
  }

  testWidgets(
    'Unfinished study reveals Pray -> Intro -> Read -> Say -> Mean -> So what -> Done with immediate Continue (never trapped on Read), scrolls on resume, restarts if left halfway, and finishes only on Mark as done',
    (WidgetTester tester) async {
      final (controller, _) = await makeReadyController(completedCount: 1);
      final launchedUris = <Uri>[];
      final adapter = EsvPassageReaderAdapter(
        launcher: (uri) async {
          launchedUris.add(uri);
          return true;
        },
      );
      final feedbackRepo = FakeFeedbackRepository();
      final study2 = studies[1]; // Day 2: The Lamb of God

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open_study_button'),
                  onPressed: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => StudyScreen(
                          study: study2,
                          progressController: controller,
                          passageReaderAdapter: adapter,
                          feedbackRepository: feedbackRepo,
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Study 2'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_study_button')));
      await tester.pumpAndSettle();

      // Step 1: Only Pray is visible; Continue is immediately enabled with no countdown/progress bar.
      expect(find.text('Pray'), findsOneWidget);
      expect(find.text('Intro'), findsNothing);
      expect(find.text('Read'), findsNothing);
      expect(find.text('Read ${study2.passage}'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Ready when you are'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('study_continue_button')),
            )
            .onPressed,
        isNotNull,
      );

      // Step 2: Advance to Intro immediately (Read still hidden).
      await _tapContinue(tester);
      expect(find.text('Pray'), findsOneWidget);
      expect(find.text('Intro'), findsOneWidget);
      expect(find.text('Read'), findsNothing);
      expect(find.text('Read ${study2.passage}'), findsNothing);

      // Step 3: Advance to Read (shows "Today's reading" card and inline return helper).
      await _tapContinue(tester);
      expect(find.text('Read'), findsOneWidget);
      expect(find.text("Today's reading"), findsOneWidget);
      expect(find.text('Read ${study2.passage}'), findsOneWidget);
      expect(find.byKey(const Key('esv_return_helper_text')), findsOneWidget);
      expect(find.text(PassageReaderSection.esvTipMessage), findsOneWidget);
      expect(find.text('What does it say?'), findsNothing);

      // Continue is enabled after Read even BEFORE opening ESV.org (never traps the reader).
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('study_continue_button')),
            )
            .onPressed,
        isNotNull,
      );
      expect(launchedUris, isEmpty);

      // Leave halfway and reopen -> restarts at Pray.
      expect(controller.isCompleted(2), isFalse);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_study_button')));
      await tester.pumpAndSettle();
      expect(find.text('Pray'), findsOneWidget);
      expect(find.text('Intro'), findsNothing);
      expect(find.text('Read'), findsNothing);

      // Walk through all sections in order without needing to open ESV.org first.
      await _tapContinue(tester); // -> Intro
      expect(find.text('Intro'), findsOneWidget);
      expect(find.text('Read'), findsNothing);

      await _tapContinue(tester); // -> Read
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('What does it say?'), findsNothing);

      await _tapContinue(
        tester,
      ); // -> What does it say? (without opening ESV.org!)
      expect(find.text('What does it say?'), findsOneWidget);
      expect(launchedUris, isEmpty);

      await _tapContinue(tester); // -> What does it mean?
      expect(find.text('What does it mean?'), findsOneWidget);
      expect(find.text('So what?'), findsNothing);

      // Scroll back to Read and tap ESV.org -> opens directly with no modal dialog.
      final studyScrollView = tester.widget<SingleChildScrollView>(
        find.byKey(const PageStorageKey<String>('study_scroll_2')),
      );
      final scrollController = studyScrollView.controller!;
      scrollController.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Read ${study2.passage}'));
      await tester.tap(find.text('Read ${study2.passage}'));
      await tester.pumpAndSettle();
      expect(launchedUris.length, 1);

      // When the reading window closes and the app resumes (inactive -> resumed),
      // StudyScreen scrolls to the newest visible section ("What does it mean?").
      final offsetBeforeResume = scrollController.offset;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(scrollController.offset, greaterThan(offsetBeforeResume));

      await _tapContinue(tester); // -> So what? (first question only at first)
      expect(find.text('So what?'), findsOneWidget);
      expect(find.text(study2.soWhat[0]), findsOneWidget);
      expect(find.text(study2.soWhat[1]), findsNothing);
      expect(find.byKey(const Key('so_what_continue_button')), findsOneWidget);
      expect(find.byKey(const Key('mark_as_done_button')), findsNothing);

      await _tapContinue(tester); // -> reveals second So what? question
      expect(find.text(study2.soWhat[1]), findsOneWidget);
      expect(find.byKey(const Key('so_what_continue_button')), findsNothing);
      expect(find.byKey(const Key('mark_as_done_button')), findsNothing);

      await _tapContinue(tester); // -> Mark as done
      expect(find.byKey(const Key('study_continue_button')), findsNothing);
      final markDoneBtn = find.byKey(const Key('mark_as_done_button'));
      await tester.scrollUntilVisible(markDoneBtn, 300);
      await tester.ensureVisible(markDoneBtn);
      await tester.pump();
      expect(tester.widget<FilledButton>(markDoneBtn).onPressed, isNotNull);
      expect(controller.isCompleted(2), isFalse);

      await tester.tap(markDoneBtn);
      await tester.pumpAndSettle();
      expect(controller.isCompleted(2), isTrue);
    },
  );

  testWidgets(
    'Reduce motion skips fade animation (shows instantly) while keeping the immediate Continue step',
    (WidgetTester tester) async {
      final (controller, _) = await makeReadyController(completedCount: 1);

      // 1. With animations enabled: newly revealed section uses FadeTransition.
      await tester.pumpWidget(
        buildStudyHost(
          study: studies[1],
          controller: controller,
          adapter: EsvPassageReaderAdapter(launcher: (_) async => true),
          feedbackRepository: FakeFeedbackRepository(),
          disableAnimations: false,
        ),
      );
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('study_section_pray')),
          matching: find.byType(FadeTransition),
        ),
        findsOneWidget,
      );

      // 2. With system reduce motion / remove animations ON: no FadeTransition,
      // sections appear immediately on tapping Continue (Intro then Read).
      await tester.pumpWidget(
        buildStudyHost(
          study: studies[1],
          controller: controller,
          adapter: EsvPassageReaderAdapter(launcher: (_) async => true),
          feedbackRepository: FakeFeedbackRepository(),
          disableAnimations: true,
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
      final continueFinder = find.byKey(const Key('study_continue_button'));
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNotNull);

      await tester.tap(continueFinder);
      await tester.pump();
      expect(find.text('Intro'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('study_section_intro')),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );

      await tester.pump(const Duration(milliseconds: 260));
      await tester.ensureVisible(continueFinder);
      await tester.tap(continueFinder);
      await tester.pump();
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Read ${studies[1].passage}'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('study_section_read')),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Already-completed study shows every section at once with no pacing or Continue button',
    (WidgetTester tester) async {
      final (controller, _) = await makeReadyController(completedCount: 1);
      final study1 = studies[0]; // Day 1 already completed

      await tester.pumpWidget(
        buildStudyHost(
          study: study1,
          controller: controller,
          adapter: EsvPassageReaderAdapter(launcher: (_) async => true),
          feedbackRepository: FakeFeedbackRepository(),
        ),
      );
      await tester.pump();

      expect(find.text('Completed, reading again'), findsOneWidget);
      expect(find.text('Pray'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Read ${study1.passage}'), findsOneWidget);
      expect(find.text('Intro'), findsOneWidget);
      expect(find.text('What does it say?'), findsOneWidget);
      expect(find.text('What does it mean?'), findsOneWidget);
      expect(find.text('So what?'), findsOneWidget);
      expect(find.text(study1.soWhat[0]), findsOneWidget);
      expect(find.text(study1.soWhat[1]), findsOneWidget);
      expect(find.text('Study completed'), findsOneWidget);

      expect(find.byKey(const Key('study_continue_button')), findsNothing);
      expect(find.byKey(const Key('mark_as_done_button')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('study_section_pray')),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Mark as done queues offline on network error and shows generic error SnackBar on permission-denied',
    (WidgetTester tester) async {
      final (controller, repo) = await makeReadyController(completedCount: 1);
      final feedbackRepo = FakeFeedbackRepository();
      final adapter = EsvPassageReaderAdapter(launcher: (_) async => true);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    key: const Key('open_study_error_test'),
                    onPressed: () {
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => StudyScreen(
                            study: studies[1],
                            progressController: controller,
                            passageReaderAdapter: adapter,
                            feedbackRepository: feedbackRepo,
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Study 2'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_study_error_test')));
      await tester.pumpAndSettle();

      for (var i = 0; i < 7; i++) {
        await _tapContinue(tester);
      }

      final markDoneBtn = find.byKey(const Key('mark_as_done_button'));
      await tester.scrollUntilVisible(markDoneBtn, 300);
      await tester.ensureVisible(markDoneBtn);
      await tester.pump();

      // 1. Non-network error (permission-denied) -> unchanged generic feedback SnackBar; stays incomplete.
      repo.completeError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      );
      await tester.tap(markDoneBtn);
      await tester.pumpAndSettle();
      expect(
        find.text(
          "Couldn't save this study. Please try again later, or send feedback from Settings.",
        ),
        findsOneWidget,
      );
      expect(controller.isCompleted(2), isFalse);
      expect(controller.pendingCompletions, isEmpty);

      // 2. Network error (unavailable) -> queues locally, pops, and shows offline SnackBar.
      repo.completeError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'The service is currently unavailable.',
      );
      await tester.tap(markDoneBtn);
      await tester.pumpAndSettle();
      expect(
        find.text("Saved on this phone. It will sync when you're back online."),
        findsOneWidget,
      );
      expect(controller.isCompleted(2), isTrue);
      expect(controller.pendingCompletions.map((p) => p.studyNumber), [2]);

      // Dispose before FakeAsync checks pending periodic sync timers.
      await controller.clearForSignOut();
    },
  );

  testWidgets(
    'StudyScreen pins Continue and Mark as done in bottom SafeArea bar, keeps Report a problem in scroll content, and auto-scrolls on Continue',
    (WidgetTester tester) async {
      // Use a compact phone viewport so sections overflow vertically and scroll is measurable.
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final (controller, _) = await makeReadyController(completedCount: 1);
      final study2 = studies[1];

      await tester.pumpWidget(
        buildStudyHost(
          study: study2,
          controller: controller,
          adapter: EsvPassageReaderAdapter(launcher: (_) async => true),
          feedbackRepository: FakeFeedbackRepository(),
        ),
      );
      await tester.pumpAndSettle();

      final barFinder = find.byKey(const Key('study_bottom_action_bar'));
      final continueFinder = find.byKey(const Key('study_continue_button'));
      final reportFinder = find.byKey(const Key('study_report_problem_button'));
      final scrollFinder = find.byKey(
        const PageStorageKey<String>('study_scroll_2'),
      );

      // Pinned bar sits inside SafeArea at bottom, outside the SingleChildScrollView.
      expect(barFinder, findsOneWidget);
      expect(
        find.descendant(of: barFinder, matching: continueFinder),
        findsOneWidget,
      );
      expect(
        find.descendant(of: scrollFinder, matching: continueFinder),
        findsNothing,
      );
      expect(
        find.descendant(of: barFinder, matching: reportFinder),
        findsNothing,
      );
      expect(
        find.descendant(of: scrollFinder, matching: reportFinder),
        findsOneWidget,
      );

      // Button spans full width (minus horizontal padding) without needing to scroll.
      expect(tester.getSize(continueFinder).width, greaterThanOrEqualTo(300));
      final scrollController = tester
          .widget<SingleChildScrollView>(scrollFinder)
          .controller!;
      expect(scrollController.offset, 0);

      // Tapping Continue without scrolling reveals each section and scrolls down automatically.
      for (var i = 0; i < 5; i++) {
        await tester.tap(continueFinder);
        await tester.pumpAndSettle();
      }
      expect(find.text('So what?'), findsOneWidget);
      expect(scrollController.offset, greaterThan(0));

      // Reveal second So what? question via pinned bottom Continue (full width,
      // inside bar, not in scroll view), then final bottom Continue switches
      // pinned button to Mark as done.
      final soWhatContinue = find.byKey(const Key('so_what_continue_button'));
      expect(
        find.descendant(of: barFinder, matching: soWhatContinue),
        findsOneWidget,
      );
      expect(
        find.descendant(of: scrollFinder, matching: soWhatContinue),
        findsNothing,
      );
      expect(tester.getSize(soWhatContinue).width, greaterThanOrEqualTo(300));
      await tester.tap(soWhatContinue);
      await tester.pumpAndSettle();

      await tester.tap(continueFinder);
      await tester.pumpAndSettle();
      expect(continueFinder, findsNothing);
      expect(
        find.descendant(
          of: barFinder,
          matching: find.byKey(const Key('mark_as_done_button')),
        ),
        findsOneWidget,
      );

      // Also verify reduce-motion auto-scrolls immediately without throwing.
      await tester.pumpWidget(
        buildStudyHost(
          study: study2,
          controller: controller,
          adapter: EsvPassageReaderAdapter(launcher: (_) async => true),
          feedbackRepository: FakeFeedbackRepository(),
          disableAnimations: true,
        ),
      );
      await tester.pump();
      // Completed study has no pinned bottom action bar.
      await tester.pumpWidget(
        buildStudyHost(
          study: studies[0],
          controller: controller,
          adapter: EsvPassageReaderAdapter(launcher: (_) async => true),
          feedbackRepository: FakeFeedbackRepository(),
        ),
      );
      await tester.pump();
      expect(barFinder, findsNothing);
    },
  );
}
