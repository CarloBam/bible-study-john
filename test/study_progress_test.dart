import 'dart:async';

import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/services/connectivity_monitor.dart';
import 'package:bible_study/services/membership_repository.dart';
import 'package:bible_study/services/pending_completion_store.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeConnectivityMonitor implements ConnectivityMonitor {
  FakeConnectivityMonitor({bool initialOnline = true})
    : _online = initialOnline;

  bool _online;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  bool get isOnline => _online;

  void setOnline(bool online, {bool emit = true}) {
    _online = online;
    if (emit && !_controller.isClosed) {
      _controller.add(online);
    }
  }

  @override
  Future<bool> hasConnectivity() async => _online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  Future<void> dispose() async {
    await _controller.close();
  }
}

class CompleteStudyCall {
  const CompleteStudyCall({
    required this.uid,
    required this.studyNumber,
    required this.capeTownDayKey,
    this.incrementDailyCount = true,
  });

  final String uid;
  final int studyNumber;
  final String capeTownDayKey;
  final bool incrementDailyCount;
}

class FakeInvite {
  const FakeInvite({
    required this.groupId,
    required this.enabled,
    required this.expiresAt,
  });

  final String groupId;
  final bool enabled;
  final DateTime expiresAt;
}

class FakeMembershipRepository implements MembershipRepository {
  FakeMembershipRepository({
    Map<String, GroupMetadata>? groups,
    Map<String, FakeInvite>? invites,
    Map<String, MemberProgressRecord>? members,
    Map<String, int>? dailyCounts,
    StudyClock? serverClock,
  }) : groups = Map<String, GroupMetadata>.from(groups ?? {}),
       invites = Map<String, FakeInvite>.from(invites ?? {}),
       members = Map<String, MemberProgressRecord>.from(members ?? {}),
       dailyCounts = Map<String, int>.from(dailyCounts ?? {}),
       serverClock = serverClock ?? FixedStudyClock(DateTime.utc(2026, 6, 3));

  final Map<String, GroupMetadata> groups;
  final Map<String, FakeInvite> invites;
  final Map<String, MemberProgressRecord> members;
  final Map<String, int> dailyCounts;
  final StudyClock serverClock;
  final Map<String, StreamController<MemberProgressRecord?>> _controllers = {};
  final Map<String, Set<StreamController<DailyGroupCountState>>>
  _dailyControllers = {};
  final List<String> watchedDailyKeys = [];
  final List<CompleteStudyCall> completeStudyCalls = [];

  int _inFlightCompletes = 0;
  int maxConcurrentCompletes = 0;
  Duration? completeDelay;

  bool failOnComplete = false;
  Object? completeError;
  Object? Function(int studyNumber)? completeErrorForStudy;
  bool dailyCountUnavailable = false;
  int leaveGroupCalls = 0;
  Object? leaveError;
  int joinGroupCalls = 0;
  Completer<void>? joinCompleter;

  /// Helper matching the M1/M2/M3 Group Day 3 test scenario: Group started
  /// 2026-06-01 (midnight SAST = 2026-05-31T22:00Z), closes 2026-07-15,
  /// clock on 2026-06-03 (Group Day 3), Study 1 completed on Day 1.
  factory FakeMembershipRepository.day3Sample({
    String uid = 'test-uid',
    int completedCount = 1,
    DateTime? startsAtCapeTown,
    DateTime? closesAtCapeTown,
    StudyClock? clock,
    bool includeMember = true,
  }) {
    final startDate = startsAtCapeTown ?? DateTime.utc(2026, 6, 1);
    final closeDate = closesAtCapeTown ?? DateTime.utc(2026, 7, 15);
    // Midnight Africa/Johannesburg = UTC - 2h.
    final startsAtUtc = DateTime.utc(
      startDate.year,
      startDate.month,
      startDate.day,
    ).subtract(capeTownUtcOffset);
    final closesAtUtc = DateTime.utc(
      closeDate.year,
      closeDate.month,
      closeDate.day,
    ).subtract(capeTownUtcOffset);

    final group = GroupMetadata(
      id: 'pilot-1',
      name: 'Church Group Pilot',
      startsAt: startsAtUtc,
      closesAt: closesAtUtc,
      enabled: true,
    );

    final completions = <DateTime>[
      for (var i = 0; i < completedCount; i++)
        DateTime.utc(
          startDate.year,
          startDate.month,
          startDate.day + i,
          8,
          0,
        ).subtract(capeTownUtcOffset),
    ];

    final member = includeMember
        ? MemberProgressRecord(
            uid: uid,
            groupId: 'pilot-1',
            joinCode: 'valid-secret',
            priorDoneAt: completions.length > 1
                ? completions.sublist(0, completions.length - 1)
                : const [],
            lastDoneAt: completions.isEmpty ? null : completions.last,
          )
        : null;

    return FakeMembershipRepository(
      groups: {'pilot-1': group},
      invites: {
        'valid-secret': FakeInvite(
          groupId: 'pilot-1',
          enabled: true,
          expiresAt: DateTime.utc(2026, 7, 1),
        ),
        'expired-secret': FakeInvite(
          groupId: 'pilot-1',
          enabled: true,
          expiresAt: DateTime.utc(2026, 5, 1),
        ),
        'disabled-secret': FakeInvite(
          groupId: 'pilot-1',
          enabled: false,
          expiresAt: DateTime.utc(2026, 7, 1),
        ),
      },
      members: {uid: ?member},
      serverClock: clock ?? FixedStudyClock(DateTime.utc(2026, 6, 3)),
    );
  }

  @override
  Future<MemberProgressRecord?> fetchMember(String uid) async => members[uid];

  @override
  Stream<MemberProgressRecord?> watchMember(String uid) {
    final controller = _controllers.putIfAbsent(
      uid,
      () => StreamController<MemberProgressRecord?>.broadcast(),
    );
    return controller.stream;
  }

  @override
  Future<GroupMetadata?> fetchGroup(String groupId) async => groups[groupId];

  int get activeDailyCountListeners =>
      _dailyControllers.values.fold<int>(0, (sum, set) => sum + set.length);

  String _dailyKey(String groupId, String capeTownDayKey) =>
      '$groupId/$capeTownDayKey';

  @override
  Stream<DailyGroupCountState> watchDailyCount({
    required String groupId,
    required String capeTownDayKey,
  }) {
    final key = _dailyKey(groupId, capeTownDayKey);
    watchedDailyKeys.add(key);
    late final StreamController<DailyGroupCountState> controller;
    controller = StreamController<DailyGroupCountState>(
      onListen: () {
        if (dailyCountUnavailable) {
          controller.add(const DailyGroupCountState.unavailable());
        } else {
          controller.add(DailyGroupCountState.available(dailyCounts[key] ?? 0));
        }
      },
      onCancel: () {
        _dailyControllers[key]?.remove(controller);
        unawaited(controller.close());
      },
    );
    _dailyControllers
        .putIfAbsent(key, () => <StreamController<DailyGroupCountState>>{})
        .add(controller);
    return controller.stream;
  }

  void pushDailyCountState(
    String groupId,
    String capeTownDayKey,
    DailyGroupCountState state,
  ) {
    final key = _dailyKey(groupId, capeTownDayKey);
    if (state.status == DailyGroupCountStatus.available &&
        state.count != null) {
      dailyCounts[key] = state.count!;
    }
    final subs = _dailyControllers[key];
    if (subs == null) {
      return;
    }
    for (final c in List<StreamController<DailyGroupCountState>>.from(subs)) {
      if (!c.isClosed) {
        c.add(state);
      }
    }
  }

  void pushDailyCountError(String groupId, String capeTownDayKey) {
    final key = _dailyKey(groupId, capeTownDayKey);
    final subs = _dailyControllers[key];
    if (subs == null) {
      return;
    }
    for (final c in List<StreamController<DailyGroupCountState>>.from(subs)) {
      if (!c.isClosed) {
        c.addError(StateError('permission-denied'));
      }
    }
  }

  @override
  Future<void> joinGroup({
    required String uid,
    required String groupId,
    required String joinCode,
  }) async {
    joinGroupCalls++;
    if (joinCompleter != null && !joinCompleter!.isCompleted) {
      await joinCompleter!.future;
    }
    final now = serverClock.nowUtc();
    final invite = invites[joinCode];
    final group = groups[groupId];
    if (invite == null ||
        !invite.enabled ||
        invite.groupId != groupId ||
        !invite.expiresAt.isAfter(now) ||
        group == null ||
        !group.enabled ||
        !group.closesAt.isAfter(now)) {
      throw StateError('permission-denied');
    }
    final record = MemberProgressRecord(
      uid: uid,
      groupId: groupId,
      joinCode: joinCode,
      priorDoneAt: const [],
      lastDoneAt: null,
      joinedAt: now,
    );
    members[uid] = record;
    _controllers[uid]?.add(record);
  }

  @override
  Future<void> leaveGroup(String uid) async {
    leaveGroupCalls++;
    if (leaveError != null) {
      throw leaveError!;
    }
    members.remove(uid);
    _controllers[uid]?.add(null);
  }

  @override
  Future<CompleteStudyResult> completeStudy({
    required String uid,
    required int studyNumber,
    required String capeTownDayKey,
    bool incrementDailyCount = true,
  }) async {
    completeStudyCalls.add(
      CompleteStudyCall(
        uid: uid,
        studyNumber: studyNumber,
        capeTownDayKey: capeTownDayKey,
        incrementDailyCount: incrementDailyCount,
      ),
    );
    _inFlightCompletes++;
    if (_inFlightCompletes > maxConcurrentCompletes) {
      maxConcurrentCompletes = _inFlightCompletes;
    }
    try {
      if (completeDelay != null) {
        await Future<void>.delayed(completeDelay!);
      }
      final perStudyError = completeErrorForStudy?.call(studyNumber);
      if (perStudyError != null) {
        throw perStudyError;
      }
      if (completeError != null) {
        throw completeError!;
      }
      if (failOnComplete) {
        throw StateError('network-error');
      }
      final existing = members[uid];
      if (existing == null) {
        throw StateError('missing-member');
      }
      final group = groups[existing.groupId]!;
      final now = serverClock.nowUtc();

      if (existing.completedCount >= studyNumber) {
        return CompleteStudyResult.alreadyCompleted;
      }
      if (existing.completedCount != studyNumber - 1) {
        throw StateError('out-of-order');
      }

      final schedule = group.toSchedule(memberJoinedAt: existing.joinedAt);
      final serverToday = toCapeTownDate(now);
      if (schedule.isBeforeStart(serverToday) ||
          schedule.isClosed(serverToday) ||
          studyNumber > schedule.unlockedCount(serverToday)) {
        throw StateError('not-unlocked-or-closed');
      }

      final serverDayKey = formatCapeTownDayKey(toCapeTownDate(now));
      if (serverDayKey != capeTownDayKey) {
        throw StateError('day-key-mismatch');
      }
      final isFirstCompletionToday =
          existing.lastDoneAt == null ||
          formatCapeTownDayKey(toCapeTownDate(existing.lastDoneAt!)) !=
              capeTownDayKey;

      final nextPrior = <DateTime>[
        ...existing.priorDoneAt,
        ?existing.lastDoneAt,
      ];
      final updated = MemberProgressRecord(
        uid: uid,
        groupId: existing.groupId,
        joinCode: existing.joinCode,
        priorDoneAt: List<DateTime>.unmodifiable(nextPrior),
        lastDoneAt: now,
        joinedAt: existing.joinedAt,
      );
      members[uid] = updated;
      _controllers[uid]?.add(updated);

      if (incrementDailyCount && isFirstCompletionToday) {
        final key = _dailyKey(existing.groupId, capeTownDayKey);
        final nextCount = (dailyCounts[key] ?? 0) + 1;
        dailyCounts[key] = nextCount;
        pushDailyCountState(
          existing.groupId,
          capeTownDayKey,
          DailyGroupCountState.available(nextCount),
        );
      }

      return CompleteStudyResult.completed;
    } finally {
      _inFlightCompletes--;
    }
  }

  Future<void> dispose() async {
    for (final c in _controllers.values) {
      await c.close();
    }
    for (final groupSubs in _dailyControllers.values) {
      for (final c in List<StreamController<DailyGroupCountState>>.from(
        groupSubs,
      )) {
        if (!c.isClosed) {
          await c.close();
        }
      }
    }
    _dailyControllers.clear();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('InviteCodeParts', () {
    test('parses valid groupId.secret and rejects malformed codes', () {
      final parsed = InviteCodeParts.tryParse('  pilot-1.abc-123  ');
      expect(parsed, isNotNull);
      expect(parsed!.groupId, 'pilot-1');
      expect(parsed.secret, 'abc-123');

      expect(InviteCodeParts.tryParse(''), isNull);
      expect(InviteCodeParts.tryParse('no-dot-here'), isNull);
      expect(InviteCodeParts.tryParse('.leading'), isNull);
      expect(InviteCodeParts.tryParse('trailing.'), isNull);
      expect(InviteCodeParts.tryParse('group/bad.secret'), isNull);
      expect(InviteCodeParts.tryParse('group.bad secret'), isNull);
    });
  });

  group('Cape Town calendar & streak', () {
    DateTime sast(int year, int month, int day, [int hour = 10]) {
      return DateTime.utc(year, month, day, hour).subtract(capeTownUtcOffset);
    }

    test('converts UTC instants around SAST midnight accurately', () {
      // 2026-06-01 21:59 UTC == 2026-06-01 23:59 SAST
      expect(
        toCapeTownDate(DateTime.utc(2026, 6, 1, 21, 59)),
        DateTime.utc(2026, 6, 1),
      );
      // 2026-06-01 22:00 UTC == 2026-06-02 00:00 SAST
      expect(
        toCapeTownDate(DateTime.utc(2026, 6, 1, 22, 0)),
        DateTime.utc(2026, 6, 2),
      );
    });

    test('distinct Cape Town dates earn streak days; multiple catch-up studies on one day earn 1 day', () {
      // Late joiner completes Studies 1, 2, 3 all on Wednesday 2026-06-03.
      final calc = calculateCapeTownStreak(
        completionInstants: [
          sast(2026, 6, 3, 8),
          sast(2026, 6, 3, 9),
          sast(2026, 6, 3, 10),
        ],
        todayCapeTown: DateTime.utc(2026, 6, 3),
      );
      expect(calc.currentStreak, 1);
      expect(calc.completedToday, isTrue);
      expect(calc.graceUsedThisWeek, isFalse);
    });

    test('first missed date per Monday-Sunday week bridges streak without earning a day', () {
      // Mon Jun 1 (done), Tue Jun 2 (done), Wed Jun 3 (missed -> 1st miss in week, bridges!),
      // Thu Jun 4 (done). Today = Thu Jun 4.
      final calc = calculateCapeTownStreak(
        completionInstants: [
          sast(2026, 6, 1),
          sast(2026, 6, 2),
          sast(2026, 6, 4),
        ],
        todayCapeTown: DateTime.utc(2026, 6, 4),
      );
      expect(calc.currentStreak, 3);
      expect(calc.graceUsedThisWeek, isTrue);
      expect(calc.completedToday, isTrue);
    });

    test('grace is unlimited: several missed days in one week never break the streak', () {
      // Mon Jun 1 (done), Tue Jun 2 (done), Wed Jun 3 and Thu Jun 4 missed
      // (both covered by grace), Fri Jun 5 (done). Today = Fri Jun 5.
      final calc = calculateCapeTownStreak(
        completionInstants: [
          sast(2026, 6, 1),
          sast(2026, 6, 2),
          sast(2026, 6, 5),
        ],
        todayCapeTown: DateTime.utc(2026, 6, 5),
      );
      expect(calc.currentStreak, 3);
      expect(calc.bestStreak, 3);
      expect(calc.graceUsedThisWeek, isTrue);
      expect(calc.completedToday, isTrue);
    });

    test('current date is not missed until midnight', () {
      // Completed Mon Jun 1 and Tue Jun 2; today is Wed Jun 3 (not completed yet).
      final calc = calculateCapeTownStreak(
        completionInstants: [sast(2026, 6, 1), sast(2026, 6, 2)],
        todayCapeTown: DateTime.utc(2026, 6, 3),
      );
      expect(calc.currentStreak, 2);
      expect(calc.completedToday, isFalse);
      expect(calc.graceUsedThisWeek, isFalse);
    });

    test('misses in separate Monday-Sunday weeks each get one grace day', () {
      // Week 1: Sat Jun 6 (done), Sun Jun 7 (miss 1 of Week 1 -> bridges).
      // Week 2: Mon Jun 8 (miss 1 of Week 2 -> bridges), Tue Jun 9 (done).
      final calc = calculateCapeTownStreak(
        completionInstants: [sast(2026, 6, 6), sast(2026, 6, 9)],
        todayCapeTown: DateTime.utc(2026, 6, 9),
      );
      expect(calc.currentStreak, 2);
      expect(calc.graceUsedThisWeek, isTrue);
    });
  });

  group('StudyProgressController', () {
    test('handles join errors with one generic message, late join catch-up, midnight unlock, and repeat completion', () async {
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-1',
        includeMember: false,
        clock: clock,
      );
      addTearDown(repo.dispose);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      addTearDown(controller.dispose);

      await controller.loadForUser('uid-1');
      expect(controller.status, MembershipLoadStatus.needsGroup);

      // Malformed, invalid, expired, disabled all yield the same generic error.
      for (final badCode in [
        'bad-format',
        'pilot-1.wrong-secret',
        'pilot-1.expired-secret',
        'pilot-1.disabled-secret',
      ]) {
        expect(await controller.joinGroupWithCode(badCode), isFalse);
        expect(
          controller.joinErrorMessage,
          StudyProgressController.genericInviteError,
        );
      }

      // Valid join on June 3 (group started June 1) starts at personal Day 1
      // with 0 completions and nothing to catch up.
      expect(
        await controller.joinGroupWithCode('pilot-1.valid-secret'),
        isTrue,
      );
      expect(controller.status, MembershipLoadStatus.ready);
      expect(controller.memberCalendarDay, 1);
      expect(controller.groupCalendarDay, 1);
      expect(controller.catchUpCount, 0);
      expect(controller.completedCount, 0);
      expect(controller.nextStudyNumber, 1);

      // Cannot skip ahead to Day 2 or locked Day 4 on personal Day 1.
      expect(await controller.markStudyDone(2), MarkStudyDoneResult.notAllowed);
      expect(await controller.markStudyDone(4), MarkStudyDoneResult.notAllowed);

      // Complete personal Day 1 -> caught up for today, streak = 1.
      expect(await controller.markStudyDone(1), MarkStudyDoneResult.completed);
      expect(controller.completedCount, 1);
      expect(controller.streak.currentStreak, 1);
      expect(controller.journeyState, StudyJourneyState.caughtUp);

      // Repeat completion returns alreadyCompleted without adding a 2nd timestamp.
      expect(
        await controller.markStudyDone(1),
        MarkStudyDoneResult.alreadyCompleted,
      );
      expect(controller.completedCount, 1);

      // Midnight rollover to personal Day 2 unlocks Study 2!
      clock.setDate(DateTime.utc(2026, 6, 4));
      controller.refreshForCurrentDate();
      expect(controller.memberCalendarDay, 2);
      expect(controller.nextStudyNumber, 2);
      expect(controller.journeyState, StudyJourneyState.active);
      expect(await controller.markStudyDone(2), MarkStudyDoneResult.completed);
      expect(controller.completedCount, 2);
      expect(controller.streak.currentStreak, 2);

      // Advance 2 more days (to personal Day 4) -> Studies 3 and 4 unlocked for catch-up!
      clock.setDate(DateTime.utc(2026, 6, 6));
      controller.refreshForCurrentDate();
      expect(controller.memberCalendarDay, 4);
      expect(controller.catchUpCount, 1);
      expect(await controller.markStudyDone(3), MarkStudyDoneResult.completed);
      expect(await controller.markStudyDone(4), MarkStudyDoneResult.completed);
      expect(controller.completedCount, 4);
      expect(controller.streak.currentStreak, 3); // 3 distinct Cape Town dates!
      expect(controller.journeyState, StudyJourneyState.caughtUp);
    });

    test('M5 daily group counter: formatCapeTownDayKey, atomic increment once per member per day, midnight switch, and sign-out cleanup', () async {
      // SAST boundary: 21:59 UTC == 23:59 SAST (same day), 22:00 UTC == 00:00 SAST (next day).
      expect(
        formatCapeTownDayKey(toCapeTownDate(DateTime.utc(2026, 6, 1, 21, 59))),
        '2026-06-01',
      );
      expect(
        formatCapeTownDayKey(toCapeTownDate(DateTime.utc(2026, 6, 1, 22, 0))),
        '2026-06-02',
      );

      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-a',
        completedCount: 0,
        clock: clock,
      );
      addTearDown(repo.dispose);

      // Add a second member in the same group.
      await repo.joinGroup(
        uid: 'uid-b',
        groupId: 'pilot-1',
        joinCode: 'valid-secret',
      );

      final controllerA = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      final controllerB = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      addTearDown(controllerA.dispose);
      addTearDown(controllerB.dispose);

      await controllerA.loadForUser('uid-a');
      await controllerB.loadForUser('uid-b');
      await Future<void>.delayed(Duration.zero);

      // Confirmed missing doc starts at 0.
      expect(controllerA.activeDailyCountKey, '2026-06-03');
      expect(
        controllerA.dailyGroupCount,
        const DailyGroupCountState.available(0),
      );

      // User A completes 3 catch-up studies on 2026-06-03 -> count increments ONCE to 1.
      expect(await controllerA.markStudyDone(1), MarkStudyDoneResult.completed);
      expect(await controllerA.markStudyDone(2), MarkStudyDoneResult.completed);
      expect(await controllerA.markStudyDone(3), MarkStudyDoneResult.completed);
      await Future<void>.delayed(Duration.zero);
      expect(
        controllerA.dailyGroupCount,
        const DailyGroupCountState.available(1),
      );
      expect(
        controllerB.dailyGroupCount,
        const DailyGroupCountState.available(1),
      );

      // User B completes Study 1 on 2026-06-03 -> count increments to 2.
      expect(await controllerB.markStudyDone(1), MarkStudyDoneResult.completed);
      await Future<void>.delayed(Duration.zero);
      expect(
        controllerA.dailyGroupCount,
        const DailyGroupCountState.available(2),
      );
      expect(
        controllerB.dailyGroupCount,
        const DailyGroupCountState.available(2),
      );

      // Repeat completion does not increment count.
      expect(
        await controllerB.markStudyDone(1),
        MarkStudyDoneResult.alreadyCompleted,
      );
      expect(
        controllerA.dailyGroupCount,
        const DailyGroupCountState.available(2),
      );

      // Cape Town midnight rollover switches listener to 2026-06-04 (missing doc -> 0).
      clock.setDate(DateTime.utc(2026, 6, 4));
      controllerA.refreshForCurrentDate();
      await Future<void>.delayed(Duration.zero);
      expect(controllerA.activeDailyCountKey, '2026-06-04');
      expect(
        controllerA.dailyGroupCount,
        const DailyGroupCountState.available(0),
      );
      expect(
        repo.watchedDailyKeys,
        containsAll(['pilot-1/2026-06-03', 'pilot-1/2026-06-04']),
      );

      // Completing Day 4 on 2026-06-04 increments the new day's counter to 1 without altering yesterday's 2.
      expect(await controllerA.markStudyDone(4), MarkStudyDoneResult.completed);
      await Future<void>.delayed(Duration.zero);
      expect(
        controllerA.dailyGroupCount,
        const DailyGroupCountState.available(1),
      );
      expect(repo.dailyCounts['pilot-1/2026-06-03'], 2);
      expect(repo.dailyCounts['pilot-1/2026-06-04'], 1);

      // Sign-out closes listener and resets daily counter state.
      await controllerA.clearForSignOut();
      expect(controllerA.activeDailyCountKey, isNull);
      expect(controllerA.dailyGroupCount, const DailyGroupCountState.loading());
    });

    test('markStudyDone logs safe diagnostics without PII and classifies network vs other errors', () async {
      final logs = <String>[];
      final previousDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          logs.add(message);
        }
      };
      addTearDown(() => debugPrint = previousDebugPrint);

      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'secret-uid-123',
        completedCount: 1,
        clock: clock,
      );
      addTearDown(repo.dispose);
      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        scheduleMidnightTimer: false,
      );
      addTearDown(controller.dispose);

      // 1. Not signed in.
      expect(await controller.markStudyDone(2), MarkStudyDoneResult.notAllowed);
      expect(logs.last, contains('path=not_signed_in'));

      await controller.loadForUser('secret-uid-123');

      // 2. canMarkDone false (locked Day 4 on Day 3).
      expect(await controller.markStudyDone(4), MarkStudyDoneResult.notAllowed);
      expect(logs.last, contains('path=canMarkDone_false'));

      // 3. Firebase unavailable & deadline-exceeded -> savedOffline (queued).
      repo.completeError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'Transient network failure',
      );
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      expect(logs.last, contains('code=unavailable'));
      expect(logs.last, contains('Transient network failure'));
      expect(controller.pendingCompletions.map((p) => p.studyNumber), [2]);

      // Clear pending item 2 so we can test deadline-exceeded on Study 2 too.
      await controller.clearPendingCompletionsForUser('secret-uid-123');
      repo.completeError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'deadline-exceeded',
        message: 'Transient timeout',
      );
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      expect(logs.last, contains('code=deadline-exceeded'));
      expect(logs.last, contains('Transient timeout'));
      await controller.clearPendingCompletionsForUser('secret-uid-123');

      // 4. Firebase permission-denied -> failed (not queued offline).
      repo.completeError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Rules rejected write',
      );
      expect(await controller.markStudyDone(2), MarkStudyDoneResult.failed);
      expect(logs.last, contains('code=permission-denied'));
      expect(controller.pendingCompletions, isEmpty);

      // 5. Generic StateError -> failed (not queued offline).
      repo.completeError = StateError('Unexpected state');
      expect(await controller.markStudyDone(2), MarkStudyDoneResult.failed);
      expect(logs.last, contains('type=StateError'));
      expect(controller.pendingCompletions, isEmpty);

      // Verify zero PII (uid or invite joinCode) ever appeared in logs.
      final combined = logs.join('\n');
      expect(combined, isNot(contains('secret-uid-123')));
      expect(combined, isNot(contains('valid-secret')));
    });
  });

  group('Offline-tolerant completion and sync', () {
    test('queues on unavailable, deadline-exceeded, or no connectivity, updates UI/streak, and respects date-based unlock', () async {
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-offline',
        completedCount: 1,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: true);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(controller.dispose);

      await controller.loadForUser('uid-offline');
      expect(controller.completedCount, 1);
      expect(controller.unlockedCount, 3);
      expect(controller.nextStudyNumber, 2);

      // 1. Mark Study 2 done when Firestore throws unavailable -> queued locally.
      repo.completeError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'Offline',
      );
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      expect(controller.isCompleted(2), isTrue);
      expect(controller.statusForStudy(2), StudyTileStatus.done);
      expect(controller.completedCount, 2);
      // Server had Day 1 (2026-06-01), pending has Day 2 (2026-06-03) -> 1 grace day bridged -> streak 2.
      expect(controller.streak.currentStreak, 2);
      // Study 3 is unlocked on Group Day 3, so it becomes next.
      expect(controller.nextStudyNumber, 3);

      // 2. Drop device connectivity completely and mark Study 3 done -> queued without calling Firestore.
      final callsBeforeOffline = repo.completeStudyCalls.length;
      connectivity.setOnline(false, emit: false);
      repo.completeError = null;
      expect(
        await controller.markStudyDone(3),
        MarkStudyDoneResult.savedOffline,
      );
      expect(repo.completeStudyCalls.length, callsBeforeOffline);
      expect(controller.isCompleted(3), isTrue);
      expect(controller.completedCount, 3);

      // Date-based unlock still prevents Study 4 from unlocking on Group Day 3!
      expect(controller.nextStudyNumber, isNull);
      expect(controller.statusForStudy(4), StudyTileStatus.locked);
      expect(controller.journeyState, StudyJourneyState.caughtUp);
      expect(await controller.markStudyDone(4), MarkStudyDoneResult.notAllowed);

      // Persisted in SharedPreferences keyed by uid.
      final store = PendingCompletionStore();
      final saved = await store.loadForUid('uid-offline');
      expect(saved.map((p) => p.studyNumber), [2, 3]);
    });

    test('syncs on connectivity return, app start, resume, and periodic timer using Cape Town day key at sync time, removing on completed or alreadyCompleted', () async {
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-sync',
        completedCount: 1,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: true,
        syncInterval: const Duration(milliseconds: 40),
      );
      addTearDown(controller.dispose);

      await controller.loadForUser('uid-sync');
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      expect(repo.completeStudyCalls, isEmpty);

      // Roll over to next Cape Town date (2026-06-04) BEFORE connectivity returns.
      clock.setDate(DateTime.utc(2026, 6, 4));

      // Connectivity returns -> automatic sync fires using 2026-06-04 day key!
      connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(repo.completeStudyCalls.length, 1);
      expect(repo.completeStudyCalls.single.studyNumber, 2);
      expect(repo.completeStudyCalls.single.capeTownDayKey, '2026-06-04');
      expect(controller.pendingCompletions, isEmpty);
      expect(repo.members['uid-sync']?.completedCount, 2);

      // Queue Study 3 offline, then simulate periodic timer firing while online.
      connectivity.setOnline(false, emit: false);
      expect(
        await controller.markStudyDone(3),
        MarkStudyDoneResult.savedOffline,
      );
      expect(controller.pendingCompletions.map((p) => p.studyNumber), [3]);

      // Switch connectivity silently (emit: false) so only the periodic timer triggers sync.
      connectivity.setOnline(true, emit: false);
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(controller.pendingCompletions, isEmpty);
      expect(repo.members['uid-sync']?.completedCount, 3);

      // Seed Study 3 again directly in SharedPreferences (simulating alreadyCompleted on another device)
      // and verify app start / sync removes it on alreadyCompleted.
      final store = PendingCompletionStore();
      await store.saveForUid('uid-sync', [
        PendingCompletion(studyNumber: 3, completedAtUtc: clock.nowUtc()),
      ]);
      // Also seed Study 4 to verify app start syncs pending items automatically.
      await store.saveForUid('uid-sync', [
        PendingCompletion(studyNumber: 3, completedAtUtc: clock.nowUtc()),
        PendingCompletion(studyNumber: 4, completedAtUtc: clock.nowUtc()),
      ]);

      final restarted = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(restarted.dispose);
      await restarted.loadForUser('uid-sync');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(restarted.pendingCompletions, isEmpty);
      expect(await store.loadForUid('uid-sync'), isEmpty);
      expect(repo.members['uid-sync']?.completedCount, 4);

      // Verify resume trigger syncs pending item when app returns to foreground.
      final resumeClock = FixedStudyClock(DateTime.utc(2026, 6, 5));
      final resumeRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-resume',
        completedCount: 1,
        clock: resumeClock,
      );
      final resumeConn = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(resumeRepo.dispose);
      addTearDown(resumeConn.dispose);
      final resumeController = StudyProgressController(
        repository: resumeRepo,
        clock: resumeClock,
        connectivityMonitor: resumeConn,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(resumeController.dispose);
      await resumeController.loadForUser('uid-resume');
      expect(
        await resumeController.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      resumeConn.setOnline(true, emit: false);
      resumeController.onAppResumed();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(resumeController.pendingCompletions, isEmpty);
      expect(resumeRepo.members['uid-resume']?.completedCount, 2);
    });

    test('syncs multiple pending items strictly in ascending study order, one at a time', () async {
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-order',
        completedCount: 0,
        clock: clock,
      )..completeDelay = const Duration(milliseconds: 10);
      final connectivity = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      // Seed out-of-order pending entries in storage to verify ascending sort.
      final store = PendingCompletionStore();
      await store.saveForUid('uid-order', [
        PendingCompletion(studyNumber: 3, completedAtUtc: clock.nowUtc()),
        PendingCompletion(studyNumber: 1, completedAtUtc: clock.nowUtc()),
        PendingCompletion(studyNumber: 2, completedAtUtc: clock.nowUtc()),
      ]);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(controller.dispose);

      await controller.loadForUser('uid-order');
      expect(controller.pendingCompletions.map((p) => p.studyNumber), [
        1,
        2,
        3,
      ]);

      connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(repo.completeStudyCalls.map((c) => c.studyNumber), [1, 2, 3]);
      expect(repo.maxConcurrentCompletes, 1);
      expect(controller.pendingCompletions, isEmpty);
      expect(repo.members['uid-order']?.completedCount, 3);
    });

    test('permission-denied stops automatic retries, logs without PII, and retries only on manual retryBlockedSync', () async {
      final logs = <String>[];
      final previousDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          logs.add(message);
        }
      };
      addTearDown(() => debugPrint = previousDebugPrint);

      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'private-uid-999',
        completedCount: 1,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: true,
        syncInterval: const Duration(milliseconds: 30),
      );
      addTearDown(controller.dispose);

      await controller.loadForUser('private-uid-999');
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      expect(controller.hasSyncError, isFalse);

      // Connectivity returns, but Firestore rejects with permission-denied.
      repo.completeError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Consent stale or rules rejected',
      );
      connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(repo.completeStudyCalls.length, 1);
      expect(controller.hasSyncError, isTrue);
      expect(controller.pendingCompletions.single.syncBlocked, isTrue);

      // Subsequent automatic triggers (resume, connectivity flaps, periodic timer,
      // direct syncPendingCompletions) must NOT retry the blocked item.
      controller.onAppResumed();
      connectivity.setOnline(false);
      connectivity.setOnline(true);
      await controller.syncPendingCompletions();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(repo.completeStudyCalls.length, 1);

      // Verify safe logging (no uid or invite code).
      final combinedLogs = logs.join('\n');
      expect(combinedLogs, contains('sync_blocked'));
      expect(combinedLogs, contains('permission-denied'));
      expect(combinedLogs, isNot(contains('private-uid-999')));
      expect(combinedLogs, isNot(contains('valid-secret')));

      // Manual retry ("Try again") clears blocked state and succeeds once server allows.
      repo.completeError = null;
      await controller.retryBlockedSync();
      expect(repo.completeStudyCalls.length, 2);
      expect(controller.hasSyncError, isFalse);
      expect(controller.pendingCompletions, isEmpty);
      expect(repo.members['private-uid-999']?.completedCount, 2);
    });

    test('keeps pending completions strictly separated between two uids and clears on deletion', () async {
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-alice',
        completedCount: 1,
        clock: clock,
      );
      repo.members['uid-bob'] = MemberProgressRecord(
        uid: 'uid-bob',
        groupId: 'pilot-1',
        joinCode: 'valid-secret',
        priorDoneAt: const [],
        lastDoneAt: null,
        joinedAt: DateTime.utc(2026, 6, 1, 7, 0),
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(controller.dispose);

      // Alice queues Study 2 offline.
      await controller.loadForUser('uid-alice');
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      expect(controller.completedCount, 2);
      expect(controller.pendingCompletions.map((p) => p.studyNumber), [2]);

      // Alice signs out, Bob signs in -> Bob sees 0 pending and 0 completed.
      await controller.clearForSignOut();
      await controller.loadForUser('uid-bob');
      expect(controller.pendingCompletions, isEmpty);
      expect(controller.completedCount, 0);
      expect(controller.isCompleted(2), isFalse);

      // Bob queues Study 1 offline.
      expect(
        await controller.markStudyDone(1),
        MarkStudyDoneResult.savedOffline,
      );
      expect(controller.pendingCompletions.map((p) => p.studyNumber), [1]);

      // Bob comes online -> only Bob's Study 1 syncs; Alice's Study 2 stays untouched in storage.
      connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(repo.completeStudyCalls.length, 1);
      expect(repo.completeStudyCalls.single.uid, 'uid-bob');
      expect(repo.completeStudyCalls.single.studyNumber, 1);
      expect(repo.members['uid-alice']?.completedCount, 1);

      final store = PendingCompletionStore();
      expect((await store.loadForUid('uid-alice')).map((p) => p.studyNumber), [
        2,
      ]);

      // Re-queue Study 2 for Bob offline, then clear Alice's pending items (account deletion):
      // Alice's storage is wiped while Bob's remains intact.
      connectivity.setOnline(false, emit: false);
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      await controller.clearPendingCompletionsForUser('uid-alice');
      expect(await store.loadForUid('uid-alice'), isEmpty);
      expect((await store.loadForUid('uid-bob')).map((p) => p.studyNumber), [
        2,
      ]);
    });
  });

  group('Offline-tolerant completion and sync', () {
    test('queues on unavailable, deadline-exceeded, or no connectivity, updates UI/streak, and respects date-based unlock', () async {
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-offline',
        completedCount: 1,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: true);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(controller.dispose);

      await controller.loadForUser('uid-offline');
      expect(controller.completedCount, 1);
      expect(controller.unlockedCount, 3);
      expect(controller.nextStudyNumber, 2);

      // 1. Mark Study 2 done when Firestore throws unavailable -> queued locally.
      repo.completeError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'Offline',
      );
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      expect(controller.isCompleted(2), isTrue);
      expect(controller.statusForStudy(2), StudyTileStatus.done);
      expect(controller.completedCount, 2);
      // Server had Day 1 (2026-06-01), pending has Day 2 (2026-06-03) -> 1 grace day bridged -> streak 2.
      expect(controller.streak.currentStreak, 2);
      // Study 3 is unlocked on Group Day 3, so it becomes next.
      expect(controller.nextStudyNumber, 3);

      // 2. Drop device connectivity completely and mark Study 3 done -> queued without calling Firestore.
      final callsBeforeOffline = repo.completeStudyCalls.length;
      connectivity.setOnline(false, emit: false);
      repo.completeError = null;
      expect(
        await controller.markStudyDone(3),
        MarkStudyDoneResult.savedOffline,
      );
      expect(repo.completeStudyCalls.length, callsBeforeOffline);
      expect(controller.isCompleted(3), isTrue);
      expect(controller.completedCount, 3);

      // Date-based unlock still prevents Study 4 from unlocking on Group Day 3!
      expect(controller.nextStudyNumber, isNull);
      expect(controller.statusForStudy(4), StudyTileStatus.locked);
      expect(controller.journeyState, StudyJourneyState.caughtUp);
      expect(await controller.markStudyDone(4), MarkStudyDoneResult.notAllowed);

      // Persisted in SharedPreferences keyed by uid.
      final store = PendingCompletionStore();
      final saved = await store.loadForUid('uid-offline');
      expect(saved.map((p) => p.studyNumber), [2, 3]);
    });

    test('syncs on connectivity return, app start, resume, and periodic timer using Cape Town day key at sync time, removing on completed or alreadyCompleted', () async {
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-sync',
        completedCount: 1,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: true,
        syncInterval: const Duration(milliseconds: 40),
      );
      addTearDown(controller.dispose);

      await controller.loadForUser('uid-sync');
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      expect(repo.completeStudyCalls, isEmpty);

      // Roll over to next Cape Town date (2026-06-04) BEFORE connectivity returns.
      clock.setDate(DateTime.utc(2026, 6, 4));

      // Connectivity returns -> automatic sync fires using 2026-06-04 day key!
      connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(repo.completeStudyCalls.length, 1);
      expect(repo.completeStudyCalls.single.studyNumber, 2);
      expect(repo.completeStudyCalls.single.capeTownDayKey, '2026-06-04');
      expect(controller.pendingCompletions, isEmpty);
      expect(repo.members['uid-sync']?.completedCount, 2);

      // Queue Study 3 offline, then simulate periodic timer firing while online.
      connectivity.setOnline(false, emit: false);
      expect(
        await controller.markStudyDone(3),
        MarkStudyDoneResult.savedOffline,
      );
      expect(controller.pendingCompletions.map((p) => p.studyNumber), [3]);

      // Switch connectivity silently (emit: false) so only the periodic timer triggers sync.
      connectivity.setOnline(true, emit: false);
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(controller.pendingCompletions, isEmpty);
      expect(repo.members['uid-sync']?.completedCount, 3);

      // Seed Study 3 again directly in SharedPreferences (simulating alreadyCompleted on another device)
      // and verify app start / sync removes it on alreadyCompleted.
      final store = PendingCompletionStore();
      await store.saveForUid('uid-sync', [
        PendingCompletion(studyNumber: 3, completedAtUtc: clock.nowUtc()),
      ]);
      // Also seed Study 4 to verify app start syncs pending items automatically.
      await store.saveForUid('uid-sync', [
        PendingCompletion(studyNumber: 3, completedAtUtc: clock.nowUtc()),
        PendingCompletion(studyNumber: 4, completedAtUtc: clock.nowUtc()),
      ]);

      final restarted = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(restarted.dispose);
      await restarted.loadForUser('uid-sync');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(restarted.pendingCompletions, isEmpty);
      expect(await store.loadForUid('uid-sync'), isEmpty);
      expect(repo.members['uid-sync']?.completedCount, 4);

      // Verify resume trigger syncs pending item when app returns to foreground.
      final resumeClock = FixedStudyClock(DateTime.utc(2026, 6, 5));
      final resumeRepo = FakeMembershipRepository.day3Sample(
        uid: 'uid-resume',
        completedCount: 1,
        clock: resumeClock,
      );
      final resumeConn = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(resumeRepo.dispose);
      addTearDown(resumeConn.dispose);
      final resumeController = StudyProgressController(
        repository: resumeRepo,
        clock: resumeClock,
        connectivityMonitor: resumeConn,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(resumeController.dispose);
      await resumeController.loadForUser('uid-resume');
      expect(
        await resumeController.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      resumeConn.setOnline(true, emit: false);
      resumeController.onAppResumed();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(resumeController.pendingCompletions, isEmpty);
      expect(resumeRepo.members['uid-resume']?.completedCount, 2);
    });

    test('syncs multiple pending items strictly in ascending study order, one at a time', () async {
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-order',
        completedCount: 0,
        clock: clock,
      )..completeDelay = const Duration(milliseconds: 10);
      final connectivity = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      // Seed out-of-order pending entries in storage to verify ascending sort.
      final store = PendingCompletionStore();
      await store.saveForUid('uid-order', [
        PendingCompletion(studyNumber: 3, completedAtUtc: clock.nowUtc()),
        PendingCompletion(studyNumber: 1, completedAtUtc: clock.nowUtc()),
        PendingCompletion(studyNumber: 2, completedAtUtc: clock.nowUtc()),
      ]);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(controller.dispose);

      await controller.loadForUser('uid-order');
      expect(controller.pendingCompletions.map((p) => p.studyNumber), [
        1,
        2,
        3,
      ]);

      connectivity.setOnline(true);
      await Future<void>.delayed(Duration.zero);
      await controller.syncPendingCompletions();

      expect(repo.completeStudyCalls.map((c) => c.studyNumber), [1, 2, 3]);
      expect(repo.maxConcurrentCompletes, 1);
      expect(controller.pendingCompletions, isEmpty);
      expect(repo.members['uid-order']?.completedCount, 3);
    });

    test('permission-denied stops automatic retries, logs without PII, and retries only on manual retryBlockedSync', () async {
      final logs = <String>[];
      final previousDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          logs.add(message);
        }
      };
      addTearDown(() => debugPrint = previousDebugPrint);

      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'private-uid-999',
        completedCount: 1,
        clock: clock,
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: true,
        syncInterval: const Duration(milliseconds: 30),
      );
      addTearDown(controller.dispose);

      await controller.loadForUser('private-uid-999');
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      expect(controller.hasSyncError, isFalse);

      // Connectivity returns, but Firestore rejects with permission-denied.
      repo.completeError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Consent stale or rules rejected',
      );
      connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(repo.completeStudyCalls.length, 1);
      expect(controller.hasSyncError, isTrue);
      expect(controller.pendingCompletions.single.syncBlocked, isTrue);

      // Subsequent automatic triggers (resume, connectivity flaps, periodic timer,
      // direct syncPendingCompletions) must NOT retry the blocked item.
      controller.onAppResumed();
      connectivity.setOnline(false);
      connectivity.setOnline(true);
      await controller.syncPendingCompletions();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(repo.completeStudyCalls.length, 1);

      // Verify safe logging (no uid or invite code).
      final combinedLogs = logs.join('\n');
      expect(combinedLogs, contains('sync_blocked'));
      expect(combinedLogs, contains('permission-denied'));
      expect(combinedLogs, isNot(contains('private-uid-999')));
      expect(combinedLogs, isNot(contains('valid-secret')));

      // Manual retry ("Try again") clears blocked state and succeeds once server allows.
      repo.completeError = null;
      await controller.retryBlockedSync();
      expect(repo.completeStudyCalls.length, 2);
      expect(controller.hasSyncError, isFalse);
      expect(controller.pendingCompletions, isEmpty);
      expect(repo.members['private-uid-999']?.completedCount, 2);
    });

    test('keeps pending completions strictly separated between two uids and clears on deletion', () async {
      final clock = FixedStudyClock(DateTime.utc(2026, 6, 3));
      final repo = FakeMembershipRepository.day3Sample(
        uid: 'uid-alice',
        completedCount: 1,
        clock: clock,
      );
      repo.members['uid-bob'] = MemberProgressRecord(
        uid: 'uid-bob',
        groupId: 'pilot-1',
        joinCode: 'valid-secret',
        priorDoneAt: const [],
        lastDoneAt: null,
        joinedAt: DateTime.utc(2026, 6, 1, 7, 0),
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(repo.dispose);
      addTearDown(connectivity.dispose);

      final controller = StudyProgressController(
        repository: repo,
        clock: clock,
        connectivityMonitor: connectivity,
        scheduleMidnightTimer: false,
        scheduleSyncTimer: false,
      );
      addTearDown(controller.dispose);

      // Alice queues Study 2 offline.
      await controller.loadForUser('uid-alice');
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      expect(controller.completedCount, 2);
      expect(controller.pendingCompletions.map((p) => p.studyNumber), [2]);

      // Alice signs out, Bob signs in -> Bob sees 0 pending and 0 completed.
      await controller.clearForSignOut();
      await controller.loadForUser('uid-bob');
      expect(controller.pendingCompletions, isEmpty);
      expect(controller.completedCount, 0);
      expect(controller.isCompleted(2), isFalse);

      // Bob queues Study 1 offline.
      expect(
        await controller.markStudyDone(1),
        MarkStudyDoneResult.savedOffline,
      );
      expect(controller.pendingCompletions.map((p) => p.studyNumber), [1]);

      // Bob comes online -> only Bob's Study 1 syncs; Alice's Study 2 stays untouched in storage.
      connectivity.setOnline(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(repo.completeStudyCalls.length, 1);
      expect(repo.completeStudyCalls.single.uid, 'uid-bob');
      expect(repo.completeStudyCalls.single.studyNumber, 1);
      expect(repo.members['uid-alice']?.completedCount, 1);

      final store = PendingCompletionStore();
      expect((await store.loadForUid('uid-alice')).map((p) => p.studyNumber), [
        2,
      ]);

      // Re-queue Study 2 for Bob offline, then clear Alice's pending items (account deletion):
      // Alice's storage is wiped while Bob's remains intact.
      connectivity.setOnline(false, emit: false);
      expect(
        await controller.markStudyDone(2),
        MarkStudyDoneResult.savedOffline,
      );
      await controller.clearPendingCompletionsForUser('uid-alice');
      expect(await store.loadForUid('uid-alice'), isEmpty);
      expect((await store.loadForUid('uid-bob')).map((p) => p.studyNumber), [
        2,
      ]);
    });
  });
}
