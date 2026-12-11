import 'dart:async';

import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/study_progress.dart';

/// Outcome of a transactional study completion write.
enum CompleteStudyResult { completed, alreadyCompleted }

/// Data access boundary for `members/{uid}`, `groups/{gid}`, and
/// `groups/{gid}/daily/{capeTownDayKey}` (M4–M5).
abstract interface class MembershipRepository {
  Future<MemberProgressRecord?> fetchMember(String uid);

  Stream<MemberProgressRecord?> watchMember(String uid);

  Future<GroupMetadata?> fetchGroup(String groupId);

  /// Listens to today's aggregate group counter (`groups/{gid}/daily/{dayKey}`).
  ///
  /// Emits `DailyGroupCountState.available(0)` ONLY when the document is
  /// confirmed missing from the server, and `DailyGroupCountState.unavailable()`
  /// on offline cache misses or permission/network errors.
  Stream<DailyGroupCountState> watchDailyCount({
    required String groupId,
    required String capeTownDayKey,
  });

  Future<void> joinGroup({
    required String uid,
    required String groupId,
    required String joinCode,
  });

  /// Deletes the signed-in member's `members/{uid}` document so they can join
  /// a different group with a new invite code.
  Future<void> leaveGroup(String uid);

  /// Saves completion of [studyNumber] (1..25) once inside a transaction,
  /// appending the previous trusted `lastDoneAt` to `priorDoneAt`, writing
  /// `FieldValue.serverTimestamp()` to `lastDoneAt`, and (when
  /// [incrementDailyCount] is `true`) incrementing
  /// `groups/{gid}/daily/{capeTownDayKey}` by 1 only on the member's first
  /// confirmed completion on [capeTownDayKey].
  Future<CompleteStudyResult> completeStudy({
    required String uid,
    required int studyNumber,
    required String capeTownDayKey,
    bool incrementDailyCount = true,
  });
}

/// Firestore implementation of [MembershipRepository].
class FirestoreMembershipRepository implements MembershipRepository {
  FirestoreMembershipRepository({
    FirebaseFirestore? firestore,
    math.Random? random,
    Future<void> Function(Duration)? delay,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _random = random ?? math.Random(),
       _delay = delay ?? Future<void>.delayed;

  static const int maxContentionRetries = 4;
  static const int minContentionJitterMs = 100;
  static const int maxContentionJitterMs = 800;

  static const String membersCollection = 'members';
  static const String groupsCollection = 'groups';
  static const String dailySubcollection = 'daily';

  static const String groupIdField = 'groupId';
  static const String joinCodeField = 'joinCode';
  static const String priorDoneAtField = 'priorDoneAt';
  static const String lastDoneAtField = 'lastDoneAt';
  static const String joinedAtField = 'joinedAt';

  static const String groupNameField = 'name';
  static const String startsAtField = 'startsAt';
  static const String closesAtField = 'closesAt';
  static const String enabledField = 'enabled';
  static const String allDaysOpenField = 'allDaysOpen';
  static const String countField = 'count';

  final FirebaseFirestore _firestore;
  final math.Random _random;
  final Future<void> Function(Duration) _delay;

  @override
  Future<MemberProgressRecord?> fetchMember(String uid) async {
    final snapshot = await _firestore
        .collection(membersCollection)
        .doc(uid)
        .get();
    if (!snapshot.exists) {
      return null;
    }
    return _parseMember(uid, snapshot.data());
  }

  @override
  Stream<MemberProgressRecord?> watchMember(String uid) {
    return _firestore.collection(membersCollection).doc(uid).snapshots().map((
      snapshot,
    ) {
      if (!snapshot.exists) {
        return null;
      }
      return _parseMember(uid, snapshot.data());
    });
  }

  @override
  Future<GroupMetadata?> fetchGroup(String groupId) async {
    final snapshot = await _firestore
        .collection(groupsCollection)
        .doc(groupId)
        .get();
    if (!snapshot.exists) {
      return null;
    }
    return parseGroup(groupId, snapshot.data());
  }

  /// Parses a `groups/{gid}` document map into [GroupMetadata].
  static GroupMetadata? parseGroup(String groupId, Map<String, dynamic>? data) {
    if (data == null) {
      return null;
    }
    final startsAt = _parseTimestamp(data[startsAtField]);
    final closesAt = _parseTimestamp(data[closesAtField]);
    if (startsAt == null || closesAt == null) {
      throw const FormatException(
        'Group document is missing startsAt or closesAt timestamps.',
      );
    }

    final rawName = data[groupNameField]?.toString().trim();
    final enabled = data[enabledField] is bool
        ? data[enabledField] as bool
        : true;
    final allDaysOpen = data[allDaysOpenField] is bool
        ? data[allDaysOpenField] as bool
        : false;

    return GroupMetadata(
      id: groupId,
      name: (rawName != null && rawName.isNotEmpty) ? rawName : null,
      startsAt: startsAt,
      closesAt: closesAt,
      enabled: enabled,
      allDaysOpen: allDaysOpen,
    );
  }

  @override
  Stream<DailyGroupCountState> watchDailyCount({
    required String groupId,
    required String capeTownDayKey,
  }) {
    final docRef = _firestore
        .collection(groupsCollection)
        .doc(groupId)
        .collection(dailySubcollection)
        .doc(capeTownDayKey);
    return docRef
        .snapshots(includeMetadataChanges: true)
        .transform(
          StreamTransformer<
            DocumentSnapshot<Map<String, dynamic>>,
            DailyGroupCountState
          >.fromHandlers(
            handleData: (snapshot, sink) {
              if (!snapshot.exists) {
                // Show 0 only when the server confirms the document is missing.
                // Offline cache misses surface as unavailable instead of 0.
                if (snapshot.metadata.isFromCache) {
                  sink.add(const DailyGroupCountState.unavailable());
                } else {
                  sink.add(const DailyGroupCountState.available(0));
                }
                return;
              }
              final rawCount = snapshot.data()?[countField];
              if (rawCount is int && rawCount >= 0) {
                sink.add(DailyGroupCountState.available(rawCount));
              } else {
                sink.add(const DailyGroupCountState.unavailable());
              }
            },
            handleError: (error, stackTrace, sink) {
              sink.add(const DailyGroupCountState.unavailable());
            },
          ),
        );
  }

  @override
  Future<void> joinGroup({
    required String uid,
    required String groupId,
    required String joinCode,
  }) async {
    await _firestore.collection(membersCollection).doc(uid).set({
      groupIdField: groupId,
      joinCodeField: joinCode,
      priorDoneAtField: <Timestamp>[],
      lastDoneAtField: null,
      joinedAtField: FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> leaveGroup(String uid) async {
    await _firestore.collection(membersCollection).doc(uid).delete();
  }

  static bool isContentionFirebaseError(FirebaseException error) {
    final code = error.code.toLowerCase();
    return code == 'aborted' || code == 'failed-precondition';
  }

  /// Runs [attempt] with bounded jittered retries on Firestore transaction
  /// contention (`aborted` or `failed-precondition`).
  ///
  /// When [incrementDailyCount] is `true` and all [maxRetries] outer retries
  /// still fail with contention on the hot daily counter document, falls back
  /// once to `attempt(incrementDailyCount: false)` so the member's completion
  /// is still saved cleanly without error.
  static Future<CompleteStudyResult> runWithContentionRetry({
    required bool incrementDailyCount,
    required Future<CompleteStudyResult> Function({
      required bool incrementDailyCount,
    })
    attempt,
    int maxRetries = maxContentionRetries,
    math.Random? random,
    Future<void> Function(Duration)? delay,
  }) async {
    final rng = random ?? math.Random();
    final wait = delay ?? Future<void>.delayed;
    final spanMs = maxContentionJitterMs - minContentionJitterMs + 1;

    for (var retry = 0; retry <= maxRetries; retry++) {
      try {
        return await attempt(incrementDailyCount: incrementDailyCount);
      } on FirebaseException catch (e) {
        if (!isContentionFirebaseError(e)) {
          rethrow;
        }
        if (retry < maxRetries) {
          final jitterMs = minContentionJitterMs + rng.nextInt(spanMs);
          debugPrint(
            '[completeStudy] contention_retry=${retry + 1}/$maxRetries '
            'code=${e.code} waitMs=$jitterMs',
          );
          await wait(Duration(milliseconds: jitterMs));
          continue;
        }
        if (incrementDailyCount) {
          debugPrint(
            '[completeStudy] contention_fallback=member_only code=${e.code}',
          );
          return await attempt(incrementDailyCount: false);
        }
        rethrow;
      }
    }
    throw StateError('Unreachable');
  }

  @override
  Future<CompleteStudyResult> completeStudy({
    required String uid,
    required int studyNumber,
    required String capeTownDayKey,
    bool incrementDailyCount = true,
  }) async {
    try {
      final result = await runWithContentionRetry(
        incrementDailyCount: incrementDailyCount,
        random: _random,
        delay: _delay,
        attempt: ({required bool incrementDailyCount}) =>
            _runCompletionTransaction(
              uid: uid,
              studyNumber: studyNumber,
              capeTownDayKey: capeTownDayKey,
              incrementDailyCount: incrementDailyCount,
            ),
      );
      debugPrint(
        '[completeStudy] study=$studyNumber dayKey=$capeTownDayKey '
        'result=${result.name}',
      );
      return result;
    } on FirebaseException catch (e) {
      debugPrint(
        '[completeStudy] study=$studyNumber dayKey=$capeTownDayKey '
        'path=exception type=${e.runtimeType} code=${e.code} '
        'message=${e.message}',
      );
      rethrow;
    } catch (e) {
      debugPrint(
        '[completeStudy] study=$studyNumber dayKey=$capeTownDayKey '
        'path=exception type=${e.runtimeType} message=$e',
      );
      rethrow;
    }
  }

  Future<CompleteStudyResult> _runCompletionTransaction({
    required String uid,
    required int studyNumber,
    required String capeTownDayKey,
    required bool incrementDailyCount,
  }) async {
    final memberRef = _firestore.collection(membersCollection).doc(uid);
    return _firestore.runTransaction<CompleteStudyResult>((transaction) async {
      final snapshot = await transaction.get(memberRef);
      if (!snapshot.exists) {
        throw StateError('Member document does not exist.');
      }

      final data = snapshot.data();
      if (data == null) {
        throw StateError('Member document is empty.');
      }

      final groupId = data[groupIdField]?.toString().trim();
      if (groupId == null || groupId.isEmpty) {
        throw StateError('Member document is missing groupId.');
      }

      final rawPrior = data[priorDoneAtField];
      final priorTimestamps = <Timestamp>[
        if (rawPrior is List)
          for (final item in rawPrior)
            if (item is Timestamp) item,
      ];
      final lastTimestamp = data[lastDoneAtField] is Timestamp
          ? data[lastDoneAtField] as Timestamp
          : null;

      final currentCompleted =
          priorTimestamps.length + (lastTimestamp == null ? 0 : 1);

      if (currentCompleted >= studyNumber) {
        return CompleteStudyResult.alreadyCompleted;
      }
      if (currentCompleted != studyNumber - 1) {
        throw StateError(
          'Expected study ${currentCompleted + 1}, received $studyNumber.',
        );
      }

      final isFirstCompletionToday =
          lastTimestamp == null ||
          formatCapeTownDayKey(toCapeTownDate(lastTimestamp.toDate())) !=
              capeTownDayKey;
      final shouldIncrementDaily =
          incrementDailyCount && isFirstCompletionToday;

      DocumentReference<Map<String, dynamic>>? dailyRef;
      DocumentSnapshot<Map<String, dynamic>>? dailySnapshot;
      if (shouldIncrementDaily) {
        dailyRef = _firestore
            .collection(groupsCollection)
            .doc(groupId)
            .collection(dailySubcollection)
            .doc(capeTownDayKey);
        // Firestore requires all transaction reads before any writes.
        dailySnapshot = await transaction.get(dailyRef);
      }

      final nextPrior = <Timestamp>[...priorTimestamps, ?lastTimestamp];

      final updatePayload = <String, Object?>{
        groupIdField: data[groupIdField],
        joinCodeField: data[joinCodeField],
        priorDoneAtField: nextPrior,
        lastDoneAtField: FieldValue.serverTimestamp(),
        if (data.containsKey(joinedAtField) && data[joinedAtField] is Timestamp)
          joinedAtField: data[joinedAtField],
      };
      transaction.update(memberRef, updatePayload);

      if (shouldIncrementDaily && dailyRef != null && dailySnapshot != null) {
        if (!dailySnapshot.exists) {
          transaction.set(dailyRef, {countField: 1});
        } else {
          final rawCount = dailySnapshot.data()?[countField];
          if (rawCount is! int || rawCount < 0) {
            throw StateError('Daily counter document has an invalid count.');
          }
          transaction.update(dailyRef, {countField: rawCount + 1});
        }
      }

      return CompleteStudyResult.completed;
    });
  }

  static MemberProgressRecord? _parseMember(
    String uid,
    Map<String, dynamic>? data,
  ) {
    if (data == null) {
      return null;
    }
    final groupId = data[groupIdField]?.toString().trim();
    final joinCode = data[joinCodeField]?.toString().trim() ?? '';
    if (groupId == null || groupId.isEmpty) {
      return null;
    }

    final rawPrior = data[priorDoneAtField];
    final priorDoneAt = <DateTime>[
      if (rawPrior is List)
        for (final item in rawPrior)
          if (_parseTimestamp(item) case final DateTime dt) dt,
    ];
    final lastDoneAt = _parseTimestamp(data[lastDoneAtField]);
    final joinedAt = _parseTimestamp(data[joinedAtField]);

    return MemberProgressRecord(
      uid: uid,
      groupId: groupId,
      joinCode: joinCode,
      priorDoneAt: List<DateTime>.unmodifiable(priorDoneAt),
      lastDoneAt: lastDoneAt,
      joinedAt: joinedAt,
    );
  }

  static DateTime? _parseTimestamp(Object? value) {
    return switch (value) {
      Timestamp ts => ts.toDate().toUtc(),
      DateTime dt => dt.toUtc(),
      _ => null,
    };
  }
}
