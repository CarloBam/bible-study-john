import 'package:bible_study/models/auth_consent_controller.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/services/auth_service.dart';
import 'package:bible_study/services/consent_repository.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'study_progress_test.dart';

class FakeAuthService implements AuthService {
  FakeAuthService({
    this.user,
    this.nextOutcome,
    this.requiresRecentLoginHint = false,
    this.nextReauthOutcome = const ReauthSuccess(),
    this.requireReauthOnceOnDelete = false,
    this.deleteError,
  });

  AuthUser? user;
  SignInOutcome? nextOutcome;
  @override
  bool requiresRecentLoginHint;
  ReauthOutcome nextReauthOutcome;
  bool requireReauthOnceOnDelete;
  Object? deleteError;

  int signInCalls = 0;
  int signOutCalls = 0;
  int reauthCalls = 0;
  int deleteCalls = 0;

  @override
  AuthUser? get currentUser => user;

  @override
  Future<SignInOutcome> signInWithGoogle() async {
    signInCalls++;
    final outcome = nextOutcome ?? const SignInCancelled();
    if (outcome is SignInSuccess) {
      user = outcome.user;
    }
    return outcome;
  }

  @override
  Future<ReauthOutcome> reauthenticateWithGoogle() async {
    reauthCalls++;
    if (nextReauthOutcome is ReauthSuccess) {
      requiresRecentLoginHint = false;
    }
    return nextReauthOutcome;
  }

  @override
  Future<void> deleteCurrentUser() async {
    deleteCalls++;
    if (requireReauthOnceOnDelete) {
      requireReauthOnceOnDelete = false;
      throw FirebaseAuthException(
        code: 'requires-recent-login',
        message: 'Requires recent login',
      );
    }
    if (deleteError != null) {
      throw deleteError!;
    }
    user = null;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    user = null;
  }
}

class FakeConsentRepository implements ConsentRepository {
  FakeConsentRepository({
    this.policyVersion = '1.0',
    Map<String, UserConsentRecord>? initialRecords,
    this.throwOnFetchPolicy = false,
    this.throwOnSaveConsent = false,
    this.throwOnDeleteUserData = false,
  }) : records = Map<String, UserConsentRecord>.from(initialRecords ?? {});

  String policyVersion;
  final Map<String, UserConsentRecord> records;
  final List<String> deletedUids = [];
  bool throwOnFetchPolicy;
  bool throwOnSaveConsent;
  bool throwOnDeleteUserData;
  final List<({String uid, String policyVersion})> savedWrites = [];

  @override
  Future<String> fetchCurrentPolicyVersion() async {
    if (throwOnFetchPolicy) {
      throw const PolicyConfigException('Missing config/policy');
    }
    return policyVersion;
  }

  @override
  Future<UserConsentRecord?> fetchUserConsent(String uid) async {
    return records[uid];
  }

  @override
  Future<void> saveUserConsent({
    required String uid,
    required String policyVersion,
  }) async {
    if (throwOnSaveConsent) {
      throw Exception('Firestore write denied');
    }
    savedWrites.add((uid: uid, policyVersion: policyVersion));
    records[uid] = UserConsentRecord(
      policyVersion: policyVersion,
      acceptedAt: DateTime.utc(2026, 6, 3, 10, 0),
    );
  }

  @override
  Future<void> deleteUserData(String uid) async {
    if (throwOnDeleteUserData) {
      throw Exception('Firestore delete failed');
    }
    deletedUids.add(uid);
    records.remove(uid);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AuthConsentController', () {
    test(
      'signed-out flow requires Sign-in -> Consent -> users/{uid} write',
      () async {
        const accountA = AuthUser(
          uid: 'uid-a',
          displayName: 'Test Reader',
          email: 'reader@example.com',
        );
        final auth = FakeAuthService(nextOutcome: const SignInCancelled());
        final repo = FakeConsentRepository(policyVersion: '1.0');
        var clearedCount = 0;

        final controller = AuthConsentController(
          authService: auth,
          consentRepository: repo,
          onAccountCleared: () async => clearedCount++,
        );
        addTearDown(controller.dispose);

        await controller.initialize();
        expect(controller.status, AuthGateStatus.needsSignIn);
        expect(controller.currentPolicyVersion, '1.0');

        // Cancelled Google sign-in stays on sign-in with message and no write.
        await controller.signInWithGoogle();
        expect(controller.status, AuthGateStatus.needsSignIn);
        expect(controller.signInNotice, isNotNull);
        expect(repo.savedWrites, isEmpty);

        // Successful Google sign-in for a new user moves to separate explicit Consent.
        auth.nextOutcome = const SignInSuccess(accountA);
        await controller.signInWithGoogle();
        expect(controller.status, AuthGateStatus.needsConsent);
        expect(controller.currentUser, accountA);
        expect(repo.savedWrites, isEmpty);

        // Accepting consent writes users/{uid} and unlocks Today.
        await controller.acceptConsent();
        expect(controller.status, AuthGateStatus.ready);
        expect(controller.currentUser, accountA);
        expect(repo.savedWrites, [(uid: 'uid-a', policyVersion: '1.0')]);
        expect(clearedCount, 0);
      },
    );

    test('gates access when saving users/{uid} fails after sign-in', () async {
      const accountA = AuthUser(uid: 'uid-a', email: 'reader@example.com');
      final auth = FakeAuthService(nextOutcome: const SignInSuccess(accountA));
      final repo = FakeConsentRepository(
        policyVersion: '1.0',
        throwOnSaveConsent: true,
      );

      final controller = AuthConsentController(
        authService: auth,
        consentRepository: repo,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      await controller.signInWithGoogle();
      expect(controller.status, AuthGateStatus.needsConsent);

      await controller.acceptConsent();
      expect(controller.status, AuthGateStatus.needsConsent);
      expect(controller.errorMessage, isNotNull);
      expect(repo.savedWrites, isEmpty);

      // Once Firestore write succeeds, re-accepting unlocks Today.
      repo.throwOnSaveConsent = false;
      await controller.acceptConsent();
      expect(controller.status, AuthGateStatus.ready);
      expect(repo.savedWrites, [(uid: 'uid-a', policyVersion: '1.0')]);
    });

    test('re-prompts consent when config/policy version changes on launch or resume', () async {
      const accountA = AuthUser(uid: 'uid-a', email: 'reader@example.com');
      final auth = FakeAuthService(user: accountA);
      final repo = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-a': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 1),
          ),
        },
      );

      final controller = AuthConsentController(
        authService: auth,
        consentRepository: repo,
      );
      addTearDown(controller.dispose);

      // Matching version goes straight to ready.
      await controller.initialize();
      expect(controller.status, AuthGateStatus.ready);

      // Policy bumps to 2.0 while backgrounded -> resume re-prompts consent.
      repo.policyVersion = '2.0';
      await controller.recheckPolicyOnResume();
      expect(controller.status, AuthGateStatus.needsConsent);
      expect(controller.isPolicyUpdatePrompt, isTrue);

      // Re-accepting saves 2.0 and restores ready.
      await controller.acceptConsent();
      expect(controller.status, AuthGateStatus.ready);
      expect(repo.savedWrites, [(uid: 'uid-a', policyVersion: '2.0')]);
    });

    test('signOut clears account state and never carries consent to another account', () async {
      const accountA = AuthUser(uid: 'uid-a', email: 'a@example.com');
      const accountB = AuthUser(uid: 'uid-b', email: 'b@example.com');
      final auth = FakeAuthService(user: accountA);
      final repo = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-a': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 1),
          ),
        },
      );
      var clearedCount = 0;

      final controller = AuthConsentController(
        authService: auth,
        consentRepository: repo,
        onAccountCleared: () async => clearedCount++,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.status, AuthGateStatus.ready);

      await controller.signOut();
      expect(clearedCount, 1);
      expect(auth.signOutCalls, 1);
      expect(controller.currentUser, isNull);
      expect(controller.status, AuthGateStatus.needsSignIn);

      // Account B signs in -> must still explicitly consent because Account A's
      // consent is never carried across accounts.
      auth.nextOutcome = const SignInSuccess(accountB);
      await controller.signInWithGoogle();
      expect(controller.status, AuthGateStatus.needsConsent);
      expect(controller.currentUser, accountB);
      expect(repo.records['uid-b'], isNull);

      // Account B explicitly accepts consent -> writes users/uid-b.
      await controller.acceptConsent();
      expect(controller.status, AuthGateStatus.ready);
      expect(controller.currentUser, accountB);
      expect(repo.records['uid-b']?.policyVersion, '1.0');
    });

    test(
      'enforces account isolation if signed-in uid changed unexpectedly',
      () async {
        SharedPreferences.setMockInitialValues({
          AuthConsentController.lastSignedInUidKey: 'uid-a',
        });
        const accountB = AuthUser(uid: 'uid-b', email: 'b@example.com');
        final auth = FakeAuthService(user: accountB);
        final repo = FakeConsentRepository(policyVersion: '1.0');
        var clearedCount = 0;

        final controller = AuthConsentController(
          authService: auth,
          consentRepository: repo,
          onAccountCleared: () async => clearedCount++,
        );
        addTearDown(controller.dispose);

        await controller.initialize();
        expect(clearedCount, 1);
        expect(controller.status, AuthGateStatus.needsConsent);
      },
    );

    test('deleteAccount deletes Firestore docs and Auth user, clears local state, and returns to sign-in flow', () async {
      const accountA = AuthUser(uid: 'uid-a', email: 'a@example.com');
      final auth = FakeAuthService(
        user: accountA,
        nextOutcome: const SignInSuccess(accountA),
      );
      final repo = FakeConsentRepository(
        policyVersion: '2.0',
        // Even with stale consent (1.0 vs 2.0), owner deletion works.
        initialRecords: {
          'uid-a': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 1),
          ),
        },
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: true);
      addTearDown(connectivity.dispose);
      var clearedCount = 0;
      String? deletedUidCallback;

      final controller = AuthConsentController(
        authService: auth,
        consentRepository: repo,
        connectivityMonitor: connectivity,
        onAccountDeleted: (uid) async => deletedUidCallback = uid,
        onAccountCleared: () async => clearedCount++,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.status, AuthGateStatus.needsConsent);

      final ok = await controller.deleteAccount();
      expect(ok, isTrue);
      expect(repo.deletedUids, ['uid-a']);
      expect(auth.deleteCalls, 1);
      expect(auth.signOutCalls, 1);
      expect(deletedUidCallback, 'uid-a');
      expect(clearedCount, 1);
      expect(controller.currentUser, isNull);
      expect(controller.status, AuthGateStatus.needsSignIn);
      expect(
        controller.accountDeletedNotice,
        AuthConsentController.deletedConfirmationMessage,
      );

      // Rejoining later is never blocked.
      await controller.signInWithGoogle();
      expect(controller.status, AuthGateStatus.needsConsent);
      await controller.acceptConsent();
      expect(controller.status, AuthGateStatus.ready);
      expect(controller.accountDeletedNotice, isNull);
    });

    test('deleteAccount re-authenticates with Google once on requires-recent-login and succeeds', () async {
      const accountA = AuthUser(uid: 'uid-a', email: 'a@example.com');
      final auth = FakeAuthService(
        user: accountA,
        requireReauthOnceOnDelete: true,
        nextReauthOutcome: const ReauthSuccess(),
      );
      final repo = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-a': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 1),
          ),
        },
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: true);
      addTearDown(connectivity.dispose);

      final controller = AuthConsentController(
        authService: auth,
        consentRepository: repo,
        connectivityMonitor: connectivity,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.status, AuthGateStatus.ready);

      final ok = await controller.deleteAccount();
      expect(ok, isTrue);
      expect(repo.deletedUids, ['uid-a']);
      expect(auth.reauthCalls, 1);
      expect(auth.deleteCalls, 2);
      expect(auth.signOutCalls, 1);
      expect(controller.currentUser, isNull);
      expect(controller.status, AuthGateStatus.needsSignIn);
      expect(
        controller.accountDeletedNotice,
        AuthConsentController.deletedConfirmationMessage,
      );
    });

    test('deleteAccount avoids partial deletion when offline or when pre-reauth is cancelled, and never locks user out', () async {
      const accountA = AuthUser(uid: 'uid-a', email: 'a@example.com');
      final auth = FakeAuthService(
        user: accountA,
        requiresRecentLoginHint: true,
        nextReauthOutcome: const ReauthCancelled(),
      );
      final repo = FakeConsentRepository(
        policyVersion: '1.0',
        initialRecords: {
          'uid-a': UserConsentRecord(
            policyVersion: '1.0',
            acceptedAt: DateTime.utc(2026, 6, 1),
          ),
        },
      );
      final connectivity = FakeConnectivityMonitor(initialOnline: false);
      addTearDown(connectivity.dispose);

      final controller = AuthConsentController(
        authService: auth,
        consentRepository: repo,
        connectivityMonitor: connectivity,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.status, AuthGateStatus.ready);

      // 1. Offline -> fails immediately without touching Firestore or Auth.
      expect(await controller.deleteAccount(), isFalse);
      expect(controller.errorMessage, contains('offline'));
      expect(repo.deletedUids, isEmpty);
      expect(auth.deleteCalls, 0);
      expect(controller.status, AuthGateStatus.ready);
      expect(controller.currentUser, accountA);

      // 2. Online, stale session, user cancels Google re-auth -> nothing deleted.
      connectivity.setOnline(true, emit: false);
      expect(await controller.deleteAccount(), isFalse);
      expect(controller.errorMessage, contains('Nothing was deleted'));
      expect(auth.reauthCalls, 1);
      expect(repo.deletedUids, isEmpty);
      expect(auth.deleteCalls, 0);
      expect(controller.status, AuthGateStatus.ready);
      expect(controller.currentUser, accountA);

      // 3. Re-auth succeeds, Firestore delete fails -> user stays signed in with error.
      auth.nextReauthOutcome = const ReauthSuccess();
      repo.throwOnDeleteUserData = true;
      expect(await controller.deleteAccount(), isFalse);
      expect(controller.errorMessage, isNotNull);
      expect(auth.deleteCalls, 0);
      expect(controller.status, AuthGateStatus.ready);
      expect(controller.currentUser, accountA);

      // 4. Retry after Firestore recovers -> completes cleanly.
      repo.throwOnDeleteUserData = false;
      expect(await controller.deleteAccount(), isTrue);
      expect(repo.deletedUids, ['uid-a']);
      expect(auth.deleteCalls, 1);
      expect(controller.status, AuthGateStatus.needsSignIn);
    });
  });
}
