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

Widget _host(
  Widget child, {
  Key? appKey,
  ThemeData? theme,
  double textScale = 1,
  bool highContrast = false,
}) {
  return MaterialApp(
    key: appKey,
    theme: theme ?? AppTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        textScaler: TextScaler.linear(textScale),
        highContrast: highContrast,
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
    test('every study has a scene, motif, ESV verse, thread_note when threaded, and no Book of Glory/Signs/Prologue/Epilogue visible labels', () {
      final studies = _loadStudies();
      for (final study in studies) {
        expect(study.scene, isNotNull, reason: 'Day ${study.study} scene');
        expect(study.motif, isNotNull, reason: 'Day ${study.study} motif');
        expect(study.verseRef, startsWith('John '));
        expect(study.verseText, isNotNull);
        expect(study.verseText!.contains('—'), isFalse);
        if (study.thread != null) {
          expect(
            study.threadNote,
            isNotNull,
            reason: 'Day ${study.study} thread_note',
          );
          expect(study.threadNote!.contains('—'), isFalse);
          expect(study.thread!.toLowerCase(), isNot(contains('book of glory')));
          expect(study.thread!.toLowerCase(), isNot(contains('book of signs')));
        }
      }
      // Day 17 no longer carries the "Book of Glory begins" thread badge.
      expect(studies[16].thread, isNull);
      expect(studies[16].threadNote, isNull);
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
    testWidgets(
      'night lesson gets a tinted band with Day-only eyebrow, scene, and thread',
      (tester) async {
        final day5 = _loadStudies()[4];
        await tester.pumpWidget(
          _host(LessonHeader(study: day5, totalStudies: 25)),
        );
        expect(find.byKey(const Key('lesson_header_band')), findsOneWidget);
        expect(find.text('DAY 5 OF 25'), findsOneWidget);
        expect(find.textContaining('BOOK OF SIGNS'), findsNothing);
        expect(find.text('Jerusalem · by night'), findsOneWidget);
        expect(find.byKey(const Key('lesson_header_thread')), findsOneWidget);
      },
    );

    testWidgets('lessons without a time of day have no band', (tester) async {
      final day2 = _loadStudies()[1];
      await tester.pumpWidget(
        _host(LessonHeader(study: day2, totalStudies: 25)),
      );
      expect(find.byKey(const Key('lesson_header_band')), findsNothing);
      expect(find.text('DAY 2 OF 25'), findsOneWidget);
      expect(find.text('The Lamb of God'), findsOneWidget);
    });

    testWidgets('dark mode drops the tinted band and shows Day-only eyebrow', (
      tester,
    ) async {
      final day25 = _loadStudies()[24];
      await tester.pumpWidget(
        _host(
          LessonHeader(study: day25, totalStudies: 25),
          theme: AppTheme.dark(),
        ),
      );
      expect(find.byKey(const Key('lesson_header_band')), findsNothing);
      expect(find.text('DAY 25 OF 25'), findsOneWidget);
      expect(find.textContaining('EPILOGUE'), findsNothing);
    });

    testWidgets(
      'header and verse card fit at large text and 200% scale and never show part names',
      (tester) async {
        for (final study in _loadStudies()) {
          await tester.pumpWidget(
            _host(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LessonHeader(study: study, totalStudies: 25),
                  CarryVerseCard(study: study, onShare: () {}),
                ],
              ),
              theme: AppTheme.light(textSize: AppTextSize.large),
              textScale: 2,
            ),
          );
          expect(tester.takeException(), isNull, reason: 'Day ${study.study}');
          expect(find.text('DAY ${study.study} OF 25'), findsOneWidget);
          expect(find.textContaining('PROLOGUE'), findsNothing);
          expect(find.textContaining('BOOK OF SIGNS'), findsNothing);
          expect(find.textContaining('BOOK OF GLORY'), findsNothing);
          expect(find.textContaining('EPILOGUE'), findsNothing);
        }
      },
    );

    testWidgets(
      'trailing info icon shows only on thread chips with a note, matching label size and colour',
      (tester) async {
        final day2 = _loadStudies()[1]; // has thread + threadNote
        await tester.pumpWidget(
          _host(LessonHeader(study: day2, totalStudies: 25)),
        );

        final iconFinder = find.descendant(
          of: find.byKey(const Key('lesson_header_thread')),
          matching: find.byIcon(Icons.info_outline_rounded),
        );
        expect(iconFinder, findsOneWidget);
        final icon = tester.widget<Icon>(iconFinder);
        final labelText = tester.widget<Text>(find.text(day2.thread!));
        expect(icon.size, labelText.style?.fontSize);
        expect(icon.color, labelText.style?.color);

        // Verify thread badge text and icon follow Small / Medium / Large text size
        // like body text, while keeping the chip at least 48dp tall.
        for (final size in AppTextSize.values) {
          await tester.pumpWidget(
            _host(
              LessonHeader(study: day2, totalStudies: 25),
              appKey: ValueKey<String>('badge_scale_${size.name}'),
              theme: AppTheme.light(textSize: size),
            ),
          );
          await tester.pumpAndSettle();

          final scaledBadge = find.byKey(const Key('lesson_header_thread'));
          final scaledText = tester.widget<Text>(find.text(day2.thread!));
          final scaledIcon = tester.widget<Icon>(
            find.descendant(
              of: scaledBadge,
              matching: find.byIcon(Icons.info_outline_rounded),
            ),
          );
          expect(
            scaledText.style?.fontSize,
            size.bodyFontSize,
            reason: '${size.name} badge text size',
          );
          expect(
            scaledIcon.size,
            size.bodyFontSize,
            reason: '${size.name} badge icon size',
          );
          expect(
            tester.getSize(scaledBadge).height,
            greaterThanOrEqualTo(48),
            reason: '${size.name} badge tap target height',
          );
        }

        // Thread badge without a note has no info icon and does not open a sheet.
        const unnoted = Study(
          study: 1,
          title: 'Test Study',
          passage: 'John 1:1–5',
          intro: 'Intro',
          whatDoesItSay: 'Say',
          whatDoesItMean: 'Mean',
          soWhat: ['One', 'Two'],
          part: StudyPart.prologue,
          thread: 'Plain badge',
        );
        await tester.pumpWidget(
          _host(const LessonHeader(study: unnoted, totalStudies: 25)),
        );

        final badge = find.byKey(const Key('lesson_header_thread'));
        expect(badge, findsOneWidget);
        expect(
          find.descendant(
            of: badge,
            matching: find.byIcon(Icons.info_outline_rounded),
          ),
          findsNothing,
        );
        await tester.tap(badge);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('thread_note_sheet')), findsNothing);
      },
    );

    testWidgets(
      'tapping thread chip opens thread_note_sheet in tinted (night, noon, dawn), untinted, dark mode, and high contrast headers',
      (tester) async {
        final studies = _loadStudies();
        final cases =
            <
              ({
                String name,
                Study study,
                ThemeData theme,
                bool highContrast,
                bool expectBand,
              })
            >[
              (
                name: 'untinted',
                study: studies[1], // Day 2: no light tint
                theme: AppTheme.light(),
                highContrast: false,
                expectBand: false,
              ),
              (
                name: 'tinted night',
                study: studies[4], // Day 5: night
                theme: AppTheme.light(),
                highContrast: false,
                expectBand: true,
              ),
              (
                name: 'tinted noon',
                study: studies[6], // Day 7: noon
                theme: AppTheme.light(),
                highContrast: false,
                expectBand: true,
              ),
              (
                name: 'tinted dawn',
                study: studies[24], // Day 25: dawn
                theme: AppTheme.light(),
                highContrast: false,
                expectBand: true,
              ),
              (
                name: 'dark mode',
                study: studies[24], // Day 25 in dark mode
                theme: AppTheme.dark(),
                highContrast: false,
                expectBand: false,
              ),
              (
                name: 'high contrast',
                study: studies[4], // Day 5 in high contrast
                theme: AppTheme.light(),
                highContrast: true,
                expectBand: false,
              ),
            ];

        for (final c in cases) {
          await tester.pumpWidget(
            _host(
              LessonHeader(study: c.study, totalStudies: 25),
              appKey: ValueKey<String>(c.name),
              theme: c.theme,
              highContrast: c.highContrast,
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('lesson_header_band')),
            c.expectBand ? findsOneWidget : findsNothing,
            reason: c.name,
          );

          final badge = find.byKey(const Key('lesson_header_thread'));
          expect(badge, findsOneWidget, reason: c.name);
          expect(
            tester.getSize(badge).height,
            greaterThanOrEqualTo(48),
            reason: '${c.name} min tap height',
          );
          expect(
            find.bySemanticsLabel(
              '${c.study.thread}. Tap for a short explanation.',
            ),
            findsOneWidget,
            reason: c.name,
          );

          await tester.tap(badge);
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('thread_note_sheet')),
            findsOneWidget,
            reason: c.name,
          );
          expect(
            find.text(c.study.threadNote!),
            findsOneWidget,
            reason: c.name,
          );

          await tester.tap(find.byKey(const Key('thread_note_close_button')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('thread_note_sheet')),
            findsNothing,
            reason: c.name,
          );
        }
      },
    );

    testWidgets(
      'thread badge text follows Small, Medium, and Large text sizes in light and dark mode (noted and unnoted)',
      (tester) async {
        final day2 = _loadStudies()[1]; // has thread + threadNote
        const unnoted = Study(
          study: 1,
          title: 'Test Study',
          passage: 'John 1:1–5',
          intro: 'Intro',
          whatDoesItSay: 'Say',
          whatDoesItMean: 'Mean',
          soWhat: ['One', 'Two'],
          part: StudyPart.prologue,
          thread: 'Plain badge',
        );

        for (final brightness in Brightness.values) {
          for (final size in AppTextSize.values) {
            final theme = brightness == Brightness.dark
                ? AppTheme.dark(textSize: size)
                : AppTheme.light(textSize: size);
            for (final study in [day2, unnoted]) {
              await tester.pumpWidget(
                _host(
                  LessonHeader(study: study, totalStudies: 25),
                  appKey: ValueKey<String>(
                    'thread_scale_${brightness.name}_${size.name}_${study.study}',
                  ),
                  theme: theme,
                ),
              );
              await tester.pumpAndSettle();

              final labelText = tester.widget<Text>(find.text(study.thread!));
              expect(
                labelText.style?.fontSize,
                size.bodyFontSize,
                reason: '${brightness.name}/${size.name}/${study.thread}',
              );
            }
          }
        }
      },
    );

    testWidgets(
      'CarryVerseCard labels verse as ESV and supports Share verse button',
      (tester) async {
        var shared = false;
        final day1 = _loadStudies()[0];
        await tester.pumpWidget(
          _host(CarryVerseCard(study: day1, onShare: () => shared = true)),
        );

        expect(find.text('John 1:14 · ESV'), findsOneWidget);
        expect(find.textContaining('WEB'), findsNothing);
        final shareBtn = find.byKey(const Key('carry_verse_share_button'));
        expect(shareBtn, findsOneWidget);
        expect(tester.getSize(shareBtn).height, greaterThanOrEqualTo(48));
        await tester.tap(shareBtn);
        await tester.pumpAndSettle();
        expect(shared, isTrue);
      },
    );
  });
}
