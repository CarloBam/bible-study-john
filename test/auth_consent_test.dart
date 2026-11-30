import 'package:bible_study/models/auth_consent_controller.dart';
import 'package:bible_study/models/auth_models.dart';
import 'package:bible_study/services/auth_service.dart';
import 'package:bible_study/services/consent_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAuthService implements AuthService {
  FakeAuthService({this.user, this.nextOutcome});

  AuthUser? user;
  SignInOutcome? nextOutcome;
  int signInCalls = 0;
  int signOutCalls = 0;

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
  Future<void> signOut() async {
    signOutCalls++;
    user = null;
  }
}

class FakeConsentRepository implements ConsentRepository {
  FakeConsentRepository({
    this.policyVersion = '1.0',
    Map<String, UserConsentRecord>? initialRecords,
    Set<String>? initialDeletions,
    this.throwOnFetchPolicy = false,
    this.throwOnSaveConsent = false,
    this.throwOnCreateDeletion = false,
  }) : records = Map<String, UserConsentRecord>.from(initialRecords ?? {}),
       deletions = Set<String>.from(initialDeletions ?? {});

  String policyVersion;
  final Map<String, UserConsentRecord> records;
  final Set<String> deletions;
  bool throwOnFetchPolicy;
  bool throwOnSaveConsent;
  bool throwOnCreateDeletion;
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
  Future<bool> hasDeletionRequest(String uid) async => deletions.contains(uid);

  @override
  Future<void> createDeletionRequest(String uid) async {
    if (throwOnCreateDeletion) {
      throw Exception('Deletion write failed');
    }
    deletions.add(uid);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AuthConsentController', () {
    test(
      'signed-out flow requires Consent -> Sign-in -> users/{uid} write',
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
        expect(controller.status, AuthGateStatus.needsConsent);
        expect(controller.currentPolicyVersion, '1.0');

        // Accept consent while signed out -> moves to Google sign-in.
        await controller.acceptConsent();
        expect(controller.status, AuthGateStatus.needsSignIn);
        expect(repo.savedWrites, isEmpty);

        // Cancelled Google sign-in stays on sign-in with message and no write.
        await controller.signInWithGoogle();
        expect(controller.status, AuthGateStatus.needsSignIn);
        expect(controller.signInNotice, isNotNull);
        expect(repo.savedWrites, isEmpty);

        // Successful Google sign-in writes users/{uid} and unlocks Today.
        auth.nextOutcome = const SignInSuccess(accountA);
        await controller.signInWithGoogle();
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
      await controller.acceptConsent();
      await controller.signInWithGoogle();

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
      expect(controller.status, AuthGateStatus.needsConsent);

      // Attempting sign-in without fresh consent stays blocked at needsConsent.
      auth.nextOutcome = const SignInSuccess(accountB);
      await controller.signInWithGoogle();
      expect(controller.status, AuthGateStatus.needsConsent);
      expect(auth.signInCalls, 0);

      // Account B explicitly accepts consent and signs in -> writes users/uid-b.
      await controller.acceptConsent();
      expect(controller.status, AuthGateStatus.needsSignIn);
      await controller.signInWithGoogle();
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

    test('requestAccountDeletion creates deletions/{uid}, clears account, signs out, and freezes future logins', () async {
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
      var clearedCount = 0;

      final controller = AuthConsentController(
        authService: auth,
        consentRepository: repo,
        onAccountCleared: () async => clearedCount++,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.status, AuthGateStatus.needsConsent);

      final ok = await controller.requestAccountDeletion();
      expect(ok, isTrue);
      expect(repo.deletions.contains('uid-a'), isTrue);
      expect(clearedCount, 1);
      expect(auth.signOutCalls, 1);
      expect(controller.currentUser, isNull);
      expect(controller.status, AuthGateStatus.deletionPending);
      expect(controller.isDeletionReceipt, isTrue);

      // Dismiss receipt -> Consent screen.
      controller.returnToConsent();
      expect(controller.status, AuthGateStatus.needsConsent);

      // Signing back in with same pending-deletion account stays frozen.
      await controller.acceptConsent();
      await controller.signInWithGoogle();
      expect(controller.status, AuthGateStatus.deletionPending);
      expect(controller.isDeletionReceipt, isFalse);
    });

    test('requestAccountDeletion creates deletions/{uid}, clears account, signs out, and freezes future logins', () async {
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
      var clearedCount = 0;

      final controller = AuthConsentController(
        authService: auth,
        consentRepository: repo,
        onAccountCleared: () async => clearedCount++,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.status, AuthGateStatus.needsConsent);

      final ok = await controller.requestAccountDeletion();
      expect(ok, isTrue);
      expect(repo.deletions.contains('uid-a'), isTrue);
      expect(clearedCount, 1);
      expect(auth.signOutCalls, 1);
      expect(controller.currentUser, isNull);
      expect(controller.status, AuthGateStatus.deletionPending);
      expect(controller.isDeletionReceipt, isTrue);

      // Dismiss receipt -> Consent screen.
      controller.returnToConsent();
      expect(controller.status, AuthGateStatus.needsConsent);

      // Signing back in with same pending-deletion account stays frozen.
      await controller.acceptConsent();
      await controller.signInWithGoogle();
      expect(controller.status, AuthGateStatus.deletionPending);
      expect(controller.isDeletionReceipt, isFalse);
    });
  });
}
