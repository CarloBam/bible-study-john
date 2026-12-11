import 'dart:convert';
import 'dart:io';

import 'package:bible_study/main.dart';
import 'package:bible_study/models/app_settings.dart';
import 'package:bible_study/models/study.dart';
import 'package:bible_study/services/reminder_service_web.dart';
import 'package:bible_study/theme/app_theme.dart';
import 'package:bible_study/widgets/verse_share.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _UnsupportedWebSharer extends VerseSharer {
  int textCalls = 0;

  @override
  Future<void> shareImage(Uint8List png, String text) async {
    throw Exception('Navigator.canShare() is false');
  }

  @override
  Future<void> shareText(String text) async {
    textCalls++;
  }
}

void main() {
  group('WebNoOpReminderService', () {
    test('reports unsupported and safely no-ops all reminder calls', () async {
      const service = WebNoOpReminderService();
      expect(service.isSupported, isFalse);
      expect(await service.initialize(onReminderTap: () {}), isFalse);
      expect(await service.requestPermission(), isFalse);
      expect(await service.areNotificationsEnabled(), isFalse);
      expect(await service.getCurrentTimeZone(), 'Africa/Johannesburg');
      await service.openNotificationSettings();
      await service.openAppSettings();
      await service.scheduleDailyReminders(
        time: const ReminderTime(hour: 7, minute: 0),
        remainingActiveDays: 10,
      );
      await service.cancelReminders();
    });
  });

  group('WebPhoneFrame', () {
    testWidgets(
      'renders full-bleed up to 600px and shows a 560px rounded floating card on wider viewports',
      (WidgetTester tester) async {
        // 1. iPhone viewport (390x844) -> full-bleed, no backdrop, no rounding.
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const WebPhoneFrame(
              child: Scaffold(body: Center(child: Text('Phone content'))),
            ),
          ),
        );
        expect(find.byKey(const Key('web_phone_frame_backdrop')), findsNothing);
        expect(find.byKey(const Key('web_phone_frame_box')), findsNothing);
        expect(find.byKey(const Key('web_phone_frame_clip')), findsNothing);
        expect(find.text('Phone content'), findsOneWidget);

        // 2. Boundary phone width (600x844) -> still full-bleed.
        tester.view.physicalSize = const Size(600, 844);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('web_phone_frame_backdrop')), findsNothing);
        expect(find.byKey(const Key('web_phone_frame_box')), findsNothing);

        // 3. Laptop viewport (1280x800) -> 560px floating rounded card with
        // 24px vertical margins, theme surfaceContainerHigh backdrop,
        // outlineVariant border, soft shadow, and clipped rounded corners.
        final lightTheme = AppTheme.light(colorTheme: AppColorTheme.blush);
        tester.view.physicalSize = const Size(1280, 800);
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: lightTheme,
            home: const WebPhoneFrame(
              child: Scaffold(body: Center(child: Text('Laptop content'))),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final backdropFinder = find.byKey(
          const Key('web_phone_frame_backdrop'),
        );
        expect(backdropFinder, findsOneWidget);
        final backdrop = tester.widget<ColoredBox>(backdropFinder);
        expect(backdrop.color, lightTheme.colorScheme.surfaceContainerHigh);

        final frameFinder = find.byKey(const Key('web_phone_frame_box'));
        expect(frameFinder, findsOneWidget);
        final frameRect = tester.getRect(frameFinder);
        expect(frameRect.width, WebPhoneFrame.maxPhoneWidth);
        expect(frameRect.width, 560.0);
        expect(frameRect.top, closeTo(WebPhoneFrame.verticalMargin, 0.5));
        expect(
          800.0 - frameRect.bottom,
          closeTo(WebPhoneFrame.verticalMargin, 0.5),
        );

        final frameContainer = tester.widget<Container>(frameFinder);
        final decoration = frameContainer.decoration! as BoxDecoration;
        expect(
          decoration.borderRadius,
          BorderRadius.circular(WebPhoneFrame.cardBorderRadius),
        );
        expect(decoration.boxShadow, isNotEmpty);

        final foreground =
            frameContainer.foregroundDecoration! as BoxDecoration;
        expect(
          foreground.borderRadius,
          BorderRadius.circular(WebPhoneFrame.cardBorderRadius),
        );
        expect(
          foreground.border,
          Border.all(color: lightTheme.colorScheme.outlineVariant, width: 1),
        );

        final clipFinder = find.byKey(const Key('web_phone_frame_clip'));
        expect(clipFinder, findsOneWidget);
        final clip = tester.widget<ClipRRect>(clipFinder);
        expect(
          clip.borderRadius,
          BorderRadius.circular(WebPhoneFrame.cardBorderRadius),
        );
      },
    );

    testWidgets(
      'adapts backdrop tint and border to alternate themes on wide viewports',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final altTheme = AppTheme.light(colorTheme: AppColorTheme.tiberiasBlue);
        await tester.pumpWidget(
          MaterialApp(
            theme: altTheme,
            home: const WebPhoneFrame(
              child: Scaffold(body: Center(child: Text('Themed laptop'))),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final backdrop = tester.widget<ColoredBox>(
          find.byKey(const Key('web_phone_frame_backdrop')),
        );
        expect(backdrop.color, altTheme.colorScheme.surfaceContainerHigh);

        final frameContainer = tester.widget<Container>(
          find.byKey(const Key('web_phone_frame_box')),
        );
        final foreground =
            frameContainer.foregroundDecoration! as BoxDecoration;
        expect(
          foreground.border,
          Border.all(color: altTheme.colorScheme.outlineVariant, width: 1),
        );
      },
    );
  });

  group('Web verse sharing fallback', () {
    testWidgets(
      'on web, falls back silently to copying text when browser share sheet is unavailable (no error message, no mailto)',
      (WidgetTester tester) async {
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String?;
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

        final studies = StudyRepository.parseStudies(
          File('assets/studies/john_studies.json').readAsStringSync(),
        );
        final sharer = _UnsupportedWebSharer();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: VerseShareScreen(
              study: studies.first,
              sharer: sharer,
              webFallbackCopyOnly: true,
            ),
          ),
        );

        await tester.runAsync(() async {
          await tester.tap(find.byKey(const Key('verse_share_image_button')));
          for (var i = 0; i < 20 && copied == null; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pump();
          }
        });
        await tester.pumpAndSettle();

        expect(sharer.textCalls, 0);
        expect(copied, contains('John 1:14 (ESV)'));
        expect(find.text('Verse copied.'), findsOneWidget);
        expect(find.textContaining("Couldn't"), findsNothing);
      },
    );
  });

  group('Web PWA manifest and index.html', () {
    test(
      'manifest.json and index.html match butter cream #FBF1D3 colours and iOS PWA tags',
      () {
        final manifest =
            jsonDecode(File('web/manifest.json').readAsStringSync())
                as Map<String, dynamic>;
        expect(manifest['name'], 'Bible Study: John');
        expect(manifest['short_name'], 'John Study');
        expect(manifest['display'], 'standalone');
        expect(manifest['background_color'], '#FBF1D3');
        expect(manifest['theme_color'], '#FBF1D3');
        expect((manifest['icons'] as List).length, greaterThanOrEqualTo(4));

        final html = File('web/index.html').readAsStringSync();
        expect(html, contains('<title>Bible Study: John</title>'));
        expect(
          html,
          contains('<meta name="apple-mobile-web-app-capable" content="yes">'),
        );
        expect(
          html,
          contains(
            '<meta name="apple-mobile-web-app-title" content="John Study">',
          ),
        );
        expect(html, contains('<meta name="theme-color" content="#FBF1D3">'));
        expect(html, contains('background-color: #FBF1D3;'));
        expect(html, contains('apple-touch-icon'));
        expect(html, contains('viewport-fit=cover'));
        expect(html, isNot(contains('A new Flutter project')));
      },
    );
  });
}
