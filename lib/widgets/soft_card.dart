import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Calm, borderless card used across Today, Progress and Settings.
///
/// Uses the theme surface colour with a soft shadow. In dark mode (where
/// shadows disappear) and when the system asks for high contrast, it falls
/// back to a thin border so the card edge stays visible.
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 22,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final showBorder = highContrast || palette.isDark;

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: showBorder
          ? BorderSide(
              color: highContrast ? palette.outline : palette.subtleBorder,
              width: highContrast ? 2 : 1,
            )
          : BorderSide.none,
    );

    // The shadow sits on an uncoloured box behind a Material, so rows inside
    // the card (ListTile, InkWell) still show their ink splashes.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: showBorder
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0D1A1D21),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
                BoxShadow(
                  color: Color(0x0F1A1D21),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
      ),
      child: Material(
        color: highContrast
            ? palette.cardSurface
            : (color ?? palette.cardSurface),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Small uppercase label used for card status rows and settings sections.
class EyebrowLabel extends StatelessWidget {
  const EyebrowLabel(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Text(
      text.toUpperCase(),
      style: theme.textTheme.labelMedium?.copyWith(
        color: color ?? palette.secondaryInk,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    );
  }
}
