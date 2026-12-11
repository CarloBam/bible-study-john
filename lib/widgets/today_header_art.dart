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
      child: RepaintBoundary(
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
      case TodayHeaderArtKind.wheatSprig:
        _paintWheatSprig(canvas, size);
      case TodayHeaderArtKind.lavenderSprigs:
        _paintLavenderSprigs(canvas, size);
      case TodayHeaderArtKind.rosebuds:
        _paintRosebuds(canvas, size);
      case TodayHeaderArtKind.forgetMeNots:
        _paintForgetMeNots(canvas, size);
      case TodayHeaderArtKind.daisies:
        _paintDaisies(canvas, size);
      case TodayHeaderArtKind.wisteriaCluster:
        _paintWisteriaCluster(canvas, size);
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

  Paint _goldStemPaint({double width = 1.35}) {
    return Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
  }

  /// Blush & Butter: fine gold line-drawn sprig of wheat (two ears of wheat
  /// with paired grains and slender awns) with small butter-coloured accents.
  void _paintWheatSprig(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final lift = (1.0 - entranceProgress) * 6.0;
    final stemPaint = _goldStemPaint(width: 1.3);
    final awnPaint = _goldStemPaint(width: 0.9);

    canvas.save();
    canvas.translate(0, lift);

    // Tall primary arching wheat stalk.
    final stalk1 = Path()
      ..moveTo(w * 0.18, h * 0.92)
      ..quadraticBezierTo(w * 0.42, h * 0.56, w * 0.72, h * 0.16);
    canvas.drawPath(stalk1, stemPaint);

    // Second shorter arching wheat stalk.
    final stalk2 = Path()
      ..moveTo(w * 0.24, h * 0.92)
      ..quadraticBezierTo(w * 0.54, h * 0.74, w * 0.86, h * 0.42);
    canvas.drawPath(stalk2, stemPaint);

    // Single slender grass blade near the base.
    final blade = Path()
      ..moveTo(w * 0.28, h * 0.82)
      ..quadraticBezierTo(w * 0.14, h * 0.64, w * 0.12, h * 0.44);
    canvas.drawPath(blade, stemPaint);

    // Primary ear of wheat (four pairs of grains + crown grain + fine awns).
    final ear1Points = <Offset>[
      Offset(w * 0.46, h * 0.50),
      Offset(w * 0.54, h * 0.39),
      Offset(w * 0.62, h * 0.29),
      Offset(w * 0.69, h * 0.20),
    ];
    for (var i = 0; i < ear1Points.length; i++) {
      final p = ear1Points[i];
      final grainLen = w * (0.12 - i * 0.01);
      final grainW = h * 0.045;
      _drawGrain(canvas, p, -1.25, grainLen, grainW, fillSecondary, stemPaint);
      _drawGrain(canvas, p, -0.35, grainLen, grainW, fillSecondary, stemPaint);
    }
    _drawGrain(
      canvas,
      Offset(w * 0.71, h * 0.18),
      -0.80,
      w * 0.10,
      h * 0.04,
      fillSecondary,
      stemPaint,
    );
    // Slender golden awns extending past the ear tip.
    canvas.drawLine(
      Offset(w * 0.73, h * 0.16),
      Offset(w * 0.82, h * 0.05),
      awnPaint,
    );
    canvas.drawLine(
      Offset(w * 0.68, h * 0.19),
      Offset(w * 0.72, h * 0.06),
      awnPaint,
    );

    // Second ear of wheat (three pairs of grains + tip + awns).
    final ear2Points = <Offset>[
      Offset(w * 0.62, h * 0.65),
      Offset(w * 0.71, h * 0.57),
      Offset(w * 0.79, h * 0.49),
    ];
    for (var i = 0; i < ear2Points.length; i++) {
      final p = ear2Points[i];
      final grainLen = w * (0.105 - i * 0.008);
      final grainW = h * 0.04;
      _drawGrain(canvas, p, -1.05, grainLen, grainW, fillSecondary, stemPaint);
      _drawGrain(canvas, p, -0.10, grainLen, grainW, fillSecondary, stemPaint);
    }
    _drawGrain(
      canvas,
      Offset(w * 0.83, h * 0.45),
      -0.55,
      w * 0.09,
      h * 0.036,
      fillSecondary,
      stemPaint,
    );
    canvas.drawLine(
      Offset(w * 0.85, h * 0.43),
      Offset(w * 0.94, h * 0.34),
      awnPaint,
    );

    // Subtle butter-coloured accent dots near the wheat tips.
    final butterDot = Paint()
      ..color = fillSecondary
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(w * 0.44, h * 0.24), 2.3, butterDot);
    canvas.drawCircle(Offset(w * 0.90, h * 0.24), 1.9, butterDot);
    canvas.restore();
  }

  void _drawGrain(
    Canvas canvas,
    Offset base,
    double angle,
    double length,
    double halfWidth,
    Color fill,
    Paint outline,
  ) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);
    final grain = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(length * 0.45, -halfWidth, length, 0)
      ..quadraticBezierTo(length * 0.45, halfWidth, 0, 0);
    canvas.drawPath(
      grain,
      Paint()
        ..color = fill.withValues(alpha: 0.88)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(grain, outline);
    canvas.restore();
  }

  /// Lilac & Linen: two fine gold lavender sprigs with tiered lilac buds.
  void _paintLavenderSprigs(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stemPaint = _goldStemPaint();
    final budStroke = _goldStemPaint(width: 1.0);

    // Two slender arching stems.
    final stem1 = Path()
      ..moveTo(w * 0.20, h * 0.90)
      ..quadraticBezierTo(w * 0.36, h * 0.54, w * 0.58, h * 0.14);
    canvas.drawPath(stem1, stemPaint);

    final stem2 = Path()
      ..moveTo(w * 0.28, h * 0.90)
      ..quadraticBezierTo(w * 0.56, h * 0.66, w * 0.84, h * 0.28);
    canvas.drawPath(stem2, stemPaint);

    void drawSpike(List<Offset> centers, double tilt, Color primaryBud) {
      for (var i = 0; i < centers.length; i++) {
        final c = centers[i];
        final budW = w * (0.068 - i * 0.005);
        final budH = h * (0.05 - i * 0.003);
        final color = i.isEven ? primaryBud : fillSecondary;
        _drawOvalBud(
          canvas,
          c.translate(-budW * 0.65, 0),
          tilt - 0.35,
          budW,
          budH,
          color,
          budStroke,
        );
        _drawOvalBud(
          canvas,
          c.translate(budW * 0.65, 0),
          tilt + 0.35,
          budW,
          budH,
          color,
          budStroke,
        );
      }
      final tip = centers.last;
      _drawOvalBud(
        canvas,
        tip.translate(0, -h * 0.04),
        tilt,
        w * 0.055,
        h * 0.045,
        primaryBud,
        budStroke,
      );
    }

    drawSpike(
      [
        Offset(w * 0.41, h * 0.46),
        Offset(w * 0.46, h * 0.36),
        Offset(w * 0.51, h * 0.26),
        Offset(w * 0.56, h * 0.17),
      ],
      0.42,
      fillPrimary,
    );
    drawSpike(
      [
        Offset(w * 0.64, h * 0.52),
        Offset(w * 0.71, h * 0.43),
        Offset(w * 0.78, h * 0.34),
      ],
      0.68,
      fillPrimary,
    );
  }

  void _drawOvalBud(
    Canvas canvas,
    Offset center,
    double angle,
    double rx,
    double ry,
    Color fill,
    Paint outline,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: rx * 2,
      height: ry * 2,
    );
    canvas.drawOval(
      rect,
      Paint()
        ..color = fill
        ..style = PaintingStyle.fill,
    );
    canvas.drawOval(rect, outline);
    canvas.restore();
  }

  /// Rose Garden: fine gold stems with delicate leaves and two small rosebuds.
  void _paintRosebuds(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stemPaint = _goldStemPaint();

    // Main stem & side stem.
    final stem1 = Path()
      ..moveTo(w * 0.16, h * 0.90)
      ..cubicTo(w * 0.36, h * 0.72, w * 0.54, h * 0.46, w * 0.74, h * 0.24);
    canvas.drawPath(stem1, stemPaint);

    final stem2 = Path()
      ..moveTo(w * 0.44, h * 0.62)
      ..quadraticBezierTo(w * 0.30, h * 0.48, w * 0.28, h * 0.30);
    canvas.drawPath(stem2, stemPaint);

    _drawLeaf(
      canvas,
      Offset(w * 0.32, h * 0.74),
      -0.95,
      w * 0.14,
      h * 0.075,
      fillSecondary,
      stemPaint,
    );
    _drawLeaf(
      canvas,
      Offset(w * 0.56, h * 0.48),
      0.30,
      w * 0.14,
      h * 0.075,
      fillSecondary,
      stemPaint,
    );

    _drawRosebud(
      canvas,
      base: Offset(w * 0.74, h * 0.24),
      angle: 0.45,
      scale: math.min(w, h) * 0.26,
      outerFill: fillPrimary,
      innerFill: fillSecondary,
      outline: accent,
    );
    _drawRosebud(
      canvas,
      base: Offset(w * 0.28, h * 0.30),
      angle: -0.30,
      scale: math.min(w, h) * 0.21,
      outerFill: fillSecondary,
      innerFill: fillPrimary,
      outline: accent,
    );
  }

  void _drawRosebud(
    Canvas canvas, {
    required Offset base,
    required double angle,
    required double scale,
    required Color outerFill,
    required Color innerFill,
    required Color outline,
  }) {
    final stroke = Paint()
      ..color = outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);

    // Outer cupped rosebud body.
    final outer = Path()
      ..moveTo(0, 0)
      ..cubicTo(
        -scale * 0.72,
        -scale * 0.18,
        -scale * 0.58,
        -scale * 0.95,
        0,
        -scale * 1.05,
      )
      ..cubicTo(scale * 0.58, -scale * 0.95, scale * 0.72, -scale * 0.18, 0, 0)
      ..close();
    canvas.drawPath(
      outer,
      Paint()
        ..color = outerFill
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(outer, stroke);

    // Inner overlapping petal fold.
    final inner = Path()
      ..moveTo(-scale * 0.26, -scale * 0.28)
      ..quadraticBezierTo(0, -scale * 0.85, scale * 0.28, -scale * 0.38)
      ..quadraticBezierTo(0, -scale * 0.52, -scale * 0.26, -scale * 0.28);
    canvas.drawPath(
      inner,
      Paint()
        ..color = innerFill
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(inner, stroke);

    // Fine gold calyx sepals cupping the base.
    canvas.drawLine(Offset(0, 0), Offset(-scale * 0.36, -scale * 0.30), stroke);
    canvas.drawLine(Offset(0, 0), Offset(scale * 0.36, -scale * 0.30), stroke);
    canvas.restore();
  }

  /// Morning Dove: fine gold stems with a cluster of forget-me-nots.
  void _paintForgetMeNots(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stemPaint = _goldStemPaint();

    // Branching delicate stems.
    final mainStem = Path()
      ..moveTo(w * 0.16, h * 0.88)
      ..quadraticBezierTo(w * 0.38, h * 0.62, w * 0.64, h * 0.34);
    canvas.drawPath(mainStem, stemPaint);

    final twigLeft = Path()
      ..moveTo(w * 0.40, h * 0.60)
      ..quadraticBezierTo(w * 0.34, h * 0.44, w * 0.36, h * 0.28);
    canvas.drawPath(twigLeft, stemPaint);

    final twigRight = Path()
      ..moveTo(w * 0.52, h * 0.48)
      ..quadraticBezierTo(w * 0.68, h * 0.48, w * 0.80, h * 0.42);
    canvas.drawPath(twigRight, stemPaint);

    _drawLeaf(
      canvas,
      Offset(w * 0.28, h * 0.74),
      -0.9,
      w * 0.13,
      h * 0.07,
      fillPrimary,
      stemPaint,
    );

    final unit = math.min(w, h);
    // Cluster of four petite forget-me-not blossoms.
    _drawFivePetalFlower(
      canvas,
      center: Offset(w * 0.64, h * 0.28),
      petalRadius: unit * 0.115,
      petalFill: fillPrimary,
      outline: accent,
    );
    _drawFivePetalFlower(
      canvas,
      center: Offset(w * 0.38, h * 0.26),
      petalRadius: unit * 0.095,
      petalFill: fillPrimary,
      outline: accent,
    );
    _drawFivePetalFlower(
      canvas,
      center: Offset(w * 0.80, h * 0.42),
      petalRadius: unit * 0.09,
      petalFill: fillSecondary,
      outline: accent,
    );
    _drawFivePetalFlower(
      canvas,
      center: Offset(w * 0.56, h * 0.50),
      petalRadius: unit * 0.085,
      petalFill: fillPrimary,
      outline: accent,
    );
  }

  /// Honey & Cream: fine gold stems with two cheerful daisies.
  void _paintDaisies(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stemPaint = _goldStemPaint();

    final stem1 = Path()
      ..moveTo(w * 0.18, h * 0.90)
      ..quadraticBezierTo(w * 0.46, h * 0.66, w * 0.72, h * 0.26);
    canvas.drawPath(stem1, stemPaint);

    final stem2 = Path()
      ..moveTo(w * 0.38, h * 0.72)
      ..quadraticBezierTo(w * 0.28, h * 0.54, w * 0.28, h * 0.36);
    canvas.drawPath(stem2, stemPaint);

    _drawLeaf(
      canvas,
      Offset(w * 0.32, h * 0.78),
      0.22,
      w * 0.15,
      h * 0.075,
      fillPrimary,
      stemPaint,
    );

    final unit = math.min(w, h);
    _drawDaisy(
      canvas,
      center: Offset(w * 0.72, h * 0.28),
      radius: unit * 0.22,
      petalFill: fillSecondary,
      centerFill: fillPrimary,
      outline: accent,
    );
    _drawDaisy(
      canvas,
      center: Offset(w * 0.30, h * 0.38),
      radius: unit * 0.165,
      petalFill: fillSecondary,
      centerFill: fillPrimary,
      outline: accent,
    );
  }

  void _drawDaisy(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color petalFill,
    required Color centerFill,
    required Color outline,
  }) {
    final fillPaint = Paint()
      ..color = petalFill
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    const petalCount = 10;
    for (var i = 0; i < petalCount; i++) {
      final angle = (i * 2 * math.pi) / petalCount;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(angle);
      final petalRect = Rect.fromCenter(
        center: Offset(radius * 0.62, 0),
        width: radius * 0.74,
        height: radius * 0.28,
      );
      canvas.drawOval(petalRect, fillPaint);
      canvas.drawOval(petalRect, strokePaint);
      canvas.restore();
    }

    canvas.drawCircle(
      center,
      radius * 0.30,
      Paint()
        ..color = centerFill
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(center, radius * 0.30, strokePaint);
  }

  /// Wisteria: arching fine gold branch with a hanging cascading cluster of
  /// wisteria blossoms.
  void _paintWisteriaCluster(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stemPaint = _goldStemPaint();
    final petalStroke = _goldStemPaint(width: 1.0);

    // Arching branch across the upper edge.
    final branch = Path()
      ..moveTo(w * 0.10, h * 0.20)
      ..quadraticBezierTo(w * 0.48, h * 0.08, w * 0.90, h * 0.22);
    canvas.drawPath(branch, stemPaint);

    _drawLeaf(
      canvas,
      Offset(w * 0.24, h * 0.16),
      -0.45,
      w * 0.13,
      h * 0.065,
      fillSecondary,
      stemPaint,
    );
    _drawLeaf(
      canvas,
      Offset(w * 0.72, h * 0.17),
      0.35,
      w * 0.13,
      h * 0.065,
      fillSecondary,
      stemPaint,
    );

    // Drooping central raceme stem.
    final raceme1 = Path()
      ..moveTo(w * 0.52, h * 0.14)
      ..quadraticBezierTo(w * 0.50, h * 0.48, w * 0.54, h * 0.86);
    canvas.drawPath(raceme1, stemPaint);

    // Shorter secondary drooping stem beside it.
    final raceme2 = Path()
      ..moveTo(w * 0.74, h * 0.18)
      ..quadraticBezierTo(w * 0.76, h * 0.40, w * 0.74, h * 0.62);
    canvas.drawPath(raceme2, stemPaint);

    // Tapering tiers of hanging petals on the main cluster.
    final tiers1 =
        <({double y, int count, double spread, double rx, double ry})>[
          (y: 0.24, count: 3, spread: 0.10, rx: 0.062, ry: 0.056),
          (y: 0.36, count: 3, spread: 0.09, rx: 0.058, ry: 0.052),
          (y: 0.49, count: 2, spread: 0.07, rx: 0.054, ry: 0.050),
          (y: 0.62, count: 2, spread: 0.055, rx: 0.048, ry: 0.045),
          (y: 0.74, count: 1, spread: 0.0, rx: 0.045, ry: 0.045),
          (y: 0.84, count: 1, spread: 0.0, rx: 0.036, ry: 0.038),
        ];
    for (var t = 0; t < tiers1.length; t++) {
      final tier = tiers1[t];
      for (var j = 0; j < tier.count; j++) {
        final offsetIndex = j - (tier.count - 1) / 2;
        final cx = w * (0.52 + offsetIndex * tier.spread);
        final cy = h * tier.y;
        final color = (t + j).isEven ? fillPrimary : fillSecondary;
        _drawOvalBud(
          canvas,
          Offset(cx, cy),
          offsetIndex * 0.25,
          w * tier.rx,
          h * tier.ry,
          color,
          petalStroke,
        );
      }
    }

    // Smaller hanging cluster on the right.
    final tiers2 =
        <({double y, int count, double spread, double rx, double ry})>[
          (y: 0.29, count: 2, spread: 0.07, rx: 0.05, ry: 0.046),
          (y: 0.42, count: 2, spread: 0.055, rx: 0.045, ry: 0.042),
          (y: 0.54, count: 1, spread: 0.0, rx: 0.04, ry: 0.04),
        ];
    for (var t = 0; t < tiers2.length; t++) {
      final tier = tiers2[t];
      for (var j = 0; j < tier.count; j++) {
        final offsetIndex = j - (tier.count - 1) / 2;
        final cx = w * (0.75 + offsetIndex * tier.spread);
        final cy = h * tier.y;
        final color = (t + j).isOdd ? fillPrimary : fillSecondary;
        _drawOvalBud(
          canvas,
          Offset(cx, cy),
          offsetIndex * 0.2,
          w * tier.rx,
          h * tier.ry,
          color,
          petalStroke,
        );
      }
    }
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
