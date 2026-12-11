import 'dart:io';

import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  group('StudyRepository', () {
    test(
      'parses all 25 ordered studies preserving wording and punctuation',
      () {
        final raw = File('assets/studies/john_studies.json').readAsStringSync();
        final studies = StudyRepository.parseStudies(raw);

        expect(studies.length, 25);
        for (var i = 0; i < studies.length; i++) {
          expect(studies[i].study, i + 1);
          expect(studies[i].soWhat.length, 2);
        }

        expect(studies.first.title, 'The Word Became a Man');
        expect(studies.first.passage, 'John 1:1–18');
        expect(
          studies.first.whatDoesItSay,
          'What does John tell us about “the Word”?',
        );
        expect(studies.last.study, 25);
        expect(studies.last.title, 'Do You Love Me?');
        expect(studies.last.passage, 'John 21:15–19');
        expect(
          studies.last.soWhat[1],
          'Do you love Jesus, and how does your life show it?',
        );
      },
    );
  });

  group('EsvPassageReaderAdapter', () {
    test('builds https www.esv.org URLs normalizing range dashes only', () {
      final adapter = EsvPassageReaderAdapter(launcher: (_) async => true);

      const displayPassage = 'John 1:1–18';
      final uri = adapter.buildPassageUri(displayPassage);

      expect(uri.scheme, 'https');
      expect(uri.host, 'www.esv.org');
      expect(uri.toString(), 'https://www.esv.org/John+1:1-18/');
      expect(displayPassage, contains('–'));
    });

    test('builds valid https URLs for all 25 studies', () {
      final raw = File('assets/studies/john_studies.json').readAsStringSync();
      final studies = StudyRepository.parseStudies(raw);
      final adapter = EsvPassageReaderAdapter(launcher: (_) async => true);

      for (final study in studies) {
        final uri = adapter.buildPassageUri(study.passage);
        expect(uri.scheme, 'https');
        expect(uri.host, 'www.esv.org');
        expect(uri.toString(), isNot(contains('–')));
        expect(uri.toString(), contains('-'));
      }
    });

    test('builds dynamic Read [passage] button labels', () {
      final adapter = EsvPassageReaderAdapter(launcher: (_) async => true);

      expect(adapter.buttonLabelFor('John 1:1–18'), 'Read John 1:1–18');
      expect(adapter.buttonLabelFor('John 7:53–8:11'), 'Read John 7:53–8:11');
      expect(adapter.buttonLabelFor('John 3:16'), 'Read John 3:16');
    });

    test('returns false when launcher throws', () async {
      final adapter = EsvPassageReaderAdapter(
        launcher: (_) async => throw Exception('No browser'),
      );

      final result = await adapter.openPassage('John 1:1–18');
      expect(result, isFalse);
    });

    test('prefers LaunchMode.inAppBrowserView and falls back to externalApplication', () async {
      final attemptedModes = <LaunchMode>[];
      final inAppAdapter = EsvPassageReaderAdapter(
        modeLauncher: (uri, mode) async {
          attemptedModes.add(mode);
          return true;
        },
      );
      expect(await inAppAdapter.openPassage('John 1:1–18'), isTrue);
      expect(attemptedModes, [LaunchMode.inAppBrowserView]);

      attemptedModes.clear();
      final fallbackAdapter = EsvPassageReaderAdapter(
        modeLauncher: (uri, mode) async {
          attemptedModes.add(mode);
          return mode == LaunchMode.externalApplication;
        },
      );
      expect(await fallbackAdapter.openPassage('John 1:1–18'), isTrue);
      expect(attemptedModes, [
        LaunchMode.inAppBrowserView,
        LaunchMode.externalApplication,
      ]);

      attemptedModes.clear();
      final throwingFallback = EsvPassageReaderAdapter(
        modeLauncher: (uri, mode) async {
          attemptedModes.add(mode);
          if (mode == LaunchMode.inAppBrowserView) {
            throw StateError('in-app browser unavailable');
          }
          return true;
        },
      );
      expect(await throwingFallback.openPassage('John 1:1–18'), isTrue);
      expect(attemptedModes, [
        LaunchMode.inAppBrowserView,
        LaunchMode.externalApplication,
      ]);
    });
  });

  group('readingStopInstruction', () {
    test(
      'produces exact stopping text for all 25 studies in john_studies.json',
      () {
        final raw = File('assets/studies/john_studies.json').readAsStringSync();
        final studies = StudyRepository.parseStudies(raw);

        const expectedEndVerses = <int, int>{
          1: 18,
          2: 34,
          3: 51,
          4: 11,
          5: 15,
          6: 21,
          7: 26,
          8: 42,
          9: 30,
          10: 40,
          11: 69,
          12: 20,
          13: 59,
          14: 18,
          15: 27,
          16: 44,
          17: 17,
          18: 35,
          19: 7,
          20: 8,
          21: 25,
          22: 15,
          23: 26,
          24: 30,
          25: 19,
        };

        expect(studies.length, 25);
        for (final study in studies) {
          final expectedVerse = expectedEndVerses[study.study]!;
          expect(
            readingStopInstruction(study.passage),
            'Stop at the end of verse $expectedVerse, then tap ✕ to come back.',
            reason: 'Day ${study.study} (${study.passage})',
          );
        }
      },
    );

    test('handles cross-chapter ranges, single verses, chapters, and invalid strings', () {
      expect(
        readingStopInstruction('John 7:53–8:11'),
        'Stop at the end of John 8:11, then tap ✕ to come back.',
      );
      expect(
        readingStopInstruction('John 7:53-8:11'),
        'Stop at the end of John 8:11, then tap ✕ to come back.',
      );
      expect(
        readingStopInstruction('1 John 2:28–3:3'),
        'Stop at the end of 1 John 3:3, then tap ✕ to come back.',
      );
      expect(readingStopInstruction('John 3:16'), 'Read just this verse.');
      expect(readingStopInstruction('John 11:35'), 'Read just this verse.');
      expect(readingStopInstruction('John 3:16–16'), 'Read just this verse.');
      expect(
        readingStopInstruction('John 20'),
        'Stop at the end of chapter 20, then tap ✕ to come back.',
      );
      expect(
        readingStopInstruction('John 20–21'),
        'Stop at the end of chapter 21, then tap ✕ to come back.',
      );
      expect(readingStopInstruction(''), isNull);
    });
  });

  group('PassageReaderSection Today\'s reading card', () {
    testWidgets(
      'renders Today\'s reading card above the Read [passage] button for same-chapter, cross-chapter, and single-verse passages',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final launched = <Uri>[];
        final adapter = EsvPassageReaderAdapter(
          launcher: (uri) async {
            launched.add(uri);
            return true;
          },
        );

        Future<void> pumpPassage(
          String passage, {
          ThemeData? theme,
          double textScale = 1.0,
        }) async {
          await tester.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: theme ?? AppTheme.light(),
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: PassageReaderSection(
                      passage: passage,
                      adapter: adapter,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        // 1. Same-chapter range
        await pumpPassage('John 1:1–18');
        final cardFinder = find.byKey(const Key('todays_reading_card'));
        final buttonFinder = find.text('Read John 1:1–18');
        expect(cardFinder, findsOneWidget);
        expect(find.text("Today's reading"), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('todays_reading_passage')))
              .data,
          'John 1:1–18',
        );
        expect(
          find.text('Stop at the end of verse 18, then tap ✕ to come back.'),
          findsOneWidget,
        );
        expect(buttonFinder, findsOneWidget);
        expect(find.text('Read on ESV.org'), findsNothing);
        expect(
          tester.getBottomLeft(cardFinder).dy,
          lessThanOrEqualTo(tester.getTopLeft(buttonFinder).dy),
        );

        await tester.tap(buttonFinder);
        await tester.pumpAndSettle();
        expect(launched, [Uri.parse('https://www.esv.org/John+1:1-18/')]);

        // 2. Cross-chapter range
        await pumpPassage('John 7:53–8:11');
        expect(
          find.text('Stop at the end of John 8:11, then tap ✕ to come back.'),
          findsOneWidget,
        );
        expect(find.text('Read John 7:53–8:11'), findsOneWidget);

        // 3. Single verse
        await pumpPassage('John 3:16');
        expect(find.text('Read just this verse.'), findsOneWidget);
        expect(find.text('Read John 3:16'), findsOneWidget);

        // 4. Large text + 200% scale on a small handset in dark mode without overflow
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await pumpPassage(
          'John 7:53–8:11',
          theme: AppTheme.light(
            textSize: AppTextSize.large,
            colorTheme: AppColorTheme.shepherdsNavy,
          ),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expect(cardFinder, findsOneWidget);
      },
    );
  });

  group('PassageReaderSection return helper counter and migration', () {
    Widget buildSection(PassageReaderAdapter adapter) {
      return MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: PassageReaderSection(
              passage: 'John 1:1–18',
              adapter: adapter,
            ),
          ),
        ),
      );
    }

    testWidgets(
      'shows return helper under Read [passage] on opens 0, 1, 2 and hides it from 3 onward',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        var shouldSucceed = false;
        final adapter = EsvPassageReaderAdapter(
          launcher: (_) async => shouldSucceed,
        );

        await tester.pumpWidget(buildSection(adapter));

        // Helper text must already be visible on the very first frame BEFORE
        // any tap on the passage button (and before async prefs resolution).
        final helperFinder = find.byKey(const Key('esv_return_helper_text'));
        final readButtonFinder = find.text('Read John 1:1–18');
        expect(helperFinder, findsOneWidget);
        expect(find.text(PassageReaderSection.esvTipMessage), findsOneWidget);

        await tester.pumpAndSettle();

        // Open count = 0 -> helper stays shown directly under the passage button.
        final esvButtonY = tester.getTopLeft(readButtonFinder).dy;
        expect(helperFinder, findsOneWidget);
        expect(find.text(PassageReaderSection.esvTipMessage), findsOneWidget);
        expect(tester.getTopLeft(helperFinder).dy, greaterThan(esvButtonY));

        // A failed open does NOT increment the count; helper stays visible.
        await tester.tap(readButtonFinder);
        await tester.pumpAndSettle();
        var prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(PassageReaderSection.esvOpenCountKey), isNull);
        expect(helperFinder, findsOneWidget);

        // Open 1 succeeds -> count becomes 1, helper still shown.
        shouldSucceed = true;
        await tester.tap(readButtonFinder);
        await tester.pumpAndSettle();
        prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(PassageReaderSection.esvOpenCountKey), 1);
        expect(helperFinder, findsOneWidget);

        // Open 2 succeeds -> count becomes 2, helper still shown.
        await tester.tap(readButtonFinder);
        await tester.pumpAndSettle();
        prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(PassageReaderSection.esvOpenCountKey), 2);
        expect(helperFinder, findsOneWidget);

        // Open 3 succeeds -> count becomes 3, helper is hidden!
        await tester.tap(readButtonFinder);
        await tester.pumpAndSettle();
        prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(PassageReaderSection.esvOpenCountKey), 3);
        expect(helperFinder, findsNothing);

        // Rebuilding fresh widget with count == 3 keeps helper hidden.
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: PassageReaderSection(
                  passage: 'John 1:1–18',
                  adapter: adapter,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(helperFinder, findsNothing);
      },
    );

    testWidgets(
      'migrates legacy one-time tip flag (true) to open count 3 and hides helper immediately',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({
          PassageReaderSection.esvTipSeenKey: true,
        });
        final adapter = EsvPassageReaderAdapter(launcher: (_) async => true);

        await tester.pumpWidget(buildSection(adapter));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('esv_return_helper_text')), findsNothing);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(PassageReaderSection.esvOpenCountKey), 3);
        expect(prefs.containsKey(PassageReaderSection.esvTipSeenKey), isFalse);
      },
    );

    testWidgets(
      'legacy one-time tip flag (false) starts count at 0 and shows helper',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({
          PassageReaderSection.esvTipSeenKey: false,
        });
        final adapter = EsvPassageReaderAdapter(launcher: (_) async => true);

        await tester.pumpWidget(buildSection(adapter));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('esv_return_helper_text')), findsOneWidget);
      },
    );
  });

  group('PassageReaderSection settled state after reading', () {
    testWidgets(
      'normal before tapping, unchanged after failed open, settled after successful open (still tappable), and resets to normal on a fresh screen',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        var shouldSucceed = false;
        var launchCount = 0;
        final adapter = EsvPassageReaderAdapter(
          launcher: (_) async {
            launchCount++;
            return shouldSucceed;
          },
        );

        Widget buildHost({required Key key, AppColorTheme? colorTheme}) {
          return MaterialApp(
            key: key,
            theme: AppTheme.light(
              colorTheme: colorTheme ?? AppColorTheme.defaultTheme,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: PassageReaderSection(
                  passage: 'John 1:1–18',
                  adapter: adapter,
                ),
              ),
            ),
          );
        }

        // 1. Normal before tapping.
        await tester.pumpWidget(buildHost(key: const ValueKey('visit_1')));
        await tester.pumpAndSettle();

        final readBtnFinder = find.byKey(const Key('read_passage_button'));
        final settledWrapperFinder = find.byKey(
          const Key('esv_button_read_state'),
        );
        expect(readBtnFinder, findsOneWidget);
        expect(settledWrapperFinder, findsNothing);
        expect(find.byIcon(Icons.open_in_new), findsOneWidget);
        expect(find.byIcon(Icons.check_rounded), findsNothing);
        expect(tester.widget<FilledButton>(readBtnFinder).onPressed, isNotNull);

        // 2. Unchanged after a failed open.
        await tester.tap(readBtnFinder);
        await tester.pumpAndSettle();
        expect(launchCount, 1);
        expect(settledWrapperFinder, findsNothing);
        expect(find.byIcon(Icons.open_in_new), findsOneWidget);
        expect(find.byIcon(Icons.check_rounded), findsNothing);

        // 3. Settled after a successful open: wrapper key present, check icon,
        // soft cream background, theme foreground, 1px outlineVariant border,
        // and still enabled + tappable.
        shouldSucceed = true;
        await tester.tap(readBtnFinder);
        await tester.pumpAndSettle();
        expect(launchCount, 2);
        expect(settledWrapperFinder, findsOneWidget);
        expect(
          find.descendant(of: settledWrapperFinder, matching: readBtnFinder),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
        expect(find.byIcon(Icons.open_in_new), findsNothing);
        expect(find.text('Read John 1:1–18'), findsOneWidget);

        final ctx = tester.element(readBtnFinder);
        final theme = Theme.of(ctx);
        final palette = AppTheme.paletteOf(ctx);
        final settledBtn = tester.widget<FilledButton>(readBtnFinder);
        expect(settledBtn.onPressed, isNotNull);
        expect(
          settledBtn.style?.backgroundColor?.resolve(<WidgetState>{}),
          theme.colorScheme.surfaceContainerHighest,
        );
        expect(
          settledBtn.style?.foregroundColor?.resolve(<WidgetState>{}),
          AppTheme.settledActionForegroundFor(palette),
        );
        expect(
          settledBtn.style?.side?.resolve(<WidgetState>{}),
          BorderSide(color: theme.colorScheme.outlineVariant, width: 1),
        );

        // Still tappable while settled.
        await tester.tap(readBtnFinder);
        await tester.pumpAndSettle();
        expect(launchCount, 3);
        expect(settledWrapperFinder, findsOneWidget);

        // 4. Normal again on a fresh screen (session-only, never persisted).
        await tester.pumpWidget(buildHost(key: const ValueKey('visit_2')));
        await tester.pumpAndSettle();
        expect(settledWrapperFinder, findsNothing);
        expect(find.byIcon(Icons.open_in_new), findsOneWidget);
        expect(find.byIcon(Icons.check_rounded), findsNothing);
      },
    );
  });
}
