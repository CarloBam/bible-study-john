import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/auth_models.dart';

/// Thrown when `config/policy` cannot be read or is missing a policy version.
class PolicyConfigException implements Exception {
  const PolicyConfigException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads the active policy version (`config/policy`), reads/writes each
/// user's private consent record (`users/{uid}`), and deletes all
/// user-specific Firestore documents during immediate account deletion.
abstract interface class ConsentRepository {
  Future<String> fetchCurrentPolicyVersion();

  Future<UserConsentRecord?> fetchUserConsent(String uid);

  Future<void> saveUserConsent({
    required String uid,
    required String policyVersion,
  });

  /// Deletes every Firestore document owned by [uid] (`members/{uid}`,
  /// `users/{uid}`, and any legacy `deletions/{uid}`).
  Future<void> deleteUserData(String uid);
}

/// Firestore implementation backed by `config/policy`, `users/{uid}`,
/// `members/{uid}`, and legacy `deletions/{uid}`.
class FirestoreConsentRepository implements ConsentRepository {
  FirestoreConsentRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  static const String configCollection = 'config';
  static const String policyDocumentId = 'policy';
  static const String usersCollection = 'users';
  static const String membersCollection = 'members';
  static const String deletionsCollection = 'deletions';

  static const String policyVersionField = 'policyVersion';
  static const String acceptedAtField = 'acceptedAt';

  final FirebaseFirestore _firestore;

  @override
  Future<String> fetchCurrentPolicyVersion() async {
    final snapshot = await _firestore
        .collection(configCollection)
        .doc(policyDocumentId)
        .get();
    if (!snapshot.exists) {
      throw const PolicyConfigException(
        'The policy document (config/policy) was not found.',
      );
    }

    final data = snapshot.data();
    final rawVersion = (data?[policyVersionField] ?? data?['version'])
        ?.toString()
        .trim();
    if (rawVersion == null || rawVersion.isEmpty) {
      throw const PolicyConfigException(
        'The policy document (config/policy) is missing a policyVersion value.',
      );
    }
    return rawVersion;
  }

  @override
  Future<UserConsentRecord?> fetchUserConsent(String uid) async {
    final snapshot = await _firestore
        .collection(usersCollection)
        .doc(uid)
        .get();
    if (!snapshot.exists) {
      return null;
    }

    final data = snapshot.data();
    if (data == null) {
      return null;
    }

    final version = data[policyVersionField]?.toString().trim();
    if (version == null || version.isEmpty) {
      return null;
    }

    final rawAcceptedAt = data[acceptedAtField];
    final DateTime? acceptedAt = switch (rawAcceptedAt) {
      Timestamp ts => ts.toDate(),
      DateTime dt => dt,
      _ => null,
    };

    return UserConsentRecord(policyVersion: version, acceptedAt: acceptedAt);
  }

  @override
  Future<void> saveUserConsent({
    required String uid,
    required String policyVersion,
  }) async {
    await _firestore.collection(usersCollection).doc(uid).set({
      policyVersionField: policyVersion,
      acceptedAtField: FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteUserData(String uid) async {
    final batch = _firestore.batch()
      ..delete(_firestore.collection(membersCollection).doc(uid))
      ..delete(_firestore.collection(usersCollection).doc(uid))
      ..delete(_firestore.collection(deletionsCollection).doc(uid));
    await batch.commit().timeout(const Duration(seconds: 15));
  }
}
