import 'dart:async';

import 'package:bible_study/models/study_progress.dart';
import 'package:bible_study/services/membership_repository.dart';
import 'package:flutter_test/flutter_test.dart';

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
    StudyClock? serverClock,
  }) : groups = Map<String, GroupMetadata>.from(groups ?? {}),
       invites = Map<String, FakeInvite>.from(invites ?? {}),
       members = Map<String, MemberProgressRecord>.from(members ?? {}),
       serverClock = serverClock ?? FixedStudyClock(DateTime.utc(2026, 6, 3));

  final Map<String, GroupMetadata> groups;
  final Map<String, FakeInvite> invites;
  final Map<String, MemberProgressRecord> members;
  final StudyClock serverClock;
  final Map<String, StreamController<MemberProgressRecord?>> _controllers = {};

  bool failOnComplete = false;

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
      name: "St Luke's Pilot",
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

  @override
  Future<void> joinGroup({
    required String uid,
    required String groupId,
    required String joinCode,
  }) async {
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
    );
    members[uid] = record;
    _controllers[uid]?.add(record);
  }

  @override
  Future<CompleteStudyResult> completeStudy({
    required String uid,
    required int studyNumber,
  }) async {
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

    final unlockInstant = group.startsAt.add(Duration(days: studyNumber - 1));
    if (now.isBefore(unlockInstant) || !now.isBefore(group.closesAt)) {
      throw StateError('not-unlocked-or-closed');
    }

    final nextPrior = <DateTime>[...existing.priorDoneAt, ?existing.lastDoneAt];
    final updated = MemberProgressRecord(
      uid: uid,
      groupId: existing.groupId,
      joinCode: existing.joinCode,
      priorDoneAt: List<DateTime>.unmodifiable(nextPrior),
      lastDoneAt: now,
    );
    members[uid] = updated;
    _controllers[uid]?.add(updated);
    return CompleteStudyResult.completed;
  }

  Future<void> dispose() async {
    for (final c in _controllers.values) {
      await c.close();
    }
  }
}

void main() {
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

    test(
      'second missed date in the same Monday-Sunday week breaks the streak',
      () {
        // Mon Jun 1 (done), Tue Jun 2 (done), Wed Jun 3 (miss 1 -> bridges),
        // Thu Jun 4 (miss 2 -> breaks!), Fri Jun 5 (done). Today = Fri Jun 5.
        final calc = calculateCapeTownStreak(
          completionInstants: [
            sast(2026, 6, 1),
            sast(2026, 6, 2),
            sast(2026, 6, 5),
          ],
          todayCapeTown: DateTime.utc(2026, 6, 5),
        );
        expect(calc.currentStreak, 1);
        expect(calc.completedToday, isTrue);
      },
    );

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

      // Valid join on Day 3 starts at 0 completions (priorDoneAt: [], lastDoneAt: null).
      expect(
        await controller.joinGroupWithCode('pilot-1.valid-secret'),
        isTrue,
      );
      expect(controller.status, MembershipLoadStatus.ready);
      expect(controller.groupCalendarDay, 3);
      expect(controller.completedCount, 0);
      expect(controller.nextStudyNumber, 1);

      // Cannot skip ahead to Day 2 or locked Day 4.
      expect(await controller.markStudyDone(2), MarkStudyDoneResult.notAllowed);
      expect(await controller.markStudyDone(4), MarkStudyDoneResult.notAllowed);

      // Late join sequential catch-up: Days 1, 2, 3 all on Day 3.
      expect(await controller.markStudyDone(1), MarkStudyDoneResult.completed);
      expect(await controller.markStudyDone(2), MarkStudyDoneResult.completed);
      expect(await controller.markStudyDone(3), MarkStudyDoneResult.completed);
      expect(controller.completedCount, 3);
      expect(controller.streak.currentStreak, 1); // 1 distinct Cape Town date!
      expect(controller.journeyState, StudyJourneyState.caughtUp);

      // Repeat completion returns alreadyCompleted without adding a 4th timestamp.
      expect(
        await controller.markStudyDone(3),
        MarkStudyDoneResult.alreadyCompleted,
      );
      expect(controller.completedCount, 3);

      // Midnight rollover to Day 4 unlocks Study 4!
      clock.setDate(DateTime.utc(2026, 6, 4));
      controller.refreshForCurrentDate();
      expect(controller.groupCalendarDay, 4);
      expect(controller.nextStudyNumber, 4);
      expect(controller.journeyState, StudyJourneyState.active);
      expect(await controller.markStudyDone(4), MarkStudyDoneResult.completed);
      expect(controller.completedCount, 4);
      expect(controller.streak.currentStreak, 2);
    });
  });
}
