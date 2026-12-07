import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Provides a gentle, theme-coloured shimmer animation to descendant
/// [SkeletonBox] widgets. Automatically renders static placeholders with no
/// animation when system reduce-motion / disable-animations is enabled.
class SkeletonShimmer extends StatefulWidget {
  const SkeletonShimmer({
    super.key,
    required this.child,
    required this.semanticsLabel,
  });

  static const Duration shimmerDuration = Duration(milliseconds: 1400);

  final Widget child;
  final String semanticsLabel;

  @override
  State<SkeletonShimmer> createState() => _SkeletonShimmerState();
}

class _SkeletonShimmerState extends State<SkeletonShimmer>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      _reduceMotion = true;
      _controller?.stop();
      _controller?.dispose();
      _controller = null;
    } else {
      _reduceMotion = false;
      _controller ??= AnimationController(
        vsync: this,
        duration: SkeletonShimmer.shimmerDuration,
      )..repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Semantics(
      label: widget.semanticsLabel,
      child: ExcludeSemantics(
        child: _SkeletonShimmerScope(
          animation: _reduceMotion ? null : controller,
          child: widget.child,
        ),
      ),
    );
  }
}

class _SkeletonShimmerScope extends InheritedWidget {
  const _SkeletonShimmerScope({required this.animation, required super.child});

  final Animation<double>? animation;

  static Animation<double>? maybeAnimationOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_SkeletonShimmerScope>()
        ?.animation;
  }

  @override
  bool updateShouldNotify(_SkeletonShimmerScope oldWidget) {
    return animation != oldWidget.animation;
  }
}

/// Single rounded skeleton block painted with the current [AppPalette] colours.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 10,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final palette = AppTheme.paletteOf(context);
    final baseColor = palette.isDark
        ? colorScheme.surfaceContainerHigh
        : Color.lerp(palette.cardSurface, palette.outline, 0.22)!;
    final highlightColor = palette.isDark
        ? colorScheme.surfaceContainerHighest
        : Color.lerp(baseColor, palette.primaryContainer, 0.65)!;
    final animation = _SkeletonShimmerScope.maybeAnimationOf(context);
    final radius = BorderRadius.circular(borderRadius);

    if (animation == null) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(color: baseColor, borderRadius: radius),
      );
    }

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final slide = -1.2 + (animation.value * 2.4);
        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment(slide - 0.8, 0),
              end: Alignment(slide + 0.8, 0),
              colors: [baseColor, highlightColor, baseColor],
              stops: const [0.15, 0.5, 0.85],
            ),
          ),
        );
      },
    );
  }
}

/// Skeleton placeholder shaped like the real Today screen (greeting header,
/// Today's study card, badge pills, and encouraging closing card).
class TodayLoadingSkeleton extends StatelessWidget {
  const TodayLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    return SkeletonShimmer(
      key: const Key('today_loading_skeleton'),
      semanticsLabel: "Loading today's study",
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Greeting + group chip & day label
            const Align(
              alignment: Alignment.centerLeft,
              child: SkeletonBox(width: 190, height: 30, borderRadius: 10),
            ),
            const SizedBox(height: 10),
            const Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                SkeletonBox(width: 132, height: 28, borderRadius: 20),
                SkeletonBox(width: 118, height: 24, borderRadius: 10),
              ],
            ),
            const SizedBox(height: 14),
            // Today's study card
            Card(
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: palette.subtleBorder, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: palette.isDark
                        ? Theme.of(context).colorScheme.surfaceContainerHigh
                        : palette.primaryContainer.withValues(alpha: 0.45),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SkeletonBox(width: 120, height: 18, borderRadius: 8),
                        SkeletonBox(width: 78, height: 16, borderRadius: 8),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SkeletonBox(width: 210, height: 26, borderRadius: 10),
                        SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: SkeletonBox(
                            width: 110,
                            height: 18,
                            borderRadius: 8,
                          ),
                        ),
                        SizedBox(height: 16),
                        SkeletonBox(height: 16, borderRadius: 8),
                        SizedBox(height: 8),
                        SkeletonBox(height: 16, borderRadius: 8),
                        SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: SkeletonBox(
                            width: 180,
                            height: 16,
                            borderRadius: 8,
                          ),
                        ),
                        SizedBox(height: 22),
                        SkeletonBox(height: 48, borderRadius: 14),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Visual badges row
            const Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SkeletonBox(width: 136, height: 42, borderRadius: 16),
                SkeletonBox(width: 184, height: 42, borderRadius: 16),
                SkeletonBox(width: 220, height: 42, borderRadius: 16),
              ],
            ),
            const SizedBox(height: 16),
            // Encouraging line card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(
                color: palette.cardSurface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: palette.subtleBorder, width: 1.5),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(height: 15, borderRadius: 8),
                  SizedBox(height: 8),
                  SkeletonBox(width: 200, height: 15, borderRadius: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton placeholder shaped like the real Progress screen (summary card,
/// section heading, and responsive 1- or 2-column grid of study tiles).
class ProgressLoadingSkeleton extends StatelessWidget {
  const ProgressLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final bodySize = AppTheme.metricsOf(context).bodyFontSize;
    final effectiveScale =
        MediaQuery.textScalerOf(context).scale(bodySize) / 18.0;

    return SkeletonShimmer(
      key: const Key('progress_loading_skeleton'),
      semanticsLabel: 'Loading progress',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useTwoColumns =
              constraints.maxWidth >= 380 && effectiveScale < 1.35;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(width: 150, height: 18, borderRadius: 8),
                        SizedBox(height: 10),
                        SkeletonBox(width: 220, height: 20, borderRadius: 8),
                        SizedBox(height: 12),
                        SkeletonBox(height: 8, borderRadius: 8),
                        SizedBox(height: 12),
                        SkeletonBox(width: 165, height: 16, borderRadius: 8),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: SkeletonBox(width: 136, height: 22, borderRadius: 8),
                ),
                const SizedBox(height: 12),
                if (useTwoColumns)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var row = 0; row < 4; row++) ...[
                        if (row > 0) const SizedBox(height: 12),
                        const Row(
                          children: [
                            Expanded(child: _SkeletonStudyTile()),
                            SizedBox(width: 12),
                            Expanded(child: _SkeletonStudyTile()),
                          ],
                        ),
                      ],
                    ],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < 6; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        const _SkeletonStudyTile(),
                      ],
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SkeletonStudyTile extends StatelessWidget {
  const _SkeletonStudyTile();

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.subtleBorder, width: 1.5),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SkeletonBox(width: 58, height: 18, borderRadius: 8),
              SkeletonBox(width: 22, height: 22, borderRadius: 11),
            ],
          ),
          SizedBox(height: 10),
          SkeletonBox(height: 15, borderRadius: 8),
          SizedBox(height: 6),
          SkeletonBox(width: 96, height: 15, borderRadius: 8),
          SizedBox(height: 12),
          SkeletonBox(width: 64, height: 14, borderRadius: 8),
        ],
      ),
    );
  }
}
