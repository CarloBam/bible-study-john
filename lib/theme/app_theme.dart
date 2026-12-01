import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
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
    required this.onSurface,
    required this.secondaryInk,
    required this.outline,
    required this.subtleBorder,
    required this.error,
    required this.onError,
    required this.errorContainer,
    required this.onErrorContainer,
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
  final Color cardSurface;
  final Color onSurface;
  final Color secondaryInk;
  final Color outline;
  final Color subtleBorder;
  final Color error;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;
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
    Color? onSurface,
    Color? secondaryInk,
    Color? outline,
    Color? subtleBorder,
    Color? error,
    Color? onError,
    Color? errorContainer,
    Color? onErrorContainer,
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
      onSurface: onSurface ?? this.onSurface,
      secondaryInk: secondaryInk ?? this.secondaryInk,
      outline: outline ?? this.outline,
      subtleBorder: subtleBorder ?? this.subtleBorder,
      error: error ?? this.error,
      onError: onError ?? this.onError,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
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
      swatchPrimary: Color.lerp(swatchPrimary, other.swatchPrimary, t)!,
      swatchPastel: Color.lerp(swatchPastel, other.swatchPastel, t)!,
    );
  }
}

/// High-contrast, accessible theme builder for John: 25 Days.
///
/// Supports five colour themes (`Classic`, `Blush`, `Lavender`, `Sage`, `Sky`),
/// light and dark modes, an optional warm cream journaling-paper background
/// within each theme, and five app-wide text levels starting at 16 lp body /
/// 18 lp reading (default Medium). System text scaling is never clamped.
class AppTheme {
  AppTheme._();

  /// Minimum reading text size (>= 17 logical pixels at Extra small).
  static const double readingFontSize = 17.0;

  /// Minimum body text size (>= 15 logical pixels at Extra small).
  static const double bodyFontSize = 15.0;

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
  /// [colorTheme], [brightness], and [warmCream].
  static AppPalette paletteFor({
    required AppColorTheme colorTheme,
    required Brightness brightness,
    bool warmCream = false,
  }) {
    final base = brightness == Brightness.dark
        ? _darkBasePalette(colorTheme)
        : _lightBasePalette(colorTheme);
    if (!warmCream) {
      return base;
    }
    if (brightness == Brightness.dark) {
      return base.copyWith(
        surface: const Color(0xFF191612),
        cardSurface: const Color(0xFF24201A),
        subtleBorder: const Color(0xFF453D32),
        outline: const Color(0xFF9F9381),
      );
    }
    return base.copyWith(
      surface: const Color(0xFFF7EFE1),
      cardSurface: const Color(0xFFFFFDF8),
      subtleBorder: const Color(0xFFDDD1BC),
      outline: const Color(0xFF6C604E),
    );
  }

  static AppPalette _lightBasePalette(AppColorTheme colorTheme) {
    const onSurface = Color(0xFF181C22);
    const secondaryInk = Color(0xFF414A57);
    const error = Color(0xFF8C1D18);
    const onError = Color(0xFFFFFFFF);
    const errorContainer = Color(0xFFFDECEC);
    const onErrorContainer = Color(0xFF5C110E);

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
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF5A6577),
        subtleBorder: Color(0xFFC5CCD6),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        swatchPrimary: Color(0xFF143A5F),
        swatchPastel: Color(0xFFD6E6F5),
      ),
      AppColorTheme.blush => const AppPalette(
        brightness: Brightness.light,
        primary: Color(0xFF83354E),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFF9E4EA),
        onPrimaryContainer: Color(0xFF521B2E),
        secondary: Color(0xFF6E4B3A),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFF6EBE5),
        onSecondaryContainer: Color(0xFF4A2E21),
        surface: Color(0xFFFDF6F8),
        cardSurface: Color(0xFFFFFFFF),
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF7B5B66),
        subtleBorder: Color(0xFFE5CDD4),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        swatchPrimary: Color(0xFF83354E),
        swatchPastel: Color(0xFFF6D5DF),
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
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF665B7A),
        subtleBorder: Color(0xFFD7CEE8),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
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
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF526A5D),
        subtleBorder: Color(0xFFC8DBD0),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        swatchPrimary: Color(0xFF2B5B46),
        swatchPastel: Color(0xFFD2E9DD),
      ),
      AppColorTheme.sky => const AppPalette(
        brightness: Brightness.light,
        primary: Color(0xFF1F567D),
        onPrimary: Color(0xFFFFFFFF),
        primaryContainer: Color(0xFFE1F0FA),
        onPrimaryContainer: Color(0xFF10344E),
        secondary: Color(0xFF255B4A),
        onSecondary: Color(0xFFFFFFFF),
        secondaryContainer: Color(0xFFE3F2EC),
        onSecondaryContainer: Color(0xFF143A2E),
        surface: Color(0xFFF4F9FD),
        cardSurface: Color(0xFFFFFFFF),
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF526878),
        subtleBorder: Color(0xFFC5D9E8),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        swatchPrimary: Color(0xFF1F567D),
        swatchPastel: Color(0xFFD1E8F8),
      ),
    };
  }

  static AppPalette _darkBasePalette(AppColorTheme colorTheme) {
    const onSurface = Color(0xFFF2F0EC);
    const secondaryInk = Color(0xFFC4C2BC);
    const error = Color(0xFFF4A59F);
    const onError = Color(0xFF470A07);
    const errorContainer = Color(0xFF4D1A18);
    const onErrorContainer = Color(0xFFFFDAD6);

    return switch (colorTheme) {
      AppColorTheme.classic => const AppPalette(
        brightness: Brightness.dark,
        primary: Color(0xFF8CC2F0),
        onPrimary: Color(0xFF0A2239),
        primaryContainer: Color(0xFF1B344D),
        onPrimaryContainer: Color(0xFFD7EBFC),
        secondary: Color(0xFF93D1B2),
        onSecondary: Color(0xFF0D2E1E),
        secondaryContainer: Color(0xFF1B3529),
        onSecondaryContainer: Color(0xFFCBEAD9),
        surface: Color(0xFF12161C),
        cardSurface: Color(0xFF1C2129),
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF8C97A8),
        subtleBorder: Color(0xFF333C4A),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        swatchPrimary: Color(0xFF8CC2F0),
        swatchPastel: Color(0xFF1B344D),
      ),
      AppColorTheme.blush => const AppPalette(
        brightness: Brightness.dark,
        primary: Color(0xFFF2AEC2),
        onPrimary: Color(0xFF421122),
        primaryContainer: Color(0xFF42212E),
        onPrimaryContainer: Color(0xFFFCE4EC),
        secondary: Color(0xFFE0BFA8),
        onSecondary: Color(0xFF362116),
        secondaryContainer: Color(0xFF3B2B25),
        onSecondaryContainer: Color(0xFFF5E4DA),
        surface: Color(0xFF1A1417),
        cardSurface: Color(0xFF251D21),
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFFA58F98),
        subtleBorder: Color(0xFF45343C),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        swatchPrimary: Color(0xFFF2AEC2),
        swatchPastel: Color(0xFF42212E),
      ),
      AppColorTheme.lavender => const AppPalette(
        brightness: Brightness.dark,
        primary: Color(0xFFC8B6F5),
        onPrimary: Color(0xFF241447),
        primaryContainer: Color(0xFF31254A),
        onPrimaryContainer: Color(0xFFEFE9FE),
        secondary: Color(0xFFA5CBE2),
        onSecondary: Color(0xFF122C3C),
        secondaryContainer: Color(0xFF21323D),
        onSecondaryContainer: Color(0xFFD9ECF7),
        surface: Color(0xFF16141C),
        cardSurface: Color(0xFF211E2A),
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF988FAE),
        subtleBorder: Color(0xFF3E374F),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        swatchPrimary: Color(0xFFC8B6F5),
        swatchPastel: Color(0xFF31254A),
      ),
      AppColorTheme.sage => const AppPalette(
        brightness: Brightness.dark,
        primary: Color(0xFF9CD4B6),
        onPrimary: Color(0xFF0E3020),
        primaryContainer: Color(0xFF1E372B),
        onPrimaryContainer: Color(0xFFDCF3E6),
        secondary: Color(0xFFD3C99C),
        onSecondary: Color(0xFF2D2710),
        secondaryContainer: Color(0xFF333022),
        onSecondaryContainer: Color(0xFFEEE8D0),
        surface: Color(0xFF131916),
        cardSurface: Color(0xFF1D2621),
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF8AA093),
        subtleBorder: Color(0xFF35453C),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        swatchPrimary: Color(0xFF9CD4B6),
        swatchPastel: Color(0xFF1E372B),
      ),
      AppColorTheme.sky => const AppPalette(
        brightness: Brightness.dark,
        primary: Color(0xFF92CCF2),
        onPrimary: Color(0xFF0A2A40),
        primaryContainer: Color(0xFF1A3447),
        onPrimaryContainer: Color(0xFFDCF0FC),
        secondary: Color(0xFF97D4BE),
        onSecondary: Color(0xFF0D2F23),
        secondaryContainer: Color(0xFF1C362D),
        onSecondaryContainer: Color(0xFFD3F0E4),
        surface: Color(0xFF12181E),
        cardSurface: Color(0xFF1B242C),
        onSurface: onSurface,
        secondaryInk: secondaryInk,
        outline: Color(0xFF889CAE),
        subtleBorder: Color(0xFF32414E),
        error: error,
        onError: onError,
        errorContainer: errorContainer,
        onErrorContainer: onErrorContainer,
        swatchPrimary: Color(0xFF92CCF2),
        swatchPastel: Color(0xFF1A3447),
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
  }) {
    return _buildTheme(
      textSize: textSize,
      palette: paletteFor(
        colorTheme: colorTheme,
        brightness: Brightness.dark,
        warmCream: warmCream,
      ),
    );
  }

  static ThemeData _buildTheme({
    required AppTextSize textSize,
    required AppPalette palette,
  }) {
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
      outline: palette.outline,
      outlineVariant: palette.subtleBorder,
    );

    final bodySize = textSize.bodyFontSize;
    final navLabelSize = bodySize > 20 ? 18.0 : 16.0;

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
        backgroundColor: palette.cardSurface,
        foregroundColor: palette.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        titleTextStyle: TextStyle(
          fontSize: textSize.titleLargeSize,
          fontWeight: FontWeight.w700,
          color: palette.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: palette.cardSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: palette.subtleBorder, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.cardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.subtleBorder, width: 1.5),
        ),
        titleTextStyle: baseTextTheme.titleLarge,
        contentTextStyle: baseTextTheme.bodyLarge,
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
          return palette.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.primary;
          }
          return palette.surface;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return palette.primary;
          }
          return palette.outline;
        }),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.cardSurface,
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
        backgroundColor: palette.isDark
            ? const Color(0xFFEAE7E1)
            : palette.onSurface,
        contentTextStyle: TextStyle(
          fontSize: bodySize,
          color: palette.isDark ? const Color(0xFF15181E) : palette.cardSurface,
          height: 1.4,
        ),
        actionTextColor: palette.isDark
            ? const Color(0xFF143A5F)
            : const Color(0xFF9CD0FF),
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
    required this.borderWidth,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color border;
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
          background: Color(0xFF1A3426),
          foreground: Color(0xFFC2EED4),
          border: Color(0xFF5CA97A),
          borderWidth: 1.5,
        ),
        StudyTileStatus.today => TileStatusStyle(
          label: 'Today',
          icon: Icons.today,
          background: palette.primaryContainer,
          foreground: palette.onPrimaryContainer,
          border: palette.primary,
          borderWidth: 2.5,
        ),
        StudyTileStatus.missed => const TileStatusStyle(
          label: 'Missed',
          icon: Icons.history,
          background: Color(0xFF3A2914),
          foreground: Color(0xFFFCD9A8),
          border: Color(0xFFD6984E),
          borderWidth: 2.0,
        ),
        StudyTileStatus.locked => const TileStatusStyle(
          label: 'Locked',
          icon: Icons.lock_outline,
          background: Color(0xFF232730),
          foreground: Color(0xFFC8CCD4),
          border: Color(0xFF565E6D),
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
        borderWidth: 1.5,
      ),
      StudyTileStatus.today => TileStatusStyle(
        label: 'Today',
        icon: Icons.today,
        background: palette.primaryContainer,
        foreground: palette.onPrimaryContainer,
        border: palette.primary,
        borderWidth: 2.5,
      ),
      StudyTileStatus.missed => const TileStatusStyle(
        label: 'Missed',
        icon: Icons.history,
        background: Color(0xFFFFF4DC),
        foreground: Color(0xFF6B2D0B),
        border: Color(0xFF9A4612),
        borderWidth: 2.0,
      ),
      StudyTileStatus.locked => const TileStatusStyle(
        label: 'Locked',
        icon: Icons.lock_outline,
        background: Color(0xFFECEFF3),
        foreground: Color(0xFF374151),
        border: Color(0xFF9AA4B2),
        borderWidth: 1.5,
      ),
    };
  }
}
