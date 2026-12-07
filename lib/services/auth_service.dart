import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/auth_models.dart';

/// Abstraction over Google sign-in + Firebase Auth for clean testing.
abstract interface class AuthService {
  AuthUser? get currentUser;

  /// True when the current session is old enough that Firebase Auth is likely
  /// to require a fresh Google sign-in before account deletion.
  bool get requiresRecentLoginHint;

  Future<SignInOutcome> signInWithGoogle();

  Future<ReauthOutcome> reauthenticateWithGoogle();

  Future<void> deleteCurrentUser();

  Future<void> signOut();
}

/// Production Google-only sign-in service backed by Firebase Auth and
/// `google_sign_in` v7 (Android) / `signInWithPopup` (Web).
class FirebaseGoogleAuthService implements AuthService {
  FirebaseGoogleAuthService({FirebaseAuth? firebaseAuth})
    : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance;

  static const Duration recentLoginThreshold = Duration(minutes: 4);

  final FirebaseAuth _firebaseAuth;
  bool _googleSignInInitialized = false;

  @override
  AuthUser? get currentUser {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      return null;
    }
    return _mapUser(user);
  }

  @override
  bool get requiresRecentLoginHint {
    final lastSignIn = _firebaseAuth.currentUser?.metadata.lastSignInTime;
    if (lastSignIn == null) {
      return false;
    }
    return DateTime.now().toUtc().difference(lastSignIn.toUtc()) >
        recentLoginThreshold;
  }

  @override
  Future<SignInOutcome> signInWithGoogle() async {
    if (kIsWeb) {
      return _signInWithGoogleWeb();
    }
    return _signInWithGoogleMobile();
  }

  @override
  Future<ReauthOutcome> reauthenticateWithGoogle() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      return const ReauthFailure(
        'Your sign-in session ended. Please sign in again and retry.',
      );
    }
    if (kIsWeb) {
      return _reauthenticateWithGoogleWeb(user);
    }
    return _reauthenticateWithGoogleMobile(user);
  }

  @override
  Future<void> deleteCurrentUser() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      return;
    }
    await user.delete();
  }

  Future<ReauthOutcome> _reauthenticateWithGoogleWeb(User user) async {
    try {
      final provider = GoogleAuthProvider()
        ..setCustomParameters({'prompt': 'select_account'});
      await user.reauthenticateWithPopup(provider);
      return const ReauthSuccess();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled-popup-request') {
        return const ReauthCancelled();
      }
      if (e.code == 'popup-blocked') {
        return const ReauthFailure(
          'Pop-up was blocked by your browser. Please allow pop-ups for this site and try again.',
        );
      }
      if (e.code == 'user-mismatch') {
        return const ReauthFailure(
          'Please choose the same Google account you are signed in with and try again.',
        );
      }
      return ReauthFailure(
        'Could not confirm your Google sign-in (${e.code}). Please try again.',
      );
    } catch (_) {
      return const ReauthFailure(
        'Could not confirm your Google sign-in. Check your connection and try again.',
      );
    }
  }

  Future<ReauthOutcome> _reauthenticateWithGoogleMobile(User user) async {
    try {
      await _ensureGoogleSignInInitialized();
      final googleAccount = await GoogleSignIn.instance.authenticate();
      final idToken = googleAccount.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        return const ReauthFailure(
          'Google sign-in did not return an identity token. Please try again.',
        );
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      await user.reauthenticateWithCredential(credential);
      return const ReauthSuccess();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return const ReauthCancelled();
      }
      return const ReauthFailure(
        'Could not confirm your Google sign-in. Check your connection and try again.',
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-mismatch') {
        return const ReauthFailure(
          'Please choose the same Google account you are signed in with and try again.',
        );
      }
      return ReauthFailure(
        'Could not confirm your Google sign-in (${e.code}). Please try again.',
      );
    } catch (_) {
      return const ReauthFailure(
        'Could not confirm your Google sign-in. Check your connection and try again.',
      );
    }
  }

  Future<SignInOutcome> _signInWithGoogleWeb() async {
    try {
      final provider = GoogleAuthProvider()
        ..setCustomParameters({'prompt': 'select_account'});
      final credential = await _firebaseAuth.signInWithPopup(provider);
      final user = credential.user;
      if (user == null) {
        return const SignInFailure(
          'Could not complete Google sign-in. Please try again.',
        );
      }
      return SignInSuccess(_mapUser(user));
    } on FirebaseAuthException catch (e) {
      if (e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled-popup-request') {
        return const SignInCancelled();
      }
      if (e.code == 'popup-blocked') {
        return const SignInFailure(
          'Pop-up was blocked by your browser. Please allow pop-ups for this site and try again.',
        );
      }
      return SignInFailure(
        'Could not sign in with Google (${e.code}). Please try again.',
      );
    } catch (_) {
      return const SignInFailure(
        'Could not sign in with Google. Check your connection and try again.',
      );
    }
  }

  Future<SignInOutcome> _signInWithGoogleMobile() async {
    try {
      await _ensureGoogleSignInInitialized();
      final googleAccount = await GoogleSignIn.instance.authenticate();
      final idToken = googleAccount.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        return const SignInFailure(
          'Google sign-in did not return an identity token. Please try again.',
        );
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCredential = await _firebaseAuth.signInWithCredential(
        credential,
      );
      final user = userCredential.user;
      if (user == null) {
        return const SignInFailure(
          'Could not complete Google sign-in. Please try again.',
        );
      }
      return SignInSuccess(_mapUser(user));
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return const SignInCancelled();
      }
      if (e.code == GoogleSignInExceptionCode.clientConfigurationError ||
          e.code == GoogleSignInExceptionCode.providerConfigurationError) {
        return const SignInFailure(
          'Google sign-in is not configured for this build yet. Check the Android SHA-1 fingerprint and Google provider in Firebase.',
        );
      }
      return const SignInFailure(
        'Could not sign in with Google. Check your connection and try again.',
      );
    } on FirebaseAuthException catch (e) {
      return SignInFailure(
        'Could not complete sign-in (${e.code}). Please try again.',
      );
    } catch (_) {
      return const SignInFailure(
        'Could not sign in with Google. Check your connection and try again.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    if (!kIsWeb) {
      try {
        await _ensureGoogleSignInInitialized();
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Always continue signing out of Firebase Auth even if the Google SDK
        // had no cached session.
      }
    }
    await _firebaseAuth.signOut();
  }

  Future<void> _ensureGoogleSignInInitialized() async {
    if (_googleSignInInitialized) {
      return;
    }
    await GoogleSignIn.instance.initialize();
    _googleSignInInitialized = true;
  }

  static AuthUser _mapUser(User user) {
    return AuthUser(
      uid: user.uid,
      displayName: user.displayName,
      email: user.email,
    );
  }
}
