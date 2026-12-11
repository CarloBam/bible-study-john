import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/reminder_service.dart';
import 'app_settings.dart';
import 'study_notes.dart';

/// Persists device-local settings (app-wide text size and daily reminder
/// preferences) via [SharedPreferences] and coordinates Android local reminder
/// scheduling through [ReminderService].
class LocalSettingsController extends ChangeNotifier {
  LocalSettingsController({
    ReminderService? reminderService,
    Future<SharedPreferences> Function()? preferencesLoader,
  }) : _reminderService = reminderService ?? createDefaultReminderService(),
       _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const String textSizeKey = 'app_text_size';
  static const String textSizeSchemaVersionKey = 'app_text_size_schema_version';
  static const int currentTextSizeSchemaVersion = 2;
  static const String themeModeKey = 'app_theme_mode';
  static const String colorThemeKey = 'app_color_theme';
  static const String warmCreamKey = 'app_warm_cream_background';
  static const String showGroupActivityKey = 'app_show_group_activity';
  static const String includeInGroupCountKey = 'app_include_in_group_count';
  static const String firstLaunchWelcomeSeenKey = 'first_launch_welcome_seen';
  static const String finishReminderOfferSeenKey = 'finish_reminder_offer_seen';
  static const String themeTipSeenKey = 'theme_tip_seen';
  static const String themeTipLastMilestoneKey = 'theme_tip_last_milestone';
  static const List<int> themeTipMilestones = <int>[3, 7, 21];
  static const String favouriteStudiesKey = 'favourite_studies';
  static const String studyNoteKeyPrefix = 'study_note_';
  static const String lastShareQuestionStyleKey = 'last_share_question_style';
  static const String reminderEnabledKey = 'reminder_enabled';
  static const String reminderHourKey = 'reminder_hour';
  static const String reminderMinuteKey = 'reminder_minute';
  static const String reminderTimeZoneKey = 'reminder_timezone';

  final ReminderService _reminderService;
  final Future<SharedPreferences> Function() _preferencesLoader;

  SharedPreferences? _prefs;
  bool _initialized = false;

  AppTextSize _textSize = AppTextSize.defaultSize;
  AppColorTheme _colorTheme = AppColorTheme.defaultTheme;
  bool _showGroupActivity = true;
  bool _includeInGroupCount = true;
  bool _firstLaunchWelcomeSeen = false;
  bool _finishReminderOfferSeen = false;
  int _lastThemeTipMilestoneSeen = 0;
  Set<int> _favouriteStudies = <int>{};
  Map<String, String> _notes = <String, String>{};
  QuestionShareStyle? _lastShareQuestionStyle;
  bool _reminderEnabled = false;
  ReminderTime _reminderTime = ReminderTime.defaultTime;
  bool _permissionDenied = false;
  String? _lastScheduledTimeZone;

  bool get isInitialized => _initialized;

  bool get remindersSupported => _reminderService.isSupported;

  AppTextSize get textSize => _textSize;

  AppColorTheme get colorTheme => _colorTheme;

  bool get showGroupActivity => _showGroupActivity;

  bool get includeInGroupCount => _includeInGroupCount;

  bool get firstLaunchWelcomeSeen => _firstLaunchWelcomeSeen;

  bool get finishReminderOfferSeen => _finishReminderOfferSeen;

  int get lastThemeTipMilestoneSeen => _lastThemeTipMilestoneSeen;

  bool get themeTipSeen =>
      _lastThemeTipMilestoneSeen >= themeTipMilestones.first;

  /// Returns the latest pending theme-tip milestone (3, 7, or 21) for
  /// [completedCount], or `null` if no tip should be shown.
  ///
  /// Never returns a milestone once the reader has chosen a theme other than
  /// [AppColorTheme.defaultTheme].
  int? pendingThemeTipMilestone(int completedCount) {
    if (_colorTheme != AppColorTheme.defaultTheme) {
      return null;
    }
    int? latestReached;
    for (final milestone in themeTipMilestones) {
      if (completedCount >= milestone) {
        latestReached = milestone;
      }
    }
    if (latestReached == null || latestReached <= _lastThemeTipMilestoneSeen) {
      return null;
    }
    return latestReached;
  }

  /// Sorted list of favourited study day numbers stored locally on this device.
  List<int> get favouriteStudies => _favouriteStudies.toList()..sort();

  bool isFavourite(int studyNumber) => _favouriteStudies.contains(studyNumber);

  /// True when the reader has saved at least one non-empty private note on this
  /// phone.
  bool get hasAnyNotes => _notes.isNotEmpty;

  /// Returns the saved private note for [studyNumber] and [question], or an
  /// empty string if none is saved.
  String noteFor(int studyNumber, StudyQuestionKey question) {
    return _notes[_noteStorageKey(studyNumber, question)] ?? '';
  }

  /// Last question-sharing template chosen on this device, if any.
  QuestionShareStyle? get lastShareQuestionStyle => _lastShareQuestionStyle;

  static String _noteStorageKey(int studyNumber, StudyQuestionKey question) {
    return '$studyNoteKeyPrefix${studyNumber}_${question.storageKey}';
  }

  bool get reminderEnabled => _reminderEnabled;

  ReminderTime get reminderTime => _reminderTime;

  bool get permissionDenied => _permissionDenied;

  /// Loads persisted settings, initializes local notifications on supported
  /// platforms, and refreshes any active reminder schedule.
  ///
  /// Returns `true` if the app was launched from a reminder notification tap.
  Future<bool> initialize({
    required VoidCallback onReminderTap,
    required int remainingActiveDays,
  }) async {
    final prefs = await _getPrefs();
    final savedTextSizeKey = prefs.getString(textSizeKey);
    final savedSchemaVersion = prefs.getInt(textSizeSchemaVersionKey) ?? 1;
    if (savedSchemaVersion < currentTextSizeSchemaVersion) {
      if (savedTextSizeKey != null) {
        _textSize = AppTextSize.migrateFromLegacyKey(savedTextSizeKey);
        await prefs.setString(textSizeKey, _textSize.storageKey);
      } else {
        _textSize = AppTextSize.defaultSize;
      }
      await prefs.setInt(
        textSizeSchemaVersionKey,
        currentTextSizeSchemaVersion,
      );
    } else {
      _textSize = AppTextSize.fromStorageKey(savedTextSizeKey);
    }
    // Legacy dark-mode and background-colour preferences (themeModeKey,
    // warmCreamKey) are intentionally ignored: the app always uses the light
    // warm-cream palette.
    final savedColorThemeKey = prefs.getString(colorThemeKey);
    _colorTheme = AppColorTheme.fromStorageKey(savedColorThemeKey);
    if (savedColorThemeKey != null &&
        savedColorThemeKey != _colorTheme.storageKey) {
      await prefs.setString(colorThemeKey, _colorTheme.storageKey);
    }
    _showGroupActivity = prefs.getBool(showGroupActivityKey) ?? true;
    _includeInGroupCount = prefs.getBool(includeInGroupCountKey) ?? true;
    _firstLaunchWelcomeSeen = prefs.getBool(firstLaunchWelcomeSeenKey) ?? false;
    _finishReminderOfferSeen =
        prefs.getBool(finishReminderOfferSeenKey) ?? false;
    final savedTipMilestone = prefs.getInt(themeTipLastMilestoneKey);
    if (savedTipMilestone != null) {
      _lastThemeTipMilestoneSeen = savedTipMilestone;
    } else if (prefs.getBool(themeTipSeenKey) == true) {
      // Migration: legacy theme_tip_seen == true counts as the Day 3 moment seen.
      _lastThemeTipMilestoneSeen = themeTipMilestones.first;
      await prefs.setInt(themeTipLastMilestoneKey, _lastThemeTipMilestoneSeen);
    } else {
      _lastThemeTipMilestoneSeen = 0;
    }
    final savedFavs = prefs.getStringList(favouriteStudiesKey) ?? const [];
    _favouriteStudies = {
      for (final raw in savedFavs)
        if (int.tryParse(raw) case final n? when n >= 1 && n <= 25) n,
    };
    final loadedNotes = <String, String>{};
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(studyNoteKeyPrefix)) {
        continue;
      }
      final raw = prefs.getString(key);
      if (raw != null && raw.trim().isNotEmpty) {
        loadedNotes[key] = raw.length > maxStudyNoteLength
            ? raw.substring(0, maxStudyNoteLength)
            : raw;
      }
    }
    _notes = loadedNotes;
    _lastShareQuestionStyle = QuestionShareStyle.fromStorageKey(
      prefs.getString(lastShareQuestionStyleKey),
    );
    _reminderEnabled = prefs.getBool(reminderEnabledKey) ?? false;

    final savedHour = prefs.getInt(reminderHourKey);
    final savedMinute = prefs.getInt(reminderMinuteKey);
    if (savedHour != null &&
        savedMinute != null &&
        savedHour >= 0 &&
        savedHour <= 23 &&
        savedMinute >= 0 &&
        savedMinute <= 59) {
      _reminderTime = ReminderTime(hour: savedHour, minute: savedMinute);
    } else {
      _reminderTime = ReminderTime.defaultTime;
    }
    _lastScheduledTimeZone = prefs.getString(reminderTimeZoneKey);

    var launchedFromReminder = false;
    if (remindersSupported) {
      launchedFromReminder = await _reminderService.initialize(
        onReminderTap: onReminderTap,
      );
      if (_reminderEnabled) {
        await _syncActiveReminder(remainingActiveDays: remainingActiveDays);
      }
    }

    _initialized = true;
    notifyListeners();
    return launchedFromReminder;
  }

  Future<void> setTextSize(AppTextSize value) async {
    if (_textSize == value) {
      return;
    }
    _textSize = value;
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.setString(textSizeKey, value.storageKey);
    await prefs.setInt(textSizeSchemaVersionKey, currentTextSizeSchemaVersion);
  }

  Future<void> setColorTheme(AppColorTheme value) async {
    if (_colorTheme == value) {
      return;
    }
    _colorTheme = value;
    final markAllTipsSeen =
        value != AppColorTheme.defaultTheme &&
        _lastThemeTipMilestoneSeen < themeTipMilestones.last;
    if (markAllTipsSeen) {
      _lastThemeTipMilestoneSeen = themeTipMilestones.last;
    }
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.setString(colorThemeKey, value.storageKey);
    if (markAllTipsSeen) {
      await prefs.setInt(themeTipLastMilestoneKey, _lastThemeTipMilestoneSeen);
      await prefs.setBool(themeTipSeenKey, true);
    }
  }

  Future<void> setShowGroupActivity(bool value) async {
    if (_showGroupActivity == value) {
      return;
    }
    _showGroupActivity = value;
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.setBool(showGroupActivityKey, value);
  }

  Future<void> setIncludeInGroupCount(bool value) async {
    if (_includeInGroupCount == value) {
      return;
    }
    _includeInGroupCount = value;
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.setBool(includeInGroupCountKey, value);
  }

  Future<void> markFirstLaunchWelcomeSeen() async {
    if (_firstLaunchWelcomeSeen) {
      return;
    }
    _firstLaunchWelcomeSeen = true;
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.setBool(firstLaunchWelcomeSeenKey, true);
  }

  Future<void> markFinishReminderOfferSeen() async {
    if (_finishReminderOfferSeen) {
      return;
    }
    _finishReminderOfferSeen = true;
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.setBool(finishReminderOfferSeenKey, true);
  }

  Future<void> markThemeTipSeen() =>
      markThemeTipMilestoneSeen(themeTipMilestones.first);

  /// Marks theme-tip moments up through [milestone] as seen on this device.
  Future<void> markThemeTipMilestoneSeen(int milestone) async {
    if (milestone <= _lastThemeTipMilestoneSeen) {
      return;
    }
    _lastThemeTipMilestoneSeen = milestone;
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.setInt(themeTipLastMilestoneKey, milestone);
    if (milestone >= themeTipMilestones.first) {
      await prefs.setBool(themeTipSeenKey, true);
    }
  }

  /// Toggles whether [studyNumber] is saved as a favourite on this device.
  /// Stored in [SharedPreferences] only and never synced to Firestore.
  Future<void> toggleFavourite(int studyNumber) async {
    if (studyNumber < 1 || studyNumber > 25) {
      return;
    }
    final next = Set<int>.of(_favouriteStudies);
    if (!next.remove(studyNumber)) {
      next.add(studyNumber);
    }
    _favouriteStudies = next;
    notifyListeners();
    final prefs = await _getPrefs();
    final sorted = next.toList()..sort();
    await prefs.setStringList(favouriteStudiesKey, [
      for (final n in sorted) '$n',
    ]);
  }

  /// Saves an optional private note on this device only (never in Firestore).
  ///
  /// Blank or empty text removes any stored entry so empty notes are never
  /// persisted. Text longer than [maxStudyNoteLength] is truncated cleanly.
  Future<void> saveNote(
    int studyNumber,
    StudyQuestionKey question,
    String rawText,
  ) async {
    if (studyNumber < 1 || studyNumber > 25) {
      return;
    }
    final key = _noteStorageKey(studyNumber, question);
    final prefs = await _getPrefs();
    if (rawText.trim().isEmpty) {
      final removed = _notes.remove(key) != null;
      await prefs.remove(key);
      if (removed) {
        notifyListeners();
      }
      return;
    }
    final bounded = rawText.length > maxStudyNoteLength
        ? rawText.substring(0, maxStudyNoteLength)
        : rawText;
    if (_notes[key] == bounded) {
      return;
    }
    _notes = Map<String, String>.of(_notes)..[key] = bounded;
    notifyListeners();
    await prefs.setString(key, bounded);
  }

  /// Removes every private study note stored on this phone. Called only when
  /// the person deletes their account in the app (never when changing group or
  /// signing out).
  Future<void> clearAllNotes() async {
    final hadNotes = _notes.isNotEmpty;
    _notes = <String, String>{};
    if (hadNotes) {
      notifyListeners();
    }
    final prefs = await _getPrefs();
    final keysToRemove = prefs
        .getKeys()
        .where((key) => key.startsWith(studyNoteKeyPrefix))
        .toList();
    for (final key in keysToRemove) {
      await prefs.remove(key);
    }
  }

  /// Remembers the reader's last chosen question-sharing template on device.
  Future<void> setLastShareQuestionStyle(QuestionShareStyle style) async {
    if (_lastShareQuestionStyle == style) {
      return;
    }
    _lastShareQuestionStyle = style;
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.setString(lastShareQuestionStyleKey, style.storageKey);
  }

  Future<ReminderEnableResult> setReminderEnabled(
    bool enabled, {
    required int remainingActiveDays,
  }) async {
    if (!remindersSupported) {
      return ReminderEnableResult.unsupported;
    }

    final prefs = await _getPrefs();
    if (!enabled) {
      _reminderEnabled = false;
      _permissionDenied = false;
      notifyListeners();
      await prefs.setBool(reminderEnabledKey, false);
      await _reminderService.cancelReminders();
      return ReminderEnableResult.enabled;
    }

    if (remainingActiveDays <= 0) {
      _reminderEnabled = false;
      _permissionDenied = false;
      notifyListeners();
      await prefs.setBool(reminderEnabledKey, false);
      await _reminderService.cancelReminders();
      return ReminderEnableResult.closed;
    }

    final granted = await _reminderService.requestPermission();
    if (!granted) {
      _reminderEnabled = false;
      _permissionDenied = true;
      notifyListeners();
      await prefs.setBool(reminderEnabledKey, false);
      return ReminderEnableResult.permissionDenied;
    }

    _permissionDenied = false;
    _reminderEnabled = true;
    notifyListeners();

    await prefs.setBool(reminderEnabledKey, true);
    await prefs.setInt(reminderHourKey, _reminderTime.hour);
    await prefs.setInt(reminderMinuteKey, _reminderTime.minute);
    await _scheduleAndSaveTimeZone(remainingActiveDays: remainingActiveDays);
    return ReminderEnableResult.enabled;
  }

  Future<void> setReminderTime(
    ReminderTime time, {
    required int remainingActiveDays,
  }) async {
    _reminderTime = time;
    notifyListeners();

    final prefs = await _getPrefs();
    await prefs.setInt(reminderHourKey, time.hour);
    await prefs.setInt(reminderMinuteKey, time.minute);

    if (remindersSupported && _reminderEnabled) {
      await _scheduleAndSaveTimeZone(remainingActiveDays: remainingActiveDays);
    }
  }

  /// Refreshes reminder schedule on app resume to handle time zone changes,
  /// OS permission changes, and group closure boundaries.
  Future<void> refreshOnResume({required int remainingActiveDays}) async {
    if (!remindersSupported) {
      return;
    }
    if (_permissionDenied) {
      final nowEnabled = await _reminderService.areNotificationsEnabled();
      if (nowEnabled) {
        _permissionDenied = false;
        notifyListeners();
      }
    }
    if (!_reminderEnabled) {
      return;
    }
    await _syncActiveReminder(
      remainingActiveDays: remainingActiveDays,
      onlyIfTimeZoneChangedOrClosed: true,
    );
  }

  Future<void> openNotificationSettings() {
    return _reminderService.openNotificationSettings();
  }

  Future<void> openAppSettings() {
    return _reminderService.openAppSettings();
  }

  /// Cancels all reminders and clears reminder preferences so reminder state
  /// is never carried from one Google account to another on sign out, deletion,
  /// or account switch.
  Future<void> cancelAllReminders() async {
    _reminderEnabled = false;
    _reminderTime = ReminderTime.defaultTime;
    _permissionDenied = false;
    _lastScheduledTimeZone = null;
    notifyListeners();
    final prefs = await _getPrefs();
    await prefs.remove(reminderEnabledKey);
    await prefs.remove(reminderHourKey);
    await prefs.remove(reminderMinuteKey);
    await prefs.remove(reminderTimeZoneKey);
    if (remindersSupported) {
      await _reminderService.cancelReminders();
    }
  }

  Future<void> _syncActiveReminder({
    required int remainingActiveDays,
    bool onlyIfTimeZoneChangedOrClosed = false,
  }) async {
    if (remainingActiveDays <= 0) {
      await _reminderService.cancelReminders();
      return;
    }

    final permitted = await _reminderService.areNotificationsEnabled();
    if (!permitted) {
      _reminderEnabled = false;
      _permissionDenied = true;
      final prefs = await _getPrefs();
      await prefs.setBool(reminderEnabledKey, false);
      await _reminderService.cancelReminders();
      notifyListeners();
      return;
    }

    final currentTz = await _reminderService.getCurrentTimeZone();
    if (onlyIfTimeZoneChangedOrClosed && currentTz == _lastScheduledTimeZone) {
      return;
    }

    await _scheduleAndSaveTimeZone(
      remainingActiveDays: remainingActiveDays,
      resolvedTimeZone: currentTz,
    );
  }

  Future<void> _scheduleAndSaveTimeZone({
    required int remainingActiveDays,
    String? resolvedTimeZone,
  }) async {
    await _reminderService.scheduleDailyReminders(
      time: _reminderTime,
      remainingActiveDays: remainingActiveDays,
    );
    final tzName =
        resolvedTimeZone ?? await _reminderService.getCurrentTimeZone();
    _lastScheduledTimeZone = tzName;
    final prefs = await _getPrefs();
    await prefs.setString(reminderTimeZoneKey, tzName);
  }

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ??= await _preferencesLoader();
  }
}
