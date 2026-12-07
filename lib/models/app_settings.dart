import 'package:material_ui/material_ui.dart';

/// Three app-wide text size levels persisted on device.
///
/// Minimum level ([small]) uses 13 logical pixels for body text and 15 logical
/// pixels for reading content. [medium] is the default for new users. Android
/// system text scaling is always applied on top.
enum AppTextSize {
  small(
    storageKey: 'small',
    label: 'Small',
    bodyFontSize: 13.0,
    readingFontSize: 15.0,
    passageReferenceFontSize: 17.0,
    headlineMediumSize: 21.0,
    headlineSmallSize: 17.0,
    titleLargeSize: 16.0,
    titleMediumSize: 15.0,
  ),
  medium(
    storageKey: 'medium',
    label: 'Medium',
    bodyFontSize: 15.0,
    readingFontSize: 17.0,
    passageReferenceFontSize: 19.0,
    headlineMediumSize: 23.0,
    headlineSmallSize: 19.0,
    titleLargeSize: 18.0,
    titleMediumSize: 17.0,
  ),
  large(
    storageKey: 'large',
    label: 'Large',
    bodyFontSize: 19.0,
    readingFontSize: 21.0,
    passageReferenceFontSize: 23.0,
    headlineMediumSize: 27.0,
    headlineSmallSize: 23.0,
    titleLargeSize: 22.0,
    titleMediumSize: 20.0,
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

  /// Migrates saved keys from the previous 5-preset schema (`extraSmall`,
  /// `small`, `medium`, `large`, `extraLarge`) to the 3-preset schema.
  static AppTextSize migrateFromLegacyKey(String? key) {
    return switch (key) {
      'extraSmall' || 'small' => AppTextSize.medium,
      'medium' || 'large' || 'extraLarge' => AppTextSize.large,
      _ => defaultSize,
    };
  }

  static AppTextSize fromStorageKey(String? key) {
    for (final value in AppTextSize.values) {
      if (value.storageKey == key) {
        return value;
      }
    }
    if (key == 'extraSmall') {
      return AppTextSize.medium;
    }
    if (key == 'extraLarge') {
      return AppTextSize.large;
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

/// Night mode preference persisted on device (`Light` by default).
enum AppThemeMode {
  system(storageKey: 'system', label: 'System'),
  light(storageKey: 'light', label: 'Light'),
  dark(storageKey: 'dark', label: 'Dark');

  const AppThemeMode({required this.storageKey, required this.label});

  static const AppThemeMode defaultMode = AppThemeMode.light;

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

/// Five accessible colour themes persisted on device (`Blush & Butter` by default).
enum AppColorTheme {
  classic(
    storageKey: 'classic',
    label: 'Classic',
    description: 'Deep navy & crisp paper',
  ),
  blush(
    storageKey: 'blush',
    label: 'Blush & Butter',
    description: 'Rose with warm butter and sage',
  ),
  lavender(
    storageKey: 'lavender',
    label: 'Lavender',
    description: 'Gentle wisteria & plum',
  ),
  sage(storageKey: 'sage', label: 'Sage', description: 'Calm botanical green'),
  sky(
    storageKey: 'sky',
    label: 'Galilee Morning',
    description: 'Lake blue with soft coral and sand',
  );

  const AppColorTheme({
    required this.storageKey,
    required this.label,
    required this.description,
  });

  static const AppColorTheme defaultTheme = AppColorTheme.blush;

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
