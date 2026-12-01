import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A study completion saved locally on device when Firestore could not be
/// reached, waiting to sync when connectivity returns.
@immutable
class PendingCompletion {
  const PendingCompletion({
    required this.studyNumber,
    required this.completedAtUtc,
    this.syncBlocked = false,
  });

  final int studyNumber;

  /// Local completion instant normalized to UTC for Cape Town calendar / streak
  /// calculations.
  final DateTime completedAtUtc;

  /// True after a non-network sync failure (e.g. `permission-denied`).
  /// Blocked items stop retrying automatically until the user taps "Try again".
  final bool syncBlocked;

  PendingCompletion copyWith({
    int? studyNumber,
    DateTime? completedAtUtc,
    bool? syncBlocked,
  }) {
    return PendingCompletion(
      studyNumber: studyNumber ?? this.studyNumber,
      completedAtUtc: completedAtUtc ?? this.completedAtUtc,
      syncBlocked: syncBlocked ?? this.syncBlocked,
    );
  }

  Map<String, Object?> toJson() => {
    'study': studyNumber,
    'localTime': completedAtUtc.toUtc().toIso8601String(),
    'syncBlocked': syncBlocked,
  };

  static PendingCompletion? tryFromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final study = raw['study'];
    final rawTime = raw['localTime'] ?? raw['completedAt'];
    if (study is! int || study < 1 || rawTime is! String) {
      return null;
    }
    final parsed = DateTime.tryParse(rawTime);
    if (parsed == null) {
      return null;
    }
    final syncBlocked = raw['syncBlocked'] == true;
    return PendingCompletion(
      studyNumber: study,
      completedAtUtc: parsed.toUtc(),
      syncBlocked: syncBlocked,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PendingCompletion &&
        other.studyNumber == studyNumber &&
        other.completedAtUtc.isAtSameMomentAs(completedAtUtc) &&
        other.syncBlocked == syncBlocked;
  }

  @override
  int get hashCode =>
      Object.hash(studyNumber, completedAtUtc.toUtc(), syncBlocked);
}

/// Persists offline-queued study completions per account (`uid`) in
/// `SharedPreferences`.
class PendingCompletionStore {
  PendingCompletionStore({
    Future<SharedPreferences> Function()? preferencesLoader,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const String keyPrefix = 'pending_completions_';

  static String storageKeyForUid(String uid) => '$keyPrefix$uid';

  final Future<SharedPreferences> Function() _preferencesLoader;

  Future<List<PendingCompletion>> loadForUid(String uid) async {
    final prefs = await _preferencesLoader();
    final raw = prefs.getString(storageKeyForUid(uid));
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const [];
      }
      final byStudy = <int, PendingCompletion>{};
      for (final entry in decoded) {
        final item = PendingCompletion.tryFromJson(entry);
        if (item != null) {
          byStudy[item.studyNumber] = item;
        }
      }
      final items = byStudy.values.toList()
        ..sort((a, b) => a.studyNumber.compareTo(b.studyNumber));
      return List<PendingCompletion>.unmodifiable(items);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveForUid(String uid, List<PendingCompletion> items) async {
    final prefs = await _preferencesLoader();
    final key = storageKeyForUid(uid);
    if (items.isEmpty) {
      await prefs.remove(key);
      return;
    }
    final sorted = List<PendingCompletion>.from(items)
      ..sort((a, b) => a.studyNumber.compareTo(b.studyNumber));
    final encoded = jsonEncode([for (final item in sorted) item.toJson()]);
    await prefs.setString(key, encoded);
  }

  Future<void> clearForUid(String uid) async {
    final prefs = await _preferencesLoader();
    await prefs.remove(storageKeyForUid(uid));
  }
}
