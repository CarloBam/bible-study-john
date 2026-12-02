import 'package:flutter/foundation.dart';

/// Minimal representation of a signed-in Google/Firebase user.
///
/// Display name and email remain in Firebase Auth and are not duplicated into
/// Firestore documents.
@immutable
class AuthUser {
  const AuthUser({required this.uid, this.displayName, this.email});

  final String uid;
  final String? displayName;
  final String? email;

  @override
  bool operator ==(Object other) {
    return other is AuthUser &&
        other.uid == uid &&
        other.displayName == displayName &&
        other.email == email;
  }

  @override
  int get hashCode => Object.hash(uid, displayName, email);
}

/// Consent record stored privately at `users/{uid}`.
@immutable
class UserConsentRecord {
  const UserConsentRecord({
    required this.policyVersion,
    required this.acceptedAt,
  });

  final String policyVersion;
  final DateTime? acceptedAt;
}

/// Result of an interactive Google sign-in attempt.
sealed class SignInOutcome {
  const SignInOutcome();
}

final class SignInSuccess extends SignInOutcome {
  const SignInSuccess(this.user);

  final AuthUser user;
}

final class SignInCancelled extends SignInOutcome {
  const SignInCancelled();
}

final class SignInFailure extends SignInOutcome {
  const SignInFailure(this.message);

  final String message;
}

/// Result of re-authenticating the signed-in Google user before a sensitive
/// operation such as immediate account deletion.
sealed class ReauthOutcome {
  const ReauthOutcome();
}

final class ReauthSuccess extends ReauthOutcome {
  const ReauthSuccess();
}

final class ReauthCancelled extends ReauthOutcome {
  const ReauthCancelled();
}

final class ReauthFailure extends ReauthOutcome {
  const ReauthFailure(this.message);

  final String message;
}

/// High-level launch gate state enforcing Consent -> Google sign-in -> Today.
enum AuthGateStatus {
  loading,
  policyLoadError,
  needsConsent,
  needsSignIn,
  ready,
}
