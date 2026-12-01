import 'dart:io';

import 'package:bible_study/models/study.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:flutter_test/flutter_test.dart';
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
          'Do you love Jesus — and how does your life show it?',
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
}
