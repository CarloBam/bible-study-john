import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../config/preview_mode.dart';
import '../services/connectivity_monitor.dart';
import '../services/membership_repository.dart';
import '../services/pending_completion_store.dart';

/// Tile state for each of the 25 studies on the Progress screen.
enum StudyTileStatus { done, today, missed, locked }

/// High-level state shown on the Today screen.
enum StudyJourneyState { beforeStart, active, caughtUp, complete, closed }

/// Load state for the signed-in member's group membership and progress.
enum MembershipLoadStatus { signedOut, loading, needsGroup, ready, error }

/// Result of attempting to save a study completion to Firestore.
enum MarkStudyDoneResult {
  completed,
  savedOffline,
  alreadyCompleted,
  groupClosed,
  notAllowed,
  networkError,
  failed,
}

/// Live state of today's aggregate group counter (`groups/{gid}/daily/{dayKey}`).
enum DailyGroupCountStatus { loading, available, unavailable }

/// Immutable snapshot of today's aggregate group counter.
@immutable
class DailyGroupCountState {
  const DailyGroupCountState._({required this.status, this.count});

  const DailyGroupCountState.loading()
    : this._(status: DailyGroupCountStatus.loading);

  const DailyGroupCountState.available(int count)
    : this._(status: DailyGroupCountStatus.available, count: count);

  const DailyGroupCountState.unavailable()
    : this._(status: DailyGroupCountStatus.unavailable);

  final DailyGroupCountStatus status;
  final int? count;

  @override
  bool operator ==(Object other) {
    return other is DailyGroupCountState &&
        other.status == status &&
        other.count == count;
  }

  @override
  int get hashCode => Object.hash(status, count);
}

/// South Africa Standard Time (Africa/Johannesburg) is fixed at UTC+2 with no
/// daylight saving time transitions.
const Duration capeTownUtcOffset = Duration(hours: 2);

/// Converts any instant into a UTC date-only value representing the calendar
/// date in `Africa/Johannesburg` (UTC+2).
DateTime toCapeTownDate(DateTime instant) {
  final sast = instant.toUtc().add(capeTownUtcOffset);
  return DateTime.utc(sast.year, sast.month, sast.day);
}

/// Normalizes a date-only [DateTime] into a UTC midnight date key so day
/// arithmetic is never affected by local device DST transitions.
DateTime capeTownDateOnly(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

/// Formats a Cape Town calendar date as `YYYY-MM-DD` for
/// `groups/{gid}/daily/{capeTownDayKey}` document IDs.
String formatCapeTownDayKey(DateTime capeTownDate) {
  final date = capeTownDateOnly(capeTownDate);
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Returns the Monday (UTC date-only) of the Monday–Sunday week containing
/// [capeTownDate].
DateTime mondayOfWeek(DateTime capeTownDate) {
  final date = capeTownDateOnly(capeTownDate);
  return date.subtract(Duration(days: date.weekday - DateTime.monday));
}

/// Computes the duration from [nowUtc] until the next midnight in
/// `Africa/Johannesburg` (plus a 1-second buffer).
Duration durationUntilNextCapeTownMidnight(DateTime nowUtc) {
  final sastNow = nowUtc.toUtc().add(capeTownUtcOffset);
  final nextMidnightSast = DateTime.utc(
    sastNow.year,
    sastNow.month,
    sastNow.day + 1,
    0,
    0,
    1,
  );
  final diff = nextMidnightSast.difference(sastNow);
  return diff.isNegative ? const Duration(seconds: 1) : diff;
}

/// Provides the current Cape Town (`Africa/Johannesburg`) calendar date.
abstract interface class StudyClock {
  DateTime todayCapeTown();

  DateTime nowUtc();
}

/// Production clock returning the device's current UTC instant converted to
/// `Africa/Johannesburg` (UTC+2).
class SystemCapeTownClock implements StudyClock {
  const SystemCapeTownClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  DateTime todayCapeTown() => toCapeTownDate(nowUtc());
}

/// Fixed clock for deterministic unit and widget testing.
class FixedStudyClock implements StudyClock {
  FixedStudyClock(DateTime capeTownDate)
    : _date = capeTownDateOnly(capeTownDate);

  DateTime _date;

  void setDate(DateTime capeTownDate) {
    _date = capeTownDateOnly(capeTownDate);
  }

  @override
  DateTime nowUtc() => DateTime.utc(
    _date.year,
    _date.month,
    _date.day,
    10,
    0,
  ).subtract(capeTownUtcOffset);

  @override
  DateTime todayCapeTown() => _date;
}

/// Parsed components of a pasteable `groupId.secret` invite code.
@immutable
class InviteCodeParts {
  const InviteCodeParts({required this.groupId, required this.secret});

  final String groupId;
  final String secret;

  static const Set<String> _surroundingQuotes = {
    '"',
    "'",
    '“',
    '”',
    '‘',
    '’',
    '`',
  };

  /// Trims leading/trailing whitespace and strips surrounding straight or
  /// curly quotation marks from a pasted invite code.
  static String cleanRawInput(String raw) {
    var cleaned = raw.trim();
    while (cleaned.isNotEmpty) {
      final first = cleaned[0];
      final last = cleaned[cleaned.length - 1];
      final stripStart = _surroundingQuotes.contains(first);
      final stripEnd = _surroundingQuotes.contains(last);
      if (!stripStart && !stripEnd) {
        break;
      }
      final startIndex = stripStart ? 1 : 0;
      final endIndex = stripEnd ? cleaned.length - 1 : cleaned.length;
      if (startIndex >= endIndex) {
        return '';
      }
      cleaned = cleaned.substring(startIndex, endIndex).trim();
    }
    return cleaned;
  }

  /// Parses `groupId.secret`. Trims whitespace and strips surrounding quotes
  /// before validating. Returns `null` if malformed or containing path
  /// separators or whitespace.
  static InviteCodeParts? tryParse(String raw) {
    final trimmed = cleanRawInput(raw);
    final dotIndex = trimmed.indexOf('.');
    if (dotIndex <= 0 || dotIndex >= trimmed.length - 1) {
      return null;
    }
    final groupId = trimmed.substring(0, dotIndex).trim();
    final secret = trimmed.substring(dotIndex + 1).trim();
    if (groupId.isEmpty || secret.isEmpty) {
      return null;
    }
    final invalidChars = RegExp(r'[\s/]');
    if (invalidChars.hasMatch(groupId) || invalidChars.hasMatch(secret)) {
      return null;
    }
    if (groupId == '.' || groupId == '..' || secret == '.' || secret == '..') {
      return null;
    }
    return InviteCodeParts(groupId: groupId, secret: secret);
  }
}

/// Authorized metadata read from `groups/{gid}`.
@immutable
class GroupMetadata {
  const GroupMetadata({
    required this.id,
    required this.startsAt,
    required this.closesAt,
    this.name,
    this.enabled = true,
    this.allDaysOpen = false,
  });

  final String id;
  final String? name;
  final DateTime startsAt;
  final DateTime closesAt;
  final bool enabled;
  final bool allDaysOpen;

  StudyGroupSchedule toSchedule({
    DateTime? memberJoinedAt,
    int totalStudies = 25,
  }) {
    final groupStart = toCapeTownDate(startsAt);
    final effectiveStart = memberJoinedAt != null
        ? (() {
            final joinedDate = toCapeTownDate(memberJoinedAt);
            return joinedDate.isAfter(groupStart) ? joinedDate : groupStart;
          })()
        : groupStart;
    return StudyGroupSchedule(
      startsAt: effectiveStart,
      closesAt: toCapeTownDate(closesAt),
      totalStudies: totalStudies,
    );
  }
}

/// Private membership & completion record read from `members/{uid}`.
@immutable
class MemberProgressRecord {
  const MemberProgressRecord({
    required this.uid,
    required this.groupId,
    required this.joinCode,
    required this.priorDoneAt,
    required this.lastDoneAt,
    this.joinedAt,
  });

  final String uid;
  final String groupId;
  final String joinCode;
  final List<DateTime> priorDoneAt;
  final DateTime? lastDoneAt;

  /// Server timestamp when the member joined the group. `null` for legacy
  /// members created before personal Day 1, who start on the group's startsAt.
  final DateTime? joinedAt;

  /// All completion timestamps in order (at most 25).
  List<DateTime> get completionInstants {
    if (lastDoneAt == null) {
      return List<DateTime>.unmodifiable(priorDoneAt);
    }
    return List<DateTime>.unmodifiable([...priorDoneAt, lastDoneAt!]);
  }

  /// Total completed studies (0..25), independent of streak.
  int get completedCount => completionInstants.length;
}

/// Result of computing a member's Cape Town streak. Grace is unlimited:
/// missed days pause the streak but never reset it.
@immutable
class StreakCalculation {
  const StreakCalculation({
    required this.currentStreak,
    required this.graceUsedThisWeek,
    required this.completedToday,
    this.bestStreak = 0,
  });

  final int currentStreak;

  /// The longest run reached so far, including the current one.
  final int bestStreak;
  final bool graceUsedThisWeek;
  final bool completedToday;
}

/// Computes the member's streak from distinct `Africa/Johannesburg` completion
/// dates.
///
/// Rules (grace is unlimited):
/// - Each distinct Cape Town completion date earns 1 streak day.
/// - Missed days never break the streak. They only pause it, so a member can
///   always pick up where they left off.
/// - [StreakCalculation.graceUsedThisWeek] is true when a missed day in the
///   current Monday–Sunday week was covered by grace.
/// - The current Cape Town date is not missed until midnight.
StreakCalculation calculateCapeTownStreak({
  required Iterable<DateTime> completionInstants,
  required DateTime todayCapeTown,
}) {
  final today = capeTownDateOnly(todayCapeTown);
  final distinctDates = completionInstants.map(toCapeTownDate).toSet().toList()
    ..sort();

  if (distinctDates.isEmpty) {
    return const StreakCalculation(
      currentStreak: 0,
      graceUsedThisWeek: false,
      completedToday: false,
    );
  }

  // If a server timestamp is slightly ahead of the device clock right around
  // midnight, include it as the effective current day so fresh completions count.
  final effectiveToday = distinctDates.last.isAfter(today)
      ? distinctDates.last
      : today;
  final dateSet = distinctDates.toSet();

  var streak = 0;
  var best = 0;
  final graceUsedWeeks = <DateTime>{};

  var day = distinctDates.first;
  while (day.isBefore(effectiveToday)) {
    if (dateSet.contains(day)) {
      streak++;
      if (streak > best) {
        best = streak;
      }
    } else if (streak > 0) {
      graceUsedWeeks.add(mondayOfWeek(day));
    }
    day = day.add(const Duration(days: 1));
  }

  final completedToday = dateSet.contains(effectiveToday);
  if (completedToday) {
    streak++;
  }
  if (streak > best) {
    best = streak;
  }

  final currentWeekStart = mondayOfWeek(effectiveToday);
  return StreakCalculation(
    currentStreak: streak,
    graceUsedThisWeek: streak > 0 && graceUsedWeeks.contains(currentWeekStart),
    completedToday: completedToday,
    bestStreak: best,
  );
}

/// Group calendar boundaries in Africa/Johannesburg date-only coordinates.
class StudyGroupSchedule {
  StudyGroupSchedule({
    required DateTime startsAt,
    required DateTime closesAt,
    this.totalStudies = 25,
  }) : startsAt = capeTownDateOnly(startsAt),
       closesAt = capeTownDateOnly(closesAt);

  final DateTime startsAt;
  final DateTime closesAt;
  final int totalStudies;

  bool isBeforeStart(DateTime today) =>
      capeTownDateOnly(today).isBefore(startsAt);

  bool isClosed(DateTime today) => !capeTownDateOnly(today).isBefore(closesAt);

  /// 1-based group calendar day (`0` before start, capped at [totalStudies]
  /// once all 25 days have unlocked).
  int groupCalendarDay(DateTime today) {
    final current = capeTownDateOnly(today);
    if (current.isBefore(startsAt)) {
      return 0;
    }
    final daysElapsed = current.difference(startsAt).inDays;
    final day = daysElapsed + 1;
    if (day > totalStudies) {
      return totalStudies;
    }
    return day;
  }

  /// Number of studies unlocked by the group's calendar day (0..25).
  int unlockedCount(DateTime today) {
    if (isBeforeStart(today)) {
      return 0;
    }
    return groupCalendarDay(today);
  }
}

/// Firestore-backed membership, progress, daily unlock, streak, and
/// offline-tolerant completion sync controller.
class StudyProgressController extends ChangeNotifier {
  StudyProgressController({
    required this.repository,
    this.clock = const SystemCapeTownClock(),
    this.totalStudies = 25,
    this.scheduleMidnightTimer = true,
    this.scheduleSyncTimer = true,
    this.syncInterval = const Duration(seconds: 60),
    PendingCompletionStore? pendingStore,
    ConnectivityMonitor? connectivityMonitor,
  }) : pendingStore = pendingStore ?? PendingCompletionStore(),
       connectivityMonitor = connectivityMonitor ?? ConnectivityPlusMonitor();

  static const String genericInviteError =
      "We couldn't join with that code. Check that you pasted the full invite code and that it hasn't expired.";

  final MembershipRepository repository;
  final StudyClock clock;
  final int totalStudies;
  final bool scheduleMidnightTimer;
  final bool scheduleSyncTimer;
  final Duration syncInterval;
  final PendingCompletionStore pendingStore;
  final ConnectivityMonitor connectivityMonitor;

  MembershipLoadStatus _status = MembershipLoadStatus.signedOut;
  String? _activeUid;
  MemberProgressRecord? _member;
  GroupMetadata? _group;
  StudyGroupSchedule? _schedule;
  StreamSubscription<MemberProgressRecord?>? _memberSubscription;
  StreamSubscription<DailyGroupCountState>? _dailyCountSubscription;
  StreamSubscription<bool>? _connectivitySubscription;
  String? _activeDailyCountKey;
  DailyGroupCountState _dailyGroupCount = const DailyGroupCountState.loading();
  bool _watchDailyCountEnabled = true;
  bool _includeInGroupCount = true;
  Timer? _midnightTimer;
  Timer? _syncTimer;

  List<PendingCompletion> _pendingCompletions = const [];
  Future<void>? _activeSyncFuture;
  bool _isSyncing = false;
  bool _isAppInForeground = true;

  bool _isBusy = false;
  bool _isLeavingGroup = false;
  bool _pendingJoinWelcome = false;
  bool _welcomeBackDismissed = false;
  String? _errorMessage;
  String? _joinErrorMessage;

  MembershipLoadStatus get status => _status;
  bool get isBusy => _isBusy;
  bool get isSyncing => _isSyncing;
  bool get hasPendingJoinWelcome => _pendingJoinWelcome;
  String? get errorMessage => _errorMessage;
  String? get joinErrorMessage => _joinErrorMessage;
  MemberProgressRecord? get member => _member;
  GroupMetadata? get group => _group;
  StudyGroupSchedule? get schedule => _schedule;
  DailyGroupCountState get dailyGroupCount => _dailyGroupCount;
  String? get activeDailyCountKey => _activeDailyCountKey;
  bool get watchDailyCountEnabled => _watchDailyCountEnabled;
  bool get includeInGroupCount => _includeInGroupCount;

  /// Controls whether completing a study increments the group's daily count
  /// document. When false, completions still update `members/{uid}` normally.
  void setIncludeInGroupCount(bool enabled) {
    if (_includeInGroupCount == enabled) {
      return;
    }
    _includeInGroupCount = enabled;
    notifyListeners();
  }

  /// Latest completion timestamp across server progress and local offline queue.
  DateTime? get _latestCompletionInstant {
    DateTime? latest = _member?.lastDoneAt;
    for (final item in _effectivePendingCompletions) {
      if (latest == null || item.completedAtUtc.isAfter(latest)) {
        latest = item.completedAtUtc;
      }
    }
    return latest;
  }

  /// True when the member's last completed study was 3 or more Cape Town days
  /// ago, studies remain to do, and the welcome-back card has not yet been
  /// dismissed during this return.
  bool get showWelcomeBackCard {
    if (_welcomeBackDismissed ||
        _status != MembershipLoadStatus.ready ||
        journeyState != StudyJourneyState.active ||
        nextStudyNumber == null) {
      return false;
    }
    final lastDone = _latestCompletionInstant;
    if (lastDone == null) {
      return false;
    }
    final daysSince = today.difference(toCapeTownDate(lastDone)).inDays;
    return daysSince >= 3;
  }

  /// Dismisses the "Welcome back" card for the current return.
  void dismissWelcomeBack() {
    if (_welcomeBackDismissed) {
      return;
    }
    _welcomeBackDismissed = true;
    notifyListeners();
  }

  /// Controls whether the controller listens to `groups/{gid}/daily/{dayKey}`
  /// for the "studied today" count. Turning this off cancels any active
  /// listener immediately so no Firestore reads are consumed.
  void setWatchDailyCountEnabled(bool enabled) {
    if (_watchDailyCountEnabled == enabled) {
      return;
    }
    _watchDailyCountEnabled = enabled;
    if (!enabled) {
      final oldSub = _dailyCountSubscription;
      _dailyCountSubscription = null;
      if (oldSub != null) {
        unawaited(oldSub.cancel());
      }
      _activeDailyCountKey = null;
      _dailyGroupCount = const DailyGroupCountState.loading();
      notifyListeners();
      return;
    }
    final uid = _activeUid;
    final group = _group;
    if (_status == MembershipLoadStatus.ready && uid != null && group != null) {
      _subscribeToDailyCount(
        uid: uid,
        groupId: group.id,
        dayKey: formatCapeTownDayKey(today),
      );
    }
    notifyListeners();
  }

  List<PendingCompletion> get pendingCompletions =>
      List<PendingCompletion>.unmodifiable(_pendingCompletions);

  List<PendingCompletion> get _effectivePendingCompletions {
    final serverCount = _member?.completedCount ?? 0;
    return _pendingCompletions
        .where((item) => item.studyNumber > serverCount)
        .toList(growable: false);
  }

  /// True when at least one pending completion has not yet been synced to
  /// Firestore.
  bool get hasPendingCompletions => _effectivePendingCompletions.isNotEmpty;

  /// True when a pending completion failed with a non-network error (such as
  /// `permission-denied`) and stopped retrying automatically.
  bool get hasSyncError =>
      _effectivePendingCompletions.any((item) => item.syncBlocked);

  bool get _hasRetryablePendingItems {
    final effective = _effectivePendingCompletions;
    if (effective.isEmpty) {
      return false;
    }
    // Sync runs strictly in ascending study order; if the earliest pending
    // item is blocked by a non-network error, wait for a manual "Try again".
    return !effective.first.syncBlocked;
  }

  DateTime get today => clock.todayCapeTown();

  int get completedCount {
    final serverCount = _member?.completedCount ?? 0;
    final total = serverCount + _effectivePendingCompletions.length;
    return total > totalStudies ? totalStudies : total;
  }

  List<DateTime> get completionInstants {
    final serverInstants = _member?.completionInstants ?? const <DateTime>[];
    final effectivePending = _effectivePendingCompletions;
    if (effectivePending.isEmpty) {
      return serverInstants;
    }
    return List<DateTime>.unmodifiable([
      ...serverInstants,
      for (final item in effectivePending) item.completedAtUtc,
    ]);
  }

  StreakCalculation get streak => calculateCapeTownStreak(
    completionInstants: completionInstants,
    todayCapeTown: today,
  );

  /// The member's personal calendar day (1..25, or 0 before start), anchored
  /// to the later of their join date or the group's startsAt.
  int get memberCalendarDay => _schedule?.groupCalendarDay(today) ?? 0;

  /// Alias for [memberCalendarDay] kept for compatibility with existing callers.
  int get groupCalendarDay => memberCalendarDay;

  int get unlockedCount => _schedule?.unlockedCount(today) ?? 0;

  bool get isBeforeStart => _schedule?.isBeforeStart(today) ?? false;

  bool get isClosed {
    final group = _group;
    final schedule = _schedule;
    if (group == null || schedule == null) {
      return false;
    }
    return !group.enabled || schedule.isClosed(today);
  }

  /// Active days remaining before group closure (`0` when closed or no group).
  int get remainingActiveDays {
    final schedule = _schedule;
    if (schedule == null || isClosed) {
      return 0;
    }
    final days = schedule.closesAt.difference(today).inDays;
    return days > 0 ? days : 0;
  }

  /// Earliest incomplete unlocked study (1-based), or `null` if none is
  /// currently available to complete.
  int? get nextStudyNumber {
    if (_status != MembershipLoadStatus.ready || isBeforeStart || isClosed) {
      return null;
    }
    if (completedCount >= totalStudies) {
      return null;
    }
    final candidate = completedCount + 1;
    if (candidate > unlockedCount) {
      return null;
    }
    return candidate;
  }

  /// Number of earlier unlocked studies behind the group's current day.
  int get catchUpCount {
    final next = nextStudyNumber;
    if (next == null || next >= groupCalendarDay) {
      return 0;
    }
    return groupCalendarDay - next;
  }

  StudyJourneyState get journeyState {
    if (isBeforeStart) {
      return StudyJourneyState.beforeStart;
    }
    if (isClosed) {
      return StudyJourneyState.closed;
    }
    if (completedCount >= totalStudies) {
      return StudyJourneyState.complete;
    }
    if (nextStudyNumber == null) {
      return StudyJourneyState.caughtUp;
    }
    return StudyJourneyState.active;
  }

  StudyTileStatus statusForStudy(int studyNumber) {
    assert(studyNumber >= 1 && studyNumber <= totalStudies);
    if (isCompleted(studyNumber)) {
      return StudyTileStatus.done;
    }
    if (isBeforeStart || studyNumber > unlockedCount) {
      return StudyTileStatus.locked;
    }
    if (!isClosed && studyNumber == groupCalendarDay) {
      return StudyTileStatus.today;
    }
    return StudyTileStatus.missed;
  }

  bool isCompleted(int studyNumber) {
    if (studyNumber <= (_member?.completedCount ?? 0)) {
      return true;
    }
    return _pendingCompletions.any((item) => item.studyNumber == studyNumber);
  }

  /// True when every lesson opens for reading without unlocking completion
  /// (either because the group sets `allDaysOpen: true` or the compile-time
  /// `PREVIEW_ALL_LESSONS` flag is enabled).
  bool get allLessonsOpenForReading =>
      previewAllLessons || (_group?.allDaysOpen ?? false);

  /// True when the current group enables reviewer read-all access.
  bool get isReviewGroup => _group?.allDaysOpen ?? false;

  /// Only the member's earliest incomplete unlocked study can be marked done.
  bool canMarkDone(int studyNumber) => nextStudyNumber == studyNumber;

  static bool _isNetworkFirebaseError(FirebaseException e) {
    return e.code == 'unavailable' || e.code == 'deadline-exceeded';
  }

  /// Marks the one-time post-join welcome screen as shown so it will not
  /// reappear for this membership.
  void consumeJoinWelcome() {
    if (!_pendingJoinWelcome) {
      return;
    }
    _pendingJoinWelcome = false;
    notifyListeners();
  }

  /// Loads the signed-in user's `members/{uid}` and `groups/{gid}` documents,
  /// restores any locally queued completions for [uid], and begins listening
  /// for progress and connectivity updates.
  Future<void> loadForUser(String uid) async {
    await _cancelSubscriptionAndTimer();
    _activeUid = uid;
    _pendingJoinWelcome = false;
    _welcomeBackDismissed = false;
    _member = null;
    _group = null;
    _schedule = null;
    _pendingCompletions = const [];
    _activeDailyCountKey = null;
    _dailyGroupCount = const DailyGroupCountState.loading();
    _errorMessage = null;
    _joinErrorMessage = null;
    _status = MembershipLoadStatus.loading;
    notifyListeners();

    try {
      final pending = await pendingStore.loadForUid(uid);
      if (_activeUid != uid) {
        return;
      }
      _pendingCompletions = pending;

      final member = await repository.fetchMember(uid);
      if (_activeUid != uid) {
        return;
      }

      if (member == null) {
        _status = MembershipLoadStatus.needsGroup;
        notifyListeners();
        return;
      }

      await _loadGroupAndStartListening(uid, member);
    } catch (_) {
      if (_activeUid != uid) {
        return;
      }
      _errorMessage = 'Could not load your study group right now. Check your connection and try again.';
      _status = MembershipLoadStatus.error;
      notifyListeners();
    }
  }

  /// Joins a group using a single pasteable `groupId.secret` invite code.
  ///
  /// Any invalid, expired, disabled, or malformed code displays one generic
  /// error message so invalid codes cannot be enumerated.
  Future<bool> joinGroupWithCode(String rawCode) async {
    final uid = _activeUid;
    if (uid == null || _isBusy) {
      return false;
    }

    _joinErrorMessage = null;
    final parsed = InviteCodeParts.tryParse(rawCode);
    if (parsed == null) {
      _joinErrorMessage = genericInviteError;
      notifyListeners();
      return false;
    }

    _isBusy = true;
    notifyListeners();

    try {
      await repository.joinGroup(
        uid: uid,
        groupId: parsed.groupId,
        joinCode: parsed.secret,
      );
      if (_activeUid != uid) {
        return false;
      }

      final member = await repository.fetchMember(uid);
      if (_activeUid != uid || member == null) {
        _joinErrorMessage = genericInviteError;
        return false;
      }

      await _loadGroupAndStartListening(uid, member);
      if (_status == MembershipLoadStatus.ready &&
          !isBeforeStart &&
          !isClosed &&
          completedCount == 0) {
        _pendingJoinWelcome = true;
      }
      return _status == MembershipLoadStatus.ready;
    } catch (_) {
      if (_activeUid == uid) {
        _joinErrorMessage = genericInviteError;
      }
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Leaves the current study group by deleting `members/{uid}` and returning
  /// to [MembershipLoadStatus.needsGroup] so the existing [JoinGroupScreen]
  /// flow lets the user join a different group with a new invite code.
  ///
  /// If the device is offline or deletion fails, leaves the current membership
  /// untouched, sets a friendly [errorMessage], and returns `false`.
  Future<bool> leaveGroup() async {
    final uid = _activeUid;
    if (uid == null || _isBusy || _status != MembershipLoadStatus.ready) {
      return false;
    }

    _errorMessage = null;
    _isBusy = true;
    _isLeavingGroup = true;
    notifyListeners();

    try {
      final inFlight = _activeSyncFuture;
      if (inFlight != null) {
        await inFlight;
        if (_activeUid != uid) {
          return false;
        }
      }

      final hasConnectivity = await connectivityMonitor.hasConnectivity();
      if (_activeUid != uid) {
        return false;
      }
      if (!hasConnectivity) {
        _errorMessage =
            'You appear to be offline. Connect to the internet and try again.';
        return false;
      }

      await repository.leaveGroup(uid);
      if (_activeUid != uid) {
        return false;
      }

      await pendingStore.clearForUid(uid);
      if (_activeUid != uid) {
        return false;
      }

      _detachSubscriptionsAndTimers();
      _member = null;
      _group = null;
      _schedule = null;
      _pendingCompletions = const [];
      _activeDailyCountKey = null;
      _dailyGroupCount = const DailyGroupCountState.loading();
      _joinErrorMessage = null;
      _errorMessage = null;
      _pendingJoinWelcome = false;
      _welcomeBackDismissed = false;
      _status = MembershipLoadStatus.needsGroup;
      return true;
    } catch (_) {
      if (_activeUid == uid) {
        _errorMessage = 'Could not leave your group right now. Check your connection and try again.';
      }
      return false;
    } finally {
      _isLeavingGroup = false;
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Saves completion of the specifically displayed [studyNumber] once via
  /// Firestore transaction using `FieldValue.serverTimestamp()`.
  ///
  /// When offline or when Firestore fails with a transient network error
  /// (`unavailable` or `deadline-exceeded`), saves a pending completion in
  /// `SharedPreferences` keyed by `uid` and returns
  /// [MarkStudyDoneResult.savedOffline].
  Future<MarkStudyDoneResult> markStudyDone(int studyNumber) async {
    final uid = _activeUid;
    if (uid == null) {
      debugPrint('[markStudyDone] study=$studyNumber path=not_signed_in');
      return MarkStudyDoneResult.notAllowed;
    }
    if (_isBusy) {
      debugPrint('[markStudyDone] study=$studyNumber path=busy');
      return MarkStudyDoneResult.notAllowed;
    }
    if (isCompleted(studyNumber)) {
      debugPrint('[markStudyDone] study=$studyNumber path=already_completed');
      return MarkStudyDoneResult.alreadyCompleted;
    }
    if (isClosed || (_group != null && !_group!.enabled)) {
      debugPrint('[markStudyDone] study=$studyNumber path=group_closed');
      return MarkStudyDoneResult.groupClosed;
    }
    if (!canMarkDone(studyNumber)) {
      debugPrint(
        '[markStudyDone] study=$studyNumber path=canMarkDone_false '
        '(status=$_status, completed=$completedCount, unlocked=$unlockedCount, '
        'next=$nextStudyNumber, isClosed=$isClosed)',
      );
      return MarkStudyDoneResult.notAllowed;
    }

    _isBusy = true;
    notifyListeners();
    try {
      // Wait for any in-flight sync pass so we never run concurrent Firestore
      // transactions against members/{uid}.
      final inFlight = _activeSyncFuture;
      if (inFlight != null) {
        await inFlight;
        if (_activeUid != uid) {
          return MarkStudyDoneResult.notAllowed;
        }
        if (isCompleted(studyNumber)) {
          return MarkStudyDoneResult.alreadyCompleted;
        }
      }

      final hasConnectivity = await connectivityMonitor.hasConnectivity();
      if (_activeUid != uid) {
        return MarkStudyDoneResult.notAllowed;
      }
      if (!hasConnectivity) {
        debugPrint('[markStudyDone] study=$studyNumber path=offline_queued');
        return await _queuePendingCompletion(uid, studyNumber);
      }

      // If earlier studies are still waiting in the offline queue, sync them
      // first so Firestore receives completions in ascending study order.
      final hasEarlierPending = _effectivePendingCompletions.any(
        (item) => item.studyNumber < studyNumber,
      );
      if (hasEarlierPending) {
        await _runSyncPass(uid: uid, includeBlocked: false);
        if (_activeUid != uid) {
          return MarkStudyDoneResult.notAllowed;
        }
        final remainingEarlier = _effectivePendingCompletions
            .where((item) => item.studyNumber < studyNumber)
            .toList(growable: false);
        if (remainingEarlier.isNotEmpty) {
          if (!remainingEarlier.first.syncBlocked) {
            debugPrint(
              '[markStudyDone] study=$studyNumber path=queued_behind_pending',
            );
            return await _queuePendingCompletion(uid, studyNumber);
          }
          debugPrint(
            '[markStudyDone] study=$studyNumber path=blocked_by_earlier_sync_error',
          );
          return MarkStudyDoneResult.failed;
        }
      }

      final result = await repository.completeStudy(
        uid: uid,
        studyNumber: studyNumber,
        capeTownDayKey: formatCapeTownDayKey(today),
        incrementDailyCount: _includeInGroupCount,
      );
      if (_activeUid != uid) {
        debugPrint(
          '[markStudyDone] study=$studyNumber path=account_changed_mid_flight',
        );
        return MarkStudyDoneResult.notAllowed;
      }

      // Refresh member record immediately so UI reflects the server timestamp
      // even before the snapshot stream delivers the echo.
      try {
        final updated = await repository.fetchMember(uid);
        if (_activeUid == uid && updated != null) {
          _member = updated;
          await _pruneSyncedPending(uid, updated.completedCount);
        }
      } catch (_) {
        // Transaction already succeeded; the member snapshot stream will catch up.
      }

      debugPrint('[markStudyDone] study=$studyNumber path=${result.name}');
      return switch (result) {
        CompleteStudyResult.completed => MarkStudyDoneResult.completed,
        CompleteStudyResult.alreadyCompleted =>
          MarkStudyDoneResult.alreadyCompleted,
      };
    } on FirebaseException catch (e) {
      debugPrint(
        '[markStudyDone] study=$studyNumber path=exception '
        'type=${e.runtimeType} code=${e.code} message=${e.message}',
      );
      if (_isNetworkFirebaseError(e)) {
        if (_activeUid != uid) {
          return MarkStudyDoneResult.notAllowed;
        }
        return await _queuePendingCompletion(uid, studyNumber);
      }
      if (await _recheckGroupClosedOrDisabled(uid)) {
        return MarkStudyDoneResult.groupClosed;
      }
      return MarkStudyDoneResult.failed;
    } catch (e) {
      debugPrint(
        '[markStudyDone] study=$studyNumber path=exception '
        'type=${e.runtimeType} message=$e',
      );
      if (await _recheckGroupClosedOrDisabled(uid)) {
        return MarkStudyDoneResult.groupClosed;
      }
      return MarkStudyDoneResult.failed;
    } finally {
      _isBusy = false;
      _updateSyncTimer();
      notifyListeners();
    }
  }

  bool _isGroupClosedOrDisabled(GroupMetadata group) {
    if (!group.enabled) {
      return true;
    }
    if (!clock.nowUtc().isBefore(group.closesAt)) {
      return true;
    }
    final schedule = group.toSchedule(memberJoinedAt: _member?.joinedAt);
    return schedule.isClosed(today);
  }

  /// Refreshes the active group's metadata after a save failure so mid-study
  /// closure or disabling surfaces a clear message instead of a generic error.
  Future<bool> _recheckGroupClosedOrDisabled(String uid) async {
    final groupId = _member?.groupId ?? _group?.id;
    if (groupId == null || _activeUid != uid) {
      return false;
    }
    try {
      final latestGroup = await repository.fetchGroup(groupId);
      if (_activeUid != uid) {
        return false;
      }
      if (latestGroup != null) {
        _group = latestGroup;
        _schedule = latestGroup.toSchedule(memberJoinedAt: _member?.joinedAt);
        return _isGroupClosedOrDisabled(latestGroup);
      }
    } catch (_) {
      // Ignore secondary lookup failure and fall back to the generic error.
    }
    final currentGroup = _group;
    return currentGroup != null && _isGroupClosedOrDisabled(currentGroup);
  }

  /// Syncs locally queued completions for the active user in ascending study
  /// order, one at a time, calculating the Cape Town day key at sync time.
  ///
  /// When [includeBlocked] is `true` (triggered by the user tapping "Try again"
  /// on Today), items previously paused after a non-network error are re-tried.
  Future<void> syncPendingCompletions({bool includeBlocked = false}) async {
    final uid = _activeUid;
    if (uid == null || _status != MembershipLoadStatus.ready) {
      return;
    }
    if (_isBusy && !includeBlocked) {
      return;
    }
    final inFlight = _activeSyncFuture;
    if (inFlight != null) {
      await inFlight;
      if (!includeBlocked ||
          _activeUid != uid ||
          _status != MembershipLoadStatus.ready) {
        return;
      }
    }

    final future = _runSyncPass(uid: uid, includeBlocked: includeBlocked);
    _activeSyncFuture = future;
    try {
      await future;
    } finally {
      if (identical(_activeSyncFuture, future)) {
        _activeSyncFuture = null;
      }
    }
  }

  /// Manually retries any pending completions that stopped after a non-network
  /// sync error.
  Future<void> retryBlockedSync() =>
      syncPendingCompletions(includeBlocked: true);

  /// Clears all locally persisted pending completions for [uid] (e.g. on
  /// account deletion).
  Future<void> clearPendingCompletionsForUser(String uid) async {
    await pendingStore.clearForUid(uid);
    if (_activeUid == uid) {
      _pendingCompletions = const [];
      _updateSyncTimer();
      notifyListeners();
    }
  }

  /// Re-evaluates group calendar day, streak, and today's group counter
  /// listener (called on Cape Town midnight rollover or app resume).
  void refreshForCurrentDate() {
    if (_status != MembershipLoadStatus.ready) {
      return;
    }
    _armMidnightTimer();
    final uid = _activeUid;
    final group = _group;
    if (_watchDailyCountEnabled && uid != null && group != null) {
      final dayKey = formatCapeTownDayKey(today);
      if (dayKey != _activeDailyCountKey ||
          _dailyGroupCount.status == DailyGroupCountStatus.unavailable) {
        _subscribeToDailyCount(uid: uid, groupId: group.id, dayKey: dayKey);
      }
    }
    notifyListeners();
  }

  /// Called when the app returns to the foreground: refreshes Cape Town date /
  /// counter, re-arms the periodic sync timer, and triggers a sync pass if
  /// unblocked items are pending.
  void onAppResumed() {
    _isAppInForeground = true;
    refreshForCurrentDate();
    _updateSyncTimer();
    if (_status == MembershipLoadStatus.ready && _hasRetryablePendingItems) {
      unawaited(syncPendingCompletions());
    }
  }

  /// Called when the app moves to the background: pauses the 60-second sync
  /// timer until the app is open again.
  void onAppPaused() {
    _isAppInForeground = false;
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  /// Closes active listeners and clears all in-memory account-scoped
  /// membership, progress, and pending completion state on sign out, deletion,
  /// or account switch.
  Future<void> clearForSignOut() async {
    _activeUid = null;
    _midnightTimer?.cancel();
    _midnightTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    final sub = _memberSubscription;
    _memberSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    final dailySub = _dailyCountSubscription;
    _dailyCountSubscription = null;
    if (dailySub != null) {
      unawaited(dailySub.cancel());
    }
    final connSub = _connectivitySubscription;
    _connectivitySubscription = null;
    if (connSub != null) {
      unawaited(connSub.cancel());
    }
    _member = null;
    _group = null;
    _schedule = null;
    _pendingCompletions = const [];
    _activeDailyCountKey = null;
    _dailyGroupCount = const DailyGroupCountState.loading();
    _isBusy = false;
    _isSyncing = false;
    _pendingJoinWelcome = false;
    _welcomeBackDismissed = false;
    _errorMessage = null;
    _joinErrorMessage = null;
    _status = MembershipLoadStatus.signedOut;
    notifyListeners();
  }

  Future<MarkStudyDoneResult> _queuePendingCompletion(
    String uid,
    int studyNumber,
  ) async {
    final item = PendingCompletion(
      studyNumber: studyNumber,
      completedAtUtc: clock.nowUtc(),
    );
    final next = <PendingCompletion>[
      for (final existing in _pendingCompletions)
        if (existing.studyNumber != studyNumber) existing,
      item,
    ]..sort((a, b) => a.studyNumber.compareTo(b.studyNumber));

    try {
      await pendingStore.saveForUid(uid, next);
    } catch (e) {
      debugPrint(
        '[markStudyDone] study=$studyNumber path=pending_save_failed '
        'type=${e.runtimeType} message=$e',
      );
      return MarkStudyDoneResult.networkError;
    }

    if (_activeUid != uid) {
      return MarkStudyDoneResult.notAllowed;
    }
    _pendingCompletions = List<PendingCompletion>.unmodifiable(next);
    _updateSyncTimer();
    notifyListeners();
    return MarkStudyDoneResult.savedOffline;
  }

  Future<void> _runSyncPass({
    required String uid,
    required bool includeBlocked,
  }) async {
    if (_activeUid != uid || _status != MembershipLoadStatus.ready) {
      return;
    }

    if (includeBlocked && _pendingCompletions.any((p) => p.syncBlocked)) {
      final unblocked = [
        for (final item in _pendingCompletions)
          item.copyWith(syncBlocked: false),
      ];
      _pendingCompletions = List<PendingCompletion>.unmodifiable(unblocked);
      await pendingStore.saveForUid(uid, unblocked);
      if (_activeUid != uid) {
        return;
      }
      notifyListeners();
    }

    if (!_hasRetryablePendingItems) {
      _updateSyncTimer();
      return;
    }

    final hasConnectivity = await connectivityMonitor.hasConnectivity();
    if (!hasConnectivity || _activeUid != uid) {
      _updateSyncTimer();
      return;
    }

    _isSyncing = true;
    notifyListeners();
    try {
      while (true) {
        if (_activeUid != uid || _status != MembershipLoadStatus.ready) {
          break;
        }
        final effective = _effectivePendingCompletions;
        if (effective.isEmpty || effective.first.syncBlocked) {
          break;
        }

        final item = effective.first;
        final dayKey = formatCapeTownDayKey(today);
        try {
          final result = await repository.completeStudy(
            uid: uid,
            studyNumber: item.studyNumber,
            capeTownDayKey: dayKey,
            incrementDailyCount: _includeInGroupCount,
          );
          if (_activeUid != uid) {
            break;
          }

          debugPrint(
            '[syncPending] study=${item.studyNumber} dayKey=$dayKey '
            'result=${result.name}',
          );

          final remaining = _pendingCompletions
              .where((p) => p.studyNumber != item.studyNumber)
              .toList(growable: false);
          _pendingCompletions = List<PendingCompletion>.unmodifiable(remaining);
          await pendingStore.saveForUid(uid, remaining);

          try {
            final updated = await repository.fetchMember(uid);
            if (_activeUid == uid && updated != null) {
              _member = updated;
              await _pruneSyncedPending(uid, updated.completedCount);
            }
          } catch (_) {
            // Sync succeeded; member snapshot stream will catch up.
          }
          notifyListeners();
        } on FirebaseException catch (e) {
          if (_activeUid != uid) {
            break;
          }
          if (_isNetworkFirebaseError(e)) {
            debugPrint(
              '[syncPending] study=${item.studyNumber} path=network_error '
              'code=${e.code} message=${e.message}',
            );
            break;
          }
          debugPrint(
            '[syncPending] study=${item.studyNumber} path=sync_blocked '
            'type=${e.runtimeType} code=${e.code} message=${e.message}',
          );
          await _markPendingItemBlocked(uid, item.studyNumber);
          break;
        } catch (e) {
          if (_activeUid != uid) {
            break;
          }
          debugPrint(
            '[syncPending] study=${item.studyNumber} path=sync_blocked '
            'type=${e.runtimeType} message=$e',
          );
          await _markPendingItemBlocked(uid, item.studyNumber);
          break;
        }
      }
    } finally {
      _isSyncing = false;
      _updateSyncTimer();
      notifyListeners();
    }
  }

  Future<void> _markPendingItemBlocked(String uid, int studyNumber) async {
    final updated = [
      for (final item in _pendingCompletions)
        if (item.studyNumber == studyNumber)
          item.copyWith(syncBlocked: true)
        else
          item,
    ];
    _pendingCompletions = List<PendingCompletion>.unmodifiable(updated);
    await pendingStore.saveForUid(uid, updated);
    if (_activeUid == uid) {
      notifyListeners();
    }
  }

  Future<void> _pruneSyncedPending(String uid, int serverCompletedCount) async {
    if (!_pendingCompletions.any(
      (item) => item.studyNumber <= serverCompletedCount,
    )) {
      return;
    }
    final remaining = _pendingCompletions
        .where((item) => item.studyNumber > serverCompletedCount)
        .toList(growable: false);
    _pendingCompletions = List<PendingCompletion>.unmodifiable(remaining);
    await pendingStore.saveForUid(uid, remaining);
    _updateSyncTimer();
  }

  Future<void> _loadGroupAndStartListening(
    String uid,
    MemberProgressRecord member,
  ) async {
    final group = await repository.fetchGroup(member.groupId);
    if (_activeUid != uid) {
      return;
    }
    if (group == null) {
      _errorMessage = 'Your study group could not be loaded. Please try again or contact support.';
      _status = MembershipLoadStatus.error;
      notifyListeners();
      return;
    }

    _member = member;
    _group = group;
    _schedule = group.toSchedule(
      memberJoinedAt: member.joinedAt,
      totalStudies: totalStudies,
    );
    await _pruneSyncedPending(uid, member.completedCount);
    if (_activeUid != uid) {
      return;
    }
    _errorMessage = null;
    _joinErrorMessage = null;
    _status = MembershipLoadStatus.ready;
    _armMidnightTimer();
    _startConnectivityListener(uid);
    _updateSyncTimer();
    if (_watchDailyCountEnabled) {
      _subscribeToDailyCount(
        uid: uid,
        groupId: group.id,
        dayKey: formatCapeTownDayKey(today),
      );
    }

    _memberSubscription = repository
        .watchMember(uid)
        .listen(
          (updated) {
            if (_activeUid != uid) {
              return;
            }
            if (updated == null) {
              if (_isLeavingGroup) {
                return;
              }
              final dailySub = _dailyCountSubscription;
              _dailyCountSubscription = null;
              if (dailySub != null) {
                unawaited(dailySub.cancel());
              }
              _member = null;
              _group = null;
              _schedule = null;
              _activeDailyCountKey = null;
              _dailyGroupCount = const DailyGroupCountState.loading();
              _status = MembershipLoadStatus.needsGroup;
              _updateSyncTimer();
              notifyListeners();
              return;
            }
            _member = updated;
            if (_group != null) {
              _schedule = _group!.toSchedule(
                memberJoinedAt: updated.joinedAt,
                totalStudies: totalStudies,
              );
            }
            unawaited(_pruneSyncedPending(uid, updated.completedCount));
            notifyListeners();
          },
          onError: (_) {
            // Keep last known good state on transient stream errors; writes
            // and explicit retries still surface errors clearly.
          },
        );
    notifyListeners();

    if (_hasRetryablePendingItems) {
      unawaited(syncPendingCompletions());
    }
  }

  void _startConnectivityListener(String uid) {
    final oldSub = _connectivitySubscription;
    _connectivitySubscription = null;
    if (oldSub != null) {
      unawaited(oldSub.cancel());
    }
    _connectivitySubscription = connectivityMonitor.onConnectivityChanged
        .listen((isOnline) {
          if (_activeUid != uid || _status != MembershipLoadStatus.ready) {
            return;
          }
          if (isOnline && _hasRetryablePendingItems) {
            unawaited(syncPendingCompletions());
          }
        }, onError: (_) {});
  }

  void _subscribeToDailyCount({
    required String uid,
    required String groupId,
    required String dayKey,
  }) {
    final oldSub = _dailyCountSubscription;
    _dailyCountSubscription = null;
    if (oldSub != null) {
      unawaited(oldSub.cancel());
    }
    _activeDailyCountKey = dayKey;
    _dailyGroupCount = const DailyGroupCountState.loading();

    _dailyCountSubscription = repository
        .watchDailyCount(groupId: groupId, capeTownDayKey: dayKey)
        .listen(
          (state) {
            if (_activeUid != uid || _activeDailyCountKey != dayKey) {
              return;
            }
            if (_dailyGroupCount != state) {
              _dailyGroupCount = state;
              notifyListeners();
            }
          },
          onError: (_) {
            if (_activeUid != uid || _activeDailyCountKey != dayKey) {
              return;
            }
            _dailyGroupCount = const DailyGroupCountState.unavailable();
            notifyListeners();
          },
        );
  }

  void _armMidnightTimer() {
    _midnightTimer?.cancel();
    _midnightTimer = null;
    if (!scheduleMidnightTimer) {
      return;
    }
    final wait = durationUntilNextCapeTownMidnight(clock.nowUtc());
    _midnightTimer = Timer(wait, refreshForCurrentDate);
  }

  void _updateSyncTimer() {
    final shouldRun =
        scheduleSyncTimer &&
        _isAppInForeground &&
        _status == MembershipLoadStatus.ready &&
        _hasRetryablePendingItems;
    if (!shouldRun) {
      _syncTimer?.cancel();
      _syncTimer = null;
      return;
    }
    if (_syncTimer != null) {
      return;
    }
    _syncTimer = Timer.periodic(syncInterval, (_) {
      if (_status == MembershipLoadStatus.ready && _hasRetryablePendingItems) {
        unawaited(syncPendingCompletions());
      } else {
        _syncTimer?.cancel();
        _syncTimer = null;
      }
    });
  }

  void _detachSubscriptionsAndTimers() {
    _midnightTimer?.cancel();
    _midnightTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    final sub = _memberSubscription;
    _memberSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    final dailySub = _dailyCountSubscription;
    _dailyCountSubscription = null;
    if (dailySub != null) {
      unawaited(dailySub.cancel());
    }
    final connSub = _connectivitySubscription;
    _connectivitySubscription = null;
    if (connSub != null) {
      unawaited(connSub.cancel());
    }
  }

  Future<void> _cancelSubscriptionAndTimer() async {
    _midnightTimer?.cancel();
    _midnightTimer = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    final sub = _memberSubscription;
    _memberSubscription = null;
    if (sub != null) {
      await sub.cancel();
    }
    final dailySub = _dailyCountSubscription;
    _dailyCountSubscription = null;
    if (dailySub != null) {
      await dailySub.cancel();
    }
    final connSub = _connectivitySubscription;
    _connectivitySubscription = null;
    if (connSub != null) {
      await connSub.cancel();
    }
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    _syncTimer?.cancel();
    unawaited(_memberSubscription?.cancel());
    unawaited(_dailyCountSubscription?.cancel());
    unawaited(_connectivitySubscription?.cancel());
    super.dispose();
  }
}
