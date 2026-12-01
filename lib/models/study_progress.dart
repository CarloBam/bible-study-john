import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../services/membership_repository.dart';

/// Tile state for each of the 25 studies on the Progress screen.
enum StudyTileStatus { done, today, missed, locked }

/// High-level state shown on the Today screen.
enum StudyJourneyState { beforeStart, active, caughtUp, complete, closed }

/// Load state for the signed-in member's group membership and progress.
enum MembershipLoadStatus { signedOut, loading, needsGroup, ready, error }

/// Result of attempting to save a study completion to Firestore.
enum MarkStudyDoneResult {
  completed,
  alreadyCompleted,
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

  /// Parses `groupId.secret`. Returns `null` if malformed or containing path
  /// separators or whitespace.
  static InviteCodeParts? tryParse(String raw) {
    final trimmed = raw.trim();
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
  });

  final String id;
  final String? name;
  final DateTime startsAt;
  final DateTime closesAt;
  final bool enabled;

  StudyGroupSchedule toSchedule({int totalStudies = 25}) {
    return StudyGroupSchedule(
      startsAt: toCapeTownDate(startsAt),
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
  });

  final String uid;
  final String groupId;
  final String joinCode;
  final List<DateTime> priorDoneAt;
  final DateTime? lastDoneAt;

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

/// Result of computing a member's Cape Town streak with one grace day per
/// Monday–Sunday week.
@immutable
class StreakCalculation {
  const StreakCalculation({
    required this.currentStreak,
    required this.graceUsedThisWeek,
    required this.completedToday,
  });

  final int currentStreak;
  final bool graceUsedThisWeek;
  final bool completedToday;
}

/// Computes the member's streak from distinct `Africa/Johannesburg` completion
/// dates.
///
/// Rules:
/// - Each distinct Cape Town completion date earns 1 streak day.
/// - The first missed date per Monday–Sunday week bridges an established
///   streak (`streak > 0`) without earning a day.
/// - A second missed date in the same Monday–Sunday week breaks the streak.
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
  final graceUsedWeeks = <DateTime>{};

  var day = distinctDates.first;
  while (day.isBefore(effectiveToday)) {
    if (dateSet.contains(day)) {
      streak++;
    } else if (streak > 0) {
      final weekStart = mondayOfWeek(day);
      if (!graceUsedWeeks.contains(weekStart)) {
        graceUsedWeeks.add(weekStart);
      } else {
        streak = 0;
      }
    }
    day = day.add(const Duration(days: 1));
  }

  final completedToday = dateSet.contains(effectiveToday);
  if (completedToday) {
    streak++;
  }

  final currentWeekStart = mondayOfWeek(effectiveToday);
  return StreakCalculation(
    currentStreak: streak,
    graceUsedThisWeek: streak > 0 && graceUsedWeeks.contains(currentWeekStart),
    completedToday: completedToday,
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

/// Firestore-backed membership, progress, daily unlock, and streak controller
/// for Milestone M4.
class StudyProgressController extends ChangeNotifier {
  StudyProgressController({
    required this.repository,
    this.clock = const SystemCapeTownClock(),
    this.totalStudies = 25,
    this.scheduleMidnightTimer = true,
  });

  static const String genericInviteError =
      "We couldn't join with that code. Check that you pasted the full invite code and that it hasn't expired.";

  final MembershipRepository repository;
  final StudyClock clock;
  final int totalStudies;
  final bool scheduleMidnightTimer;

  MembershipLoadStatus _status = MembershipLoadStatus.signedOut;
  String? _activeUid;
  MemberProgressRecord? _member;
  GroupMetadata? _group;
  StudyGroupSchedule? _schedule;
  StreamSubscription<MemberProgressRecord?>? _memberSubscription;
  StreamSubscription<DailyGroupCountState>? _dailyCountSubscription;
  String? _activeDailyCountKey;
  DailyGroupCountState _dailyGroupCount = const DailyGroupCountState.loading();
  Timer? _midnightTimer;

  bool _isBusy = false;
  String? _errorMessage;
  String? _joinErrorMessage;

  MembershipLoadStatus get status => _status;
  bool get isBusy => _isBusy;
  String? get errorMessage => _errorMessage;
  String? get joinErrorMessage => _joinErrorMessage;
  MemberProgressRecord? get member => _member;
  GroupMetadata? get group => _group;
  StudyGroupSchedule? get schedule => _schedule;
  DailyGroupCountState get dailyGroupCount => _dailyGroupCount;
  String? get activeDailyCountKey => _activeDailyCountKey;

  DateTime get today => clock.todayCapeTown();

  int get completedCount => _member?.completedCount ?? 0;

  List<DateTime> get completionInstants =>
      _member?.completionInstants ?? const [];

  StreakCalculation get streak => calculateCapeTownStreak(
    completionInstants: completionInstants,
    todayCapeTown: today,
  );

  int get groupCalendarDay => _schedule?.groupCalendarDay(today) ?? 0;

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
    if (studyNumber <= completedCount) {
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

  bool isCompleted(int studyNumber) => studyNumber <= completedCount;

  /// Only the member's earliest incomplete unlocked study can be marked done.
  bool canMarkDone(int studyNumber) => nextStudyNumber == studyNumber;

  /// Loads the signed-in user's `members/{uid}` and `groups/{gid}` documents
  /// and begins listening for progress updates.
  Future<void> loadForUser(String uid) async {
    await _cancelSubscriptionAndTimer();
    _activeUid = uid;
    _member = null;
    _group = null;
    _schedule = null;
    _activeDailyCountKey = null;
    _dailyGroupCount = const DailyGroupCountState.loading();
    _errorMessage = null;
    _joinErrorMessage = null;
    _status = MembershipLoadStatus.loading;
    notifyListeners();

    try {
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

  /// Saves completion of the specifically displayed [studyNumber] once via
  /// Firestore transaction using `FieldValue.serverTimestamp()`.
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
      final result = await repository.completeStudy(
        uid: uid,
        studyNumber: studyNumber,
        capeTownDayKey: formatCapeTownDayKey(today),
      );
      if (_activeUid != uid) {
        debugPrint(
          '[markStudyDone] study=$studyNumber path=account_changed_mid_flight',
        );
        return MarkStudyDoneResult.notAllowed;
      }

      // Refresh member record immediately so UI reflects the server timestamp
      // even before the snapshot stream delivers the echo.
      final updated = await repository.fetchMember(uid);
      if (_activeUid == uid && updated != null) {
        _member = updated;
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
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
        return MarkStudyDoneResult.networkError;
      }
      return MarkStudyDoneResult.failed;
    } catch (e) {
      debugPrint(
        '[markStudyDone] study=$studyNumber path=exception '
        'type=${e.runtimeType} message=$e',
      );
      return MarkStudyDoneResult.failed;
    } finally {
      _isBusy = false;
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
    if (uid != null && group != null) {
      final dayKey = formatCapeTownDayKey(today);
      if (dayKey != _activeDailyCountKey ||
          _dailyGroupCount.status == DailyGroupCountStatus.unavailable) {
        _subscribeToDailyCount(uid: uid, groupId: group.id, dayKey: dayKey);
      }
    }
    notifyListeners();
  }

  /// Closes active listeners and clears all account-scoped membership and
  /// progress state on sign out, deletion, or account switch.
  Future<void> clearForSignOut() async {
    _activeUid = null;
    _midnightTimer?.cancel();
    _midnightTimer = null;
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
    _member = null;
    _group = null;
    _schedule = null;
    _activeDailyCountKey = null;
    _dailyGroupCount = const DailyGroupCountState.loading();
    _isBusy = false;
    _errorMessage = null;
    _joinErrorMessage = null;
    _status = MembershipLoadStatus.signedOut;
    notifyListeners();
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
    _schedule = group.toSchedule(totalStudies: totalStudies);
    _errorMessage = null;
    _joinErrorMessage = null;
    _status = MembershipLoadStatus.ready;
    _armMidnightTimer();
    _subscribeToDailyCount(
      uid: uid,
      groupId: group.id,
      dayKey: formatCapeTownDayKey(today),
    );

    _memberSubscription = repository
        .watchMember(uid)
        .listen(
          (updated) {
            if (_activeUid != uid) {
              return;
            }
            if (updated == null) {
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
              notifyListeners();
              return;
            }
            _member = updated;
            notifyListeners();
          },
          onError: (_) {
            // Keep last known good state on transient stream errors; writes
            // and explicit retries still surface errors clearly.
          },
        );
    notifyListeners();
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

  Future<void> _cancelSubscriptionAndTimer() async {
    _midnightTimer?.cancel();
    _midnightTimer = null;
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
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    unawaited(_memberSubscription?.cancel());
    unawaited(_dailyCountSubscription?.cancel());
    super.dispose();
  }
}
