import 'package:flutter/foundation.dart';

/// Tile state for each of the 25 studies on the Progress screen.
enum StudyTileStatus { done, today, missed, locked }

/// High-level state shown on the Today screen.
enum StudyJourneyState { beforeStart, active, caughtUp, complete, closed }

/// Provides the current Cape Town (Africa/Johannesburg) calendar date.
abstract interface class StudyClock {
  DateTime todayCapeTown();
}

/// Fixed development/test clock returning a date-only Cape Town calendar day.
class FixedStudyClock implements StudyClock {
  FixedStudyClock(DateTime capeTownDate)
    : _date = DateTime(capeTownDate.year, capeTownDate.month, capeTownDate.day);

  final DateTime _date;

  @override
  DateTime todayCapeTown() => _date;
}

/// Group calendar boundaries in Africa/Johannesburg date-only coordinates.
class StudyGroupSchedule {
  StudyGroupSchedule({
    required DateTime startsAt,
    required DateTime closesAt,
    this.totalStudies = 25,
  }) : startsAt = DateTime(startsAt.year, startsAt.month, startsAt.day),
       closesAt = DateTime(closesAt.year, closesAt.month, closesAt.day);

  /// Development schedule for M1 where the fixed clock lands on Group Day 3.
  factory StudyGroupSchedule.m1Development() {
    return StudyGroupSchedule(
      startsAt: DateTime(2026, 6, 1),
      closesAt: DateTime(2026, 7, 15),
    );
  }

  /// Fixed development date matching Group Day 3 of [m1Development].
  static final DateTime m1DevelopmentDate = DateTime(2026, 6, 3);

  final DateTime startsAt;
  final DateTime closesAt;
  final int totalStudies;

  bool isBeforeStart(DateTime today) => _dateOnly(today).isBefore(startsAt);

  bool isClosed(DateTime today) => !_dateOnly(today).isBefore(closesAt);

  /// 1-based group calendar day (0 before start, capped at [totalStudies] once
  /// all 25 days have unlocked).
  int groupCalendarDay(DateTime today) {
    final current = _dateOnly(today);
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

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
}

/// Local in-memory progress controller for Milestone M1.
///
/// Tracks sequential completions (`1..completedCount`) so later unlocked
/// studies are caught up in order and finished studies can be reread.
class LocalStudyProgressController extends ChangeNotifier {
  LocalStudyProgressController({
    required this.schedule,
    required this.clock,
    int initialCompletedCount = 1,
  }) : assert(
         initialCompletedCount >= 0 &&
             initialCompletedCount <= schedule.totalStudies,
       ),
       _initialCompletedCount = initialCompletedCount,
       _completedCount = initialCompletedCount;

  /// Default M1 development state: Group Day 3 with Study 1 completed,
  /// Study 2 missed (next to catch up), Study 3 today, and Studies 4-25 locked.
  factory LocalStudyProgressController.m1Development() {
    return LocalStudyProgressController(
      schedule: StudyGroupSchedule.m1Development(),
      clock: FixedStudyClock(StudyGroupSchedule.m1DevelopmentDate),
      initialCompletedCount: 1,
    );
  }

  final StudyGroupSchedule schedule;
  final StudyClock clock;
  final int _initialCompletedCount;

  int _completedCount;

  DateTime get today => clock.todayCapeTown();

  int get totalStudies => schedule.totalStudies;

  int get completedCount => _completedCount;

  int get groupCalendarDay => schedule.groupCalendarDay(today);

  int get unlockedCount => schedule.unlockedCount(today);

  bool get isBeforeStart => schedule.isBeforeStart(today);

  bool get isClosed => schedule.isClosed(today);

  /// Active days remaining before group closure (`0` when closed).
  int get remainingActiveDays {
    if (isClosed) {
      return 0;
    }
    final days = schedule.closesAt.difference(today).inDays;
    return days > 0 ? days : 0;
  }

  /// Earliest incomplete unlocked study (1-based), or `null` if none is
  /// currently available to complete.
  int? get nextStudyNumber {
    if (isBeforeStart || isClosed) {
      return null;
    }
    if (_completedCount >= totalStudies) {
      return null;
    }
    final candidate = _completedCount + 1;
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
    if (_completedCount >= totalStudies) {
      return StudyJourneyState.complete;
    }
    if (nextStudyNumber == null) {
      return StudyJourneyState.caughtUp;
    }
    return StudyJourneyState.active;
  }

  StudyTileStatus statusForStudy(int studyNumber) {
    assert(studyNumber >= 1 && studyNumber <= totalStudies);
    if (studyNumber <= _completedCount) {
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

  bool isCompleted(int studyNumber) => studyNumber <= _completedCount;

  /// Only the member's earliest incomplete unlocked study can be marked done.
  bool canMarkDone(int studyNumber) => nextStudyNumber == studyNumber;

  /// Marks the specified study as done if it is the member's next unlocked
  /// study. Returns `true` if state changed, `false` otherwise.
  bool markStudyDone(int studyNumber) {
    if (!canMarkDone(studyNumber)) {
      return false;
    }
    _completedCount = studyNumber;
    notifyListeners();
    return true;
  }

  /// Resets in-memory local progress so progress is never carried from one
  /// Google account to another on sign out or account switch.
  void resetForAccountChange() {
    if (_completedCount == _initialCompletedCount) {
      return;
    }
    _completedCount = _initialCompletedCount;
    notifyListeners();
  }
}
