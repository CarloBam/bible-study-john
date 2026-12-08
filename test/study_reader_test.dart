import 'dart:io';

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

  group('PassageReaderSection return helper counter and migration', () {
    Widget buildSection(PassageReaderAdapter adapter) {
      return MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: PassageReaderSection(passage: 'John 1:1–18', adapter: adapter),
        ),
      );
    }

    testWidgets(
      'shows return helper under Read on ESV.org on opens 0, 1, 2 and hides it from 3 onward',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        var shouldSucceed = false;
        final adapter = EsvPassageReaderAdapter(
          launcher: (_) async => shouldSucceed,
        );

        await tester.pumpWidget(buildSection(adapter));

        // Helper text must already be visible on the very first frame BEFORE
        // any tap on "Read on ESV.org" (and before async prefs resolution).
        final helperFinder = find.byKey(const Key('esv_return_helper_text'));
        expect(helperFinder, findsOneWidget);
        expect(find.text(PassageReaderSection.esvTipMessage), findsOneWidget);

        await tester.pumpAndSettle();

        // Open count = 0 -> helper stays shown directly under "Read on ESV.org".
        final esvButtonY = tester.getTopLeft(find.text('Read on ESV.org')).dy;
        expect(helperFinder, findsOneWidget);
        expect(find.text(PassageReaderSection.esvTipMessage), findsOneWidget);
        expect(tester.getTopLeft(helperFinder).dy, greaterThan(esvButtonY));

        // A failed open does NOT increment the count; helper stays visible.
        await tester.tap(find.text('Read on ESV.org'));
        await tester.pumpAndSettle();
        var prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(PassageReaderSection.esvOpenCountKey), isNull);
        expect(helperFinder, findsOneWidget);

        // Open 1 succeeds -> count becomes 1, helper still shown.
        shouldSucceed = true;
        await tester.tap(find.text('Read on ESV.org'));
        await tester.pumpAndSettle();
        prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(PassageReaderSection.esvOpenCountKey), 1);
        expect(helperFinder, findsOneWidget);

        // Open 2 succeeds -> count becomes 2, helper still shown.
        await tester.tap(find.text('Read on ESV.org'));
        await tester.pumpAndSettle();
        prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(PassageReaderSection.esvOpenCountKey), 2);
        expect(helperFinder, findsOneWidget);

        // Open 3 succeeds -> count becomes 3, helper is hidden!
        await tester.tap(find.text('Read on ESV.org'));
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
              body: PassageReaderSection(
                passage: 'John 1:1–18',
                adapter: adapter,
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
}
