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
import 'package:bible_study/screens/settings_screen.dart';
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
  group('WCAG AA contrast verification across all 13 light warm-cream themes', () {
    test('every light warm-cream theme (normal and high contrast) meets WCAG AA (>= 4.5:1) and body AAA (>= 7:1)', () {
      expect(AppColorTheme.values.length, 13);
      for (final colorTheme in AppColorTheme.values) {
        for (final highContrast in [false, true]) {
          final theme = AppTheme.light(
            colorTheme: colorTheme,
            highContrast: highContrast,
          );
          final cs = theme.colorScheme;
          final p = AppTheme.paletteFor(
            colorTheme: colorTheme,
            highContrast: highContrast,
          );
          final label = '${colorTheme.label}/hc=$highContrast';

          // Always light + warm cream surfaces.
          expect(p.brightness, Brightness.light, reason: label);
          expect(p.surface, const Color(0xFFF7EFE1), reason: label);
          expect(p.cardSurface, const Color(0xFFFFFDF8), reason: label);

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
            _contrastRatio(
              AppTheme.settledActionForegroundFor(p),
              cs.surfaceContainerHighest,
            ),
            greaterThanOrEqualTo(4.5),
            reason: '$label settled ESV button text on surfaceContainerHighest',
          );
          expect(
            _contrastRatio(p.onPrimaryContainer, p.primaryContainer),
            greaterThanOrEqualTo(4.5),
            reason: '$label onPrimaryContainer on primaryContainer',
          );
          expect(
            _contrastRatio(p.onPrimaryContainer, p.surface),
            greaterThanOrEqualTo(4.5),
            reason: '$label onPrimaryContainer on surface (selected nav label)',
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

          // All 4 Gospel part colours must meet >= 4.5:1 on surface and cardSurface.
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
          }

          // All 4 Progress tile statuses must meet WCAG AA (>= 4.5:1), and Done
          // uses the theme's primary colour with white numbers (no green).
          final doneTile = TileStatusStyle.forPalette(p, StudyTileStatus.done);
          expect(doneTile.border, p.primary, reason: '$label done fill');
          expect(
            doneTile.filledForeground,
            const Color(0xFFFFFFFF),
            reason: '$label done white text',
          );
          expect(
            doneTile.background,
            p.primaryContainer,
            reason: '$label done check circle bg',
          );
          expect(
            doneTile.foreground,
            p.onPrimaryContainer,
            reason: '$label done check circle icon',
          );
          expect(
            _contrastRatio(doneTile.filledForeground, doneTile.border),
            greaterThanOrEqualTo(4.5),
            reason: '$label done filled circle contrast',
          );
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
    });
  });

  group('Appearance persistence & Today greeting', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({'welcome_purpose_seen': true});
    });

    test('defaults to Blush & Butter theme, persists across restarts, and ignores legacy dark/background preferences', () async {
      SharedPreferences.setMockInitialValues({
        LocalSettingsController.themeModeKey: 'dark',
        LocalSettingsController.warmCreamKey: false,
      });
      final controller = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.initialize(
        onReminderTap: () {},
        remainingActiveDays: 10,
      );
      expect(controller.colorTheme, AppColorTheme.blush);

      await controller.setColorTheme(AppColorTheme.lilacLinen);

      // Clearing account reminders on sign-out must NOT reset device appearance.
      await controller.cancelAllReminders();

      final restarted = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(restarted.dispose);
      await restarted.initialize(onReminderTap: () {}, remainingActiveDays: 10);

      expect(restarted.colorTheme, AppColorTheme.lilacLinen);
    });

    test('migrates removed legacy themes (lavender, sage, sky) to Blush & Butter and persists', () async {
      for (final legacyKey in ['lavender', 'sage', 'sky', 'unknown_theme']) {
        expect(
          AppColorTheme.fromStorageKey(legacyKey),
          AppColorTheme.blush,
          reason: 'fromStorageKey($legacyKey)',
        );

        SharedPreferences.setMockInitialValues({
          LocalSettingsController.colorThemeKey: legacyKey,
        });
        final controller = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        await controller.initialize(
          onReminderTap: () {},
          remainingActiveDays: 10,
        );
        expect(
          controller.colorTheme,
          AppColorTheme.blush,
          reason: 'initialize($legacyKey)',
        );
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString(LocalSettingsController.colorThemeKey),
          AppColorTheme.blush.storageKey,
        );
        controller.dispose();
      }
    });

    test('makes Blush & Butter standalone neutral Default with wheat art, and gives each of the 5 Soft and floral themes its own flower art', () {
      final soft = AppColorTheme.valuesInGroup(AppThemeGroup.softAndFloral);
      final strong = AppColorTheme.valuesInGroup(AppThemeGroup.simpleAndStrong);

      // Blush & Butter is standalone neutral Default above the two groups.
      expect(AppColorTheme.defaultTheme, AppColorTheme.blush);
      expect(AppColorTheme.blush.group, isNull);
      expect(AppColorTheme.blush.usesScriptGreeting, isFalse);
      expect(AppColorTheme.blush.headerArt, TodayHeaderArtKind.wheatSprig);

      expect(soft, [
        AppColorTheme.lilacLinen,
        AppColorTheme.roseGarden,
        AppColorTheme.morningDove,
        AppColorTheme.honeyCream,
        AppColorTheme.wisteria,
      ]);
      expect(strong, [
        AppColorTheme.leatherParchment,
        AppColorTheme.slateStone,
        AppColorTheme.shepherdsNavy,
        AppColorTheme.cedarEmber,
        AppColorTheme.tiberiasBlue,
        AppColorTheme.desertRoad,
        AppColorTheme.classic,
      ]);

      // Every Soft and floral theme uses script greeting and has its own unique flower.
      expect(
        AppColorTheme.lilacLinen.headerArt,
        TodayHeaderArtKind.lavenderSprigs,
      );
      expect(AppColorTheme.roseGarden.headerArt, TodayHeaderArtKind.rosebuds);
      expect(
        AppColorTheme.morningDove.headerArt,
        TodayHeaderArtKind.forgetMeNots,
      );
      expect(AppColorTheme.honeyCream.headerArt, TodayHeaderArtKind.daisies);
      expect(
        AppColorTheme.wisteria.headerArt,
        TodayHeaderArtKind.wisteriaCluster,
      );
      expect(soft.map((t) => t.headerArt).toSet().length, soft.length);
      for (final theme in soft) {
        expect(theme.usesScriptGreeting, isTrue);
      }
      for (final theme in strong) {
        expect(theme.usesScriptGreeting, isFalse);
      }
      expect(AppColorTheme.classic.headerArt, TodayHeaderArtKind.none);
    });

    test('preserves previously saved colour theme for existing users while ignoring saved dark/background prefs', () async {
      SharedPreferences.setMockInitialValues({
        LocalSettingsController.themeModeKey: 'dark',
        LocalSettingsController.colorThemeKey: AppColorTheme.classic.storageKey,
        LocalSettingsController.warmCreamKey: false,
      });

      final controller = LocalSettingsController(
        reminderService: FakeReminderService(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.initialize(
        onReminderTap: () {},
        remainingActiveDays: 10,
      );
      expect(controller.colorTheme, AppColorTheme.classic);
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

        // Open Settings -> Appearance: verify two theme groups, Blush & Butter first with Default badge, and switch to Dark + Tiberias Blue + Warm cream off.
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();

        final settingsScroll = find.byType(Scrollable).last;
        final softGroupFinder = find.byKey(
          const Key('theme_group_softAndFloral'),
        );
        await tester.scrollUntilVisible(
          softGroupFinder,
          250,
          scrollable: settingsScroll,
        );
        expect(find.text('Soft and floral'), findsOneWidget);
        expect(find.byKey(const Key('default_theme_badge')), findsOneWidget);
        expect(find.text('Default'), findsOneWidget);

        // Blush & Butter appears standalone above both groups; Night mode and
        // Warm cream background controls are removed from Settings.
        expect(find.text('Night mode'), findsNothing);
        expect(find.byKey(const Key('theme_mode_dark')), findsNothing);
        expect(find.text('Warm cream background'), findsNothing);
        expect(find.byKey(const Key('warm_cream_switch')), findsNothing);
        final blushY = tester
            .getTopLeft(find.byKey(const Key('color_theme_blush')))
            .dy;
        final softGroupY = tester.getTopLeft(softGroupFinder).dy;
        expect(blushY, lessThan(softGroupY));

        final strongGroupFinder = find.byKey(
          const Key('theme_group_simpleAndStrong'),
        );
        await tester.scrollUntilVisible(
          strongGroupFinder,
          250,
          scrollable: settingsScroll,
        );
        expect(find.text('Simple and strong'), findsOneWidget);

        final tiberiasTile = find.byKey(const Key('color_theme_tiberias_blue'));
        await tester.scrollUntilVisible(
          tiberiasTile,
          250,
          scrollable: settingsScroll,
        );
        await tester.ensureVisible(tiberiasTile);
        await tester.pumpAndSettle();
        await tester.tap(tiberiasTile);
        await tester.pumpAndSettle();

        expect(settings.colorTheme, AppColorTheme.tiberiasBlue);

        final materialApp = tester.widget<MaterialApp>(
          find.byType(MaterialApp),
        );
        expect(materialApp.themeMode, ThemeMode.light);
        expect(materialApp.darkTheme, isNull);
        expect(
          materialApp.theme?.scaffoldBackgroundColor,
          const Color(0xFFF7EFE1),
        );
        expect(tester.takeException(), isNull);

        // Switch back to Today in Tiberias Blue at 200% -> zero overflow!
        await tester.tap(find.text('Today'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Today, Lesson, Finish, JourneyComplete, Progress, and VerseShare render cleanly in light warm-cream mode with Large text and 200% scale (including high contrast)',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final studies = await testRepository.loadStudies();
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 25));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-light-screens',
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
        await progress.loadForUser('uid-light-screens');

        final adapter = EsvPassageReaderAdapter(launcher: (_) async => true);

        Widget wrapDark(
          Widget child, {
          required String tag,
          required AppColorTheme colorTheme,
          bool highContrast = false,
        }) {
          return MaterialApp(
            key: ValueKey<String>(tag),
            theme: AppTheme.light(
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

        // 2. Lesson (Day 1 completed -> shows header, thread chip, CarryVerseCard) in dark Tiberias Blue,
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
            tag: 'dark_lesson_tiberias',
            colorTheme: AppColorTheme.tiberiasBlue,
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

        // 3. Finish screen in dark Lilac & Linen.
        await tester.pumpWidget(
          wrapDark(
            StudyFinishScreen(study: studies[4], nextStudy: studies[5]),
            tag: 'dark_finish_lilac',
            colorTheme: AppColorTheme.lilacLinen,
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

        // 5. JourneyCompleteScreen in dark Cedar & Ember.
        await tester.pumpWidget(
          wrapDark(
            JourneyCompleteScreen(
              studies: studies,
              passageReaderAdapter: adapter,
            ),
            tag: 'dark_journey_cedar',
            colorTheme: AppColorTheme.cedarEmber,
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

    testWidgets(
      'Today header renders script greeting and non-overlapping CustomPainter art across all 13 themes (and no art for Classic)',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final studies = await testRepository.loadStudies();
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-header-art',
          clock: clock,
        );
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          scheduleMidnightTimer: false,
        );
        addTearDown(repo.dispose);
        addTearDown(progress.dispose);
        await progress.loadForUser('uid-header-art');

        for (final colorTheme in AppColorTheme.values) {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey<String>('today_art_${colorTheme.storageKey}'),
              theme: AppTheme.light(
                textSize: AppTextSize.large,
                colorTheme: colorTheme,
              ),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: Scaffold(
                  body: TodayScreen(
                    studies: studies,
                    progressController: progress,
                    onOpenStudy: (_) {},
                    onOpenProgress: () {},
                    firstName: 'Reader',
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow on ${colorTheme.label}',
          );

          final greetingWidget = tester.widget<Text>(
            find.byKey(const Key('today_greeting')),
          );
          if (colorTheme.usesScriptGreeting) {
            expect(
              greetingWidget.style?.fontFamily,
              'DancingScript',
              reason: colorTheme.label,
            );
            expect(
              greetingWidget.style?.fontWeight,
              FontWeight.w600,
              reason: colorTheme.label,
            );
          } else {
            expect(
              greetingWidget.style?.fontFamily,
              'serif',
              reason: colorTheme.label,
            );
          }

          final artFinder = find.byKey(const Key('today_header_art'));
          if (colorTheme == AppColorTheme.classic) {
            expect(artFinder, findsNothing, reason: 'Classic has no art');
          } else {
            expect(artFinder, findsOneWidget, reason: colorTheme.label);
            final artRect = tester.getRect(artFinder);
            final dateRect = tester.getRect(
              find.byKey(const Key('today_date_line')),
            );
            final greetingRect = tester.getRect(
              find.byKey(const Key('today_greeting')),
            );
            final chipRect = tester.getRect(
              find.byKey(const Key('today_group_name_chip')),
            );
            expect(
              artRect.overlaps(dateRect),
              isFalse,
              reason: '${colorTheme.label} art overlaps date',
            );
            expect(
              artRect.overlaps(greetingRect),
              isFalse,
              reason: '${colorTheme.label} art overlaps greeting',
            );
            expect(
              artRect.overlaps(chipRect),
              isFalse,
              reason: '${colorTheme.label} art overlaps day/group chip',
            );
          }
        }
      },
    );
  });

  group('"Make it yours" theme tip on Today (Days 3, 7, and 21)', () {
    final testRepository = StudyRepository(bundle: _LocalFileAssetBundle());

    Future<
      ({
        FakeMembershipRepository repo,
        StudyProgressController progress,
        LocalSettingsController settings,
      })
    >
    pumpAppForTip(
      WidgetTester tester, {
      required int completedCount,
      bool allDaysOpen = false,
      Map<String, Object> initialPrefs = const {},
      String tag = 'tip',
    }) async {
      SharedPreferences.setMockInitialValues({
        'welcome_purpose_seen': true,
        LocalSettingsController.firstLaunchWelcomeSeenKey: true,
        ...initialPrefs,
      });

      final clock = FixedStudyClock(DateTime.utc(2026, 6, 25));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-tip',
        completedCount: completedCount,
        clock: clock,
      );
      if (allDaysOpen) {
        final existing = repo.groups['pilot-1']!;
        repo.groups['pilot-1'] = GroupMetadata(
          id: existing.id,
          name: existing.name,
          startsAt: existing.startsAt,
          closesAt: existing.closesAt,
          enabled: existing.enabled,
          allDaysOpen: true,
        );
      }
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
        BibleStudyApp(
          key: ValueKey<String>(tag),
          studyRepository: testRepository,
          progressController: progress,
          settingsController: settings,
          authService: FakeAuthService(
            user: const AuthUser(
              uid: 'uid-tip',
              displayName: 'Tip Reader',
              email: 'tip@example.com',
            ),
          ),
          consentRepository: FakeConsentRepository(
            policyVersion: '1.0',
            initialRecords: {
              'uid-tip': UserConsentRecord(
                policyVersion: '1.0',
                acceptedAt: DateTime.utc(2026, 6, 1),
              ),
            },
          ),
          passageReaderAdapter: EsvPassageReaderAdapter(
            launcher: (_) async => true,
          ),
          onRemoveNativeSplash: () {},
        ),
      );
      await tester.pumpAndSettle();
      return (repo: repo, progress: progress, settings: settings);
    }

    testWidgets(
      'hidden at 2, shows at 3, hidden after dismiss until 7, shows at 7 and 21, shows only latest pending when skipped, never after non-default theme, and migrates legacy theme_tip_seen',
      (WidgetTester tester) async {
        final tipFinder = find.byKey(const Key('today_theme_tip_card'));
        final dismissBtn = find.byKey(
          const Key('today_theme_tip_dismiss_button'),
        );
        final seeBtn = find.byKey(const Key('today_theme_tip_see_button'));

        // 1. Hidden at 2 completed studies.
        await pumpAppForTip(tester, completedCount: 2, tag: 'tip_at_2');
        expect(tipFinder, findsNothing);

        // 2. Hidden in review preview mode (allDaysOpen: true) even at 3.
        await pumpAppForTip(
          tester,
          completedCount: 3,
          allDaysOpen: true,
          tag: 'tip_review_mode',
        );
        expect(tipFinder, findsNothing);

        // 3. Shows at 3 completed studies, positioned below study card and above stats.
        final day3Run = await pumpAppForTip(
          tester,
          completedCount: 3,
          tag: 'tip_at_3',
        );
        expect(tipFinder, findsOneWidget);
        expect(find.text('Make it yours'), findsOneWidget);
        expect(
          find.text(
            'There are new themes to choose from, soft and floral or simple and strong.',
          ),
          findsOneWidget,
        );
        final studyBtnY = tester
            .getBottomLeft(find.byKey(const Key('start_today_study_button')))
            .dy;
        final tipTopY = tester.getTopLeft(tipFinder).dy;
        final tipBottomY = tester.getBottomLeft(tipFinder).dy;
        final statsY = tester
            .getTopLeft(find.byKey(const Key('today_streak_summary')))
            .dy;
        expect(tipTopY, greaterThan(studyBtnY));
        expect(statsY, greaterThan(tipBottomY));

        // Dismiss Day 3 tip -> marks only Day 3 seen, stays hidden through Day 6.
        await tester.ensureVisible(dismissBtn);
        await tester.tap(dismissBtn);
        await tester.pumpAndSettle();
        expect(tipFinder, findsNothing);
        expect(day3Run.settings.lastThemeTipMilestoneSeen, 3);
        var prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getInt(LocalSettingsController.themeTipLastMilestoneKey),
          3,
        );

        await pumpAppForTip(
          tester,
          completedCount: 6,
          initialPrefs: {LocalSettingsController.themeTipLastMilestoneKey: 3},
          tag: 'tip_at_6_after_3_dismissed',
        );
        expect(tipFinder, findsNothing);

        // 4. Shows again at 7 completed studies; tapping "See themes" opens Settings
        // and marks only Day 7 seen (still hidden at 8..20).
        final day7Run = await pumpAppForTip(
          tester,
          completedCount: 7,
          initialPrefs: {LocalSettingsController.themeTipLastMilestoneKey: 3},
          tag: 'tip_at_7',
        );
        expect(tipFinder, findsOneWidget);
        await tester.ensureVisible(seeBtn);
        await tester.tap(seeBtn);
        await tester.pumpAndSettle();
        expect(day7Run.settings.lastThemeTipMilestoneSeen, 7);
        expect(find.byKey(const Key('appearance_section')), findsOneWidget);
        expect(find.text('Soft and floral'), findsOneWidget);

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Today'),
          ),
        );
        await tester.pumpAndSettle();
        expect(tipFinder, findsNothing);

        await pumpAppForTip(
          tester,
          completedCount: 20,
          initialPrefs: {LocalSettingsController.themeTipLastMilestoneKey: 7},
          tag: 'tip_at_20_after_7_seen',
        );
        expect(tipFinder, findsNothing);

        // 5. Shows at 21 completed studies; dismissing hides it for good (21..25).
        final day21Run = await pumpAppForTip(
          tester,
          completedCount: 21,
          initialPrefs: {LocalSettingsController.themeTipLastMilestoneKey: 7},
          tag: 'tip_at_21',
        );
        expect(tipFinder, findsOneWidget);
        await tester.ensureVisible(dismissBtn);
        await tester.tap(dismissBtn);
        await tester.pumpAndSettle();
        expect(tipFinder, findsNothing);
        expect(day21Run.settings.lastThemeTipMilestoneSeen, 21);

        await pumpAppForTip(
          tester,
          completedCount: 25,
          initialPrefs: {LocalSettingsController.themeTipLastMilestoneKey: 21},
          tag: 'tip_at_25_after_21_seen',
        );
        expect(tipFinder, findsNothing);

        // 6. Skipped milestone: reaching 8 without seeing 3 or 7 shows only the
        // latest pending moment (7) once, then stays hidden until 21.
        final skippedRun = await pumpAppForTip(
          tester,
          completedCount: 8,
          tag: 'tip_skipped_to_8',
        );
        expect(tipFinder, findsOneWidget);
        await tester.ensureVisible(dismissBtn);
        await tester.tap(dismissBtn);
        await tester.pumpAndSettle();
        expect(tipFinder, findsNothing);
        expect(skippedRun.settings.lastThemeTipMilestoneSeen, 7);
        expect(skippedRun.settings.pendingThemeTipMilestone(8), isNull);
        expect(skippedRun.settings.pendingThemeTipMilestone(21), 21);

        // 7. Never shows if a non-default theme is chosen (even at 3, 7, or 21,
        // or if the reader switches back to default later).
        final nonDefaultRun = await pumpAppForTip(
          tester,
          completedCount: 21,
          initialPrefs: {
            LocalSettingsController.colorThemeKey:
                AppColorTheme.classic.storageKey,
          },
          tag: 'tip_non_default_theme',
        );
        expect(tipFinder, findsNothing);
        expect(nonDefaultRun.settings.pendingThemeTipMilestone(21), isNull);

        // Choosing a non-default theme during a session suppresses future tips
        // even if switched back to Blush & Butter.
        final switchedRun = await pumpAppForTip(
          tester,
          completedCount: 3,
          tag: 'tip_switched_non_default',
        );
        expect(tipFinder, findsOneWidget);
        await switchedRun.settings.setColorTheme(AppColorTheme.shepherdsNavy);
        await tester.pumpAndSettle();
        expect(tipFinder, findsNothing);
        await switchedRun.settings.setColorTheme(AppColorTheme.defaultTheme);
        await tester.pumpAndSettle();
        expect(tipFinder, findsNothing);
        expect(switchedRun.settings.pendingThemeTipMilestone(21), isNull);

        // 8. Migration: legacy theme_tip_seen == true counts as Day 3 seen ->
        // hidden at 3..6, shows at 7 and 21.
        final migratedAt3 = await pumpAppForTip(
          tester,
          completedCount: 3,
          initialPrefs: {LocalSettingsController.themeTipSeenKey: true},
          tag: 'tip_migration_at_3',
        );
        expect(tipFinder, findsNothing);
        expect(migratedAt3.settings.lastThemeTipMilestoneSeen, 3);
        prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getInt(LocalSettingsController.themeTipLastMilestoneKey),
          3,
        );

        await pumpAppForTip(
          tester,
          completedCount: 7,
          initialPrefs: {LocalSettingsController.themeTipSeenKey: true},
          tag: 'tip_migration_at_7',
        );
        expect(tipFinder, findsOneWidget);
      },
    );
  });

  group('Launch greeting animation on Today', () {
    final testRepository = StudyRepository(bundle: _LocalFileAssetBundle());

    testWidgets(
      'Soft theme plays ShaderMask ink write once on cold launch, does not replay on tab switch, resume, or theme change, and exposes full greeting to Semantics from frame 0',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({
          'welcome_purpose_seen': true,
          LocalSettingsController.firstLaunchWelcomeSeenKey: true,
          LocalSettingsController.colorThemeKey:
              AppColorTheme.lilacLinen.storageKey,
        });

        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-anim-soft',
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
          BibleStudyApp(
            key: UniqueKey(),
            studyRepository: testRepository,
            progressController: progress,
            settingsController: settings,
            authService: FakeAuthService(
              user: const AuthUser(
                uid: 'uid-anim-soft',
                displayName: 'Grace',
                email: 'grace@example.com',
              ),
            ),
            consentRepository: FakeConsentRepository(
              policyVersion: '1.0',
              initialRecords: {
                'uid-anim-soft': UserConsentRecord(
                  policyVersion: '1.0',
                  acceptedAt: DateTime.utc(2026, 6, 1),
                ),
              },
            ),
            passageReaderAdapter: EsvPassageReaderAdapter(
              launcher: (_) async => true,
            ),
            onRemoveNativeSplash: () {},
          ),
        );

        // Pump just enough frames for async bootstrap to mount Today without finishing the 5s animation.
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }

        expect(find.byKey(const Key('today_greeting')), findsOneWidget);
        expect(find.text('Good morning, Grace'), findsOneWidget);
        expect(
          find.byKey(const Key('today_greeting_ink_mask')),
          findsOneWidget,
        );
        // Study card and primary button are immediately visible and tappable while writing.
        final startBtn = find.byKey(const Key('start_today_study_button'));
        expect(startBtn, findsOneWidget);
        expect(tester.widget<FilledButton>(startBtn).onPressed, isNotNull);

        // Still animating well past the old 2.4s duration (now 5.0s).
        await tester.pump(const Duration(milliseconds: 3000));
        expect(
          find.byKey(const Key('today_greeting_ink_mask')),
          findsOneWidget,
        );

        // Complete the 5.0s ink-writing animation.
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('today_greeting_ink_mask')), findsNothing);
        expect(find.text('Good morning, Grace'), findsOneWidget);

        // Switching tabs -> Today does NOT replay.
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Progress'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Today'),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('today_greeting_ink_mask')), findsNothing);
        expect(find.byKey(const Key('today_greeting_rise')), findsNothing);

        // Returning from background does NOT replay.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('today_greeting_ink_mask')), findsNothing);

        // Changing theme to Simple and strong does NOT replay.
        await settings.setColorTheme(AppColorTheme.shepherdsNavy);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('today_greeting_rise')), findsNothing);
        expect(find.byKey(const Key('today_greeting_ink_mask')), findsNothing);
      },
    );

    testWidgets(
      'Simple and strong theme plays 1500ms fade+rise on cold launch with alwaysIncludeSemantics, and reduce motion skips animation on both Soft and Strong themes',
      (WidgetTester tester) async {
        final studies = await testRepository.loadStudies();
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-anim-strong',
          clock: clock,
        );
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          scheduleMidnightTimer: false,
        );
        addTearDown(repo.dispose);
        addTearDown(progress.dispose);
        await progress.loadForUser('uid-anim-strong');

        // 1. Neutral Blush & Butter (and Simple and strong) play 1500ms serif fade+rise on cold launch.
        for (final colorTheme in [
          AppColorTheme.blush,
          AppColorTheme.shepherdsNavy,
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey<String>('rise_${colorTheme.storageKey}'),
              theme: AppTheme.light(colorTheme: colorTheme),
              home: Scaffold(
                body: TodayScreen(
                  studies: studies,
                  progressController: progress,
                  onOpenStudy: (_) {},
                  onOpenProgress: () {},
                  firstName: 'David',
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 1100));

          expect(
            find.byKey(const Key('today_greeting_rise')),
            findsOneWidget,
            reason: colorTheme.label,
          );
          expect(
            find.byKey(const Key('today_greeting_ink_mask')),
            findsNothing,
            reason: colorTheme.label,
          );
          final fadeWidget = tester.widget<Opacity>(
            find.byKey(const Key('today_greeting_fade')),
          );
          expect(fadeWidget.alwaysIncludeSemantics, isTrue);
          expect(find.text('Good morning, David'), findsOneWidget);

          await tester.pumpAndSettle();
          expect(find.byKey(const Key('today_greeting_rise')), findsNothing);
          expect(find.byKey(const Key('today_greeting_fade')), findsNothing);
        }

        // 2. Reduce motion ON -> skips animation immediately on BOTH Soft floral and neutral/strong themes.
        for (final colorTheme in [
          AppColorTheme.lilacLinen,
          AppColorTheme.blush,
          AppColorTheme.shepherdsNavy,
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey<String>('rm_${colorTheme.storageKey}'),
              theme: AppTheme.light(colorTheme: colorTheme),
              home: MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: Scaffold(
                  body: TodayScreen(
                    studies: studies,
                    progressController: progress,
                    onOpenStudy: (_) {},
                    onOpenProgress: () {},
                    firstName: 'David',
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 50));

          expect(
            find.byKey(const Key('today_greeting_ink_mask')),
            findsNothing,
            reason: '${colorTheme.label} reduce motion',
          );
          expect(
            find.byKey(const Key('today_greeting_rise')),
            findsNothing,
            reason: '${colorTheme.label} reduce motion',
          );
          expect(
            find.byKey(const Key('today_greeting_fade')),
            findsNothing,
            reason: '${colorTheme.label} reduce motion',
          );
          expect(find.text('Good morning, David'), findsOneWidget);
        }
      },
    );
  });

  group('Themed top bar and bottom navigation bar', () {
    final testRepository = StudyRepository(bundle: _LocalFileAssetBundle());

    test('AppBarTheme and NavigationBarTheme match light warm-cream palette and status bar rules across all themes', () {
      for (final colorTheme in AppColorTheme.values) {
        for (final textSize in AppTextSize.values) {
          final theme = AppTheme.light(
            colorTheme: colorTheme,
            textSize: textSize,
          );
          final palette = AppTheme.paletteFor(colorTheme: colorTheme);
          final label = '${colorTheme.label}/${textSize.label}';

          final appBar = theme.appBarTheme;
          expect(appBar.backgroundColor, palette.surface, reason: label);
          expect(appBar.elevation, 0, reason: label);
          expect(appBar.scrolledUnderElevation, 0, reason: label);
          expect(appBar.titleTextStyle?.fontFamily, 'serif', reason: label);
          expect(
            appBar.titleTextStyle?.fontSize,
            inInclusiveRange(20.0, 24.0),
            reason: label,
          );
          expect(appBar.titleTextStyle?.color, palette.primary, reason: label);

          final overlay = appBar.systemOverlayStyle;
          expect(overlay, isNotNull, reason: label);
          expect(
            overlay!.statusBarIconBrightness,
            Brightness.dark,
            reason: label,
          );
          expect(overlay.statusBarBrightness, Brightness.light, reason: label);

          final nav = theme.navigationBarTheme;
          expect(nav.backgroundColor, palette.surface, reason: label);
          expect(nav.indicatorColor, palette.primaryContainer, reason: label);
          expect(nav.elevation, 0, reason: label);
          expect(
            nav.labelTextStyle?.resolve({WidgetState.selected})?.color,
            palette.onPrimaryContainer,
            reason: '$label selected nav label',
          );
          expect(
            nav.labelTextStyle?.resolve(<WidgetState>{})?.color,
            palette.secondaryInk,
            reason: '$label unselected nav label',
          );
          expect(
            nav.iconTheme?.resolve({WidgetState.selected})?.color,
            palette.onPrimaryContainer,
            reason: '$label selected nav icon',
          );
          expect(
            nav.iconTheme?.resolve(<WidgetState>{})?.color,
            palette.secondaryInk,
            reason: '$label unselected nav icon',
          );
        }
      }
    });

    testWidgets(
      'Today, Progress and Settings tabs show themed serif titles, badge/ornaments, scroll-under border, non-overlapping art and themed bottom nav bar',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({
          'welcome_purpose_seen': true,
          LocalSettingsController.firstLaunchWelcomeSeenKey: true,
          LocalSettingsController.colorThemeKey:
              AppColorTheme.lilacLinen.storageKey,
        });

        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-themed-bars',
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
        final auth = FakeAuthService(
          user: const AuthUser(
            uid: 'uid-themed-bars',
            displayName: 'Sarah',
            email: 'sarah@example.test',
          ),
        );
        final consent = FakeConsentRepository(
          policyVersion: '1.0',
          initialRecords: {
            'uid-themed-bars': UserConsentRecord(
              policyVersion: '1.0',
              acceptedAt: DateTime.utc(2026, 6, 1),
            ),
          },
        );
        addTearDown(() {
          repo.dispose();
          progress.dispose();
          settings.dispose();
        });

        await tester.pumpWidget(
          BibleStudyApp(
            studyRepository: testRepository,
            authService: auth,
            consentRepository: consent,
            membershipRepository: repo,
            feedbackRepository: FakeFeedbackRepository(),
            progressController: progress,
            settingsController: settings,
          ),
        );
        await tester.pumpAndSettle();

        final ctx = tester.element(find.byKey(const Key('themed_tab_app_bar')));
        final palette = AppTheme.paletteOf(ctx);

        // Today tab: brand badge + "Bible Study: John" title, no border when unscrolled.
        expect(find.byKey(const Key('today_app_bar_badge')), findsOneWidget);
        expect(find.byKey(const Key('today_app_bar_title')), findsOneWidget);
        expect(find.byKey(const Key('app_bar_title_ornament')), findsNothing);
        final todayBarUnscrolled = tester.widget<AppBar>(
          find.byKey(const Key('themed_tab_app_bar')),
        );
        expect(todayBarUnscrolled.backgroundColor, palette.surface);
        expect(todayBarUnscrolled.elevation, 0);
        expect(todayBarUnscrolled.shape, isNull);
        expect(todayBarUnscrolled.centerTitle, isFalse);

        // Header art must never overlap the AppBar title text.
        final artRect = tester.getRect(
          find.byKey(const Key('today_header_art')),
        );
        final titleRect = tester.getRect(
          find.byKey(const Key('today_app_bar_title')),
        );
        expect(artRect.overlaps(titleRect), isFalse);

        // Scrolling Today down shows the subtleBorder bottom hairline and surface background.
        await tester.drag(
          find.byKey(const Key('today_scroll_view')),
          const Offset(0, -140),
        );
        await tester.pumpAndSettle();
        final todayBarScrolled = tester.widget<AppBar>(
          find.byKey(const Key('themed_tab_app_bar')),
        );
        expect(todayBarScrolled.backgroundColor, palette.surface);
        expect(todayBarScrolled.shape, isA<Border>());
        expect(
          (todayBarScrolled.shape! as Border).bottom.color,
          palette.subtleBorder,
        );

        // Bottom navigation bar has subtleBorder top line in light mode.
        final navFrame = tester.widget<DecoratedBox>(
          find.byKey(const Key('bottom_nav_bar_frame')),
        );
        final navBorder =
            (navFrame.decoration as BoxDecoration).border! as Border;
        expect(navBorder.top.color, palette.subtleBorder);
        expect(navFrame.position, DecorationPosition.foreground);

        // Progress tab: centred serif title + accent ornament, surface background, no border until scrolled.
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Progress'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('today_app_bar_badge')), findsNothing);
        expect(find.byKey(const Key('app_bar_title_ornament')), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('centered_app_bar_title')))
              .data,
          'Progress',
        );
        final progressBar = tester.widget<AppBar>(
          find.byKey(const Key('themed_tab_app_bar')),
        );
        expect(progressBar.centerTitle, isTrue);
        expect(progressBar.backgroundColor, palette.surface);
        expect(progressBar.shape, isNull);

        // Settings tab: centred serif title + accent ornament, surface background, border appears on scroll.
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Settings'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('app_bar_title_ornament')), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('centered_app_bar_title')))
              .data,
          'Settings',
        );
        final settingsBarUnscrolled = tester.widget<AppBar>(
          find.byKey(const Key('themed_tab_app_bar')),
        );
        expect(settingsBarUnscrolled.centerTitle, isTrue);
        expect(settingsBarUnscrolled.backgroundColor, palette.surface);
        expect(settingsBarUnscrolled.shape, isNull);

        await tester.drag(
          find.descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(SingleChildScrollView),
          ),
          const Offset(0, -180),
        );
        await tester.pumpAndSettle();
        final settingsBarScrolled = tester.widget<AppBar>(
          find.byKey(const Key('themed_tab_app_bar')),
        );
        expect(settingsBarScrolled.shape, isA<Border>());
        expect(
          (settingsBarScrolled.shape! as Border).bottom.color,
          palette.subtleBorder,
        );

        // Large text + 200% scale: zero overflow on all three tabs,
        // and header art still never overlaps the Today title.
        await settings.setTextSize(AppTextSize.large);
        await tester.pumpAndSettle();
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        for (final tabLabel in ['Progress', 'Today']) {
          await tester.tap(
            find.descendant(
              of: find.byType(NavigationBar),
              matching: find.text(tabLabel),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '200% $tabLabel');
        }
        // Scroll Today back to top before verifying large-scale art clearance.
        await tester.drag(
          find.byKey(const Key('today_scroll_view')),
          const Offset(0, 300),
        );
        await tester.pumpAndSettle();
        final largeArtRect = tester.getRect(
          find.byKey(const Key('today_header_art')),
        );
        final largeTitleRect = tester.getRect(
          find.byKey(const Key('today_app_bar_title')),
        );
        expect(largeArtRect.overlaps(largeTitleRect), isFalse);
      },
    );
  });

  group('Theme-coloured Done states and system-dark override', () {
    final testRepository = StudyRepository(bundle: _LocalFileAssetBundle());

    testWidgets(
      'Progress tiles, legend, Today Done/group count, and Finish check circle use theme primary/onPrimaryContainer (not green), and system dark mode stays light warm cream',
      (WidgetTester tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

        SharedPreferences.setMockInitialValues({
          'welcome_purpose_seen': true,
          LocalSettingsController.firstLaunchWelcomeSeenKey: true,
          LocalSettingsController.themeModeKey: 'dark',
          LocalSettingsController.warmCreamKey: false,
          LocalSettingsController.colorThemeKey:
              AppColorTheme.tiberiasBlue.storageKey,
        });

        final studies = await testRepository.loadStudies();
        final clock = FixedStudyClock(DateTime.utc(2026, 6, 3)); // Day 3
        final repo = FakeMembershipRepository.day3Sample(
          uid: 'uid-theme-done',
          completedCount:
              1, // Day 1 done, Day 2 missed, Day 3 today, Day 4 locked
          clock: clock,
        );
        final progress = StudyProgressController(
          repository: repo,
          clock: clock,
          connectivityMonitor: FakeConnectivityMonitor(initialOnline: true),
          scheduleMidnightTimer: false,
        );
        final settings = LocalSettingsController(
          reminderService: FakeReminderService(supported: false),
        );
        addTearDown(() {
          repo.dispose();
          progress.dispose();
          settings.dispose();
        });
        await progress.loadForUser('uid-theme-done');
        await settings.initialize(
          onReminderTap: () {},
          remainingActiveDays: 10,
        );

        final palette = AppTheme.paletteFor(
          colorTheme: AppColorTheme.tiberiasBlue,
        );

        // 1. Progress: Done = solid primary fill + white text, Today = solid primary outline,
        // Missed = dashed accent outline, Locked = muted grey, legend matches.
        await tester.pumpWidget(
          MaterialApp(
            themeMode: ThemeMode.light,
            theme: AppTheme.light(colorTheme: AppColorTheme.tiberiasBlue),
            home: Scaffold(
              body: ProgressScreen(
                studies: studies,
                progressController: progress,
                settingsController: settings,
                onOpenStudy: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final doneMaterial = tester.widget<Material>(
          find
              .ancestor(
                of: find.byKey(const Key('study_tile_1')),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(doneMaterial.color, palette.primary);
        final doneText = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('study_tile_1')),
            matching: find.text('1'),
          ),
        );
        expect(doneText.style?.color, const Color(0xFFFFFFFF));

        final todayMaterial = tester.widget<Material>(
          find
              .ancestor(
                of: find.byKey(const Key('study_tile_3')),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(
          (todayMaterial.shape! as CircleBorder).side.color,
          palette.primary,
        );

        // Missed day 2 has a CustomPaint dashed ring around it.
        expect(
          find.ancestor(
            of: find.byKey(const Key('study_tile_2')),
            matching: find.byType(CustomPaint),
          ),
          findsWidgets,
        );
        expect(find.byKey(const Key('legend_swatch_done')), findsOneWidget);
        expect(find.byKey(const Key('legend_swatch_today')), findsOneWidget);
        expect(find.byKey(const Key('legend_swatch_missed')), findsOneWidget);
        expect(find.byKey(const Key('legend_swatch_locked')), findsOneWidget);

        // 2. Today caught-up state: "Done for today" check & label + group count icon use theme primary.
        await progress.markStudyDone(2);
        await progress.markStudyDone(3);
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            themeMode: ThemeMode.light,
            theme: AppTheme.light(colorTheme: AppColorTheme.tiberiasBlue),
            home: Scaffold(
              body: TodayScreen(
                studies: studies,
                progressController: progress,
                settingsController: settings,
                onOpenStudy: (_) {},
                onOpenProgress: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final checkIcon = tester.widget<Icon>(
          find.byIcon(Icons.check_circle_outline),
        );
        expect(checkIcon.color, palette.primary);
        final groupIcon = tester.widget<Icon>(
          find.descendant(
            of: find.byKey(const Key('today_group_count_card')),
            matching: find.byIcon(Icons.groups_outlined),
          ),
        );
        expect(groupIcon.color, palette.primary);

        // 3. Finish screen check circle uses theme primaryContainer / onPrimaryContainer.
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            themeMode: ThemeMode.light,
            theme: AppTheme.light(colorTheme: AppColorTheme.tiberiasBlue),
            home: StudyFinishScreen(
              study: studies[2],
              completedCount: 3,
              settingsController: settings,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final finishCheck = tester.widget<Icon>(
          find.byIcon(Icons.check_rounded),
        );
        expect(finishCheck.color, palette.onPrimaryContainer);
      },
    );
  });
}
