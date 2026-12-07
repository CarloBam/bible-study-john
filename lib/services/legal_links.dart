import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'host_reachability_stub.dart'
    if (dart.library.io) 'host_reachability_io.dart';

/// Single source of truth for the public support contact email displayed in the
/// app and on the hosted policy pages.
const String publicSupportEmail = 'kovalabs.apps@gmail.com';

/// Legal and account-deletion documents hosted on Firebase Hosting with
/// matching offline in-app fallbacks.
enum PolicyDocumentType { privacy, terms, deleteAccount }

typedef ExternalLegalUrlLauncher = Future<bool> Function(Uri uri);
typedef LegalHostReachabilityChecker = Future<bool> Function(String host);

/// Opens the hosted public static pages (`https://bible-study-john.web.app/...`)
/// in the external browser when online, returning `false` when offline or when
/// launching fails so callers can show the matching in-app offline copy.
class LegalLinkLauncher {
  const LegalLinkLauncher({
    ExternalLegalUrlLauncher? launcher,
    LegalHostReachabilityChecker? reachabilityChecker,
  }) : _launcher = launcher ?? _defaultLaunch,
       _reachabilityChecker = reachabilityChecker ?? isHostReachable;

  static const String hostingOrigin = 'https://bible-study-john.web.app';
  static final Uri privacyUri = Uri.parse('$hostingOrigin/privacy');
  static final Uri termsUri = Uri.parse('$hostingOrigin/terms');
  static final Uri deleteAccountUri = Uri.parse(
    '$hostingOrigin/delete-account',
  );

  final ExternalLegalUrlLauncher _launcher;
  final LegalHostReachabilityChecker _reachabilityChecker;

  Uri uriFor(PolicyDocumentType type) => switch (type) {
    PolicyDocumentType.privacy => privacyUri,
    PolicyDocumentType.terms => termsUri,
    PolicyDocumentType.deleteAccount => deleteAccountUri,
  };

  /// Attempts to open the hosted page for [type] in the external browser.
  ///
  /// Returns `true` if the host is reachable and the external browser opened,
  /// or `false` if offline or the launch failed.
  Future<bool> tryOpenHosted(PolicyDocumentType type) async {
    final uri = uriFor(type);
    try {
      final reachable = await _reachabilityChecker(uri.host);
      if (!reachable) {
        return false;
      }
      return await _launcher(uri);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _defaultLaunch(Uri uri) {
    if (kIsWeb) {
      return launchUrl(uri, webOnlyWindowName: '_blank');
    }
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
