import 'dart:io';
import 'dart:math' as math;

import 'package:bible_study/main.dart';
import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/models/local_settings_controller.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/screens/journey_complete_screen.dart';
import 'package:bible_study/screens/progress_screen.dart';
import 'package:bible_study/screens/study_finish_screen.dart';
import 'package:bible_study/screens/study_screen.dart';
import 'package:bible_study/screens/today_screen.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/passage_reader.dart';
import 'package:bible_study/widgets/verse_share.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_consent_test.dart';
import 'feedback_widget_test.dart';
import 'local_settings_test.dart';
import 'study_progress_test.dart';

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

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
  group('WCAG AA contrast verification across all 20 theme variants', () {
    test('every theme × light/dark × warm-cream variant meets WCAG AA (>= 4.5:1) and body AAA (>= 7:1)', () {
      for (final colorTheme in AppColorTheme.values) {
        for (final brightness in Brightness.values) {
          for (final warmCream in [false, true]) {
            final p = AppTheme.paletteFor(
              colorTheme: colorTheme,
              brightness: brightness,
              warmCream: warmCream,
            );
            final label =
                '${colorTheme.label}/${brightness.name}/cream=$warmCream';

            // Body ink must exceed WCAG AAA (>= 7.0:1) on both surface and card.
            expect(
              _contrastRatio(p.onSurface, p.surface),
              greaterThanOrEqualTo(7.0),
              reason: '$label onSurface on surface',
            );
            expect(
              _contrastRatio(p.onSurface, p.cardSurface),
              greaterThanOrEqualTo(7.0),
              reason: '$label onSurface on cardSurface',
            );

            // Secondary ink, primary accents, containers, and errors must meet WCAG AA (>= 4.5:1).
            expect(
              _contrastRatio(p.secondaryInk, p.surface),
              greaterThanOrEqualTo(4.5),
              reason: '$label secondaryInk on surface',
            );
            expect(
              _contrastRatio(p.secondaryInk, p.cardSurface),
              greaterThanOrEqualTo(4.5),
              reason: '$label secondaryInk on cardSurface',
            );
            expect(
              _contrastRatio(p.primary, p.surface),
              greaterThanOrEqualTo(4.5),
              reason: '$label primary on surface',
            );
            expect(
              _contrastRatio(p.primary, p.cardSurface),
              greaterThanOrEqualTo(4.5),
              reason: '$label primary on cardSurface',
            );
            expect(
              _contrastRatio(p.onPrimary, p.primary),
              greaterThanOrEqualTo(4.5),
              reason: '$label onPrimary on primary',
            );
            expect(
              _contrastRatio(p.onPrimaryContainer, p.primaryContainer),
              greaterThanOrEqualTo(4.5),
              reason: '$label onPrimaryContainer on primaryContainer',
            );
            expect(
              _contrastRatio(p.onSecondaryContainer, p.secondaryContainer),
              greaterThanOrEqualTo(4.5),
              reason: '$label onSecondaryContainer on secondaryContainer',
            );
            expect(
              _contrastRatio(p.error, p.cardSurface),
              greaterThanOrEqualTo(4.5),
              reason: '$label error on cardSurface',
            );
            expect(
              _contrastRatio(p.onError, p.error),
              greaterThanOrEqualTo(4.5),
              reason: '$label onError on error',
            );
            expect(
              _contrastRatio(p.onErrorContainer, p.errorContainer),
              greaterThanOrEqualTo(4.5),
              reason: '$label onErrorContainer on errorContainer',
            );

            // All 4 Progress tile statuses must meet WCAG AA (>= 4.5:1).
            for (final status in StudyTileStatus.values) {
              final tile = TileStatusStyle.forPalette(p, status);
              expect(
                _contrastRatio(tile.foreground, tile.background),
                greaterThanOrEqualTo(4.5),
                reason: '$label tile ${status.name}',
              );
            }
          }
        }
      }
    });

    test('dark mode overhaul: every theme has non-black surfaces, strictly rising tonal steps, and >= 4.5:1 contrast for all text and part colour pairs', () {
      for (final colorTheme in AppColorTheme.values) {
        for (final warmCream in [false, true]) {
          for (final highContrast in [false, true]) {
            final theme = AppTheme.dark(
              colorTheme: colorTheme,
              warmCream: warmCream,
              highContrast: highContrast,
            );
            final cs = theme.colorScheme;
            final p = AppTheme.paletteFor(
              colorTheme: colorTheme,
              brightness: Brightness.dark,
              warmCream: warmCream,
              highContrast: highContrast,
            );
            final label =
                'dark/${colorTheme.label}/cream=$warmCream/hc=$highContrast';

            // No pure black; clear tonal ladder from lowest -> highest.
            expect(cs.surface, isNot(const Color(0xFF000000)), reason: label);
            expect(
              cs.surfaceContainerLowest.computeLuminance(),
              lessThan(cs.surface.computeLuminance()),
              reason: '$label lowest < surface',
            );
            expect(
              cs.surface.computeLuminance(),
              lessThan(cs.surfaceContainerLow.computeLuminance()),
              reason: '$label surface < low',
            );
            expect(
              cs.surfaceContainerLow.computeLuminance(),
              lessThan(cs.surfaceContainer.computeLuminance()),
              reason: '$label low < container (cards)',
            );
            expect(
              cs.surfaceContainer.computeLuminance(),
              lessThan(cs.surfaceContainerHigh.computeLuminance()),
              reason: '$label container < high (sheets/dialogs)',
            );
            expect(
              cs.surfaceContainerHigh.computeLuminance(),
              lessThan(cs.surfaceContainerHighest.computeLuminance()),
              reason: '$label high < highest',
            );

            // Main ColorScheme text pairs (>= 4.5:1).
            expect(
              _contrastRatio(cs.onSurface, cs.surface),
              greaterThanOrEqualTo(4.5),
              reason: '$label onSurface on surface',
            );
            expect(
              _contrastRatio(cs.onSurface, cs.surfaceContainer),
              greaterThanOrEqualTo(4.5),
              reason: '$label onSurface on surfaceContainer',
            );
            expect(
              _contrastRatio(cs.onSurface, cs.surfaceContainerHigh),
              greaterThanOrEqualTo(4.5),
              reason: '$label onSurface on surfaceContainerHigh',
            );
            expect(
              _contrastRatio(cs.onPrimary, cs.primary),
              greaterThanOrEqualTo(4.5),
              reason: '$label onPrimary on primary',
            );
            expect(
              _contrastRatio(cs.onPrimaryContainer, cs.primaryContainer),
              greaterThanOrEqualTo(4.5),
              reason: '$label onPrimaryContainer on primaryContainer',
            );
            expect(
              _contrastRatio(cs.onSecondary, cs.secondary),
              greaterThanOrEqualTo(4.5),
              reason: '$label onSecondary on secondary',
            );
            expect(
              _contrastRatio(cs.onSecondaryContainer, cs.secondaryContainer),
              greaterThanOrEqualTo(4.5),
              reason: '$label onSecondaryContainer on secondaryContainer',
            );
            expect(
              _contrastRatio(cs.primary, cs.surfaceContainerHighest),
              greaterThanOrEqualTo(4.5),
              reason: '$label primary on surfaceContainerHighest (segmented)',
            );
            expect(
              _contrastRatio(cs.onInverseSurface, cs.inverseSurface),
              greaterThanOrEqualTo(4.5),
              reason: '$label snackbar text',
            );
            expect(
              _contrastRatio(cs.inversePrimary, cs.inverseSurface),
              greaterThanOrEqualTo(4.5),
              reason: '$label snackbar action',
            );

            // All 4 Gospel part colours must meet >= 4.5:1 on dark surface,
            // cards, and elevated chip containers.
            for (final part in StudyPart.values) {
              final accent = AppTheme.partAccentForPalette(p, part);
              expect(
                _contrastRatio(accent, cs.surface),
                greaterThanOrEqualTo(4.5),
                reason: '$label part ${part.name} on surface',
              );
              expect(
                _contrastRatio(accent, cs.surfaceContainer),
                greaterThanOrEqualTo(4.5),
                reason: '$label part ${part.name} on cardSurface',
              );
              expect(
                _contrastRatio(accent, cs.surfaceContainerHigh),
                greaterThanOrEqualTo(4.5),
                reason: '$label part ${part.name} on surfaceContainerHigh',
              );
            }

            // Done solid circle ink on border fill must meet >= 4.5:1.
            final doneTile = TileStatusStyle.forPalette(
              p,
              StudyTileStatus.done,
            );
            expect(
              _contrastRatio(doneTile.filledForeground, doneTile.border),
              greaterThanOrEqualTo(4.5),
              reason: '$label done filled circle contrast',
            );
          }
        }
      }
    });
  });

  group('Appearance persistence & Today greeting', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});
    });

    test('defaults to Light night mode, Blush & Butter theme, warmCream off, and persists across restarts', () async {
      final controller = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.initialize(
        onReminderTap: () {},
        remainingActiveDays: 10,
      );
      expect(controller.themeMode, AppThemeMode.light);
      expect(controller.colorTheme, AppColorTheme.blush);
      expect(controller.warmCreamBackground, isFalse);

      await controller.setThemeMode(AppThemeMode.dark);
      await controller.setColorTheme(AppColorTheme.lavender);
      await controller.setWarmCreamBackground(true);

      // Clearing account reminders on sign-out must NOT reset device appearance.
      await controller.cancelAllReminders();

      final restarted = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(restarted.dispose);
      await restarted.initialize(onReminderTap: () {}, remainingActiveDays: 10);

      expect(restarted.themeMode, AppThemeMode.dark);
      expect(restarted.colorTheme, AppColorTheme.lavender);
      expect(restarted.warmCreamBackground, isTrue);
    });

    test(
      'preserves previously saved theme and night mode for existing users',
      () async {
        SharedPreferences.setMockInitialValues({
          LocalSettingsController.themeModeKey: AppThemeMode.system.storageKey,
          LocalSettingsController.colorThemeKey:
              AppColorTheme.classic.storageKey,
        });

        final controller = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        addTearDown(controller.dispose);

        await controller.initialize(
          onReminderTap: () {},
          remainingActiveDays: 10,
        );
        expect(controller.themeMode, AppThemeMode.system);
        expect(controller.colorTheme, AppColorTheme.classic);
        expect(controller.warmCreamBackground, isFalse);
      },
    );

    test('preserves previously saved theme and night mode for existing users', () async {
      SharedPreferences.setMockInitialValues({
        LocalSettingsController.themeModeKey: AppThemeMode.system.storageKey,
        LocalSettingsController.colorThemeKey: AppColorTheme.classic.storageKey,
      });

      final controller = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.initialize(
        onReminderTap: () {},
        remainingActiveDays: 10,
      );
      expect(controller.themeMode, AppThemeMode.system);
      expect(controller.colorTheme, AppColorTheme.classic);
      expect(controller.warmCreamBackground, isFalse);
    });

    test('greetingForInstant returns morning, afternoon, and evening in Cape Town time', () {
      // 06:00 UTC == 08:00 SAST -> Good morning
      expect(
        TodayScreen.greetingForInstant(DateTime.utc(2026, 6, 3, 6, 0)),
        'Good morning',
      );
      // 12:00 UTC == 14:00 SAST -> Good afternoon
      expect(
        TodayScreen.greetingForInstant(DateTime.utc(2026, 6, 3, 12, 0)),
        'Good afternoon',
      );
      // 18:00 UTC == 20:00 SAST -> Good evening
      expect(
        TodayScreen.greetingForInstant(DateTime.utc(2026, 6, 3, 18, 0)),
        'Good evening',
      );
    });
  });

  group('Appearance & warm Today widget integration', () {
    final testRepository = StudyRepository(bundle: _LocalFileAssetBundle());

    setUp(() {
      SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});
    });

    testWidgets(
      'Settings switches Night mode, Colour theme, and Warm cream live; Today renders warm greeting, badges, and encouragement at 200% scale on 320x568 without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-design',
          clock: clock,
        );
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          scheduleMidnightTimer: false,
        );
        final settings = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        addTearDown(repo.dispose);
        addTearDown(progress.dispose);
        addTearDown(settings.dispose);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(2.0),
            ),
            child: BibleStudyApp(
              studyRepository: testRepository,
              progressController: progress,
              settingsController: settings,
              authService: FakeAuthService(
                user: const AuthUser(
                  uid: 'uid-design',
                  displayName: 'Design Tester',
                  email: 'design@example.com',
                ),
              ),
              consentRepository: FakeConsentRepository(
                policyVersion: '1.0',
                initialRecords: {
                  'uid-design': UserConsentRecord(
                    policyVersion: '1.0',
                    acceptedAt: DateTime.utc(2026, 6, 1),
                  ),
                },
              ),
              passageReaderAdapter: EsvPassageReaderAdapter(
                launcher: (_) async => true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Warm Today screen elements visible with zero overflow at 200% on 320x568.
        expect(find.textContaining('Good morning'), findsOneWidget);
        expect(find.byKey(const Key('today_study_eyebrow')), findsOneWidget);
        expect(find.byKey(const Key('today_streak_summary')), findsOneWidget);
        expect(find.byKey(const Key('today_group_count_card')), findsOneWidget);
        expect(find.byKey(const Key('today_encouragement')), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Open Settings -> Appearance and switch to Dark + Sage + Warm cream.
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();

        final settingsScroll = find.byType(Scrollable).last;
        final darkChip = find.byKey(const Key('theme_mode_dark'));
        await tester.scrollUntilVisible(
          darkChip,
          250,
          scrollable: settingsScroll,
        );
        await tester.ensureVisible(darkChip);
        await tester.pumpAndSettle();
        await tester.tap(darkChip);
        await tester.pumpAndSettle();

        final sageTile = find.byKey(const Key('color_theme_sage'));
        await tester.scrollUntilVisible(
          sageTile,
          250,
          scrollable: settingsScroll,
        );
        await tester.ensureVisible(sageTile);
        await tester.pumpAndSettle();
        await tester.tap(sageTile);
        await tester.pumpAndSettle();

        final warmCreamSwitch = find.byKey(const Key('warm_cream_switch'));
        await tester.drag(settingsScroll, const Offset(0, -320));
        await tester.pumpAndSettle();
        final switchControl = find.descendant(
          of: warmCreamSwitch,
          matching: find.byType(Switch),
        );
        await tester.ensureVisible(switchControl);
        await tester.pumpAndSettle();
        await tester.tap(switchControl);
        await tester.pumpAndSettle();

        expect(settings.themeMode, AppThemeMode.dark);
        expect(settings.colorTheme, AppColorTheme.sage);
        expect(settings.warmCreamBackground, isTrue);

        final materialApp = tester.widget<MaterialApp>(
          find.byType(MaterialApp),
        );
        expect(materialApp.themeMode, ThemeMode.dark);
        expect(
          materialApp.darkTheme?.scaffoldBackgroundColor,
          const Color(0xFF191612),
        );
        expect(tester.takeException(), isNull);

        // Switch back to Today in Dark + Sage + Warm cream at 200% -> zero overflow!
        await tester.tap(find.text('Today'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Today, Lesson, Finish, JourneyComplete, Progress, and VerseShare render cleanly in dark mode with Large text and 200% scale (including Blush, Sky, and high contrast)',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final studies = await testRepository.loadStudies();
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 25));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-dark-screens',
          completedCount: 1,
          clock: clock,
        );
        final connectivity = FakeConnectivityMonitor();
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: connectivity,
          scheduleMidnightTimer: false,
        );
        addTearDown(repo.dispose);
        addTearDown(connectivity.dispose);
        addTearDown(progress.dispose);
        await progress.loadForUser('uid-dark-screens');

        final adapter = EsvPassageReaderAdapter(launcher: (_) async => true);

        Widget wrapDark(
          Widget child, {
          required String tag,
          required AppColorTheme colorTheme,
          bool highContrast = false,
        }) {
          return MaterialApp(
            key: ValueKey<String>(tag),
            theme: AppTheme.dark(
              textSize: AppTextSize.large,
              colorTheme: colorTheme,
              highContrast: highContrast,
            ),
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(320, 568),
                textScaler: const TextScaler.linear(2.0),
                highContrast: highContrast,
                disableAnimations: true,
              ),
              child: child,
            ),
          );
        }

        // 1. Today in dark Blush & Butter.
        await tester.pumpWidget(
          wrapDark(
            Scaffold(
              body: TodayScreen(
                studies: studies,
                progressController: progress,
                onOpenStudy: (_) {},
                onOpenProgress: () {},
                firstName: 'Reader',
              ),
            ),
            tag: 'dark_today_blush',
            colorTheme: AppColorTheme.blush,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('start_today_study_button')),
          findsOneWidget,
        );

        // 2. Lesson (Day 1 completed -> shows header, thread chip, CarryVerseCard) in dark Sky,
        // and tapping the thread chip opens thread_note_sheet cleanly.
        await tester.pumpWidget(
          wrapDark(
            StudyScreen(
              study: studies[0],
              progressController: progress,
              passageReaderAdapter: adapter,
              feedbackRepository: FakeFeedbackRepository(),
              allStudies: studies,
            ),
            tag: 'dark_lesson_sky',
            colorTheme: AppColorTheme.sky,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final threadChip = find.byKey(const Key('lesson_header_thread'));
        await tester.scrollUntilVisible(threadChip, 250);
        await tester.ensureVisible(threadChip);
        await tester.pumpAndSettle();
        await tester.tap(threadChip);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('thread_note_sheet')), findsOneWidget);
        expect(tester.takeException(), isNull);
        final closeSheetBtn = find.byKey(const Key('thread_note_close_button'));
        await tester.ensureVisible(closeSheetBtn);
        await tester.pumpAndSettle();
        await tester.tap(closeSheetBtn);
        await tester.pumpAndSettle();

        // 3. Finish screen in dark Lavender.
        await tester.pumpWidget(
          wrapDark(
            StudyFinishScreen(study: studies[4], nextStudy: studies[5]),
            tag: 'dark_finish_lavender',
            colorTheme: AppColorTheme.lavender,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('finish_done_button')), findsOneWidget);

        // 4. Progress screen in dark High Contrast Classic.
        await tester.pumpWidget(
          wrapDark(
            Scaffold(
              body: ProgressScreen(
                studies: studies,
                progressController: progress,
                onOpenStudy: (_) {},
              ),
            ),
            tag: 'dark_progress_hc',
            colorTheme: AppColorTheme.classic,
            highContrast: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('progress_rhythm_card')), findsOneWidget);

        // 5. JourneyCompleteScreen in dark Sage.
        await tester.pumpWidget(
          wrapDark(
            JourneyCompleteScreen(
              studies: studies,
              passageReaderAdapter: adapter,
            ),
            tag: 'dark_journey_sage',
            colorTheme: AppColorTheme.sage,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 6. VerseShareScreen in dark mode: surrounding scaffold is dark, while
        // VerseShareCard itself stays light & pastel.
        await tester.pumpWidget(
          wrapDark(
            VerseShareScreen(study: studies[0]),
            tag: 'dark_share_classic',
            colorTheme: AppColorTheme.classic,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final cardContainer = tester.widget<Container>(
          find
              .descendant(
                of: find.byKey(const Key('verse_share_card')),
                matching: find.byType(Container),
              )
              .first,
        );
        final cardColor = (cardContainer.decoration as BoxDecoration).color!;
        expect(cardColor.computeLuminance(), greaterThan(0.7));
      },
    );
  });
}
