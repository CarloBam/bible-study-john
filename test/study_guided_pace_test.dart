import 'dart:io';

import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/study_screen.dart';
import 'package:bible_study/services/feedback_repository.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

Future<void> _waitAndTapContinue(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: StudyScreen.paceDelaySeconds));
  await tester.pump();
  final continueBtn = find.byKey(const Key('study_continue_button'));
  await tester.scrollUntilVisible(continueBtn, 300);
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

  Future<(StudyProgressController, FakeMembershipRepository)>
  makeReadyController({int completedCount = 1}) async {
    final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
    final repo = FakeMembershipRepository.day3Sample(
      uid: 'uid-pace',
      completedCount: completedCount,
      clock: clock,
    );
    addTearDown(repo.dispose);
    final controller = StudyProgressController(
      repository: repo,
      clock: clock,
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
    'Unfinished study reveals one section at a time in order, keeps ESV unlocked, restarts from beginning if left halfway, and completes only on Mark as done',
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

      // Launch inside a tiny Navigator shell so we can leave halfway and reopen.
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

      // Step 1: Only Pray is visible.
      expect(find.text('Pray'), findsOneWidget);
      expect(find.text('Read'), findsNothing);
      expect(find.text('Read on ESV.org'), findsNothing);
      expect(find.text('Intro'), findsNothing);
      expect(find.text('What does it say?'), findsNothing);
      expect(find.text('What does it mean?'), findsNothing);
      expect(find.text('So what?'), findsNothing);
      expect(find.byKey(const Key('mark_as_done_button')), findsNothing);

      // Step 2: Advance to Read.
      await _waitAndTapContinue(tester);
      expect(find.text('Pray'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Read on ESV.org'), findsOneWidget);
      expect(find.text('Intro'), findsNothing);

      // ESV link works immediately even while Continue is counting down!
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('study_continue_button')),
            )
            .onPressed,
        isNull,
      );
      await tester.ensureVisible(find.text('Read on ESV.org'));
      await tester.tap(find.text('Read on ESV.org'));
      await tester.pump();
      expect(launchedUris.length, 1);

      // Step 3: Advance to Intro, then leave halfway!
      await _waitAndTapContinue(tester);
      expect(find.text('Intro'), findsOneWidget);
      expect(find.text('What does it say?'), findsNothing);
      expect(controller.isCompleted(2), isFalse);

      // Leave halfway and reopen Study 2 -> must restart from Pray (step 1).
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(controller.isCompleted(2), isFalse);

      await tester.tap(find.byKey(const Key('open_study_button')));
      await tester.pumpAndSettle();
      expect(find.text('Pray'), findsOneWidget);
      expect(find.text('Read'), findsNothing);
      expect(find.text('Intro'), findsNothing);

      // Complete all 6 Continue steps in exact order.
      await _waitAndTapContinue(tester); // -> Read
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Intro'), findsNothing);

      await _waitAndTapContinue(tester); // -> Intro
      expect(find.text('Intro'), findsOneWidget);
      expect(find.text('What does it say?'), findsNothing);

      await _waitAndTapContinue(tester); // -> What does it say?
      expect(find.text('What does it say?'), findsOneWidget);
      expect(find.text('What does it mean?'), findsNothing);

      await _waitAndTapContinue(tester); // -> What does it mean?
      expect(find.text('What does it mean?'), findsOneWidget);
      expect(find.text('So what?'), findsNothing);

      // ESV link is still unlocked on later steps.
      await tester.scrollUntilVisible(find.text('Read on ESV.org'), -300);
      await tester.ensureVisible(find.text('Read on ESV.org'));
      await tester.tap(find.text('Read on ESV.org'));
      await tester.pump();
      expect(launchedUris.length, 2);

      await _waitAndTapContinue(tester); // -> So what? (both questions)
      expect(find.text('So what?'), findsOneWidget);
      expect(find.text(study2.soWhat[0]), findsOneWidget);
      expect(find.text(study2.soWhat[1]), findsOneWidget);
      expect(find.byKey(const Key('mark_as_done_button')), findsNothing);
      expect(controller.isCompleted(2), isFalse);

      await _waitAndTapContinue(tester); // -> Mark as done
      expect(find.byKey(const Key('study_continue_button')), findsNothing);
      final markDoneBtn = find.byKey(const Key('mark_as_done_button'));
      await tester.scrollUntilVisible(markDoneBtn, 300);
      await tester.ensureVisible(markDoneBtn);
      await tester.pump();
      expect(tester.widget<FilledButton>(markDoneBtn).onPressed, isNotNull);
      expect(controller.isCompleted(2), isFalse);

      // Tapping Mark as done completes the study.
      await tester.tap(markDoneBtn);
      await tester.pumpAndSettle();
      expect(controller.isCompleted(2), isTrue);
    },
  );

  testWidgets(
    'Continue button stays disabled until exactly 8 seconds and shows countdown progress hint',
    (WidgetTester tester) async {
      final (controller, _) = await makeReadyController(completedCount: 1);
      await tester.pumpWidget(
        buildStudyHost(
          study: studies[1],
          controller: controller,
          adapter: EsvPassageReaderAdapter(launcher: (_) async => true),
          feedbackRepository: FakeFeedbackRepository(),
        ),
      );
      await tester.pump();

      final continueFinder = find.byKey(const Key('study_continue_button'));
      final hintFinder = find.byKey(const Key('study_pace_hint'));
      final progressFinder = find.byKey(const Key('study_pace_progress'));

      // t = 0s: disabled, shows 8s countdown.
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNull);
      expect(tester.widget<Text>(hintFinder).data, 'Continue available in 8s');
      expect(
        tester.widget<LinearProgressIndicator>(progressFinder).value,
        closeTo(0.0, 0.01),
      );

      // t = 4s: still disabled, shows 4s and 50% progress.
      await tester.pump(const Duration(seconds: 4));
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNull);
      expect(tester.widget<Text>(hintFinder).data, 'Continue available in 4s');
      expect(
        tester.widget<LinearProgressIndicator>(progressFinder).value,
        closeTo(0.5, 0.01),
      );

      // t = 7s: still disabled with 1s remaining.
      await tester.pump(const Duration(seconds: 3));
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNull);
      expect(tester.widget<Text>(hintFinder).data, 'Continue available in 1s');

      // t = 8s: now enabled and ready!
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNotNull);
      expect(tester.widget<Text>(hintFinder).data, 'Ready when you are');
      expect(
        tester.widget<LinearProgressIndicator>(progressFinder).value,
        closeTo(1.0, 0.01),
      );

      // Tapping Continue reveals Read and starts a fresh 8s countdown.
      await tester.tap(continueFinder);
      await tester.pump();
      expect(find.text('Read'), findsOneWidget);
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNull);
      expect(tester.widget<Text>(hintFinder).data, 'Continue available in 8s');
    },
  );

  testWidgets(
    'Reduce motion skips fade animation (shows instantly) while keeping the Continue step and 8s timer',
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
      // sections appear immediately, and Continue still waits 8 seconds.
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
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNull);

      // After 8 seconds, tapping Continue shows Read immediately with no FadeTransition.
      await tester.pump(const Duration(seconds: 8));
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNotNull);

      await tester.tap(continueFinder);
      await tester.pump();
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Read on ESV.org'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('study_section_read')),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
      // Fresh 8s Continue step still applies for Intro.
      expect(tester.widget<FilledButton>(continueFinder).onPressed, isNull);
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

      // Every section is visible immediately on frame 1 with zero pacing.
      expect(find.text('Completed — reading again'), findsOneWidget);
      expect(find.text('Pray'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Read on ESV.org'), findsOneWidget);
      expect(find.text('Intro'), findsOneWidget);
      expect(find.text('What does it say?'), findsOneWidget);
      expect(find.text('What does it mean?'), findsOneWidget);
      expect(find.text('So what?'), findsOneWidget);
      expect(find.text(study1.soWhat[0]), findsOneWidget);
      expect(find.text(study1.soWhat[1]), findsOneWidget);
      expect(find.text('Study completed'), findsOneWidget);

      // No pacing controls, no Continue button, no Mark as done, no FadeTransition.
      expect(find.byKey(const Key('study_continue_button')), findsNothing);
      expect(find.byKey(const Key('study_pace_controls')), findsNothing);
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
}
