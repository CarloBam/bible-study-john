import 'dart:convert';
import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/services/legal_links.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_consent_test.dart';
import 'local_settings_test.dart';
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

void main() {
  group('LegalLinkLauncher', () {
    test('builds exact hosted Firebase Hosting URLs', () {
      const launcher = LegalLinkLauncher();
      expect(
        launcher.uriFor(PolicyDocumentType.privacy),
        Uri.parse('https://bible-study-john.web.app/privacy'),
      );
      expect(
        launcher.uriFor(PolicyDocumentType.terms),
        Uri.parse('https://bible-study-john.web.app/terms'),
      );
      expect(
        launcher.uriFor(PolicyDocumentType.deleteAccount),
        Uri.parse('https://bible-study-john.web.app/delete-account'),
      );
    });

    test('launches hosted URL when reachable and falls back when offline or failing', () async {
      final opened = <Uri>[];
      final online = LegalLinkLauncher(
        reachabilityChecker: (_) async => true,
        launcher: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      expect(await online.tryOpenHosted(PolicyDocumentType.privacy), isTrue);
      expect(await online.tryOpenHosted(PolicyDocumentType.terms), isTrue);
      expect(
        await online.tryOpenHosted(PolicyDocumentType.deleteAccount),
        isTrue,
      );
      expect(opened, [
        Uri.parse('https://bible-study-john.web.app/privacy'),
        Uri.parse('https://bible-study-john.web.app/terms'),
        Uri.parse('https://bible-study-john.web.app/delete-account'),
      ]);

      var launcherCalledWhenOffline = false;
      final offline = LegalLinkLauncher(
        reachabilityChecker: (_) async => false,
        launcher: (_) async {
          launcherCalledWhenOffline = true;
          return true;
        },
      );
      expect(await offline.tryOpenHosted(PolicyDocumentType.privacy), isFalse);
      expect(launcherCalledWhenOffline, isFalse);

      final throwing = LegalLinkLauncher(
        reachabilityChecker: (_) async => true,
        launcher: (_) async => throw StateError('no browser'),
      );
      expect(await throwing.tryOpenHosted(PolicyDocumentType.terms), isFalse);
    });
  });

  group('Hosting static pages & firebase.json', () {
    test('firebase.json configures both bible-study-john and johnstudy to serve hosting/public identically with strict security headers while preserving Firestore and emulators', () {
      final config = jsonDecode(
        File('firebase.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final hostingSites = (config['hosting'] as List<dynamic>)
          .cast<Map<String, dynamic>>();

      final policySite = hostingSites.firstWhere(
        (site) => site['site'] == 'bible-study-john',
      );
      expect(policySite['public'], 'hosting/public');
      expect(policySite['cleanUrls'], isTrue);
      expect(policySite['trailingSlash'], isFalse);
      final headersList = policySite['headers'] as List<dynamic>;
      final globalHeaders =
          (headersList.first as Map<String, dynamic>)['headers']
              as List<dynamic>;
      final cspEntry = globalHeaders.cast<Map<String, dynamic>>().firstWhere(
        (h) => h['key'] == 'Content-Security-Policy',
      );
      final csp = cspEntry['value'] as String;
      expect(csp, contains("script-src 'self'"));
      expect(csp, isNot(contains('unsafe-inline')));
      expect(csp, isNot(contains('sha256-')));

      final mainSite = hostingSites.firstWhere(
        (site) => site['site'] == 'johnstudy',
      );
      expect(mainSite['public'], 'hosting/public');
      expect(mainSite['cleanUrls'], isTrue);
      expect(mainSite['trailingSlash'], isFalse);
      expect(mainSite['ignore'], policySite['ignore']);
      expect(mainSite['headers'], policySite['headers']);
      expect(mainSite.containsKey('redirects'), isFalse);
      expect(Directory('hosting/short').existsSync(), isFalse);

      expect(
        (config['firestore'] as Map<String, dynamic>)['rules'],
        'firestore.rules',
      );
      final emulators = config['emulators'] as Map<String, dynamic>;
      expect((emulators['auth'] as Map<String, dynamic>)['port'], 9099);
      expect((emulators['firestore'] as Map<String, dynamic>)['port'], 8080);
    });

    test(
      'static pages in hosting/public cover required M7 disclosures accurately',
      () {
        for (final filePath in [
          'hosting/public/index.html',
          'hosting/public/join.html',
          'hosting/public/join.js',
          'hosting/public/privacy.html',
          'hosting/public/terms.html',
          'hosting/public/delete-account.html',
          'hosting/public/404.html',
          'hosting/public/styles.css',
        ]) {
          expect(
            File(filePath).existsSync(),
            isTrue,
            reason: 'Missing $filePath',
          );
        }

        final privacy = File('hosting/public/privacy.html').readAsStringSync();
        expect(privacy, contains('Bible Study: John'));
        expect(privacy, isNot(contains('John: 25 Days')));
        expect(privacy, isNot(contains('Carlo')));
        expect(privacy, isNot(contains('—')));
        expect(privacy, isNot(contains('&mdash;')));
        expect(privacy, contains('2 December 2026'));
        expect(privacy, contains('the app administrator'));
        expect(privacy, contains(publicSupportEmail));
        expect(
          privacy,
          contains(
            'Study questions provided for your church group, used with permission.',
          ),
        );
        expect(privacy, contains('18'));
        expect(privacy, contains('Firebase Authentication'));
        expect(privacy, contains('Consent version and date'));
        expect(privacy, contains('Group membership and invite code'));
        expect(privacy, contains('Study completion times'));
        expect(privacy, contains('Group daily total (count only)'));
        expect(privacy, contains('feedback'));
        expect(privacy, contains('in-app reading window'));
        expect(privacy, contains('ESV.org'));
        expect(privacy, contains('offline'));
        expect(privacy, contains('night mode'));
        expect(privacy, contains('reading tip'));
        expect(privacy, contains('Where your data is stored'));
        expect(privacy, contains('africa-south1'));
        expect(privacy, contains('outside South Africa'));
        expect(privacy, contains('Your rights'));
        expect(privacy, contains('POPIA'));
        expect(privacy, contains('inforegulator.org.za'));
        expect(privacy, contains('immediately'));
        expect(privacy, contains('within 30 days'));
        expect(privacy, contains('No Analytics in this version'));
        expect(privacy, contains('No ads'));

        final terms = File('hosting/public/terms.html').readAsStringSync();
        expect(terms, contains('Bible Study: John'));
        expect(terms, isNot(contains('John: 25 Days')));
        expect(terms, isNot(contains('Carlo')));
        expect(terms, isNot(contains('—')));
        expect(terms, isNot(contains('&mdash;')));
        expect(terms, contains('2 December 2026'));
        expect(terms, contains('the app administrator'));
        expect(terms, contains(publicSupportEmail));
        expect(
          terms,
          contains(
            'Study questions provided for your church group, used with permission.',
          ),
        );
        expect(terms, contains('18'));
        expect(terms, contains('Acceptable use'));
        expect(terms, contains('reverse engineer'));
        expect(terms, contains('Limitation of liability'));
        expect(terms, contains('South African law'));
        expect(terms, contains('Governing law'));
        expect(terms, contains('Republic of South Africa'));
        expect(terms, contains('no Analytics in this version'));
        expect(terms, contains('ESV.org'));

        final deletePage = File('hosting/public/delete-account.html')
            .readAsStringSync();
        expect(deletePage, contains('Bible Study: John'));
        expect(deletePage, isNot(contains('John: 25 Days')));
        expect(deletePage, isNot(contains('Carlo')));
        expect(deletePage, isNot(contains('—')));
        expect(deletePage, isNot(contains('&mdash;')));
        expect(deletePage, contains('Delete my Bible Study: John account'));
        expect(deletePage, contains('the app administrator'));
        expect(deletePage, contains(publicSupportEmail));
        expect(deletePage, contains('immediately'));
        expect(deletePage, contains('within 30 days'));
        expect(deletePage, contains('Delete my account and data'));
        expect(deletePage, contains('No Analytics in this version'));

        final indexPage = File('hosting/public/index.html').readAsStringSync();
        expect(indexPage, contains('href="/join"'));
        expect(indexPage, contains('Join early access'));

        final joinPage = File('hosting/public/join.html').readAsStringSync();
        expect(joinPage, contains('Join the Bible Study: John early access'));
        expect(
          joinPage,
          contains(
            'Thank you for helping! It takes about 3 minutes. You need an Android phone and a Google account. Please keep the app installed for at least 14 days, so Google can approve it for everyone.',
          ),
        );
        expect(joinPage, isNot(contains('Which Google account?')));
        expect(joinPage, isNot(contains('step-tip')));
        expect(joinPage, isNot(contains('warning-callout')));
        expect(joinPage, contains('Start again'));
        expect(
          joinPage,
          contains('https://groups.google.com/g/bible-study-john-testers'),
        );
        expect(joinPage, isNot(contains('biblestudy-john-testers')));
        expect(
          joinPage,
          contains(
            'https://play.google.com/apps/testing/com.kovalabs.biblestudy',
          ),
        );
        expect(
          joinPage,
          contains(
            'https://play.google.com/store/apps/details?id=com.kovalabs.biblestudy&amp;referrer=invite%3DTesters.GRACE25',
          ),
        );
        expect(joinPage, contains('Step 1. Join the testers group'));
        expect(joinPage, contains('Step 2. Become a tester'));
        expect(joinPage, contains('Step 3. Install the app'));
        expect(joinPage, contains('Step 4. Sign in and join'));
        expect(joinPage, contains('Testers.GRACE25'));
        expect(joinPage, contains('Copy code'));
        expect(
          joinPage,
          contains(
            'Open the app and sign in with the same Google account. If you installed with the button above, your code is already filled in. If not, tap Copy code and paste it.',
          ),
        );
        expect(joinPage, contains('Having trouble?'));
        expect(joinPage, contains('<details'));
        expect(joinPage, contains("It says the app isn't available"));
        expect(joinPage, contains('I joined with the wrong account'));
        expect(joinPage, contains('Still stuck'));
        expect(joinPage, contains('Using an iPhone?'));
        expect(joinPage, contains("isn't available on iPhone yet."));
        expect(joinPage, contains(publicSupportEmail));
        expect(joinPage, contains('href="/privacy"'));
        expect(joinPage, contains('href="/terms"'));
        // Allow only the single local deferred /join.js script; forbid inline scripts, inline styles, and external scripts.
        expect(RegExp(r'<script\b').allMatches(joinPage).length, 1);
        expect(joinPage, contains('<script src="/join.js" defer></script>'));
        expect(joinPage, isNot(contains(RegExp(r'\sstyle='))));
        expect(joinPage, isNot(contains('fonts.googleapis')));
        expect(joinPage, isNot(contains('gtag')));
        expect(joinPage, isNot(contains('Carlo')));
        expect(joinPage, isNot(contains('—')));
        expect(joinPage, isNot(contains('&mdash;')));

        final joinScript = File('hosting/public/join.js').readAsStringSync();
        expect(joinScript, contains('localStorage'));
        expect(joinScript, contains('try'));
        expect(joinScript, contains('catch'));
        expect(joinScript, contains('navigator.clipboard.writeText'));
        expect(joinScript, contains("'Copied'"));
        expect(joinScript, isNot(contains('Carlo')));
        expect(joinScript, isNot(contains('—')));

        final styles = File('hosting/public/styles.css').readAsStringSync();
        expect(styles, contains('#F7EFE1'));
        expect(styles, contains('#FBF1D3'));
        expect(styles, contains('#FFFDF8'));
        expect(styles, contains('#83354E'));
        expect(styles, contains('#F9E4EA'));
        expect(styles, contains('#521B2E'));
        expect(styles, contains('#181C22'));
        expect(styles, contains('#414A57'));
        expect(styles, isNot(contains('step-tip')));
        expect(styles.toLowerCase(), isNot(contains('#0c1c38')));
        expect(styles.toLowerCase(), isNot(contains('#16305a')));

        final canonicalExpected = <String, String>{
          'hosting/public/index.html': 'https://johnstudy.web.app/',
          'hosting/public/join.html': 'https://johnstudy.web.app/join',
          'hosting/public/privacy.html': 'https://johnstudy.web.app/privacy',
          'hosting/public/terms.html': 'https://johnstudy.web.app/terms',
          'hosting/public/delete-account.html':
              'https://johnstudy.web.app/delete-account',
          'hosting/public/404.html': 'https://johnstudy.web.app/404',
        };
        for (final entry in canonicalExpected.entries) {
          final htmlPath = entry.key;
          final html = File(htmlPath).readAsStringSync();
          expect(
            html,
            contains('<meta name="theme-color" content="#FBF1D3">'),
            reason: htmlPath,
          );
          expect(
            html,
            contains('<link rel="canonical" href="${entry.value}">'),
            reason: 'Missing canonical link in $htmlPath',
          );
          expect(
            html,
            isNot(contains(RegExp(r'\sstyle='))),
            reason: 'Inline style in $htmlPath',
          );
        }

        for (final otherPath in [
          'hosting/public/index.html',
          'hosting/public/join.html',
          'hosting/public/join.js',
          'hosting/public/404.html',
          'hosting/public/styles.css',
        ]) {
          final text = File(otherPath).readAsStringSync();
          expect(text, isNot(contains('Carlo')), reason: otherPath);
          expect(text, isNot(contains('—')), reason: otherPath);
          expect(text, isNot(contains('&mdash;')), reason: otherPath);
        }
      },
    );
  });

  group('M7 widget integration', () {
    final testRepository = StudyRepository(bundle: _LocalFileAssetBundle());

    setUp(() {
      SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});
    });

    testWidgets(
      'Settings opens hosted Privacy, Terms, and Delete Account URLs when online, falls back offline, and immediately deletes account',
      (WidgetTester tester) async {
        const account = AuthUser(
          uid: 'uid-m7',
          displayName: 'Legal Tester',
          email: 'legal@example.com',
        );
        final authService = FakeAuthService(user: account);
        final consentRepo = FakeConsentRepository(
          policyVersion: '1.0',
          initialRecords: {
            'uid-m7': UserConsentRecord(
              policyVersion: '1.0',
              acceptedAt: DateTime.utc(2026, 6, 3),
            ),
          },
        );
        final settings = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final membershipRepo = FakeMembershipRepository.day3Sample(
          uid: 'uid-m7',
          clock: clock,
        );
        final connectivity = FakeConnectivityMonitor();
        final progress = StudyProgressController(
          repository: membershipRepo,
          clock: clock,
          connectivityMonitor: connectivity,
          scheduleMidnightTimer: false,
        );
        addTearDown(connectivity.dispose);
        addTearDown(settings.dispose);
        addTearDown(progress.dispose);
        addTearDown(membershipRepo.dispose);

        var isOnline = true;
        final launchedUris = <Uri>[];
        final legalLauncher = LegalLinkLauncher(
          reachabilityChecker: (_) async => isOnline,
          launcher: (uri) async {
            launchedUris.add(uri);
            return true;
          },
        );

        await tester.pumpWidget(
          BibleStudyApp(
            studyRepository: testRepository,
            progressController: progress,
            settingsController: settings,
            authService: authService,
            consentRepository: consentRepo,
            passageReaderAdapter: EsvPassageReaderAdapter(
              launcher: (_) async => true,
            ),
            legalLinkLauncher: legalLauncher,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();

        // Online: Privacy, Terms, and Account deletion guide open hosted URLs.
        for (final keyName in [
          'settings_privacy_button',
          'settings_terms_button',
          'settings_delete_account_web_button',
        ]) {
          final finder = find.byKey(Key(keyName));
          await tester.scrollUntilVisible(finder, 250);
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }
        expect(launchedUris, [
          Uri.parse('https://bible-study-john.web.app/privacy'),
          Uri.parse('https://bible-study-john.web.app/terms'),
          Uri.parse('https://bible-study-john.web.app/delete-account'),
        ]);

        // Offline: tapping Privacy opens in-app copy with updated POPIA / region / offline disclosures.
        isOnline = false;
        final privacyBtn = find.byKey(const Key('settings_privacy_button'));
        await tester.scrollUntilVisible(privacyBtn, -250);
        await tester.ensureVisible(privacyBtn);
        await tester.tap(privacyBtn);
        await tester.pumpAndSettle();
        expect(find.text('Where your data is stored'), findsOneWidget);
        expect(find.text('Your rights'), findsOneWidget);
        expect(find.textContaining('africa-south1'), findsOneWidget);
        expect(find.textContaining('POPIA'), findsOneWidget);
        expect(find.textContaining('inforegulator.org.za'), findsOneWidget);
        expect(find.textContaining('2 December 2026'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Offline: tapping Terms opens in-app copy with updated SA legal sections and date.
        final termsBtn = find.byKey(const Key('settings_terms_button'));
        await tester.ensureVisible(termsBtn);
        await tester.tap(termsBtn);
        await tester.pumpAndSettle();
        expect(find.text('Acceptable use'), findsOneWidget);
        expect(find.text('Limitation of liability'), findsOneWidget);
        expect(find.text('Governing law'), findsOneWidget);
        expect(find.textContaining('Republic of South Africa'), findsOneWidget);
        expect(find.textContaining('2 December 2026'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Offline: tapping Account deletion guide opens the in-app fallback copy.
        final deleteGuideBtn = find.byKey(
          const Key('settings_delete_account_web_button'),
        );
        await tester.scrollUntilVisible(deleteGuideBtn, 250);
        await tester.ensureVisible(deleteGuideBtn);
        await tester.tap(deleteGuideBtn);
        await tester.pumpAndSettle();

        expect(find.text('Delete Account & Data'), findsOneWidget);
        expect(find.byKey(const Key('policy_offline_banner')), findsOneWidget);
        expect(
          find.textContaining(
            'https://bible-study-john.web.app/delete-account',
          ),
          findsWidgets,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Submit deletion -> immediately deletes Firestore docs + Auth user and returns to sign-in flow.
        isOnline = true;
        final deleteBtn = find.byKey(
          const Key('settings_delete_account_button'),
        );
        await tester.drag(
          find.byType(SingleChildScrollView).last,
          const Offset(0, 600),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(deleteBtn);
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'This permanently deletes your progress and your sign-in. '
            'You can rejoin later with an invite code.',
          ),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('confirm_delete_account_button')),
        );
        await tester.pumpAndSettle();

        expect(consentRepo.deletedUids, ['uid-m7']);
        expect(authService.deleteCalls, 1);
        expect(find.byKey(const Key('sign_in_screen')), findsOneWidget);
        expect(find.byKey(const Key('account_deleted_notice')), findsOneWidget);
      },
    );
  });
}
