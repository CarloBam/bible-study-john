import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../theme/app_theme.dart';

/// Decorative top-right header artwork drawn purely with [CustomPainter] in
/// the active theme's primary, accent, and fill colours.
///
/// Wrapped in [ExcludeSemantics] so screen readers skip decorative line art.
/// Returns [SizedBox.shrink] for themes without header art (e.g. Classic).
class TodayHeaderArt extends StatelessWidget {
  const TodayHeaderArt({
    super.key,
    required this.palette,
    this.width = 84,
    this.height = 68,
    this.entranceProgress = 1.0,
  });

  final AppPalette palette;
  final double width;
  final double height;

  /// Entrance progress (`0.0`..`1.0`) used once on cold launch for Simple and
  /// strong themes so the main shape rises gently into place alongside the
  /// greeting.
  final double entranceProgress;

  @override
  Widget build(BuildContext context) {
    final kind = palette.colorTheme.headerArt;
    if (kind == TodayHeaderArtKind.none) {
      return const SizedBox.shrink();
    }
    return ExcludeSemantics(
      child: SizedBox(
        key: const Key('today_header_art'),
        width: width,
        height: height,
        child: CustomPaint(
          painter: _TodayHeaderArtPainter(
            kind: kind,
            primary: palette.primary,
            accent: palette.artAccent,
            fillPrimary: palette.artFillPrimary,
            fillSecondary: palette.artFillSecondary,
            entranceProgress: entranceProgress.clamp(0.0, 1.0),
          ),
        ),
      ),
    );
  }
}

class _TodayHeaderArtPainter extends CustomPainter {
  const _TodayHeaderArtPainter({
    required this.kind,
    required this.primary,
    required this.accent,
    required this.fillPrimary,
    required this.fillSecondary,
    required this.entranceProgress,
  });

  final TodayHeaderArtKind kind;
  final Color primary;
  final Color accent;
  final Color fillPrimary;
  final Color fillSecondary;
  final double entranceProgress;

  @override
  void paint(Canvas canvas, Size size) {
    switch (kind) {
      case TodayHeaderArtKind.none:
        return;
      case TodayHeaderArtKind.floralSprig:
        _paintFloralSprig(canvas, size);
      case TodayHeaderArtKind.mountainCross:
        _paintMountainCross(canvas, size);
      case TodayHeaderArtKind.shepherdStar:
        _paintShepherdStar(canvas, size);
      case TodayHeaderArtKind.cedarSun:
        _paintCedarSun(canvas, size);
      case TodayHeaderArtKind.tiberiasIchthys:
        _paintTiberiasIchthys(canvas, size);
      case TodayHeaderArtKind.desertRoad:
        _paintDesertRoad(canvas, size);
    }
  }

  /// Fine gold line-drawn sprig with two small five-petal flowers in the
  /// theme's petal colours.
  void _paintFloralSprig(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final stemPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Gentle arching main sprig stem.
    final stem = Path()
      ..moveTo(w * 0.14, h * 0.86)
      ..cubicTo(w * 0.34, h * 0.72, w * 0.56, h * 0.44, w * 0.82, h * 0.18);
    canvas.drawPath(stem, stemPaint);

    // Secondary delicate side twig.
    final twig = Path()
      ..moveTo(w * 0.44, h * 0.56)
      ..quadraticBezierTo(w * 0.32, h * 0.40, w * 0.24, h * 0.26);
    canvas.drawPath(twig, stemPaint);

    // Three delicate leaves along the sprig.
    _drawLeaf(
      canvas,
      Offset(w * 0.28, h * 0.74),
      -0.85,
      w * 0.14,
      h * 0.08,
      fillSecondary,
      stemPaint,
    );
    _drawLeaf(
      canvas,
      Offset(w * 0.56, h * 0.48),
      0.35,
      w * 0.15,
      h * 0.08,
      fillPrimary,
      stemPaint,
    );
    _drawLeaf(
      canvas,
      Offset(w * 0.70, h * 0.29),
      -1.15,
      w * 0.12,
      h * 0.07,
      fillSecondary,
      stemPaint,
    );

    // Two small five-petal flowers in the two petal colours.
    _drawFivePetalFlower(
      canvas,
      center: Offset(w * 0.78, h * 0.24),
      petalRadius: math.min(w, h) * 0.13,
      petalFill: fillPrimary,
      outline: accent,
    );
    _drawFivePetalFlower(
      canvas,
      center: Offset(w * 0.28, h * 0.32),
      petalRadius: math.min(w, h) * 0.105,
      petalFill: fillSecondary,
      outline: accent,
    );
  }

  void _drawLeaf(
    Canvas canvas,
    Offset base,
    double angle,
    double length,
    double width,
    Color fill,
    Paint outline,
  ) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);
    final leaf = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(length * 0.5, -width, length, 0)
      ..quadraticBezierTo(length * 0.5, width, 0, 0);
    canvas.drawPath(
      leaf,
      Paint()
        ..color = fill.withValues(alpha: 0.75)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(leaf, outline);
    canvas.restore();
  }

  void _drawFivePetalFlower(
    Canvas canvas, {
    required Offset center,
    required double petalRadius,
    required Color petalFill,
    required Color outline,
  }) {
    final fillPaint = Paint()
      ..color = petalFill
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    for (var i = 0; i < 5; i++) {
      final angle = -math.pi / 2 + (i * 2 * math.pi / 5);
      final petalCenter = Offset(
        center.dx + math.cos(angle) * petalRadius * 0.78,
        center.dy + math.sin(angle) * petalRadius * 0.78,
      );
      canvas.drawCircle(petalCenter, petalRadius * 0.56, fillPaint);
      canvas.drawCircle(petalCenter, petalRadius * 0.56, strokePaint);
    }

    canvas.drawCircle(
      center,
      petalRadius * 0.28,
      Paint()
        ..color = outline
        ..style = PaintingStyle.fill,
    );
  }

  /// Line-drawn mountain range with a small sun and a small cross.
  void _paintMountainCross(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final linePaint = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final accentPaint = Paint()
      ..color = accent.withValues(alpha: entranceProgress)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    // Small sun upper left rises gently into place on launch.
    final riseDy = 8.0 * (1.0 - entranceProgress);
    final sunCenter = Offset(w * 0.24, h * 0.24 + riseDy);
    final sunR = math.min(w, h) * 0.085;
    canvas.drawCircle(
      sunCenter,
      sunR,
      Paint()
        ..color = fillPrimary.withValues(alpha: 0.65 * entranceProgress)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(sunCenter, sunR, accentPaint);
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      canvas.drawLine(
        Offset(
          sunCenter.dx + math.cos(a) * (sunR + 2.5),
          sunCenter.dy + math.sin(a) * (sunR + 2.5),
        ),
        Offset(
          sunCenter.dx + math.cos(a) * (sunR + 5.0),
          sunCenter.dy + math.sin(a) * (sunR + 5.0),
        ),
        accentPaint,
      );
    }

    // Back mountain fill.
    final backRange = Path()
      ..moveTo(w * 0.06, h * 0.84)
      ..lineTo(w * 0.34, h * 0.46)
      ..lineTo(w * 0.52, h * 0.64)
      ..lineTo(w * 0.72, h * 0.38)
      ..lineTo(w * 0.94, h * 0.84)
      ..close();
    canvas.drawPath(
      backRange,
      Paint()
        ..color = fillPrimary.withValues(alpha: 0.55)
        ..style = PaintingStyle.fill,
    );

    // Foreground ridge lines.
    final frontLines = Path()
      ..moveTo(w * 0.06, h * 0.84)
      ..lineTo(w * 0.34, h * 0.46)
      ..lineTo(w * 0.54, h * 0.72)
      ..moveTo(w * 0.46, h * 0.62)
      ..lineTo(w * 0.72, h * 0.38)
      ..lineTo(w * 0.94, h * 0.84)
      ..moveTo(w * 0.04, h * 0.84)
      ..lineTo(w * 0.96, h * 0.84);
    canvas.drawPath(frontLines, linePaint);

    // Small cross standing on the tall right peak.
    final peak = Offset(w * 0.72, h * 0.38);
    final crossPaint = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(peak.dx, peak.dy),
      Offset(peak.dx, peak.dy - h * 0.22),
      crossPaint,
    );
    canvas.drawLine(
      Offset(peak.dx - w * 0.075, peak.dy - h * 0.145),
      Offset(peak.dx + w * 0.075, peak.dy - h * 0.145),
      crossPaint,
    );
  }

  /// Shepherd's staff and a five-point star.
  void _paintShepherdStar(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft halo behind the star; star rises gently into place on launch.
    final riseDy = 8.0 * (1.0 - entranceProgress);
    final starCenter = Offset(w * 0.68, h * 0.30 + riseDy);
    final outerR = math.min(w, h) * 0.17;
    final innerR = outerR * 0.42;

    final star = Path();
    for (var i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + (i * math.pi / 5);
      final r = i.isEven ? outerR : innerR;
      final pt = Offset(
        starCenter.dx + math.cos(angle) * r,
        starCenter.dy + math.sin(angle) * r,
      );
      if (i == 0) {
        star.moveTo(pt.dx, pt.dy);
      } else {
        star.lineTo(pt.dx, pt.dy);
      }
    }
    star.close();
    canvas.drawPath(
      star,
      Paint()
        ..color = fillPrimary.withValues(alpha: 0.75 * entranceProgress)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      star,
      Paint()
        ..color = accent.withValues(alpha: entranceProgress)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round,
    );

    // Shepherd's staff (crook) on the left/center.
    final staff = Path()
      ..moveTo(w * 0.32, h * 0.88)
      ..lineTo(w * 0.32, h * 0.28)
      ..arcTo(
        Rect.fromCircle(center: Offset(w * 0.43, h * 0.28), radius: w * 0.11),
        math.pi,
        math.pi * 1.18,
        false,
      );
    canvas.drawPath(
      staff,
      Paint()
        ..color = primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Cedar tree with a small sun.
  void _paintCedarSun(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final accentPaint = Paint()
      ..color = accent.withValues(alpha: entranceProgress)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    // Small warm sun upper right rises gently into place on launch.
    final riseDy = 8.0 * (1.0 - entranceProgress);
    final sunCenter = Offset(w * 0.77, h * 0.24 + riseDy);
    final sunR = math.min(w, h) * 0.095;
    canvas.drawCircle(
      sunCenter,
      sunR,
      Paint()
        ..color = fillPrimary.withValues(alpha: 0.75 * entranceProgress)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(sunCenter, sunR, accentPaint);
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      canvas.drawLine(
        Offset(
          sunCenter.dx + math.cos(a) * (sunR + 2.5),
          sunCenter.dy + math.sin(a) * (sunR + 2.5),
        ),
        Offset(
          sunCenter.dx + math.cos(a) * (sunR + 5.0),
          sunCenter.dy + math.sin(a) * (sunR + 5.0),
        ),
        accentPaint,
      );
    }

    // Layered cedar canopy fill.
    final canopy = Path()
      ..moveTo(w * 0.42, h * 0.16)
      ..lineTo(w * 0.56, h * 0.34)
      ..lineTo(w * 0.49, h * 0.34)
      ..lineTo(w * 0.64, h * 0.52)
      ..lineTo(w * 0.54, h * 0.52)
      ..lineTo(w * 0.70, h * 0.70)
      ..lineTo(w * 0.14, h * 0.70)
      ..lineTo(w * 0.30, h * 0.52)
      ..lineTo(w * 0.20, h * 0.52)
      ..lineTo(w * 0.35, h * 0.34)
      ..lineTo(w * 0.28, h * 0.34)
      ..close();
    canvas.drawPath(
      canopy,
      Paint()
        ..color = fillPrimary.withValues(alpha: 0.65)
        ..style = PaintingStyle.fill,
    );

    final treeStroke = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(canopy, treeStroke);

    // Trunk & ground line.
    canvas.drawLine(
      Offset(w * 0.42, h * 0.70),
      Offset(w * 0.42, h * 0.86),
      treeStroke,
    );
    canvas.drawLine(
      Offset(w * 0.24, h * 0.86),
      Offset(w * 0.62, h * 0.86),
      treeStroke,
    );
  }

  /// Ichthys (fish symbol) above two gentle wave lines.
  void _paintTiberiasIchthys(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final riseDy = 8.0 * (1.0 - entranceProgress);

    canvas.save();
    canvas.translate(0, riseDy);
    final fishFill = Path()
      ..moveTo(w * 0.16, h * 0.34)
      ..quadraticBezierTo(w * 0.46, h * 0.06, w * 0.76, h * 0.34)
      ..quadraticBezierTo(w * 0.46, h * 0.62, w * 0.16, h * 0.34)
      ..close();
    canvas.drawPath(
      fishFill,
      Paint()
        ..color = fillPrimary.withValues(alpha: 0.55 * entranceProgress)
        ..style = PaintingStyle.fill,
    );

    final fishPaint = Paint()
      ..color = primary.withValues(alpha: entranceProgress)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Classic intersecting ichthys arcs extending into the tail on the right.
    final upperArc = Path()
      ..moveTo(w * 0.16, h * 0.34)
      ..quadraticBezierTo(w * 0.48, h * 0.04, w * 0.86, h * 0.44);
    final lowerArc = Path()
      ..moveTo(w * 0.16, h * 0.34)
      ..quadraticBezierTo(w * 0.48, h * 0.64, w * 0.86, h * 0.24);
    canvas.drawPath(upperArc, fishPaint);
    canvas.drawPath(lowerArc, fishPaint);

    // Small eye dot.
    canvas.drawCircle(
      Offset(w * 0.30, h * 0.32),
      1.8,
      Paint()
        ..color = accent.withValues(alpha: entranceProgress)
        ..style = PaintingStyle.fill,
    );
    canvas.restore();

    // Two wave lines beneath.
    final wave1 = Path()
      ..moveTo(w * 0.10, h * 0.68)
      ..quadraticBezierTo(w * 0.26, h * 0.60, w * 0.42, h * 0.68)
      ..quadraticBezierTo(w * 0.58, h * 0.76, w * 0.74, h * 0.68)
      ..quadraticBezierTo(w * 0.84, h * 0.63, w * 0.92, h * 0.68);
    final wave2 = Path()
      ..moveTo(w * 0.14, h * 0.82)
      ..quadraticBezierTo(w * 0.30, h * 0.74, w * 0.46, h * 0.82)
      ..quadraticBezierTo(w * 0.62, h * 0.90, w * 0.78, h * 0.82)
      ..quadraticBezierTo(w * 0.86, h * 0.78, w * 0.92, h * 0.82);

    canvas.drawPath(
      wave1,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      wave2,
      Paint()
        ..color = primary.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  /// A road leading to a sun on the horizon.
  void _paintDesertRoad(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizonY = h * 0.46;
    final riseDy = 8.0 * (1.0 - entranceProgress);

    final accentPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final sunAccentPaint = Paint()
      ..color = accent.withValues(alpha: entranceProgress)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    // Half-sun rises gently above the horizon line on launch.
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, horizonY));
    final sunCenter = Offset(w * 0.52, horizonY + riseDy);
    final sunR = math.min(w, h) * 0.17;
    final sunArc = Path()
      ..addArc(
        Rect.fromCircle(center: sunCenter, radius: sunR),
        math.pi,
        math.pi,
      )
      ..close();
    canvas.drawPath(
      sunArc,
      Paint()
        ..color = fillPrimary.withValues(alpha: 0.85 * entranceProgress)
        ..style = PaintingStyle.fill,
    );
    canvas.drawArc(
      Rect.fromCircle(center: sunCenter, radius: sunR),
      math.pi,
      math.pi,
      false,
      sunAccentPaint,
    );

    // Subtle sun rays above the horizon.
    for (final angle in [math.pi * 1.2, math.pi * 1.5, math.pi * 1.8]) {
      canvas.drawLine(
        Offset(
          sunCenter.dx + math.cos(angle) * (sunR + 3),
          sunCenter.dy + math.sin(angle) * (sunR + 3),
        ),
        Offset(
          sunCenter.dx + math.cos(angle) * (sunR + 7),
          sunCenter.dy + math.sin(angle) * (sunR + 7),
        ),
        sunAccentPaint,
      );
    }
    canvas.restore();

    // Road fill below the horizon.
    final roadFill = Path()
      ..moveTo(w * 0.48, horizonY)
      ..lineTo(w * 0.56, horizonY)
      ..quadraticBezierTo(w * 0.64, h * 0.68, w * 0.84, h * 0.88)
      ..lineTo(w * 0.16, h * 0.88)
      ..quadraticBezierTo(w * 0.36, h * 0.68, w * 0.48, horizonY)
      ..close();
    canvas.drawPath(
      roadFill,
      Paint()
        ..color = fillPrimary.withValues(alpha: 0.45)
        ..style = PaintingStyle.fill,
    );

    final roadPaint = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    // Horizon line.
    canvas.drawLine(
      Offset(w * 0.08, horizonY),
      Offset(w * 0.92, horizonY),
      roadPaint,
    );

    // Perspective road edges.
    final leftEdge = Path()
      ..moveTo(w * 0.48, horizonY)
      ..quadraticBezierTo(w * 0.36, h * 0.68, w * 0.16, h * 0.88);
    final rightEdge = Path()
      ..moveTo(w * 0.56, horizonY)
      ..quadraticBezierTo(w * 0.64, h * 0.68, w * 0.84, h * 0.88);
    canvas.drawPath(leftEdge, roadPaint);
    canvas.drawPath(rightEdge, roadPaint);

    // Dashed centre line along the road.
    canvas.drawLine(
      Offset(w * 0.52, horizonY + h * 0.07),
      Offset(w * 0.515, horizonY + h * 0.15),
      accentPaint,
    );
    canvas.drawLine(
      Offset(w * 0.51, horizonY + h * 0.23),
      Offset(w * 0.50, horizonY + h * 0.35),
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _TodayHeaderArtPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.primary != primary ||
        oldDelegate.accent != accent ||
        oldDelegate.fillPrimary != fillPrimary ||
        oldDelegate.fillSecondary != fillSecondary ||
        oldDelegate.entranceProgress != entranceProgress;
  }
}
