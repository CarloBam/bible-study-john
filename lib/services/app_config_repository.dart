import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Build number matching `pubspec.yaml` (`1.0.5+6`).
const int currentAppBuildNumber = 6;

/// Google Play Store listing URL for Android update prompts.
final Uri playStoreListingUri = Uri.parse(
  'https://play.google.com/store/apps/details?id=com.kovalabs.biblestudy',
);

/// Remote app configuration read from `config/app` on startup.
///
/// Every field is optional. Missing, unreadable, or offline reads fall back
/// to normal app startup without blocking the user.
@immutable
class RemoteAppConfig {
  const RemoteAppConfig({
    this.minVersionCode,
    this.noticeActive = false,
    this.noticeTitle,
    this.noticeMessage,
    this.noticeBlocking = false,
  });

  static const RemoteAppConfig empty = RemoteAppConfig();

  final int? minVersionCode;
  final bool noticeActive;
  final String? noticeTitle;
  final String? noticeMessage;
  final bool noticeBlocking;

  /// True when [buildNumber] is strictly below [minVersionCode].
  bool requiresUpdate(int buildNumber) {
    final minCode = minVersionCode;
    return minCode != null && buildNumber < minCode;
  }

  /// True when a notice is active and has either a title or a message to show.
  bool get hasDisplayableNotice {
    if (!noticeActive) {
      return false;
    }
    final hasTitle = noticeTitle?.trim().isNotEmpty ?? false;
    final hasMessage = noticeMessage?.trim().isNotEmpty ?? false;
    return hasTitle || hasMessage;
  }

  /// True when the notice should block the entire app.
  bool get hasBlockingNotice => hasDisplayableNotice && noticeBlocking;

  /// True when the notice should appear as a dismissible banner on Today.
  bool get hasBannerNotice => hasDisplayableNotice && !noticeBlocking;

  /// Parses raw Firestore document fields safely, ignoring malformed values.
  factory RemoteAppConfig.fromMap(Map<String, dynamic> data) {
    final rawMin = data['minVersionCode'];
    final int? minVersionCode = switch (rawMin) {
      int value => value,
      num value => value.toInt(),
      _ => null,
    };
    final noticeActive = data['noticeActive'] == true;
    final noticeBlocking = data['noticeBlocking'] == true;
    final rawTitle = data['noticeTitle'];
    final rawMessage = data['noticeMessage'];
    final title = rawTitle is String ? rawTitle.trim() : null;
    final message = rawMessage is String ? rawMessage.trim() : null;

    return RemoteAppConfig(
      minVersionCode: minVersionCode,
      noticeActive: noticeActive,
      noticeTitle: (title != null && title.isNotEmpty) ? title : null,
      noticeMessage: (message != null && message.isNotEmpty) ? message : null,
      noticeBlocking: noticeBlocking,
    );
  }
}

/// Reads the optional `config/app` document on startup.
abstract interface class AppConfigRepository {
  /// Returns the parsed [RemoteAppConfig], or `null` if the document is
  /// missing, unreadable, or the device is offline.
  Future<RemoteAppConfig?> fetchAppConfig();
}

/// Firestore implementation reading `config/app`.
///
/// Never throws: any missing document, network timeout, permission failure,
/// or uninitialized Firebase state returns `null` so normal startup continues.
class FirestoreAppConfigRepository implements AppConfigRepository {
  FirestoreAppConfigRepository({
    this.firestore,
    this.timeout = const Duration(seconds: 5),
  });

  static const String configCollection = 'config';
  static const String appConfigDocument = 'app';

  final FirebaseFirestore? firestore;
  final Duration timeout;

  @override
  Future<RemoteAppConfig?> fetchAppConfig() async {
    try {
      if (firestore == null && Firebase.apps.isEmpty) {
        return null;
      }
      final db = firestore ?? FirebaseFirestore.instance;
      final snapshot = await db
          .collection(configCollection)
          .doc(appConfigDocument)
          .get()
          .timeout(timeout);
      if (!snapshot.exists) {
        return null;
      }
      final data = snapshot.data();
      if (data == null) {
        return null;
      }
      return RemoteAppConfig.fromMap(data);
    } catch (_) {
      // Never block the app because of a network or read error.
      return null;
    }
  }
}
