import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_service.dart';
import '../services/connectivity_monitor.dart';
import '../services/consent_repository.dart';
import 'auth_models.dart';

/// Manages the Consent -> Google sign-in -> Membership/Today launch gate,
/// policy version verification on launch and resume, immediate in-app account
/// deletion, and strict per-account isolation.
class AuthConsentController extends ChangeNotifier {
  AuthConsentController({
    required this.authService,
    required this.consentRepository,
    this.onAccountCleared,
    this.onAccountDeleted,
    ConnectivityMonitor? connectivityMonitor,
    Future<SharedPreferences> Function()? preferencesLoader,
  }) : connectivityMonitor = connectivityMonitor ?? ConnectivityPlusMonitor(),
       _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const String lastSignedInUidKey = 'last_signed_in_uid';
  static const String deletedConfirmationMessage =
      'Your account and data have been deleted.';

  final AuthService authService;
  final ConsentRepository consentRepository;
  final ConnectivityMonitor connectivityMonitor;
  final Future<void> Function()? onAccountCleared;
  final Future<void> Function(String uid)? onAccountDeleted;
  final Future<SharedPreferences> Function() _preferencesLoader;

  SharedPreferences? _prefs;

  AuthGateStatus _status = AuthGateStatus.loading;
  AuthUser? _currentUser;
  String? _currentPolicyVersion;
  String? _storedPolicyVersion;
  String? _pendingConsentVersion;
  bool _isBusy = false;
  String? _errorMessage;
  String? _signInNotice;
  String? _accountDeletedNotice;

  AuthGateStatus get status => _status;
  AuthUser? get currentUser => _currentUser;
  String? get currentPolicyVersion => _currentPolicyVersion;
  String? get storedPolicyVersion => _storedPolicyVersion;
  bool get isBusy => _isBusy;
  String? get errorMessage => _errorMessage;
  String? get signInNotice => _signInNotice;
  String? get accountDeletedNotice => _accountDeletedNotice;

  /// True when an already signed-in user must re-accept because `config/policy`
  /// changed since they last accepted.
  bool get isPolicyUpdatePrompt =>
      _currentUser != null &&
      _storedPolicyVersion != null &&
      _currentPolicyVersion != null &&
      _storedPolicyVersion != _currentPolicyVersion;

  /// Checks current Firebase Auth session, reads `config/policy`, enforces
  /// account isolation, and verifies `users/{uid}` consent when signed in.
  Future<void> initialize() async {
    _status = AuthGateStatus.loading;
    _isBusy = false;
    _errorMessage = null;
    _signInNotice = null;
    _accountDeletedNotice = null;
    _pendingConsentVersion = null;
    notifyListeners();

    try {
      final policyVersion = await consentRepository.fetchCurrentPolicyVersion();
      _currentPolicyVersion = policyVersion;

      final user = authService.currentUser;
      _currentUser = user;

      if (user == null) {
        _storedPolicyVersion = null;
        _status = AuthGateStatus.needsConsent;
        notifyListeners();
        return;
      }

      await _enforceAccountIsolation(user.uid);
      await _verifySignedInUserConsent(user.uid, policyVersion);
    } on PolicyConfigException catch (e) {
      _errorMessage = e.message;
      _status = AuthGateStatus.policyLoadError;
      notifyListeners();
    } catch (_) {
      _errorMessage = 'Could not verify the current Privacy Policy and Terms. Check your internet connection and try again.';
      _status = AuthGateStatus.policyLoadError;
      notifyListeners();
    }
  }

  /// Records acceptance of the current policy version.
  ///
  /// - When signed out: holds a single-use pending acceptance in memory and
  ///   advances to Google sign-in.
  /// - When already signed in (stale/missing consent): writes `users/{uid}`
  ///   with server timestamp and gates access on that write succeeding.
  Future<void> acceptConsent() async {
    final policyVersion = _currentPolicyVersion;
    if (policyVersion == null || _isBusy) {
      return;
    }

    _errorMessage = null;
    _signInNotice = null;
    _accountDeletedNotice = null;

    final user = _currentUser;
    if (user == null) {
      _pendingConsentVersion = policyVersion;
      _status = AuthGateStatus.needsSignIn;
      notifyListeners();
      return;
    }

    _isBusy = true;
    notifyListeners();
    try {
      await consentRepository.saveUserConsent(
        uid: user.uid,
        policyVersion: policyVersion,
      );
      await _recordSignedInUid(user.uid);
      _storedPolicyVersion = policyVersion;
      _pendingConsentVersion = null;
      _status = AuthGateStatus.ready;
    } catch (_) {
      _errorMessage = 'Could not save your consent right now. Check your connection and try again.';
      _status = AuthGateStatus.needsConsent;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Returns from the Google sign-in screen to Consent, clearing any pending
  /// acceptance so the user must explicitly agree again.
  void returnToConsent() {
    if (_isBusy) {
      return;
    }
    _pendingConsentVersion = null;
    _errorMessage = null;
    _signInNotice = null;
    _status = _currentPolicyVersion == null
        ? AuthGateStatus.policyLoadError
        : AuthGateStatus.needsConsent;
    notifyListeners();
  }

  /// Runs Google sign-in, binds pending consent to the selected account by
  /// writing `users/{uid}`, and gates access on that write.
  Future<void> signInWithGoogle() async {
    if (_isBusy) {
      return;
    }

    final pendingVersion = _pendingConsentVersion;
    if (pendingVersion == null || pendingVersion != _currentPolicyVersion) {
      _pendingConsentVersion = null;
      _status = AuthGateStatus.needsConsent;
      notifyListeners();
      return;
    }

    _isBusy = true;
    _errorMessage = null;
    _signInNotice = null;
    _accountDeletedNotice = null;
    notifyListeners();

    try {
      final outcome = await authService.signInWithGoogle();
      switch (outcome) {
        case SignInCancelled():
          _signInNotice = 'Sign-in was cancelled. Tap below whenever you are ready to try again.';
          _status = AuthGateStatus.needsSignIn;
        case SignInFailure(:final message):
          _errorMessage = message;
          _status = AuthGateStatus.needsSignIn;
        case SignInSuccess(:final user):
          await _enforceAccountIsolation(user.uid);
          _currentUser = user;

          // Pending acceptance is single-use and never reused across accounts.
          _pendingConsentVersion = null;

          // Re-verify the latest policy version before binding acceptance.
          final latestVersion = await consentRepository
              .fetchCurrentPolicyVersion();
          _currentPolicyVersion = latestVersion;

          if (latestVersion != pendingVersion) {
            _storedPolicyVersion = null;
            _errorMessage = 'Our Privacy Policy or Terms changed while you were signing in. Please review and agree to the latest version.';
            _status = AuthGateStatus.needsConsent;
            return;
          }

          try {
            await consentRepository.saveUserConsent(
              uid: user.uid,
              policyVersion: latestVersion,
            );
            await _recordSignedInUid(user.uid);
            _storedPolicyVersion = latestVersion;
            _status = AuthGateStatus.ready;
          } catch (_) {
            _storedPolicyVersion = null;
            _errorMessage = 'Signed in, but we could not save your consent. Check your connection and tap Continue to try again.';
            _status = AuthGateStatus.needsConsent;
          }
      }
    } catch (_) {
      _errorMessage =
          'Could not complete sign-in. Check your connection and try again.';
      _status = AuthGateStatus.needsSignIn;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Immediately deletes the signed-in user's Firestore documents
  /// (`members/{uid}`, `users/{uid}`, and any legacy `deletions/{uid}`),
  /// deletes the Firebase Auth account (re-authenticating once with Google on
  /// `requires-recent-login`), signs out of Google, clears local user state
  /// (offline outbox `pending_completions_<uid>`, last signed-in uid, and
  /// reminders), and returns to the sign-in flow with a short confirmation.
  ///
  /// Works even when the signed-in user's consent is stale. On failure
  /// (offline, cancelled re-auth, or network error), leaves the user signed in
  /// with a clear error message so they can retry and are never locked out.
  Future<bool> deleteAccount() async {
    final user = _currentUser;
    if (user == null || _isBusy) {
      return false;
    }

    _isBusy = true;
    _errorMessage = null;
    _accountDeletedNotice = null;
    notifyListeners();

    try {
      // Avoid partial deletion when the device is offline.
      if (!await connectivityMonitor.hasConnectivity()) {
        _errorMessage =
            'You appear to be offline. Connect to the internet and try again.';
        return false;
      }

      // If Firebase Auth session is likely stale, re-authenticate BEFORE
      // deleting Firestore documents so cancelling re-auth leaves nothing
      // partially deleted.
      var didReauth = false;
      if (authService.requiresRecentLoginHint) {
        final preReauth = await authService.reauthenticateWithGoogle();
        switch (preReauth) {
          case ReauthSuccess():
            didReauth = true;
          case ReauthCancelled():
            _errorMessage =
                'Sign-in confirmation was cancelled. Nothing was deleted.';
            return false;
          case ReauthFailure(:final message):
            _errorMessage = message;
            return false;
        }
      }

      // 1. Delete all uid-owned Firestore documents in one atomic batch.
      await consentRepository.deleteUserData(user.uid);

      // 2. Delete the Firebase Auth user, re-authenticating once if required.
      try {
        await authService.deleteCurrentUser();
      } on FirebaseAuthException catch (e) {
        if (e.code != 'requires-recent-login' || didReauth) {
          _errorMessage = _authDeleteErrorMessage(e.code);
          return false;
        }
        final reauth = await authService.reauthenticateWithGoogle();
        switch (reauth) {
          case ReauthCancelled():
            _errorMessage = 'Sign-in confirmation was cancelled. Please try deleting your account again.';
            return false;
          case ReauthFailure(:final message):
            _errorMessage = message;
            return false;
          case ReauthSuccess():
            try {
              await authService.deleteCurrentUser();
            } on FirebaseAuthException catch (retryError) {
              _errorMessage = _authDeleteErrorMessage(retryError.code);
              return false;
            }
        }
      }

      // 3. Clear local user-specific data, cancel reminders, and sign out of Google.
      _pendingConsentVersion = null;
      _storedPolicyVersion = null;
      _currentUser = null;

      await onAccountDeleted?.call(user.uid);
      await onAccountCleared?.call();
      final prefs = await _getPrefs();
      await prefs.remove(lastSignedInUidKey);

      try {
        await authService.signOut();
      } catch (_) {
        // Firebase Auth account is already deleted; ignore Google SDK sign-out errors.
      }

      _accountDeletedNotice = deletedConfirmationMessage;
      _status = _currentPolicyVersion == null
          ? AuthGateStatus.policyLoadError
          : AuthGateStatus.needsConsent;
      return true;
    } on FirebaseException catch (e) {
      debugPrint('[deleteAccount] path=firestore_exception code=${e.code}');
      _errorMessage = 'Could not delete your account right now. Check your internet connection and try again.';
      return false;
    } catch (e) {
      debugPrint('[deleteAccount] path=exception type=${e.runtimeType}');
      _errorMessage = 'Could not delete your account right now. Check your internet connection and try again.';
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  static String _authDeleteErrorMessage(String code) {
    if (code == 'network-request-failed') {
      return 'Could not delete your account right now. Check your internet connection and try again.';
    }
    return 'Could not delete your sign-in right now. Please try again.';
  }

  /// Rechecks `config/policy` on app resume and re-prompts Consent if needed.
  Future<void> recheckPolicyOnResume() async {
    if (_status != AuthGateStatus.ready || _currentUser == null || _isBusy) {
      return;
    }

    try {
      final latestVersion = await consentRepository.fetchCurrentPolicyVersion();
      if (latestVersion == _currentPolicyVersion &&
          latestVersion == _storedPolicyVersion) {
        return;
      }

      _currentPolicyVersion = latestVersion;
      await _verifySignedInUserConsent(_currentUser!.uid, latestVersion);
    } catch (_) {
      // Do not interrupt an already-verified reading session on a transient
      // offline resume check.
    }
  }

  /// Signs out of Google + Firebase Auth, clears all account-scoped local
  /// state (progress, listeners, reminders, pending consent), and returns to
  /// Consent.
  Future<void> signOut() async {
    if (_isBusy) {
      return;
    }
    _isBusy = true;
    _errorMessage = null;
    _signInNotice = null;
    _accountDeletedNotice = null;
    notifyListeners();

    try {
      _pendingConsentVersion = null;
      _storedPolicyVersion = null;
      _currentUser = null;

      await onAccountCleared?.call();
      final prefs = await _getPrefs();
      await prefs.remove(lastSignedInUidKey);

      await authService.signOut();
      _status = _currentPolicyVersion == null
          ? AuthGateStatus.policyLoadError
          : AuthGateStatus.needsConsent;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> _verifySignedInUserConsent(
    String uid,
    String currentPolicyVersion,
  ) async {
    final record = await consentRepository.fetchUserConsent(uid);
    _storedPolicyVersion = record?.policyVersion;
    if (record != null &&
        record.policyVersion == currentPolicyVersion &&
        record.acceptedAt != null) {
      await _recordSignedInUid(uid);
      _status = AuthGateStatus.ready;
    } else {
      _pendingConsentVersion = null;
      _status = AuthGateStatus.needsConsent;
    }
    notifyListeners();
  }

  Future<void> _enforceAccountIsolation(String uid) async {
    final prefs = await _getPrefs();
    final previousUid = prefs.getString(lastSignedInUidKey);
    if (previousUid != null && previousUid != uid) {
      await onAccountCleared?.call();
    }
  }

  Future<void> _recordSignedInUid(String uid) async {
    final prefs = await _getPrefs();
    await prefs.setString(lastSignedInUidKey, uid);
  }

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ??= await _preferencesLoader();
  }
}
