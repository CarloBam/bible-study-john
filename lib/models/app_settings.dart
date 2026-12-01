import 'package:material_ui/material_ui.dart';

/// Five app-wide text size levels persisted on device.
///
/// Minimum level ([extraSmall]) uses 16 logical pixels for body text and 18
/// logical pixels for reading content. [medium] is the default for new users.
/// Android system text scaling is always applied on top.
enum AppTextSize {
  extraSmall(
    storageKey: 'extraSmall',
    label: 'Extra small',
    bodyFontSize: 16.0,
    readingFontSize: 18.0,
    passageReferenceFontSize: 20.0,
    headlineMediumSize: 24.0,
    headlineSmallSize: 20.0,
    titleLargeSize: 19.0,
    titleMediumSize: 17.5,
  ),
  small(
    storageKey: 'small',
    label: 'Small',
    bodyFontSize: 18.0,
    readingFontSize: 20.0,
    passageReferenceFontSize: 22.0,
    headlineMediumSize: 26.0,
    headlineSmallSize: 22.0,
    titleLargeSize: 21.0,
    titleMediumSize: 19.0,
  ),
  medium(
    storageKey: 'medium',
    label: 'Medium',
    bodyFontSize: 20.0,
    readingFontSize: 22.0,
    passageReferenceFontSize: 24.0,
    headlineMediumSize: 28.0,
    headlineSmallSize: 24.0,
    titleLargeSize: 23.0,
    titleMediumSize: 21.0,
  ),
  large(
    storageKey: 'large',
    label: 'Large',
    bodyFontSize: 22.0,
    readingFontSize: 24.0,
    passageReferenceFontSize: 26.0,
    headlineMediumSize: 30.0,
    headlineSmallSize: 26.0,
    titleLargeSize: 25.0,
    titleMediumSize: 23.0,
  ),
  extraLarge(
    storageKey: 'extraLarge',
    label: 'Extra large',
    bodyFontSize: 24.0,
    readingFontSize: 27.0,
    passageReferenceFontSize: 29.0,
    headlineMediumSize: 33.0,
    headlineSmallSize: 29.0,
    titleLargeSize: 27.0,
    titleMediumSize: 25.0,
  );

  const AppTextSize({
    required this.storageKey,
    required this.label,
    required this.bodyFontSize,
    required this.readingFontSize,
    required this.passageReferenceFontSize,
    required this.headlineMediumSize,
    required this.headlineSmallSize,
    required this.titleLargeSize,
    required this.titleMediumSize,
  });

  static const AppTextSize defaultSize = AppTextSize.medium;

  final String storageKey;
  final String label;
  final double bodyFontSize;
  final double readingFontSize;
  final double passageReferenceFontSize;
  final double headlineMediumSize;
  final double headlineSmallSize;
  final double titleLargeSize;
  final double titleMediumSize;

  static AppTextSize fromStorageKey(String? key) {
    for (final value in AppTextSize.values) {
      if (value.storageKey == key) {
        return value;
      }
    }
    return defaultSize;
  }
}

/// Device-local wall-clock time for the daily study reminder.
@immutable
class ReminderTime {
  const ReminderTime({required this.hour, required this.minute})
    : assert(hour >= 0 && hour <= 23),
      assert(minute >= 0 && minute <= 59);

  factory ReminderTime.fromTimeOfDay(TimeOfDay time) {
    return ReminderTime(hour: time.hour, minute: time.minute);
  }

  static const ReminderTime defaultTime = ReminderTime(hour: 7, minute: 0);

  final int hour;
  final int minute;

  TimeOfDay toTimeOfDay() => TimeOfDay(hour: hour, minute: minute);

  /// Formats as `HH:mm` (e.g. `07:00`).
  String format24Hour() {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  bool operator ==(Object other) {
    return other is ReminderTime &&
        other.hour == hour &&
        other.minute == minute;
  }

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => 'ReminderTime(${format24Hour()})';
}

/// Night mode preference persisted on device (`System` by default).
enum AppThemeMode {
  system(storageKey: 'system', label: 'System'),
  light(storageKey: 'light', label: 'Light'),
  dark(storageKey: 'dark', label: 'Dark');

  const AppThemeMode({required this.storageKey, required this.label});

  static const AppThemeMode defaultMode = AppThemeMode.system;

  final String storageKey;
  final String label;

  ThemeMode toFlutterThemeMode() => switch (this) {
    AppThemeMode.system => ThemeMode.system,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
  };

  static AppThemeMode fromStorageKey(String? key) {
    for (final value in AppThemeMode.values) {
      if (value.storageKey == key) {
        return value;
      }
    }
    return defaultMode;
  }
}

/// Five accessible colour themes persisted on device (`Classic` by default).
enum AppColorTheme {
  classic(
    storageKey: 'classic',
    label: 'Classic',
    description: 'Deep navy & crisp paper',
  ),
  blush(
    storageKey: 'blush',
    label: 'Blush',
    description: 'Soft rose petal accents',
  ),
  lavender(
    storageKey: 'lavender',
    label: 'Lavender',
    description: 'Gentle wisteria & plum',
  ),
  sage(storageKey: 'sage', label: 'Sage', description: 'Calm botanical green'),
  sky(storageKey: 'sky', label: 'Sky', description: 'Quiet morning blue');

  const AppColorTheme({
    required this.storageKey,
    required this.label,
    required this.description,
  });

  static const AppColorTheme defaultTheme = AppColorTheme.classic;

  final String storageKey;
  final String label;
  final String description;

  static AppColorTheme fromStorageKey(String? key) {
    for (final value in AppColorTheme.values) {
      if (value.storageKey == key) {
        return value;
      }
    }
    return defaultTheme;
  }
}

/// Outcome of attempting to enable the daily local reminder.
enum ReminderEnableResult { enabled, permissionDenied, unsupported, closed }
