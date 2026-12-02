import 'dart:io';

import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/lesson_header.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

List<Study> _loadStudies() => StudyRepository.parseStudies(
  File('assets/studies/john_studies.json').readAsStringSync(),
);

Widget _host(Widget child, {ThemeData? theme, double textScale = 1}) {
  return MaterialApp(
    theme: theme ?? AppTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  group('Lesson details in john_studies.json', () {
    test('every study has a scene, motif and a WEB verse', () {
      final studies = _loadStudies();
      for (final study in studies) {
        expect(study.scene, isNotNull, reason: 'Day ${study.study} scene');
        expect(study.motif, isNotNull, reason: 'Day ${study.study} motif');
        expect(study.verseRef, startsWith('John '));
        expect(study.verseText, isNotNull);
        expect(study.verseText!.contains('—'), isFalse);
      }
    });

    test('parts follow John: prologue, signs, glory, epilogue', () {
      final studies = _loadStudies();
      expect(studies.first.part, StudyPart.prologue);
      expect(studies.last.part, StudyPart.epilogue);
      expect(studies[15].part, StudyPart.signs);
      expect(studies[16].part, StudyPart.glory);
      expect(studies[23].part, StudyPart.glory);
    });

    test('all seven "I am" sayings are threaded through the plan', () {
      final threads = _loadStudies()
          .map((s) => s.thread ?? '')
          .where((t) => t.startsWith('I am'))
          .toList();
      expect(threads, hasLength(6));
      expect(threads.any((t) => t.contains('3 and 4 of 7')), isTrue);
      expect(threads.last, 'I am · 7 of 7');
    });
  });

  group('LessonHeader', () {
    testWidgets('night lesson gets a tinted band with scene and thread', (
      tester,
    ) async {
      final day5 = _loadStudies()[4];
      await tester.pumpWidget(
        _host(LessonHeader(study: day5, totalStudies: 25)),
      );
      expect(find.byKey(const Key('lesson_header_band')), findsOneWidget);
      expect(find.text('DAY 5 OF 25 · BOOK OF SIGNS'), findsOneWidget);
      expect(find.text('Jerusalem · by night'), findsOneWidget);
      expect(find.byKey(const Key('lesson_header_thread')), findsOneWidget);
    });

    testWidgets('lessons without a time of day have no band', (tester) async {
      final day2 = _loadStudies()[1];
      await tester.pumpWidget(
        _host(LessonHeader(study: day2, totalStudies: 25)),
      );
      expect(find.byKey(const Key('lesson_header_band')), findsNothing);
      expect(find.text('The Lamb of God'), findsOneWidget);
    });

    testWidgets('dark mode drops the tinted band', (tester) async {
      final day25 = _loadStudies()[24];
      await tester.pumpWidget(
        _host(
          LessonHeader(study: day25, totalStudies: 25),
          theme: AppTheme.dark(),
        ),
      );
      expect(find.byKey(const Key('lesson_header_band')), findsNothing);
      expect(find.text('DAY 25 OF 25 · EPILOGUE'), findsOneWidget);
    });

    testWidgets('header and verse card fit at large text and 200% scale', (
      tester,
    ) async {
      for (final study in _loadStudies()) {
        await tester.pumpWidget(
          _host(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LessonHeader(study: study, totalStudies: 25),
                CarryVerseCard(study: study),
              ],
            ),
            theme: AppTheme.light(textSize: AppTextSize.large),
            textScale: 2,
          ),
        );
        expect(tester.takeException(), isNull, reason: 'Day ${study.study}');
      }
    });
  });
}
