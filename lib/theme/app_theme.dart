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

/// Semantic colour palette for each colour theme × light/dark × warm-cream
/// combination. Pastels are reserved for surfaces, badges, and soft containers;
/// body text and interactive labels always maintain WCAG AA+ contrast.
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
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
  });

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

  bool get isDark => brightness == Brightness.dark;

  @override
  AppPalette copyWith({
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
  }) {
    return AppPalette(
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
    );
  }

  @override
  AppPalette lerp(covariant ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) {
      return this;
    }
    return AppPalette(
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
    final brightness = Theme.of(context).brightness;
    return paletteFor(
      colorTheme: AppColorTheme.defaultTheme,
      brightness: brightness,
    );
  }

  /// Dark-safe and light-safe accent colour for each movement of John's Gospel.
  /// The main central section follows the active theme's primary colour.
  static Color partAccentColor(BuildContext context, StudyPart part) {
    return partAccentForPalette(paletteOf(context), part);
  }

  /// Palette-only overload for deterministic contrast tests.
  static Color partAccentForPalette(AppPalette palette, StudyPart part) {
    if (palette.isDark) {
      return switch (part) {
        StudyPart.prologue => const Color(0xFFE9C87B),
        StudyPart.signs => palette.primary,
        StudyPart.glory => const Color(0xFFCBBDF2),
        StudyPart.epilogue => const Color(0xFF8FD3D8),
      };
    }
    return switch (part) {
      StudyPart.prologue => const Color(0xFF8A5E10),
      StudyPart.signs => palette.primary,
      StudyPart.glory => const Color(0xFF4E3D80),
      StudyPart.epilogue => const Color(0xFF22595E),
    };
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

  /// Resolves the WCAG AA-verified [AppPalette] for any combination of
  /// [colorTheme], [brightness], [warmCream], and [highContrast].
  static AppPalette paletteFor({
    required AppColorTheme colorTheme,
    required Brightness brightness,
    bool warmCream = false,
    bool highContrast = false,
  }) {
    var palette = brightness == Brightness.dark
        ? _darkBasePalette(colorTheme)
        : _lightBasePalette(colorTheme);
    if (warmCream) {
      if (brightness == Brightness.dark) {
        palette = palette.copyWith(
          surface: const Color(0xFF191612),
          surfaceContainerLowest: const Color(0xFF13110E),
          surfaceContainerLow: const Color(0xFF201C17),
          cardSurface: const Color(0xFF27221C),
          surfaceContainerHigh: const Color(0xFF312B24),
          surfaceContainerHighest: const Color(0xFF3C352C),
          subtleBorder: const Color(0xFF484035),
          outline: const Color(0xFFA39785),
        );
      } else {
        palette = palette.copyWith(
          surface: const Color(0xFFF7EFE1),
          surfaceContainerLowest: const Color(0xFFFFFDF8),
          surfaceContainerLow: const Color(0xFFFCF6EB),
          cardSurface: const Color(0xFFFFFDF8),
          surfaceContainerHigh: const Color(0xFFF0E5D3),
          surfaceContainerHighest: const Color(0xFFE7D9C3),
          subtleBorder: const Color(0xFFDDD1BC),
          outline: const Color(0xFF6C604E),
        );
      }
    }
    if (highContrast && brightness == Brightness.dark) {
      palette = palette.copyWith(
        onSurface: const Color(0xFFFFFFFF),
        secondaryInk: const Color(0xFFE4E6EC),
        outline: const Color(0xFFC5CCD9),
        subtleBorder: const Color(0xFF7B8599),
      );
    }
    return palette;
  }

  static AppPalette _lightBasePalette(AppColorTheme colorTheme) {
    const onSurface = Color(0xFF181C22);
    const secondaryInk = Color(0xFF414A57);
    const error = Color(0xFF8C1D18);
    const onError = Color(0xFFFFFFFF);
    const errorContainer = Color(0xFFFDECEC);
    const onErrorContainer = Color(0xFF5C110E);
    const inverseSurface = Color(0xFF181C22);
    const onInverseSurface = Color(0xFFFFFFFF);
    const inversePrimary = Color(0xFF9CD0FF);

    return switch (colorTheme) {
      AppColorTheme.classic => const AppPalette(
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
        onSurface: onSurface,
        secondaryInk: secondaryInk,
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
      ),
      AppColorTheme.blush => const AppPalette(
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
        onSurface: onSurface,
        secondaryInk: secondaryInk,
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
      ),
      AppColorTheme.lavender => const AppPalette(
        brightness: Brightness.light,
        primary: Color(0xFF523B7A),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFECE6F9),
        onPrimaryContainer: Color(0xFF311E54),
        secondary: Color(0xFF33556B),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFE7F0F6),
        onSecondaryContainer: Color(0xFF1D3849),
        surface: Color(0xFFF8F6FC),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFF3F0F9),
        surfaceContainerHigh: Color(0xFFECE8F5),
        surfaceContainerHighest: Color(0xFFE4DFEE),
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF665B7A),
        subtleBorder: Color(0xFFD7CEE8),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF523B7A),
        swatchPastel: Color(0xFFE2D7F8),
      ),
      AppColorTheme.sage => const AppPalette(
        brightness: Brightness.light,
        primary: Color(0xFF2B5B46),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFE2F0E8),
        onPrimaryContainer: Color(0xFF163A2B),
        secondary: Color(0xFF5A5233),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF0ECE0),
        onSecondaryContainer: Color(0xFF3E371C),
        surface: Color(0xFFF5F9F6),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFEFF5F1),
        surfaceContainerHigh: Color(0xFFE7EFEA),
        surfaceContainerHighest: Color(0xFFDFE9E3),
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF526A5D),
        subtleBorder: Color(0xFFC8DBD0),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF2B5B46),
        swatchPastel: Color(0xFFD2E9DD),
      ),
      AppColorTheme.sky => const AppPalette(
        brightness: Brightness.light,
        primary: Color(0xFF2D6684),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFD3E8F3),
        onPrimaryContainer: Color(0xFF123A4F),
        secondary: Color(0xFF9A4A33),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF8D2C4),
        onSecondaryContainer: Color(0xFF5A2516),
        surface: Color(0xFFF2F6F8),
        cardSurface: Color(0xFFFFFFFF),
        surfaceContainerLowest: Color(0xFFFFFFFF),
        surfaceContainerLow: Color(0xFFECF2F5),
        surfaceContainerHigh: Color(0xFFE4ECF0),
        surfaceContainerHighest: Color(0xFFDBE6EB),
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF526878),
        subtleBorder: Color(0xFFC5D9E8),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: inversePrimary,
        swatchPrimary: Color(0xFF2D6684),
        swatchPastel: Color(0xFFF8D2C4),
      ),
    };
  }

  /// Evening-toned dark palettes: soft deep charcoals and deep navies (no pure
  /// black), clear tonal separation across surface containers, and lightened,
  /// slightly desaturated pastel accents verified >= 4.5:1 (body >= 7:1).
  static AppPalette _darkBasePalette(AppColorTheme colorTheme) {
    const error = Color(0xFFF4ACA6);
    const onError = Color(0xFF450E0B);
    const errorContainer = Color(0xFF4B2120);
    const onErrorContainer = Color(0xFFFFE0DD);
    const inverseSurface = Color(0xFFEAE6DF);
    const onInverseSurface = Color(0xFF1A1C22);

    return switch (colorTheme) {
      AppColorTheme.classic => const AppPalette(
        brightness: Brightness.dark,
        primary: Color(0xFF9AC8F0),
        onPrimary: Color(0xFF0E2338),
        primaryContainer: Color(0xFF233B54),
        onPrimaryContainer: Color(0xFFDCEEFF),
        secondary: Color(0xFF9AD2B7),
        onSecondary: Color(0xFF102B1E),
        secondaryContainer: Color(0xFF21392E),
        onSecondaryContainer: Color(0xFFD4F0E2),
        surface: Color(0xFF161922),
        surfaceContainerLowest: Color(0xFF11141B),
        surfaceContainerLow: Color(0xFF1B1F2A),
        cardSurface: Color(0xFF212633),
        surfaceContainerHigh: Color(0xFF292F3F),
        surfaceContainerHighest: Color(0xFF32394C),
        onSurface: Color(0xFFF2F1ED),
        secondaryInk: Color(0xFFC4C8D4),
        outline: Color(0xFF8E99AD),
        subtleBorder: Color(0xFF384154),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: Color(0xFF143A5F),
        swatchPrimary: Color(0xFF9AC8F0),
        swatchPastel: Color(0xFF233B54),
      ),
      AppColorTheme.blush => const AppPalette(
        brightness: Brightness.dark,
        primary: Color(0xFFEEB2C4),
        onPrimary: Color(0xFF3F1524),
        primaryContainer: Color(0xFF442633),
        onPrimaryContainer: Color(0xFFFCE6ED),
        secondary: Color(0xFFEBD39A),
        onSecondary: Color(0xFF33270B),
        secondaryContainer: Color(0xFF3C3321),
        onSecondaryContainer: Color(0xFFFAF0D2),
        surface: Color(0xFF1B161A),
        surfaceContainerLowest: Color(0xFF151114),
        surfaceContainerLow: Color(0xFF211B20),
        cardSurface: Color(0xFF292228),
        surfaceContainerHigh: Color(0xFF332A31),
        surfaceContainerHighest: Color(0xFF3E343C),
        onSurface: Color(0xFFF5F0EC),
        secondaryInk: Color(0xFFCFC3C7),
        outline: Color(0xFFA7929B),
        subtleBorder: Color(0xFF483942),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: Color(0xFF83354E),
        swatchPrimary: Color(0xFFEEB2C4),
        swatchPastel: Color(0xFF442633),
      ),
      AppColorTheme.lavender => const AppPalette(
        brightness: Brightness.dark,
        primary: Color(0xFFCABBF5),
        onPrimary: Color(0xFF241745),
        primaryContainer: Color(0xFF342A52),
        onPrimaryContainer: Color(0xFFF0EBFF),
        secondary: Color(0xFFA6CBE0),
        onSecondary: Color(0xFF122B3B),
        secondaryContainer: Color(0xFF233644),
        onSecondaryContainer: Color(0xFFDCEEF8),
        surface: Color(0xFF181621),
        surfaceContainerLowest: Color(0xFF12111A),
        surfaceContainerLow: Color(0xFF1E1B29),
        cardSurface: Color(0xFF252233),
        surfaceContainerHigh: Color(0xFF2E2A3F),
        surfaceContainerHighest: Color(0xFF38344C),
        onSurface: Color(0xFFF3F1F7),
        secondaryInk: Color(0xFFC8C2D6),
        outline: Color(0xFF9A92B2),
        subtleBorder: Color(0xFF413B56),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: Color(0xFF523B7A),
        swatchPrimary: Color(0xFFCABBF5),
        swatchPastel: Color(0xFF342A52),
      ),
      AppColorTheme.sage => const AppPalette(
        brightness: Brightness.dark,
        primary: Color(0xFFA3D6BA),
        onPrimary: Color(0xFF102E1F),
        primaryContainer: Color(0xFF223A2E),
        onPrimaryContainer: Color(0xFFDFF4E8),
        secondary: Color(0xFFDCD2A8),
        onSecondary: Color(0xFF2D2812),
        secondaryContainer: Color(0xFF363323),
        onSecondaryContainer: Color(0xFFF2ECD3),
        surface: Color(0xFF151A17),
        surfaceContainerLowest: Color(0xFF101412),
        surfaceContainerLow: Color(0xFF1B211E),
        cardSurface: Color(0xFF212A25),
        surfaceContainerHigh: Color(0xFF2A342F),
        surfaceContainerHighest: Color(0xFF33403A),
        onSurface: Color(0xFFF1F3EE),
        secondaryInk: Color(0xFFC1CCC4),
        outline: Color(0xFF8DA296),
        subtleBorder: Color(0xFF394840),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: Color(0xFF2B5B46),
        swatchPrimary: Color(0xFFA3D6BA),
        swatchPastel: Color(0xFF223A2E),
      ),
      AppColorTheme.sky => const AppPalette(
        brightness: Brightness.dark,
        primary: Color(0xFF9ACCEE),
        onPrimary: Color(0xFF0C293F),
        primaryContainer: Color(0xFF20394E),
        onPrimaryContainer: Color(0xFFDEF0FC),
        secondary: Color(0xFFF0B4A1),
        onSecondary: Color(0xFF3E1A11),
        secondaryContainer: Color(0xFF442A23),
        onSecondaryContainer: Color(0xFFFCE3DB),
        surface: Color(0xFF151A22),
        surfaceContainerLowest: Color(0xFF10151C),
        surfaceContainerLow: Color(0xFF1B222C),
        cardSurface: Color(0xFF212A36),
        surfaceContainerHigh: Color(0xFF2A3544),
        surfaceContainerHighest: Color(0xFF334052),
        onSurface: Color(0xFFF1F3F5),
        secondaryInk: Color(0xFFC2CCD8),
        outline: Color(0xFF8C9EB2),
        subtleBorder: Color(0xFF384758),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        inverseSurface: inverseSurface,
        onInverseSurface: onInverseSurface,
        inversePrimary: Color(0xFF2D6684),
        swatchPrimary: Color(0xFF9ACCEE),
        swatchPastel: Color(0xFF20394E),
      ),
    };
  }

  static ThemeData light({
    AppTextSize textSize = AppTextSize.defaultSize,
    AppColorTheme colorTheme = AppColorTheme.defaultTheme,
    bool warmCream = false,
  }) {
    return _buildTheme(
      textSize: textSize,
      palette: paletteFor(
        colorTheme: colorTheme,
        brightness: Brightness.light,
        warmCream: warmCream,
      ),
    );
  }

  static ThemeData dark({
    AppTextSize textSize = AppTextSize.defaultSize,
    AppColorTheme colorTheme = AppColorTheme.defaultTheme,
    bool warmCream = false,
    bool highContrast = false,
  }) {
    return _buildTheme(
      textSize: textSize,
      palette: paletteFor(
        colorTheme: colorTheme,
        brightness: Brightness.dark,
        warmCream: warmCream,
        highContrast: highContrast,
      ),
      highContrast: highContrast,
    );
  }

  static ThemeData highContrastDark({
    AppTextSize textSize = AppTextSize.defaultSize,
    AppColorTheme colorTheme = AppColorTheme.defaultTheme,
    bool warmCream = false,
  }) {
    return dark(
      textSize: textSize,
      colorTheme: colorTheme,
      warmCream: warmCream,
      highContrast: true,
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
        backgroundColor: isDark
            ? palette.surfaceContainerLow
            : palette.cardSurface,
        foregroundColor: palette.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: isDark ? 0 : 1,
        shape: isDark
            ? Border(
                bottom: BorderSide(
                  color: borderColor,
                  width: highContrast ? 1.5 : 1,
                ),
              )
            : null,
        titleTextStyle: TextStyle(
          fontSize: textSize.titleLargeSize,
          fontWeight: FontWeight.w700,
          color: palette.onSurface,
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
        backgroundColor: isDark
            ? palette.surfaceContainerLow
            : palette.cardSurface,
        indicatorColor: palette.primaryContainer,
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        height: 76,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: navLabelSize,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected ? palette.primary : palette.onSurface,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 26,
            color: selected ? palette.primary : palette.secondaryInk,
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
    if (palette.isDark) {
      return switch (status) {
        StudyTileStatus.done => const TileStatusStyle(
          label: 'Done',
          icon: Icons.check_circle,
          background: Color(0xFF1D3729),
          foreground: Color(0xFFC8F2D9),
          border: Color(0xFF67B887),
          filledForeground: Color(0xFF0D2015),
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
        StudyTileStatus.missed => const TileStatusStyle(
          label: 'Missed',
          icon: Icons.history,
          background: Color(0xFF3E2D18),
          foreground: Color(0xFFFDE0B6),
          border: Color(0xFFE0A458),
          filledForeground: Color(0xFF281A07),
          borderWidth: 2.0,
        ),
        StudyTileStatus.locked => TileStatusStyle(
          label: 'Locked',
          icon: Icons.lock_outline,
          background: palette.surfaceContainerHigh,
          foreground: palette.secondaryInk,
          border: palette.subtleBorder,
          filledForeground: palette.onSurface,
          borderWidth: 1.5,
        ),
      };
    }

    return switch (status) {
      StudyTileStatus.done => const TileStatusStyle(
        label: 'Done',
        icon: Icons.check_circle,
        background: Color(0xFFE6F4EA),
        foreground: Color(0xFF144D29),
        border: Color(0xFF1B6B3A),
        filledForeground: Color(0xFFFFFFFF),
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
      StudyTileStatus.missed => const TileStatusStyle(
        label: 'Missed',
        icon: Icons.history,
        background: Color(0xFFFFF4DC),
        foreground: Color(0xFF6B2D0B),
        border: Color(0xFF9A4612),
        filledForeground: Color(0xFFFFFFFF),
        borderWidth: 2.0,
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
