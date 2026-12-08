import 'package:bible_study/main.dart';
import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/services/feedback_repository.dart';
import 'package:bible_study/services/legal_links.dart';
import 'package:bible_study/services/reminder_service_web.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_consent_test.dart';
import 'study_progress_test.dart';

class _NoopFeedbackRepository implements FeedbackRepository {
  @override
  Future<void> submitFeedback({
    required FeedbackType type,
    required String message,
    required String appVersion,
  }) async {}
}

void main() {
  testWidgets(
    'Full iPhone-size (390x844) Chrome web walkthrough: sign in, join group, Welcome, Today, full lesson, finish, verse share, progress, settings, theme, dark mode, delete account dialog (cancel), and wide-screen 560px rounded frame',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({});

      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      const webUser = AuthUser(
        uid: 'uid-web-preview',
        displayName: 'Preview Reader',
        email: 'preview@example.com',
      );
      final authService = FakeAuthService(
        nextOutcome: const SignInSuccess(webUser),
      );
      final consentRepo = FakeConsentRepository(policyVersion: '1.0');
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final membershipRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-web-preview',
        includeMember: false,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor();
      final progress = StudyProgressController(
        repository: membershipRepo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
      );
      // On Chrome (kIsWeb), exercises createDefaultReminderService() directly
      // (WebNoOpReminderService). On VM tests (defaultTargetPlatform == android),
      // uses WebNoOpReminderService to simulate the web platform cleanly.
      final settings = LocalSettingsController(
        reminderService: kIsWeb ? null : const WebNoOpReminderService(),
      );
      addTearDown(membershipRepo.dispose);
      addTearDown(connectivity.dispose);
      addTearDown(progress.dispose);
      addTearDown(settings.dispose);

      final openedUris = <Uri>[];
      await tester.pumpWidget(
        BibleStudyApp(
          studyRepository: const StudyRepository(),
          progressController: progress,
          settingsController: settings,
          authService: authService,
          consentRepository: consentRepo,
          feedbackRepository: _NoopFeedbackRepository(),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (uri) async {
              openedUris.add(uri);
              return true;
            },
          ),
          legalLinkLauncher: LegalLinkLauncher(
            reachabilityChecker: (_) async => true,
            launcher: (_) async => true,
          ),
          onRemoveNativeSplash: () {},
        ),
      );
      await tester.pumpAndSettle();

      if (kIsWeb) {
        expect(settings.remindersSupported, isFalse);
        // At iPhone width (390px), WebPhoneFrame renders full-bleed.
        expect(find.byKey(const Key('web_phone_frame_backdrop')), findsNothing);
      }

      // 1. First-launch welcome -> Consent -> Google Sign-in.
      expect(
        find.byKey(const Key('first_launch_welcome_screen')),
        findsOneWidget,
      );
      expect(find.text('Welcome to Bible Study: John'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('first_launch_get_started_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('A quick note on your privacy'), findsOneWidget);
      final checkbox = find.byKey(const Key('consent_checkbox'));
      await tester.scrollUntilVisible(checkbox, 250);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      final consentContinue = find.byKey(const Key('consent_continue_button'));
      await tester.ensureVisible(consentContinue);
      await tester.tap(consentContinue);
      await tester.pumpAndSettle();

      expect(find.text('Sign in with Google'), findsOneWidget);
      await tester.tap(find.byKey(const Key('google_sign_in_button')));
      await tester.pumpAndSettle();

      // 2. Join group.
      expect(find.text('Enter your invite code'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('invite_code_field')),
        'pilot-1.valid-secret',
      );
      await tester.tap(find.byKey(const Key('join_group_button')));
      await tester.pumpAndSettle();

      // 3. One-time Welcome page -> Begin -> Today.
      expect(find.byKey(const Key('purpose_welcome_screen')), findsOneWidget);
      final beginBtn = find.byKey(const Key('purpose_welcome_begin_button'));
      await tester.ensureVisible(beginBtn);
      await tester.tap(beginBtn);
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('today_day_label'))).data,
        'Day 1 of 25',
      );
      expect(find.text('Day 1 of 25'), findsWidgets);
      expect(find.textContaining('catch up'), findsNothing);
      expect(find.text("Start today's study"), findsOneWidget);

      // 4. Full lesson (Day 1): thread badge sheet + guided pace -> Mark as done.
      await tester.ensureVisible(
        find.byKey(const Key('start_today_study_button')),
      );
      await tester.tap(find.byKey(const Key('start_today_study_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('lesson_header_thread')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('thread_note_sheet')), findsOneWidget);
      await tester.tap(find.byKey(const Key('thread_note_close_button')));
      await tester.pumpAndSettle();

      for (var step = 0; step < 6; step++) {
        final continueBtn = find.byKey(const Key('study_continue_button'));
        await tester.scrollUntilVisible(continueBtn, 300);
        await tester.ensureVisible(continueBtn);
        await tester.pump();
        await tester.tap(continueBtn);
        await tester.pumpAndSettle();
      }

      // Open ESV link during the lesson and confirm no error.
      await tester.scrollUntilVisible(find.text('Read on ESV.org'), -300);
      await tester.tap(find.text('Read on ESV.org'));
      await tester.pumpAndSettle();
      expect(openedUris, [Uri.parse('https://www.esv.org/John+1:1-18/')]);

      final markDone = find.byKey(const Key('mark_as_done_button'));
      await tester.scrollUntilVisible(markDone, 300);
      await tester.tap(markDone);
      await tester.pumpAndSettle();

      // 5. Finish screen -> Verse share -> Copy text -> Back -> Done.
      expect(find.byKey(const Key('finish_title')), findsOneWidget);
      expect(find.text('Day 1 done'), findsOneWidget);

      final shareBtn = find.byKey(const Key('finish_share_button'));
      await tester.ensureVisible(shareBtn);
      await tester.tap(shareBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('verse_share_card')), findsOneWidget);
      final copyBtn = find.byKey(const Key('verse_copy_text_button'));
      await tester.ensureVisible(copyBtn);
      await tester.tap(copyBtn);
      await tester.pumpAndSettle();
      expect(copiedText, contains('John 1:14 (ESV)'));
      expect(find.text('Verse copied.'), findsOneWidget);

      await tester.pageBack();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      final finishDone = find.byKey(const Key('finish_done_button'));
      await tester.ensureVisible(finishDone);
      await tester.tap(finishDone);
      await tester.pumpAndSettle();
      expect(find.text('All caught up for today'), findsOneWidget);

      // 6. Progress tab.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Progress'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('study_tile_1')), findsOneWidget);
      expect(find.byKey(const Key('progress_rhythm_card')), findsOneWidget);

      // 7. Settings: NO reminders on web, theme change, dark mode, delete dialog (Cancel).
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Settings'),
        ),
      );
      await tester.pumpAndSettle();

      if (kIsWeb) {
        expect(find.byKey(const Key('daily_reminder_section')), findsNothing);
        expect(find.text('Daily reminder'), findsNothing);
        expect(find.text('Reminders not arriving?'), findsNothing);
      }

      // Verify default theme is Blush & Butter + Light, then switch to Galilee Morning and Dark mode.
      expect(settings.colorTheme, AppColorTheme.blush);
      expect(settings.themeMode, AppThemeMode.light);

      final skySwatch = find.byKey(const Key('color_theme_sky'));
      await tester.scrollUntilVisible(skySwatch, 250);
      await tester.tap(skySwatch);
      await tester.pumpAndSettle();
      expect(settings.colorTheme, AppColorTheme.sky);

      final darkOption = find.byKey(const Key('theme_mode_dark'));
      await tester.scrollUntilVisible(darkOption, 250);
      await tester.tap(darkOption);
      await tester.pumpAndSettle();
      expect(settings.themeMode, AppThemeMode.dark);

      // Open Delete account confirmation dialog and Cancel (do NOT delete).
      final deleteBtn = find.byKey(const Key('settings_delete_account_button'));
      await tester.scrollUntilVisible(deleteBtn, 250);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This permanently deletes your progress and your sign-in. You can rejoin later with an invite code.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('cancel_delete_account_button')));
      await tester.pumpAndSettle();
      expect(authService.deleteCalls, 0);
      expect(consentRepo.deletedUids, isEmpty);

      // 8. Wide-screen laptop viewport (1280x800): WebPhoneFrame centres at 560px on web.
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      if (kIsWeb) {
        final frameBox = find.byKey(const Key('web_phone_frame_box'));
        expect(frameBox, findsOneWidget);
        expect(tester.getSize(frameBox).width, WebPhoneFrame.maxPhoneWidth);
      }

      expect(tester.takeException(), isNull);
    },
  );
}
