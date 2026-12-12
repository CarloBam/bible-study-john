import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/auth_consent_controller.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/group_joined_welcome_screen.dart';
import 'package:bible_study/screens/join_group_screen.dart';
import 'package:bible_study/services/install_referrer_service.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_consent_test.dart';
import 'study_progress_test.dart';

class _FakeInstallReferrerService implements InstallReferrerService {
  _FakeInstallReferrerService({this.rawReferrer, this.shouldThrow = false});

  final String? rawReferrer;
  final bool shouldThrow;
  int readCount = 0;

  @override
  Future<String?> readRawReferrer() async {
    readCount += 1;
    if (shouldThrow) {
      throw StateError('Play Install Referrer unavailable');
    }
    return rawReferrer;
  }
}

Widget _wrapWithTheme(Widget child, {double textScale = 1.0}) {
  return MaterialApp(
    theme: AppTheme.light(
      textSize: AppTextSize.medium,
      colorTheme: AppColorTheme.defaultTheme,
      highContrast: false,
    ),
    builder: (context, widget) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: widget!,
    ),
    home: child,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('InviteCodeParts trimming and quote stripping', () {
    test('trims spaces and strips straight and curly surrounding quotes', () {
      expect(
        InviteCodeParts.cleanRawInput('  Testers.GRACE25  '),
        'Testers.GRACE25',
      );
      expect(
        InviteCodeParts.cleanRawInput('"Testers.GRACE25"'),
        'Testers.GRACE25',
      );
      expect(
        InviteCodeParts.cleanRawInput("'Testers.GRACE25'"),
        'Testers.GRACE25',
      );
      expect(
        InviteCodeParts.cleanRawInput('“Testers.GRACE25”'),
        'Testers.GRACE25',
      );
      expect(
        InviteCodeParts.cleanRawInput('‘Testers.GRACE25’'),
        'Testers.GRACE25',
      );
      expect(
        InviteCodeParts.cleanRawInput('  " Testers.GRACE25 "  '),
        'Testers.GRACE25',
      );
      expect(
        InviteCodeParts.cleanRawInput('`Testers.GRACE25`'),
        'Testers.GRACE25',
      );

      final parsed = InviteCodeParts.tryParse('  “Testers.GRACE25”  ');
      expect(parsed, isNotNull);
      expect(parsed!.groupId, 'Testers');
      expect(parsed.secret, 'GRACE25');
    });

    test('still rejects malformed codes after cleaning', () {
      expect(InviteCodeParts.tryParse('""'), isNull);
      expect(InviteCodeParts.tryParse('  "notacode"  '), isNull);
      expect(InviteCodeParts.tryParse('"bad/group.secret"'), isNull);
      expect(InviteCodeParts.tryParse('group.bad/secret'), isNull);
    });
  });

  group('InstallReferrerStore', () {
    test(
      'extracts valid invite code from plain, query, and encoded referrers',
      () {
        expect(
          InstallReferrerStore.extractInviteCode('invite=Testers.GRACE25'),
          'Testers.GRACE25',
        );
        expect(
          InstallReferrerStore.extractInviteCode(
            'utm_source=web&invite=Testers.GRACE25&utm_medium=link',
          ),
          'Testers.GRACE25',
        );
        expect(
          InstallReferrerStore.extractInviteCode('invite%3DTesters.GRACE25'),
          'Testers.GRACE25',
        );
        expect(
          InstallReferrerStore.extractInviteCode(
            'invite=%22Testers.GRACE25%22',
          ),
          'Testers.GRACE25',
        );
      },
    );

    test('returns null for absent or malformed referrers', () {
      expect(InstallReferrerStore.extractInviteCode(null), isNull);
      expect(InstallReferrerStore.extractInviteCode(''), isNull);
      expect(
        InstallReferrerStore.extractInviteCode(
          'utm_source=google-play&utm_medium=organic',
        ),
        isNull,
      );
      expect(InstallReferrerStore.extractInviteCode('invite=badcode'), isNull);
      expect(
        InstallReferrerStore.extractInviteCode('invite=bad/group.secret'),
        isNull,
      );
    });

    test(
      'reads Google Play referrer once and caches locally in SharedPreferences',
      () async {
        final service = _FakeInstallReferrerService(
          rawReferrer: 'invite=Testers.GRACE25',
        );

        final first = await InstallReferrerStore.loadOrFetchInviteCode(
          service: service,
        );
        expect(first, 'Testers.GRACE25');
        expect(service.readCount, 1);

        final second = await InstallReferrerStore.loadOrFetchInviteCode(
          service: service,
        );
        expect(second, 'Testers.GRACE25');
        expect(service.readCount, 1);

        await InstallReferrerStore.clearSavedInviteCode();
        final afterClear = await InstallReferrerStore.loadOrFetchInviteCode(
          service: service,
        );
        expect(afterClear, isNull);
        expect(service.readCount, 1);
      },
    );

    test('silently returns null when reading referrer throws', () async {
      final service = _FakeInstallReferrerService(shouldThrow: true);
      final result = await InstallReferrerStore.loadOrFetchInviteCode(
        service: service,
      );
      expect(result, isNull);
      expect(service.readCount, 1);
    });
  });

  group('JoinGroupScreen volunteer sign-up flow', () {
    Future<
      ({
        FakeMembershipRepository repo,
        StudyProgressController progress,
        AuthConsentController auth,
      })
    >
    createControllers({String uid = 'uid-volunteer'}) async {
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3, 10));
      final repo = FakeMembershipRepository(
        serverClock: clock,
        groups: {
          'Testers': GroupMetadata(
            id: 'Testers',
            name: 'Testers',
            startsAt: DateTime.utc(2026, 5, 31, 22),
            closesAt: DateTime.utc(2026, 7, 31, 22),
            enabled: true,
          ),
        },
        invites: {
          'GRACE25': FakeInvite(
            groupId: 'Testers',
            enabled: true,
            expiresAt: DateTime.utc(2026, 7, 31, 22),
          ),
        },
      );
      final progress = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      await progress.loadForUser(uid);

      final auth = AuthConsentController(
        authService: FakeAuthService(
          user: AuthUser(
            uid: uid,
            displayName: 'Volunteer',
            email: 'volunteer@example.com',
          ),
        ),
        consentRepository: FakeConsentRepository(
          policyVersion: '1.0',
          initialRecords: {
            uid: UserConsentRecord(
              policyVersion: '1.0',
              acceptedAt: DateTime.utc(2026, 6, 1),
            ),
          },
        ),
      );
      await auth.initialize();
      return (repo: repo, progress: progress, auth: auth);
    }

    testWidgets(
      'pre-fills invite code from referrer, shows message, and never auto-joins without a tap',
      (WidgetTester tester) async {
        final ctx = await createControllers();
        addTearDown(ctx.repo.dispose);
        addTearDown(ctx.progress.dispose);
        addTearDown(ctx.auth.dispose);

        final referrer = _FakeInstallReferrerService(
          rawReferrer: 'invite=Testers.GRACE25',
        );

        await tester.pumpWidget(
          _wrapWithTheme(
            JoinGroupScreen(
              progressController: ctx.progress,
              authConsentController: ctx.auth,
              installReferrerService: referrer,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final field = tester.widget<TextField>(
          find.byKey(const Key('invite_code_field')),
        );
        expect(field.controller?.text, 'Testers.GRACE25');
        expect(find.byKey(const Key('join_prefilled_notice')), findsOneWidget);
        expect(
          find.text('Your group code is filled in. Tap Join.'),
          findsOneWidget,
        );
        // Must NOT auto-join before the user taps Join.
        expect(ctx.progress.status, isNot(MembershipLoadStatus.ready));
        expect(ctx.progress.member, isNull);

        await tester.tap(find.byKey(const Key('join_group_button')));
        await tester.pumpAndSettle();

        expect(ctx.progress.status, MembershipLoadStatus.ready);
        expect(ctx.progress.member?.groupId, 'Testers');
      },
    );

    testWidgets(
      'absent or malformed referrer leaves field empty with no prefill message',
      (WidgetTester tester) async {
        for (final raw in <String?>[
          null,
          '',
          'utm_source=organic',
          'invite=bad',
        ]) {
          SharedPreferences.setMockInitialValues({});
          final ctx = await createControllers();
          final referrer = _FakeInstallReferrerService(rawReferrer: raw);

          await tester.pumpWidget(
            _wrapWithTheme(
              JoinGroupScreen(
                progressController: ctx.progress,
                authConsentController: ctx.auth,
                installReferrerService: referrer,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final field = tester.widget<TextField>(
            find.byKey(const Key('invite_code_field')),
          );
          expect(field.controller?.text, isEmpty, reason: 'raw=$raw');
          expect(
            find.byKey(const Key('join_prefilled_notice')),
            findsNothing,
            reason: 'raw=$raw',
          );

          ctx.repo.dispose();
          ctx.progress.dispose();
          ctx.auth.dispose();
        }
      },
    );

    testWidgets(
      'Paste button reads clipboard only when tapped, strips spaces and quotes, and lets user join',
      (WidgetTester tester) async {
        final ctx = await createControllers();
        addTearDown(ctx.repo.dispose);
        addTearDown(ctx.progress.dispose);
        addTearDown(ctx.auth.dispose);

        var clipboardReads = 0;

        await tester.pumpWidget(
          _wrapWithTheme(
            JoinGroupScreen(
              progressController: ctx.progress,
              authConsentController: ctx.auth,
              clipboardReader: () async {
                clipboardReads += 1;
                return '  “Testers.GRACE25”  ';
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(clipboardReads, 0);
        expect(
          find.byKey(const Key('paste_invite_code_button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('paste_invite_code_button')));
        await tester.pumpAndSettle();

        expect(clipboardReads, 1);
        final field = tester.widget<TextField>(
          find.byKey(const Key('invite_code_field')),
        );
        expect(field.controller?.text, 'Testers.GRACE25');
        // Still does not auto-join.
        expect(ctx.progress.member, isNull);

        await tester.tap(find.byKey(const Key('join_group_button')));
        await tester.pumpAndSettle();
        expect(ctx.progress.member?.groupId, 'Testers');
      },
    );

    testWidgets(
      'typed invite code with surrounding quotes and spaces joins cleanly',
      (WidgetTester tester) async {
        final ctx = await createControllers();
        addTearDown(ctx.repo.dispose);
        addTearDown(ctx.progress.dispose);
        addTearDown(ctx.auth.dispose);

        await tester.pumpWidget(
          _wrapWithTheme(
            JoinGroupScreen(
              progressController: ctx.progress,
              authConsentController: ctx.auth,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('invite_code_field')),
          '  "Testers.GRACE25"  ',
        );
        await tester.tap(find.byKey(const Key('join_group_button')));
        await tester.pumpAndSettle();

        expect(ctx.progress.status, MembershipLoadStatus.ready);
        expect(ctx.progress.member?.groupId, 'Testers');
      },
    );
  });

  group('GroupJoinedWelcomeScreen Testers thank-you note', () {
    testWidgets('shows tester thank-you note for Testers group id', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          GroupJoinedWelcomeScreen(
            groupId: 'Testers',
            groupName: 'Early Access Testers',
            onStartDay1: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('group_joined_tester_note')), findsOneWidget);
      expect(
        find.text(
          'Thank you for being an early tester. Please keep the app installed for at least 14 days. If anything looks wrong, use Report a problem in Settings.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows tester thank-you note for Testers group name', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          GroupJoinedWelcomeScreen(groupName: 'Testers', onStartDay1: () {}),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('group_joined_tester_note')), findsOneWidget);
    });

    testWidgets('hides tester thank-you note for non-Testers groups', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          GroupJoinedWelcomeScreen(
            groupId: 'church-pilot-1',
            groupName: 'Cape Town Church Group',
            onStartDay1: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('group_joined_tester_note')), findsNothing);
      expect(
        find.textContaining('Thank you for being an early tester'),
        findsNothing,
      );
    });

    testWidgets(
      'renders cleanly at 200% text scale on a small handset with no overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapWithTheme(
            GroupJoinedWelcomeScreen(
              groupId: 'Testers',
              groupName: 'Testers',
              onStartDay1: () {},
            ),
            textScale: 2.0,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('group_joined_tester_note')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('group_joined_start_day1_button')),
          findsOneWidget,
        );
      },
    );
  });
}
