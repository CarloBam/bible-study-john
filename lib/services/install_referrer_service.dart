import 'package:flutter/foundation.dart';
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/study_progress.dart';

/// Reads the Google Play install referrer once on first launch (Android only)
/// and extracts an optional `invite=<groupId.secret>` code for local pre-fill
/// on the join screen.
///
/// The referrer is never sent over the network, never logged, and never used
/// to auto-join a group without the user tapping Join.
abstract interface class InstallReferrerService {
  /// Returns the raw referrer query string from Google Play, or `null` when
  /// unavailable, unsupported (e.g. web), or when reading fails.
  Future<String?> readRawReferrer();
}

/// Production Android-only [InstallReferrerService] backed by
/// `play_install_referrer`. Guarded by `!kIsWeb`.
class PlayStoreInstallReferrerService implements InstallReferrerService {
  const PlayStoreInstallReferrerService();

  @override
  Future<String?> readRawReferrer() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final details = await PlayInstallReferrer.installReferrer;
      return details.installReferrer;
    } catch (_) {
      return null;
    }
  }
}

/// Manages the one-time local persistence and parsing of an install referrer
/// invite code in [SharedPreferences].
class InstallReferrerStore {
  const InstallReferrerStore._();

  static const String checkedPrefKey = 'install_referrer_checked';
  static const String inviteCodePrefKey = 'install_referrer_invite_code';

  /// Extracts and validates an `invite=<groupId.secret>` value from a Google
  /// Play install referrer string (e.g. `invite=Testers.GRACE25` or
  /// `utm_source=web&invite=Testers.GRACE25`).
  ///
  /// Returns the cleaned `groupId.secret` string if valid, or `null` if absent
  /// or malformed.
  static String? extractInviteCode(String? rawReferrer) {
    if (rawReferrer == null) {
      return null;
    }
    var trimmed = rawReferrer.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (!trimmed.contains('=') && trimmed.contains('%3D') ||
        !trimmed.contains('=') && trimmed.contains('%3d')) {
      try {
        trimmed = Uri.decodeComponent(trimmed).trim();
      } catch (_) {
        return null;
      }
    }

    Map<String, String> params;
    try {
      params = Uri.splitQueryString(trimmed);
    } catch (_) {
      return null;
    }
    final rawInvite = params['invite'];
    if (rawInvite == null) {
      return null;
    }
    final parsed = InviteCodeParts.tryParse(rawInvite);
    if (parsed == null) {
      return null;
    }
    return '${parsed.groupId}.${parsed.secret}';
  }

  /// Reads the Google Play install referrer once on first launch, persists any
  /// valid `invite=` code locally in [SharedPreferences], and returns it.
  ///
  /// On subsequent launches, returns any still-pending local invite code
  /// without querying Google Play again. Never throws.
  static Future<String?> loadOrFetchInviteCode({
    required InstallReferrerService service,
    Future<SharedPreferences> Function()? preferencesLoader,
  }) async {
    try {
      final prefs =
          await (preferencesLoader ?? SharedPreferences.getInstance)();
      final alreadyChecked = prefs.getBool(checkedPrefKey) ?? false;
      if (alreadyChecked) {
        final saved = prefs.getString(inviteCodePrefKey);
        if (saved == null) {
          return null;
        }
        final parsed = InviteCodeParts.tryParse(saved);
        return parsed == null ? null : '${parsed.groupId}.${parsed.secret}';
      }

      await prefs.setBool(checkedPrefKey, true);
      final raw = await service.readRawReferrer();
      final code = extractInviteCode(raw);
      if (code != null) {
        await prefs.setString(inviteCodePrefKey, code);
      }
      return code;
    } catch (_) {
      return null;
    }
  }

  /// Clears any locally saved referrer invite code once the user joins a group.
  static Future<void> clearSavedInviteCode({
    Future<SharedPreferences> Function()? preferencesLoader,
  }) async {
    try {
      final prefs =
          await (preferencesLoader ?? SharedPreferences.getInstance)();
      await prefs.remove(inviteCodePrefKey);
    } catch (_) {
      // Best-effort local cleanup.
    }
  }
}
