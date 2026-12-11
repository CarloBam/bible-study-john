import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Small rounded brand badge (`primaryContainer`) with a custom-painted
/// cross-and-book glyph in `onPrimaryContainer`, used beside the Today tab
/// title.
class AppBrandBadge extends StatelessWidget {
  const AppBrandBadge({super.key, this.size = 30});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final highContrast = MediaQuery.highContrastOf(context);
    return ExcludeSemantics(
      child: Container(
        key: const Key('today_app_bar_badge'),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: palette.primaryContainer,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: highContrast ? palette.outline : palette.subtleBorder,
            width: highContrast ? 1.5 : 1.0,
          ),
        ),
        alignment: Alignment.center,
        child: CustomPaint(
          size: Size(size * 0.62, size * 0.62),
          painter: _CrossAndBookPainter(color: palette.onPrimaryContainer),
        ),
      ),
    );
  }
}

class _CrossAndBookPainter extends CustomPainter {
  const _CrossAndBookPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Slender cross rising gently above the open book spine.
    final centerX = w * 0.5;
    canvas.drawLine(
      Offset(centerX, h * 0.10),
      Offset(centerX, h * 0.62),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.32, h * 0.28),
      Offset(w * 0.68, h * 0.28),
      stroke,
    );

    // Left page of the open book.
    final leftPage = Path()
      ..moveTo(centerX, h * 0.86)
      ..quadraticBezierTo(w * 0.28, h * 0.78, w * 0.10, h * 0.84)
      ..lineTo(w * 0.10, h * 0.56)
      ..quadraticBezierTo(w * 0.28, h * 0.50, centerX, h * 0.62);
    canvas.drawPath(leftPage, stroke);

    // Right page of the open book.
    final rightPage = Path()
      ..moveTo(centerX, h * 0.86)
      ..quadraticBezierTo(w * 0.72, h * 0.78, w * 0.90, h * 0.84)
      ..lineTo(w * 0.90, h * 0.56)
      ..quadraticBezierTo(w * 0.72, h * 0.50, centerX, h * 0.62);
    canvas.drawPath(rightPage, stroke);

    // Centre spine connecting the two pages.
    canvas.drawLine(
      Offset(centerX, h * 0.62),
      Offset(centerX, h * 0.86),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _CrossAndBookPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// Today tab AppBar title: rounded cross-and-book badge followed by
/// "Bible Study: John".
class TodayAppBarTitle extends StatelessWidget {
  const TodayAppBarTitle({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppBrandBadge(),
        SizedBox(width: 10),
        Flexible(
          child: Text(
            'Bible Study: John',
            key: Key('today_app_bar_title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// Small accent-coloured ornament (two short lines flanking a tiny diamond)
/// shown underneath centred Progress and Settings AppBar titles.
class HeaderTitleOrnament extends StatelessWidget {
  const HeaderTitleOrnament({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        key: const Key('app_bar_title_ornament'),
        width: 56,
        height: 7,
        child: CustomPaint(painter: _HeaderOrnamentPainter(color: color)),
      ),
    );
  }
}

class _HeaderOrnamentPainter extends CustomPainter {
  const _HeaderOrnamentPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height * 0.5;
    final centerX = size.width * 0.5;
    final linePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    // Two short horizontal lines flanking the centre diamond.
    canvas.drawLine(Offset(0, midY), Offset(centerX - 7, midY), linePaint);
    canvas.drawLine(
      Offset(centerX + 7, midY),
      Offset(size.width, midY),
      linePaint,
    );

    // Small centred diamond.
    final diamond = Path()
      ..moveTo(centerX, midY - 2.8)
      ..lineTo(centerX + 3.2, midY)
      ..lineTo(centerX, midY + 2.8)
      ..lineTo(centerX - 3.2, midY)
      ..close();
    canvas.drawPath(
      diamond,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _HeaderOrnamentPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// Centred serif title with a quiet accent ornament below it for the Progress
/// and Settings top bars.
class CenteredOrnamentTitle extends StatelessWidget {
  const CenteredOrnamentTitle({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          title,
          key: const Key('centered_app_bar_title'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        HeaderTitleOrnament(color: palette.artAccent),
      ],
    );
  }
}

/// Computes a toolbar height that keeps the default 56 dp height at normal text
/// scale while giving enough vertical breathing room at Large + 200% scaling.
double themedAppBarHeight(BuildContext context, {bool hasOrnament = false}) {
  final titleFontSize =
      Theme.of(context).appBarTheme.titleTextStyle?.fontSize ?? 22.0;
  final scaledTitle = MediaQuery.textScalerOf(context).scale(titleFontSize);
  final extra = hasOrnament ? 24.0 : 18.0;
  return math.max(kToolbarHeight, scaledTitle * 1.25 + extra);
}

/// Builds a theme-integrated [AppBar] for the main tabs: surface background
/// (or transparent when Today's unscrolled header art extends behind it), zero
/// elevation, and a thin `subtleBorder` bottom line shown only while content
/// scrolls underneath.
PreferredSizeWidget buildThemedTabAppBar(
  BuildContext context, {
  required Widget title,
  required bool centerTitle,
  required double toolbarHeight,
  bool scrolledUnder = false,
  bool transparentWhenUnscrolled = false,
  double? titleSpacing,
}) {
  final palette = AppTheme.paletteOf(context);
  final highContrast = MediaQuery.highContrastOf(context);
  final borderColor = highContrast ? palette.outline : palette.subtleBorder;
  final borderWidth = highContrast ? 1.5 : 1.0;
  final backgroundColor = (!scrolledUnder && transparentWhenUnscrolled)
      ? Colors.transparent
      : palette.surface;

  return AppBar(
    key: const Key('themed_tab_app_bar'),
    toolbarHeight: toolbarHeight,
    centerTitle: centerTitle,
    titleSpacing: titleSpacing,
    backgroundColor: backgroundColor,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    systemOverlayStyle: AppTheme.systemOverlayStyleFor(palette),
    shape: scrolledUnder
        ? Border(
            bottom: BorderSide(color: borderColor, width: borderWidth),
          )
        : null,
    title: title,
  );
}
