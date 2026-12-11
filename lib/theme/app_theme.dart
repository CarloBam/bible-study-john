import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../models/study.dart';
import '../models/study_progress.dart';

/// Theme extension carrying the active [AppTextSize] metrics across the app.
class AppTextMetrics extends ThemeExtension<AppTextMetrics> {
  const AppTextMetrics({required this.textSize});

  final AppTextSize textSize;

  double get bodyFontSize => textSize.bodyFontSize;
  double get readingFontSize => textSize.readingFontSize;
  double get passageReferenceFontSize => textSize.passageReferenceFontSize;

  @override
  AppTextMetrics copyWith({AppTextSize? textSize}) {
    return AppTextMetrics(textSize: textSize ?? this.textSize);
  }

  @override
  AppTextMetrics lerp(
    covariant ThemeExtension<AppTextMetrics>? other,
    double t,
  ) {
    if (other is! AppTextMetrics) {
      return this;
    }
    return t < 0.5 ? this : other;
  }
}

/// Semantic colour palette for each light warm-cream colour theme.
/// Pastels are reserved for surfaces, badges, and soft containers;
/// body text and interactive labels always maintain WCAG AA+ contrast.
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.colorTheme,
    required this.brightness,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.surface,
    required this.cardSurface,
    required this.surfaceContainerLowest,
    required this.surfaceContainerLow,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.onSurface,
    required this.secondaryInk,
    required this.outline,
    required this.subtleBorder,
    required this.error,
    required this.onError,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.inverseSurface,
    required this.onInverseSurface,
    required this.inversePrimary,
    required this.swatchPrimary,
    required this.swatchPastel,
    required this.artAccent,
    required this.artFillPrimary,
    required this.artFillSecondary,
  });

  final AppColorTheme colorTheme;
  final Brightness brightness;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;
  final Color surface;

  /// Primary card surface (maps to `ColorScheme.surfaceContainer`).
  final Color cardSurface;
  final Color surfaceContainerLowest;
  final Color surfaceContainerLow;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  final Color onSurface;
  final Color secondaryInk;
  final Color outline;
  final Color subtleBorder;
  final Color error;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color inverseSurface;
  final Color onInverseSurface;
  final Color inversePrimary;
  final Color swatchPrimary;
  final Color swatchPastel;
  final Color artAccent;
  final Color artFillPrimary;
  final Color artFillSecondary;

  bool get isDark => brightness == Brightness.dark;

  @override
  AppPalette copyWith({
    AppColorTheme? colorTheme,
    Brightness? brightness,
    Color? primary,
    Color? onPrimary,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? secondary,
    Color? onSecondary,
    Color? secondaryContainer,
    Color? onSecondaryContainer,
    Color? surface,
    Color? cardSurface,
    Color? surfaceContainerLowest,
    Color? surfaceContainerLow,
    Color? surfaceContainerHigh,
    Color? surfaceContainerHighest,
    Color? onSurface,
    Color? secondaryInk,
    Color? outline,
    Color? subtleBorder,
    Color? error,
    Color? onError,
    Color? errorContainer,
    Color? onErrorContainer,
    Color? inverseSurface,
    Color? onInverseSurface,
    Color? inversePrimary,
    Color? swatchPrimary,
    Color? swatchPastel,
    Color? artAccent,
    Color? artFillPrimary,
    Color? artFillSecondary,
  }) {
    return AppPalette(
      colorTheme: colorTheme ?? this.colorTheme,
      brightness: brightness ?? this.brightness,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      secondary: secondary ?? this.secondary,
      onSecondary: onSecondary ?? this.onSecondary,
      secondaryContainer: secondaryContainer ?? this.secondaryContainer,
      onSecondaryContainer: onSecondaryContainer ?? this.onSecondaryContainer,
      surface: surface ?? this.surface,
      cardSurface: cardSurface ?? this.cardSurface,
      surfaceContainerLowest:
          surfaceContainerLowest ?? this.surfaceContainerLowest,
      surfaceContainerLow: surfaceContainerLow ?? this.surfaceContainerLow,
      surfaceContainerHigh: surfaceContainerHigh ?? this.surfaceContainerHigh,
      surfaceContainerHighest:
          surfaceContainerHighest ?? this.surfaceContainerHighest,
      onSurface: onSurface ?? this.onSurface,
      secondaryInk: secondaryInk ?? this.secondaryInk,
      outline: outline ?? this.outline,
      subtleBorder: subtleBorder ?? this.subtleBorder,
      error: error ?? this.error,
      onError: onError ?? this.onError,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      inverseSurface: inverseSurface ?? this.inverseSurface,
      onInverseSurface: onInverseSurface ?? this.onInverseSurface,
      inversePrimary: inversePrimary ?? this.inversePrimary,
      swatchPrimary: swatchPrimary ?? this.swatchPrimary,
      swatchPastel: swatchPastel ?? this.swatchPastel,
      artAccent: artAccent ?? this.artAccent,
      artFillPrimary: artFillPrimary ?? this.artFillPrimary,
      artFillSecondary: artFillSecondary ?? this.artFillSecondary,
    );
  }

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) {
      return this;
    }
    return AppPalette(
      colorTheme: t < 0.5 ? colorTheme : other.colorTheme,
      brightness: t < 0.5 ? brightness : other.brightness,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      primaryContainer: Color.lerp(
        primaryContainer,
        other.primaryContainer,
        t,
      )!,
      onPrimaryContainer: Color.lerp(
        onPrimaryContainer,
        other.onPrimaryContainer,
        t,
      )!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      onSecondary: Color.lerp(onSecondary, other.onSecondary, t)!,
      secondaryContainer: Color.lerp(
        secondaryContainer,
        other.secondaryContainer,
        t,
      )!,
      onSecondaryContainer: Color.lerp(
        onSecondaryContainer,
        other.onSecondaryContainer,
        t,
      )!,
      surface: Color.lerp(surface, other.surface, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      surfaceContainerLowest: Color.lerp(
        surfaceContainerLowest,
        other.surfaceContainerLowest,
        t,
      )!,
      surfaceContainerLow: Color.lerp(
        surfaceContainerLow,
        other.surfaceContainerLow,
        t,
      )!,
      surfaceContainerHigh: Color.lerp(
        surfaceContainerHigh,
        other.surfaceContainerHigh,
        t,
      )!,
      surfaceContainerHighest: Color.lerp(
        surfaceContainerHighest,
        other.surfaceContainerHighest,
        t,
      )!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      secondaryInk: Color.lerp(secondaryInk, other.secondaryInk, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      subtleBorder: Color.lerp(subtleBorder, other.subtleBorder, t)!,
      error: Color.lerp(error, other.error, t)!,
      onError: Color.lerp(onError, other.onError, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      onErrorContainer: Color.lerp(
        onErrorContainer,
        other.onErrorContainer,
        t,
      )!,
      inverseSurface: Color.lerp(inverseSurface, other.inverseSurface, t)!,
      onInverseSurface: Color.lerp(
        onInverseSurface,
        other.onInverseSurface,
        t,
      )!,
      inversePrimary: Color.lerp(inversePrimary, other.inversePrimary, t)!,
      swatchPrimary: Color.lerp(swatchPrimary, other.swatchPrimary, t)!,
      swatchPastel: Color.lerp(swatchPastel, other.swatchPastel, t)!,
      artAccent: Color.lerp(artAccent, other.artAccent, t)!,
      artFillPrimary: Color.lerp(artFillPrimary, other.artFillPrimary, t)!,
      artFillSecondary: Color.lerp(
        artFillSecondary,
        other.artFillSecondary,
        t,
      )!,
    );
  }
}

/// High-contrast, accessible theme builder for Bible Study: John.
///
/// Supports five colour themes (`Classic`, `Blush`, `Lavender`, `Sage`, `Sky`),
/// light and calm evening dark modes, an optional warm cream background within
/// each theme, high-contrast dark support, and three app-wide text levels
/// starting at 13 lp body / 15 lp reading (default Medium). System text scaling
/// is never clamped.
class AppTheme {
  AppTheme._();

  /// Minimum reading text size (>= 15 logical pixels at Small).
  static const double readingFontSize = 15.0;

  /// Minimum body text size (>= 13 logical pixels at Small).
  static const double bodyFontSize = 13.0;

  static const double cardRadius = 18.0;
  static const double controlRadius = 14.0;

  static AppTextMetrics metricsOf(BuildContext context) {
    return Theme.of(context).extension<AppTextMetrics>() ??
        const AppTextMetrics(textSize: AppTextSize.defaultSize);
  }

  static AppPalette paletteOf(BuildContext context) {
    final ext = Theme.of(context).extension<AppPalette>();
    if (ext != null) {
      return ext;
    }
    return paletteFor(colorTheme: AppColorTheme.defaultTheme);
  }

  /// System status bar and navigation bar overlay styling keeping dark icons
  /// legible on the light warm-cream surfaces across every theme.
  static SystemUiOverlayStyle systemOverlayStyleFor(AppPalette palette) {
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: palette.surface,
      systemNavigationBarIconBrightness: Brightness.dark,
    );
  }

  /// Light-safe accent colour for each movement of John's Gospel.
  /// The main central section follows the active theme's primary colour.
  static Color partAccentColor(BuildContext context, StudyPart part) {
    return partAccentForPalette(paletteOf(context), part);
  }

  /// Palette-only overload for deterministic contrast tests.
  static Color partAccentForPalette(AppPalette palette, StudyPart part) {
    return switch (part) {
      StudyPart.prologue => const Color(0xFF8A5E10),
      StudyPart.signs => palette.primary,
      StudyPart.glory => const Color(0xFF4E3D80),
      StudyPart.epilogue => const Color(0xFF22595E),
    };
  }

  /// Foreground colour (text and icon) for a settled button sitting on
  /// `surfaceContainerHighest` (soft cream). Uses [AppPalette.primary] when
  /// it meets at least 4.5:1 WCAG AA contrast on that surface, and steps to
  /// the theme's deeper [AppPalette.onPrimaryContainer] (same hue) otherwise.
  static Color settledActionForegroundFor(AppPalette palette) {
    if (_contrastRatio(palette.primary, palette.surfaceContainerHighest) >=
        4.5) {
      return palette.primary;
    }
    return palette.onPrimaryContainer;
  }

  static double _contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final lighter = l1 > l2 ? l1 : l2;
    final darker = l1 > l2 ? l2 : l1;
    return (lighter + 0.05) / (darker + 0.05);
  }

  static TextStyle readingStyle(BuildContext context) {
    final metrics = metricsOf(context);
    final palette = paletteOf(context);
    return Theme.of(context).textTheme.bodyLarge!.copyWith(
      fontSize: metrics.readingFontSize,
      height: 1.55,
      color: palette.onSurface,
    );
  }

  static TextStyle passageReferenceStyle(BuildContext context) {
    final metrics = metricsOf(context);
    final palette = paletteOf(context);
    return Theme.of(context).textTheme.headlineSmall!.copyWith(
      fontSize: metrics.passageReferenceFontSize,
      fontWeight: FontWeight.w700,
      height: 1.35,
      color: palette.onSurface,
    );
  }

  /// Resolves the WCAG AA-verified light warm-cream [AppPalette] for
  /// [colorTheme]. The app always uses light mode with warm cream surfaces.
  static AppPalette paletteFor({
    required AppColorTheme colorTheme,
    bool highContrast = false,
  }) {
    final base = _lightBasePalette(colorTheme);
    return base.copyWith(
      surface: const Color(0xFFF7EFE1),
      surfaceContainerLowest: const Color(0xFFFFFDF8),
      surfaceContainerLow: const Color(0xFFFCF6EB),
      cardSurface: const Color(0xFFFFFDF8),
      surfaceContainerHigh: const Color(0xFFF0E5D3),
      surfaceContainerHighest: const Color(0xFFE7D9C3),
      subtleBorder: const Color(0xFFDDD1BC),
      outline: highContrast ? const Color(0xFF4A4032) : const Color(0xFF6C604E),
    );
  }

  static AppPalette _lightBasePalette(AppColorTheme colorTheme) {
    const onSurfaceDefault = Color(0xFF181C22);
    const secondaryInkDefault = Color(0xFF414A57);
    const error = Color(0xFF8C1D18);
    const onError = Color(0xFFFFFFFF);
    const errorContainer = Color(0xFFFDECEC);
    const onErrorContainer = Color(0xFF5C110E);
    const inverseSurface = Color(0xFF181C22);
    const onInverseSurface = Color(0xFFFFFFFF);
    const inversePrimary = Color(0xFF9CD0FF);

    return switch (colorTheme) {
      AppColorTheme.blush => const AppPalette(
        colorTheme: AppColorTheme.blush,
        brightness: Brightness.light,
        primary: Color(0xFF83354E),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFF9E4EA),
        onPrimaryContainer: Color(0xFF521B2E),
        secondary: Color(0xFF7A5A12),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF7E7B4),
        onSecondaryContainer: Color(0xFF4A3608),
        surface: Color(0xFFFBF5EE),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF7F0E8),
        surfaceContainerHigh: Color(0xFFF1E7DD),
        surfaceContainerHighest: Color(0xFFEADED2),
        onSurface: onSurfaceDefault,
        secondaryInk: secondaryInkDefault,
        outline: Color(0xFF7B5B66),
        subtleBorder: Color(0xFFE5CDD4),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF83354E),
        swatchPastel: Color(0xFFF7E7B4),
        artAccent: Color(0xFFC29A55),
        artFillPrimary: Color(0xFFF4C5D3),
        artFillSecondary: Color(0xFFF7E7B4),
      ),
      AppColorTheme.lilacLinen => const AppPalette(
        colorTheme: AppColorTheme.lilacLinen,
        brightness: Brightness.light,
        primary: Color(0xFF76619A),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFEEE6F6),
        onPrimaryContainer: Color(0xFF4E3F6B),
        secondary: Color(0xFF755828),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF3EBDC),
        onSecondaryContainer: Color(0xFF4B3715),
        surface: Color(0xFFFAF6F1),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF5F0EA),
        surfaceContainerHigh: Color(0xFFEEE8E0),
        surfaceContainerHighest: Color(0xFFE6DFD5),
        onSurface: Color(0xFF2E2838),
        secondaryInk: Color(0xFF5C5468),
        outline: Color(0xFF756B85),
        subtleBorder: Color(0xFFE6DDEB),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF76619A),
        swatchPastel: Color(0xFFEEE6F6),
        artAccent: Color(0xFFB8935A),
        artFillPrimary: Color(0xFFD9C8EE),
        artFillSecondary: Color(0xFFF3D9E1),
      ),
      AppColorTheme.roseGarden => const AppPalette(
        colorTheme: AppColorTheme.roseGarden,
        brightness: Brightness.light,
        primary: Color(0xFF9E5470),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFF8E1E7),
        onPrimaryContainer: Color(0xFF6E3049),
        secondary: Color(0xFF795A1F),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF7EBD3),
        onSecondaryContainer: Color(0xFF4D380F),
        surface: Color(0xFFFFF7F4),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFFBF1ED),
        surfaceContainerHigh: Color(0xFFF4E8E3),
        surfaceContainerHighest: Color(0xFFECDDD7),
        onSurface: Color(0xFF3A2A30),
        secondaryInk: Color(0xFF6A5560),
        outline: Color(0xFF886B77),
        subtleBorder: Color(0xFFF0DCE2),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF9E5470),
        swatchPastel: Color(0xFFF8E1E7),
        artAccent: Color(0xFFC29A55),
        artFillPrimary: Color(0xFFF2C4D0),
        artFillSecondary: Color(0xFFF7E3C3),
      ),
      AppColorTheme.morningDove => const AppPalette(
        colorTheme: AppColorTheme.morningDove,
        brightness: Brightness.light,
        primary: Color(0xFF52708F),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFE2EAF3),
        onPrimaryContainer: Color(0xFF34506E),
        secondary: Color(0xFF725B2F),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF2ECE0),
        onSecondaryContainer: Color(0xFF4A3A1B),
        surface: Color(0xFFF7F8FB),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF1F4F8),
        surfaceContainerHigh: Color(0xFFE9EEF4),
        surfaceContainerHighest: Color(0xFFE0E6EE),
        onSurface: Color(0xFF23303F),
        secondaryInk: Color(0xFF55606E),
        outline: Color(0xFF67788A),
        subtleBorder: Color(0xFFDEE5EE),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF52708F),
        swatchPastel: Color(0xFFE2EAF3),
        artAccent: Color(0xFFB79A63),
        artFillPrimary: Color(0xFFC9D9EA),
        artFillSecondary: Color(0xFFF0D3D8),
      ),
      AppColorTheme.honeyCream => const AppPalette(
        colorTheme: AppColorTheme.honeyCream,
        brightness: Brightness.light,
        primary: Color(0xFF80551C),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFF6E8C8),
        onPrimaryContainer: Color(0xFF5A3A10),
        secondary: Color(0xFF7D4B55),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF6E4E7),
        onSecondaryContainer: Color(0xFF522A33),
        surface: Color(0xFFFFF9EE),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFFAF2E3),
        surfaceContainerHigh: Color(0xFFF3E8D5),
        surfaceContainerHighest: Color(0xFFEBDEC7),
        onSurface: Color(0xFF2E2416),
        secondaryInk: Color(0xFF655542),
        outline: Color(0xFF826E55),
        subtleBorder: Color(0xFFF0E3C9),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF80551C),
        swatchPastel: Color(0xFFF6E8C8),
        artAccent: Color(0xFFC29A55),
        artFillPrimary: Color(0xFFF6D98F),
        artFillSecondary: Color(0xFFF3D2D6),
      ),
      AppColorTheme.wisteria => const AppPalette(
        colorTheme: AppColorTheme.wisteria,
        brightness: Brightness.light,
        primary: Color(0xFF62669E),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFE5E6F6),
        onPrimaryContainer: Color(0xFF40447A),
        secondary: Color(0xFF725B2F),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF3ECE0),
        onSecondaryContainer: Color(0xFF4A3A1B),
        surface: Color(0xFFF7F7FC),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF1F1F8),
        surfaceContainerHigh: Color(0xFFE9EAF4),
        surfaceContainerHighest: Color(0xFFE0E2EE),
        onSurface: Color(0xFF25263A),
        secondaryInk: Color(0xFF575A6E),
        outline: Color(0xFF6B6F8A),
        subtleBorder: Color(0xFFE2E3F0),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF62669E),
        swatchPastel: Color(0xFFE5E6F6),
        artAccent: Color(0xFFB79A63),
        artFillPrimary: Color(0xFFC9CBEF),
        artFillSecondary: Color(0xFFF1D3DC),
      ),
      AppColorTheme.leatherParchment => const AppPalette(
        colorTheme: AppColorTheme.leatherParchment,
        brightness: Brightness.light,
        primary: Color(0xFF7A4B2A),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFEADCC6),
        onPrimaryContainer: Color(0xFF5A3519),
        secondary: Color(0xFF6D5225),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFEEE4CE),
        onSecondaryContainer: Color(0xFF463313),
        surface: Color(0xFFF4EDE0),
        cardSurface: Color(0xFFFBF7EF),
        surfaceContainerLowest: Color(0xFFFFFCF7),
        surfaceContainerLow: Color(0xFFF7F1E6),
        surfaceContainerHigh: Color(0xFFECE2D1),
        surfaceContainerHighest: Color(0xFFE3D6C1),
        onSurface: Color(0xFF2A221B),
        secondaryInk: Color(0xFF5E5244),
        outline: Color(0xFF7B6B58),
        subtleBorder: Color(0xFFE2D5BF),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF7A4B2A),
        swatchPastel: Color(0xFFEADCC6),
        artAccent: Color(0xFFA8834A),
        artFillPrimary: Color(0xFFD9C3A0),
        artFillSecondary: Color(0xFFEADCC6),
      ),
      AppColorTheme.slateStone => const AppPalette(
        colorTheme: AppColorTheme.slateStone,
        brightness: Brightness.light,
        primary: Color(0xFF3D4B5A),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFDDE2E7),
        onPrimaryContainer: Color(0xFF26313C),
        secondary: Color(0xFF73551D),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF0E7D4),
        onSecondaryContainer: Color(0xFF4A350E),
        surface: Color(0xFFEFEFEC),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF4F4F1),
        surfaceContainerHigh: Color(0xFFE7E7E3),
        surfaceContainerHighest: Color(0xFFDDDDD8),
        onSurface: Color(0xFF1E242B),
        secondaryInk: Color(0xFF4E5865),
        outline: Color(0xFF636F7D),
        subtleBorder: Color(0xFFDCDFE2),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF3D4B5A),
        swatchPastel: Color(0xFFDDE2E7),
        artAccent: Color(0xFFB5893C),
        artFillPrimary: Color(0xFFC3CBD3),
        artFillSecondary: Color(0xFFDDE2E7),
      ),
      AppColorTheme.shepherdsNavy => const AppPalette(
        colorTheme: AppColorTheme.shepherdsNavy,
        brightness: Brightness.light,
        primary: Color(0xFF1F3557),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFDFE5EE),
        onPrimaryContainer: Color(0xFF13233C),
        secondary: Color(0xFF70562B),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF0E9DB),
        onSecondaryContainer: Color(0xFF473617),
        surface: Color(0xFFF3F1EA),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF6F4EE),
        surfaceContainerHigh: Color(0xFFEAE7DE),
        surfaceContainerHighest: Color(0xFFE1DDD2),
        onSurface: Color(0xFF1B2230),
        secondaryInk: Color(0xFF4F5866),
        outline: Color(0xFF646E7F),
        subtleBorder: Color(0xFFE1DED5),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF1F3557),
        swatchPastel: Color(0xFFDFE5EE),
        artAccent: Color(0xFFB08D57),
        artFillPrimary: Color(0xFFC9D3E2),
        artFillSecondary: Color(0xFFDFE5EE),
      ),
      AppColorTheme.cedarEmber => const AppPalette(
        colorTheme: AppColorTheme.cedarEmber,
        brightness: Brightness.light,
        primary: Color(0xFF6E3B2E),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFEBDDD3),
        onPrimaryContainer: Color(0xFF4E2519),
        secondary: Color(0xFF7C4E14),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF4E6D1),
        onSecondaryContainer: Color(0xFF4F3009),
        surface: Color(0xFFF5EFE8),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF7F2EC),
        surfaceContainerHigh: Color(0xFFECE4DC),
        surfaceContainerHighest: Color(0xFFE3D9CF),
        onSurface: Color(0xFF2A1E1A),
        secondaryInk: Color(0xFF5E5048),
        outline: Color(0xFF79685E),
        subtleBorder: Color(0xFFE6D9CE),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF6E3B2E),
        swatchPastel: Color(0xFFEBDDD3),
        artAccent: Color(0xFFC47F2C),
        artFillPrimary: Color(0xFFE3CBB8),
        artFillSecondary: Color(0xFFEBDDD3),
      ),
      AppColorTheme.tiberiasBlue => const AppPalette(
        colorTheme: AppColorTheme.tiberiasBlue,
        brightness: Brightness.light,
        primary: Color(0xFF24506B),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFD9E5EC),
        onPrimaryContainer: Color(0xFF163548),
        secondary: Color(0xFF725B34),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF1EAD9),
        onSecondaryContainer: Color(0xFF48381B),
        surface: Color(0xFFEEF2F4),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF3F6F8),
        surfaceContainerHigh: Color(0xFFE5ECEF),
        surfaceContainerHighest: Color(0xFFDBE4E8),
        onSurface: Color(0xFF1A2630),
        secondaryInk: Color(0xFF4C5B66),
        outline: Color(0xFF607380),
        subtleBorder: Color(0xFFDAE2E7),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF24506B),
        swatchPastel: Color(0xFFD9E5EC),
        artAccent: Color(0xFFB99A6B),
        artFillPrimary: Color(0xFFA9C4D4),
        artFillSecondary: Color(0xFFD9E5EC),
      ),
      AppColorTheme.desertRoad => const AppPalette(
        colorTheme: AppColorTheme.desertRoad,
        brightness: Brightness.light,
        primary: Color(0xFF2F3338),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFE3DBCD),
        onPrimaryContainer: Color(0xFF1C1F22),
        secondary: Color(0xFF75522F),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF0E5D7),
        onSecondaryContainer: Color(0xFF4A331A),
        surface: Color(0xFFF2ECE2),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF6F1E8),
        surfaceContainerHigh: Color(0xFFE9E1D5),
        surfaceContainerHighest: Color(0xFFE0D7C8),
        onSurface: Color(0xFF1E2124),
        secondaryInk: Color(0xFF5A5249),
        outline: Color(0xFF73695E),
        subtleBorder: Color(0xFFE3DACC),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF2F3338),
        swatchPastel: Color(0xFFE3DBCD),
        artAccent: Color(0xFFB5895B),
        artFillPrimary: Color(0xFFE6D2B5),
        artFillSecondary: Color(0xFFE3DBCD),
      ),
      AppColorTheme.classic => const AppPalette(
        colorTheme: AppColorTheme.classic,
        brightness: Brightness.light,
        primary: Color(0xFF143A5F),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFE3EEF8),
        onPrimaryContainer: Color(0xFF0E2944),
        secondary: Color(0xFF1E4D38),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFE4F2EA),
        onSecondaryContainer: Color(0xFF123524),
        surface: Color(0xFFFAF9F5),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF6F5F0),
        surfaceContainerHigh: Color(0xFFEFEEE9),
        surfaceContainerHighest: Color(0xFFE7E6E0),
        onSurface: onSurfaceDefault,
        secondaryInk: secondaryInkDefault,
        outline: Color(0xFF5A6577),
        subtleBorder: Color(0xFFC5CCD6),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF143A5F),
        swatchPastel: Color(0xFFD6E6F5),
        artAccent: Color(0xFF143A5F),
        artFillPrimary: Color(0xFFD6E6F5),
        artFillSecondary: Color(0xFFE3EEF8),
      ),
    };
  }

  static ThemeData light({
    AppTextSize textSize = AppTextSize.defaultSize,
    AppColorTheme colorTheme = AppColorTheme.defaultTheme,
    bool highContrast = false,
  }) {
    return _buildTheme(
      textSize: textSize,
      palette: paletteFor(colorTheme: colorTheme, highContrast: highContrast),
      highContrast: highContrast,
    );
  }

  static ThemeData _buildTheme({
    required AppTextSize textSize,
    required AppPalette palette,
    bool highContrast = false,
  }) {
    final isDark = palette.isDark;
    final colorScheme = ColorScheme(
      brightness: palette.brightness,
      primary: palette.primary,
      onPrimary: palette.onPrimary,
      primaryContainer: palette.primaryContainer,
      onPrimaryContainer: palette.onPrimaryContainer,
      secondary: palette.secondary,
      onSecondary: palette.onSecondary,
      secondaryContainer: palette.secondaryContainer,
      onSecondaryContainer: palette.onSecondaryContainer,
      error: palette.error,
      onError: palette.onError,
      errorContainer: palette.errorContainer,
      onErrorContainer: palette.onErrorContainer,
      surface: palette.surface,
      onSurface: palette.onSurface,
      onSurfaceVariant: palette.secondaryInk,
      surfaceContainerLowest: palette.surfaceContainerLowest,
      surfaceContainerLow: palette.surfaceContainerLow,
      surfaceContainer: palette.cardSurface,
      surfaceContainerHigh: palette.surfaceContainerHigh,
      surfaceContainerHighest: palette.surfaceContainerHighest,
      outline: palette.outline,
      outlineVariant: palette.subtleBorder,
      inverseSurface: palette.inverseSurface,
      onInverseSurface: palette.onInverseSurface,
      inversePrimary: palette.inversePrimary,
      shadow: isDark ? palette.surfaceContainerLowest : palette.onSurface,
    );

    final bodySize = textSize.bodyFontSize;
    final navLabelSize = bodySize > 20 ? 18.0 : 16.0;
    final borderWidth = highContrast ? 2.0 : (isDark ? 1.0 : 1.5);
    final borderColor = highContrast ? palette.outline : palette.subtleBorder;

    final baseTextTheme = TextTheme(
      headlineMedium: TextStyle(
        fontSize: textSize.headlineMediumSize,
        fontWeight: FontWeight.w700,
        height: 1.25,
        color: palette.onSurface,
      ),
      headlineSmall: TextStyle(
        fontSize: textSize.headlineSmallSize,
        fontWeight: FontWeight.w700,
        height: 1.3,
        color: palette.onSurface,
      ),
      titleLarge: TextStyle(
        fontSize: textSize.titleLargeSize,
        fontWeight: FontWeight.w700,
        height: 1.35,
        color: palette.onSurface,
      ),
      titleMedium: TextStyle(
        fontSize: textSize.titleMediumSize,
        fontWeight: FontWeight.w700,
        height: 1.35,
        color: palette.onSurface,
      ),
      bodyLarge: TextStyle(
        fontSize: bodySize,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: palette.onSurface,
      ),
      bodyMedium: TextStyle(
        fontSize: bodySize,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: palette.onSurface,
      ),
      labelLarge: TextStyle(
        fontSize: bodySize,
        fontWeight: FontWeight.w600,
        height: 1.3,
        color: palette.onSurface,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: palette.brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: palette.surface,
      textTheme: baseTextTheme,
      extensions: [
        AppTextMetrics(textSize: textSize),
        palette,
      ],
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: palette.surface,
        foregroundColor: palette.primary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: systemOverlayStyleFor(palette),
        iconTheme: IconThemeData(color: palette.primary),
        actionsIconTheme: IconThemeData(color: palette.primary),
        titleTextStyle: TextStyle(
          fontFamily: 'serif',
          fontSize: textSize.appBarTitleSize,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: palette.primary,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.cardSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: borderColor, width: borderWidth),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark
            ? palette.surfaceContainerHigh
            : palette.cardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: borderColor, width: highContrast ? 2 : 1.5),
        ),
        titleTextStyle: baseTextTheme.titleLarge,
        contentTextStyle: baseTextTheme.bodyLarge,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark
            ? palette.surfaceContainerHigh
            : palette.cardSurface,
        modalBackgroundColor: isDark
            ? palette.surfaceContainerHigh
            : palette.cardSurface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: palette.outline,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          side: isDark || highContrast
              ? BorderSide(color: borderColor, width: highContrast ? 2 : 1)
              : BorderSide.none,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark
            ? palette.surfaceContainerHigh
            : palette.primaryContainer,
        selectedColor: palette.primaryContainer,
        disabledColor: palette.surfaceContainerLow,
        labelStyle: TextStyle(
          fontSize: bodySize,
          fontWeight: FontWeight.w600,
          color: palette.onSurface,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: bodySize,
          fontWeight: FontWeight.w600,
          color: palette.onPrimaryContainer,
        ),
        side: BorderSide(color: borderColor, width: borderWidth),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? palette.surfaceContainerLowest
            : palette.cardSurface,
        hintStyle: TextStyle(fontSize: bodySize, color: palette.secondaryInk),
        labelStyle: TextStyle(
          fontSize: bodySize,
          fontWeight: FontWeight.w600,
          color: palette.secondaryInk,
        ),
        floatingLabelStyle: TextStyle(
          fontSize: bodySize,
          fontWeight: FontWeight.w600,
          color: palette.primary,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: palette.outline, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: palette.outline, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: palette.primary, width: 2.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          borderSide: BorderSide(color: palette.error, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.primary,
          foregroundColor: palette.onPrimary,
          minimumSize: const Size(48, 54),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: TextStyle(fontSize: bodySize, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.primary,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          side: BorderSide(color: palette.primary, width: 2),
          textStyle: TextStyle(fontSize: bodySize, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.primary,
          minimumSize: const Size(48, 48),
          textStyle: TextStyle(fontSize: bodySize, fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: palette.onSurface,
          minimumSize: const Size(48, 48),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.primary;
          }
          return null;
        }),
        checkColor: WidgetStateProperty.all(palette.onPrimary),
        side: BorderSide(color: palette.outline, width: 2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.onPrimary;
          }
          return isDark ? palette.secondaryInk : palette.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.primary;
          }
          return isDark ? palette.surfaceContainerHighest : palette.surface;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.primary;
          }
          return palette.outline;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.primary,
        inactiveTrackColor: palette.surfaceContainerHighest,
        thumbColor: palette.primary,
        overlayColor: palette.primaryContainer,
      ),
      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: 1,
        space: 1,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.primary,
        linearTrackColor: palette.surfaceContainerHighest,
        circularTrackColor: palette.surfaceContainerHighest,
      ),
      listTileTheme: ListTileThemeData(
        textColor: palette.onSurface,
        iconColor: palette.secondaryInk,
        subtitleTextStyle: TextStyle(
          fontSize: bodySize,
          color: palette.secondaryInk,
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: isDark
            ? palette.surfaceContainerHigh
            : palette.cardSurface,
        dialBackgroundColor: isDark
            ? palette.surfaceContainerLowest
            : palette.surfaceContainerLow,
        dialHandColor: palette.primary,
        dialTextColor: palette.onSurface,
        hourMinuteColor: palette.primaryContainer,
        hourMinuteTextColor: palette.onPrimaryContainer,
        dayPeriodColor: palette.secondaryContainer,
        dayPeriodTextColor: palette.onSecondaryContainer,
        entryModeIconColor: palette.primary,
        helpTextStyle: TextStyle(
          fontSize: bodySize,
          fontWeight: FontWeight.w600,
          color: palette.secondaryInk,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: isDark || highContrast
              ? BorderSide(color: borderColor, width: highContrast ? 2 : 1)
              : BorderSide.none,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surface,
        indicatorColor: palette.primaryContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        height: 76,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: navLabelSize,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected ? palette.onPrimaryContainer : palette.secondaryInk,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 26,
            color: selected ? palette.onPrimaryContainer : palette.secondaryInk,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colorScheme.inverseSurface,
        contentTextStyle: TextStyle(
          fontSize: bodySize,
          color: colorScheme.onInverseSurface,
          height: 1.4,
        ),
        actionTextColor: colorScheme.inversePrimary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// High-contrast visual + textual specification for each Progress tile status,
/// adapting cleanly to both light and dark themes.
class TileStatusStyle {
  const TileStatusStyle({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.border,
    required this.filledForeground,
    required this.borderWidth,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color border;

  /// High-contrast text colour used when [border] is painted as a solid circle
  /// fill (such as completed days in the Progress grid).
  final Color filledForeground;
  final double borderWidth;

  static TileStatusStyle forStatus(
    BuildContext context,
    StudyTileStatus status,
  ) {
    return forPalette(AppTheme.paletteOf(context), status);
  }

  static TileStatusStyle forPalette(
    AppPalette palette,
    StudyTileStatus status,
  ) {
    return switch (status) {
      StudyTileStatus.done => TileStatusStyle(
        label: 'Done',
        icon: Icons.check_circle,
        background: palette.primaryContainer,
        foreground: palette.onPrimaryContainer,
        border: palette.primary,
        filledForeground: palette.onPrimary,
        borderWidth: 1.5,
      ),
      StudyTileStatus.today => TileStatusStyle(
        label: 'Today',
        icon: Icons.today,
        background: palette.primaryContainer,
        foreground: palette.onPrimaryContainer,
        border: palette.primary,
        filledForeground: palette.onPrimary,
        borderWidth: 2.5,
      ),
      StudyTileStatus.missed => TileStatusStyle(
        label: 'Missed',
        icon: Icons.history,
        background: palette.secondaryContainer,
        foreground: palette.onSecondaryContainer,
        border: palette.secondary,
        filledForeground: palette.onSecondary,
        borderWidth: 2.5,
      ),
      StudyTileStatus.locked => const TileStatusStyle(
        label: 'Locked',
        icon: Icons.lock_outline,
        background: Color(0xFFECEFF3),
        foreground: Color(0xFF374151),
        border: Color(0xFF9AA4B2),
        filledForeground: Color(0xFFFFFFFF),
        borderWidth: 1.5,
      ),
    };
  }
}
