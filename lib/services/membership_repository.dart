import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/study_progress.dart';

/// Outcome of a transactional study completion write.
enum CompleteStudyResult { completed, alreadyCompleted }

/// Data access boundary for `members/{uid}` and `groups/{gid}` (M4).
abstract interface class MembershipRepository {
  Future<MemberProgressRecord?> fetchMember(String uid);

  Stream<MemberProgressRecord?> watchMember(String uid);

  Future<GroupMetadata?> fetchGroup(String groupId);

  Future<void> joinGroup({
    required String uid,
    required String groupId,
    required String joinCode,
  });

  /// Saves completion of [studyNumber] (1..25) once inside a transaction,
  /// appending the previous trusted `lastDoneAt` to `priorDoneAt` and writing
  /// `FieldValue.serverTimestamp()` to `lastDoneAt`.
  Future<CompleteStudyResult> completeStudy({
    required String uid,
    required int studyNumber,
  });
}

/// Firestore implementation of [MembershipRepository].
class FirestoreMembershipRepository implements MembershipRepository {
  FirestoreMembershipRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  static const String membersCollection = 'members';
  static const String groupsCollection = 'groups';

  static const String groupIdField = 'groupId';
  static const String joinCodeField = 'joinCode';
  static const String priorDoneAtField = 'priorDoneAt';
  static const String lastDoneAtField = 'lastDoneAt';

  static const String groupNameField = 'name';
  static const String startsAtField = 'startsAt';
  static const String closesAtField = 'closesAt';
  static const String enabledField = 'enabled';

  final FirebaseFirestore _firestore;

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
    final data = snapshot.data();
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

    return GroupMetadata(
      id: groupId,
      name: (rawName != null && rawName.isNotEmpty) ? rawName : null,
      startsAt: startsAt,
      closesAt: closesAt,
      enabled: enabled,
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
    });
  }

  @override
  Future<CompleteStudyResult> completeStudy({
    required String uid,
    required int studyNumber,
  }) {
    final docRef = _firestore.collection(membersCollection).doc(uid);
    return _firestore.runTransaction<CompleteStudyResult>((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) {
        throw StateError('Member document does not exist.');
      }

      final data = snapshot.data();
      if (data == null) {
        throw StateError('Member document is empty.');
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

      final nextPrior = <Timestamp>[...priorTimestamps, ?lastTimestamp];

      transaction.update(docRef, {
        groupIdField: data[groupIdField],
        joinCodeField: data[joinCodeField],
        priorDoneAtField: nextPrior,
        lastDoneAtField: FieldValue.serverTimestamp(),
      });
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

    return MemberProgressRecord(
      uid: uid,
      groupId: groupId,
      joinCode: joinCode,
      priorDoneAt: List<DateTime>.unmodifiable(priorDoneAt),
      lastDoneAt: lastDoneAt,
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
