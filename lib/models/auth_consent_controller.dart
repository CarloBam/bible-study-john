import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_service.dart';
import '../services/consent_repository.dart';
import '../services/legal_links.dart';
import 'auth_models.dart';

/// Manages the Consent -> Google sign-in -> Membership/Today launch gate,
/// policy version verification on launch and resume, account deletion requests,
/// and strict per-account isolation.
class AuthConsentController extends ChangeNotifier {
  AuthConsentController({
    required this.authService,
    required this.consentRepository,
    this.onAccountCleared,
    this.onAccountDeleted,
    Future<SharedPreferences> Function()? preferencesLoader,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const String lastSignedInUidKey = 'last_signed_in_uid';

  final AuthService authService;
  final ConsentRepository consentRepository;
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
  bool _deletionReceiptShownAfterSignOut = false;

  AuthGateStatus get status => _status;
  AuthUser? get currentUser => _currentUser;
  String? get currentPolicyVersion => _currentPolicyVersion;
  String? get storedPolicyVersion => _storedPolicyVersion;
  bool get isBusy => _isBusy;
  String? get errorMessage => _errorMessage;
  String? get signInNotice => _signInNotice;

  /// True when showing the receipt confirmation right after the user submitted
  /// a deletion request and was signed out.
  bool get isDeletionReceipt => _deletionReceiptShownAfterSignOut;

  /// True when an already signed-in user must re-accept because `config/policy`
  /// changed since they last accepted.
  bool get isPolicyUpdatePrompt =>
      _currentUser != null &&
      _storedPolicyVersion != null &&
      _currentPolicyVersion != null &&
      _storedPolicyVersion != _currentPolicyVersion;

  /// Checks current Firebase Auth session, reads `config/policy`, checks for a
  /// pending deletion lock, enforces account isolation, and verifies
  /// `users/{uid}` consent when signed in.
  Future<void> initialize() async {
    _status = AuthGateStatus.loading;
    _isBusy = false;
    _errorMessage = null;
    _signInNotice = null;
    _pendingConsentVersion = null;
    _deletionReceiptShownAfterSignOut = false;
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

      if (await consentRepository.hasDeletionRequest(user.uid)) {
        await onAccountDeleted?.call(user.uid);
        await onAccountCleared?.call();
        _status = AuthGateStatus.deletionPending;
        notifyListeners();
        return;
      }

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
      if (await consentRepository.hasDeletionRequest(user.uid)) {
        await onAccountDeleted?.call(user.uid);
        await onAccountCleared?.call();
        _status = AuthGateStatus.deletionPending;
        return;
      }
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

  /// Returns from the Google sign-in screen (or deletion receipt) to Consent,
  /// clearing any pending acceptance so the user must explicitly agree again.
  void returnToConsent() {
    if (_isBusy) {
      return;
    }
    _pendingConsentVersion = null;
    _errorMessage = null;
    _signInNotice = null;
    _deletionReceiptShownAfterSignOut = false;
    _status = _currentPolicyVersion == null
        ? AuthGateStatus.policyLoadError
        : AuthGateStatus.needsConsent;
    notifyListeners();
  }

  /// Runs Google sign-in, checks deletion lock, binds pending consent to the
  /// selected account by writing `users/{uid}`, and gates access on that write.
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

          // If a deletion request already exists for this account, freeze
          // access immediately without writing consent.
          if (await consentRepository.hasDeletionRequest(user.uid)) {
            await onAccountDeleted?.call(user.uid);
            await onAccountCleared?.call();
            _storedPolicyVersion = null;
            _status = AuthGateStatus.deletionPending;
            return;
          }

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

  /// Creates `deletions/{uid}`, cancels reminders, clears local account state,
  /// signs out, and moves to the deletion receipt confirmation screen.
  ///
  /// Works even when the signed-in user's consent is stale.
  Future<bool> requestAccountDeletion() async {
    final user = _currentUser;
    if (user == null || _isBusy) {
      return false;
    }

    _isBusy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await consentRepository.createDeletionRequest(user.uid);

      _pendingConsentVersion = null;
      _storedPolicyVersion = null;
      _currentUser = null;

      await onAccountDeleted?.call(user.uid);
      await onAccountCleared?.call();
      final prefs = await _getPrefs();
      await prefs.remove(lastSignedInUidKey);

      await authService.signOut();
      _deletionReceiptShownAfterSignOut = true;
      _status = AuthGateStatus.deletionPending;
      return true;
    } catch (_) {
      _errorMessage =
          'Could not submit your deletion request right now. Please check your connection and try again, or email $publicSupportEmail.';
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  /// Rechecks `deletions/{uid}` and `config/policy` on app resume and freezes
  /// access or re-prompts Consent if needed.
  Future<void> recheckPolicyOnResume() async {
    if (_status != AuthGateStatus.ready || _currentUser == null || _isBusy) {
      return;
    }

    try {
      if (await consentRepository.hasDeletionRequest(_currentUser!.uid)) {
        await onAccountDeleted?.call(_currentUser!.uid);
        await onAccountCleared?.call();
        _status = AuthGateStatus.deletionPending;
        notifyListeners();
        return;
      }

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
    _deletionReceiptShownAfterSignOut = false;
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
