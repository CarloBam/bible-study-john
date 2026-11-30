import 'package:material_ui/material_ui.dart';

import '../models/study_progress.dart';

/// High-contrast, accessible theme for John: 25 Days.
///
/// Body text starts at 18 logical pixels and reading content starts at 20
/// logical pixels. System text scaling is never clamped.
class AppTheme {
  AppTheme._();

  static const Color primary = Color(0xFF143A5F);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFFE3EEF8);
  static const Color onPrimaryContainer = Color(0xFF0E2944);

  static const Color surface = Color(0xFFFAF9F5);
  static const Color cardSurface = Color(0xFFFFFFFF);
  static const Color onSurface = Color(0xFF14181F);
  static const Color secondaryInk = Color(0xFF333D4B);
  static const Color outline = Color(0xFF5A6577);
  static const Color subtleBorder = Color(0xFFC5CCD6);

  static const Color error = Color(0xFF8C1D18);
  static const Color onError = Color(0xFFFFFFFF);
  static const Color errorContainer = Color(0xFFFDECEC);
  static const Color onErrorContainer = Color(0xFF5C110E);

  /// Reading text size (>= 20 logical pixels per accessibility rules).
  static const double readingFontSize = 20.0;

  /// Body text size (>= 18 logical pixels per accessibility rules).
  static const double bodyFontSize = 18.0;

  static TextStyle readingStyle(BuildContext context) {
    return Theme.of(context).textTheme.bodyLarge!
        .copyWith(fontSize: readingFontSize, height: 1.55, color: onSurface);
  }

  static TextStyle passageReferenceStyle(BuildContext context) {
    return Theme.of(context).textTheme.headlineSmall!.copyWith(
      fontSize: 22.0,
      fontWeight: FontWeight.w700,
      height: 1.35,
      color: onSurface,
    );
  }

  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer: primaryContainer,
      onPrimaryContainer: onPrimaryContainer,
      secondary: Color(0xFF1E4D38),
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: Color(0xFFE4F2EA),
      onSecondaryContainer: Color(0xFF123524),
      error: error,
      onError: onError,
      errorContainer: errorContainer,
      onErrorContainer: onErrorContainer,
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: secondaryInk,
      outline: outline,
      outlineVariant: subtleBorder,
    );

    const baseTextTheme = TextTheme(
      headlineMedium: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        height: 1.25,
        color: onSurface,
      ),
      headlineSmall: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        height: 1.3,
        color: onSurface,
      ),
      titleLarge: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        height: 1.35,
        color: onSurface,
      ),
      titleMedium: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        height: 1.35,
        color: onSurface,
      ),
      bodyLarge: TextStyle(
        fontSize: bodyFontSize,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: onSurface,
      ),
      bodyMedium: TextStyle(
        fontSize: bodyFontSize,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: onSurface,
      ),
      labelLarge: TextStyle(
        fontSize: bodyFontSize,
        fontWeight: FontWeight.w600,
        height: 1.3,
        color: onSurface,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surface,
      textTheme: baseTextTheme,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: const AppBarTheme(
        backgroundColor: cardSurface,
        foregroundColor: onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        titleTextStyle: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          color: onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: subtleBorder, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          minimumSize: const Size(48, 54),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(
            fontSize: bodyFontSize,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          side: const BorderSide(color: primary, width: 2),
          textStyle: const TextStyle(
            fontSize: bodyFontSize,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardSurface,
        indicatorColor: primaryContainer,
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        height: 76,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 16,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected ? primary : onSurface,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 26,
            color: selected ? primary : secondaryInk,
          );
        }),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: onSurface,
        contentTextStyle: TextStyle(
          fontSize: bodyFontSize,
          color: cardSurface,
          height: 1.4,
        ),
        actionTextColor: Color(0xFF9CD0FF),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// High-contrast visual + textual specification for each Progress tile status.
class TileStatusStyle {
  const TileStatusStyle({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.border,
    required this.borderWidth,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color border;
  final double borderWidth;

  static TileStatusStyle forStatus(StudyTileStatus status) {
    switch (status) {
      case StudyTileStatus.done:
        return const TileStatusStyle(
          label: 'Done',
          icon: Icons.check_circle,
          background: Color(0xFFE6F4EA),
          foreground: Color(0xFF144D29),
          border: Color(0xFF1B6B3A),
          borderWidth: 1.5,
        );
      case StudyTileStatus.today:
        return const TileStatusStyle(
          label: 'Today',
          icon: Icons.today,
          background: Color(0xFFE3EEF8),
          foreground: Color(0xFF0E2944),
          border: Color(0xFF143A5F),
          borderWidth: 2.5,
        );
      case StudyTileStatus.missed:
        return const TileStatusStyle(
          label: 'Missed',
          icon: Icons.history,
          background: Color(0xFFFFF4DC),
          foreground: Color(0xFF6B2D0B),
          border: Color(0xFF9A4612),
          borderWidth: 2.0,
        );
      case StudyTileStatus.locked:
        return const TileStatusStyle(
          label: 'Locked',
          icon: Icons.lock_outline,
          background: Color(0xFFECEFF3),
          foreground: Color(0xFF374151),
          border: Color(0xFF9AA4B2),
          borderWidth: 1.5,
        );
    }
  }
}
