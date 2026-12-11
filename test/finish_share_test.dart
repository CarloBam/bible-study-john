import 'dart:io';

import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/study_finish_screen.dart';
import 'package:bible_study/screens/study_screen.dart';
import 'package:bible_study/services/feedback_repository.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:bible_study/widgets/verse_share.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'study_progress_test.dart';

class _NoopFeedbackRepository implements FeedbackRepository {
  @override
  Future<void> submitFeedback({
    required FeedbackType type,
    required String message,
    required String appVersion,
  }) async {}
}

class _FakeSharer extends VerseSharer {
  Uint8List? image;
  String? imageText;
  String? textOnly;
  bool failImage = false;

  @override
  Future<void> shareImage(Uint8List png, String text) async {
    if (failImage) {
      throw StateError('no share sheet');
    }
    image = png;
    imageText = text;
  }

  @override
  Future<void> shareText(String text) async {
    textOnly = text;
  }
}

List<Study> _studies() => StudyRepository.parseStudies(
  File('assets/studies/john_studies.json').readAsStringSync(),
);

Widget _app(Widget home) => MaterialApp(theme: AppTheme.light(), home: home);

void main() {
  testWidgets('finish screen shows thanks, verse, up next, Share and Done', (
    tester,
  ) async {
    final studies = _studies();
    await tester.pumpWidget(
      _app(
        StudyFinishScreen(
          study: studies[4],
          nextStudy: studies[5],
          completedCount: 5,
        ),
      ),
    );
    expect(find.text('Day 5 done'), findsOneWidget);
    expect(find.byKey(const Key('finish_progress_bar')), findsOneWidget);
    expect(find.text('5 of 25 done. 20 to go.'), findsOneWidget);
    expect(find.text('Thank you for making time today.'), findsOneWidget);
    expect(find.byKey(const Key('carry_verse_card')), findsOneWidget);
    expect(find.text('God Loved the World'), findsOneWidget);
    expect(find.byKey(const Key('finish_share_button')), findsOneWidget);
    expect(find.byKey(const Key('finish_done_button')), findsOneWidget);
  });

  testWidgets(
    'finish screen progress bar and line format normal, 5-or-fewer, 1-left, and hide in preview mode',
    (tester) async {
      final studies = _studies();

      // Normal: 7 of 25 done. 18 to go.
      await tester.pumpWidget(
        _app(
          StudyFinishScreen(
            key: UniqueKey(),
            study: studies[6],
            nextStudy: studies[7],
            completedCount: 7,
          ),
        ),
      );
      final titleY = tester
          .getBottomLeft(find.byKey(const Key('finish_title')))
          .dy;
      final barFinder = find.byKey(const Key('finish_progress_bar'));
      final textFinder = find.byKey(const Key('finish_progress_text'));
      expect(barFinder, findsOneWidget);
      expect(
        tester.widget<LinearProgressIndicator>(barFinder).value,
        closeTo(7 / 25, 0.001),
      );
      expect(tester.getTopLeft(barFinder).dy, greaterThanOrEqualTo(titleY));
      expect(tester.widget<Text>(textFinder).data, '7 of 25 done. 18 to go.');

      // 6 remaining is still normal format.
      expect(
        StudyFinishScreen.progressLine(completedCount: 19),
        '19 of 25 done. 6 to go.',
      );

      // 5 or fewer left: "Only X days to go."
      expect(
        StudyFinishScreen.progressLine(completedCount: 20),
        'Only 5 days to go.',
      );
      await tester.pumpWidget(
        _app(
          StudyFinishScreen(
            key: UniqueKey(),
            study: studies[21],
            nextStudy: studies[22],
            completedCount: 22,
          ),
        ),
      );
      expect(find.text('Only 3 days to go.'), findsOneWidget);

      // 1 left: "Just one day left."
      await tester.pumpWidget(
        _app(
          StudyFinishScreen(
            key: UniqueKey(),
            study: studies[23],
            nextStudy: studies[24],
            completedCount: 24,
          ),
        ),
      );
      expect(find.text('Just one day left.'), findsOneWidget);

      // Review preview mode: no progress bar or line, only the preview note.
      await tester.pumpWidget(
        _app(
          StudyFinishScreen(
            key: UniqueKey(),
            study: studies[9],
            nextStudy: studies[10],
            completedCount: 7,
            isPreview: true,
          ),
        ),
      );
      expect(find.byKey(const Key('finish_progress_bar')), findsNothing);
      expect(find.byKey(const Key('finish_progress_text')), findsNothing);
      expect(find.byKey(const Key('finish_preview_note')), findsOneWidget);
      expect(find.text(StudyFinishScreen.previewMessage), findsOneWidget);
    },
  );

  testWidgets('offline finish says it is saved on this phone', (tester) async {
    final studies = _studies();
    await tester.pumpWidget(
      _app(StudyFinishScreen(study: studies[0], savedOffline: true)),
    );
    expect(find.text(StudyFinishScreen.offlineMessage), findsOneWidget);
    expect(find.byKey(const Key('finish_up_next')), findsNothing);
  });

  testWidgets('Share image renders a PNG and hands it to the share sheet', (
    tester,
  ) async {
    final sharer = _FakeSharer();
    final day25 = _studies()[24];
    await tester.pumpWidget(
      _app(StudyFinishScreen(study: day25, sharer: sharer)),
    );
    await tester.ensureVisible(find.byKey(const Key('finish_share_button')));
    await tester.tap(find.byKey(const Key('finish_share_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verse_share_card')), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('verse_share_image_button')));
      for (var i = 0; i < 20 && sharer.image == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(sharer.image, isNotNull);
    // PNG signature.
    expect(sharer.image!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    expect(sharer.imageText, contains('John 21:17 (ESV)'));
    expect(sharer.imageText, contains('Day 25'));
    expect(
      find.text('Verse from the ESV®. Shared with credit to Crossway.'),
      findsOneWidget,
    );
    expect(find.textContaining('WEB'), findsNothing);
  });

  testWidgets(
    're-reading a completed study offers Share verse on CarryVerseCard',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final studies = _studies();
      final sharer = _FakeSharer();
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-share',
        completedCount: 1,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor();
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(progress.dispose);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);
      await progress.loadForUser('uid-share');

      await tester.pumpWidget(
        _app(
          StudyScreen(
            study: studies[0],
            progressController: progress,
            passageReaderAdapter: EsvPassageReaderAdapter(
              launcher: (_) async => true,
            ),
            feedbackRepository: _NoopFeedbackRepository(),
            verseSharer: sharer,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('carry_verse_card')), findsOneWidget);
      expect(find.text('John 1:14 · ESV'), findsOneWidget);
      final shareBtn = find.byKey(const Key('carry_verse_share_button'));
      expect(shareBtn, findsOneWidget);
      expect(find.text('Share verse'), findsOneWidget);

      await tester.ensureVisible(shareBtn);
      await tester.tap(shareBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('verse_share_card')), findsOneWidget);
      expect(find.text('John 1:14 · ESV'), findsOneWidget);
      expect(
        find.text('Verse from the ESV®. Shared with credit to Crossway.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('if the image cannot be shared, the text is shared instead', (
    tester,
  ) async {
    final sharer = _FakeSharer()..failImage = true;
    await tester.pumpWidget(
      _app(VerseShareScreen(study: _studies()[9], sharer: sharer)),
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('verse_share_image_button')));
      for (var i = 0; i < 20 && sharer.textOnly == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(sharer.textOnly, contains('I am the bread of life'));
  });

  testWidgets('Copy text puts the verse on the clipboard', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    await tester.pumpWidget(_app(VerseShareScreen(study: _studies()[15])));
    await tester.ensureVisible(find.byKey(const Key('verse_copy_text_button')));
    await tester.tap(find.byKey(const Key('verse_copy_text_button')));
    await tester.pumpAndSettle();
    expect(copied, startsWith('Jesus wept.'));
    expect(find.text('Verse copied.'), findsOneWidget);
  });

  testWidgets('every share card fits without overflow', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final study in _studies()) {
      await tester.pumpWidget(_app(VerseShareScreen(study: study)));
      expect(tester.takeException(), isNull, reason: 'Day ${study.study}');
    }
  });
}
