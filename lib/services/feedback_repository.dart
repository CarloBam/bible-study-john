import 'package:cloud_firestore/cloud_firestore.dart';

/// App version recorded alongside in-app feedback (matches `pubspec.yaml`).
const String currentAppVersion = '1.0.2+3';

/// Maximum allowed length for a feedback message.
const int maxFeedbackMessageLength = 1000;

/// Categories supported by the in-app feedback form.
enum FeedbackType {
  bug(value: 'bug', label: 'Bug'),
  idea(value: 'idea', label: 'Idea'),
  other(value: 'other', label: 'Other');

  const FeedbackType({required this.value, required this.label});

  final String value;
  final String label;
}

/// Saves anonymous in-app feedback (`type`, `message`, `appVersion`,
/// `createdAt`) without user identity or device identifiers.
abstract interface class FeedbackRepository {
  Future<void> submitFeedback({
    required FeedbackType type,
    required String message,
    required String appVersion,
  });
}

/// Firestore implementation writing create-only documents to `feedback/{autoId}`.
class FirestoreFeedbackRepository implements FeedbackRepository {
  FirestoreFeedbackRepository({this.firestore});

  static const String feedbackCollection = 'feedback';
  static const String typeField = 'type';
  static const String messageField = 'message';
  static const String appVersionField = 'appVersion';
  static const String createdAtField = 'createdAt';

  final FirebaseFirestore? firestore;

  FirebaseFirestore get _db => firestore ?? FirebaseFirestore.instance;

  @override
  Future<void> submitFeedback({
    required FeedbackType type,
    required String message,
    required String appVersion,
  }) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty || trimmed.length > maxFeedbackMessageLength) {
      throw ArgumentError(
        'Feedback message must be between 1 and $maxFeedbackMessageLength characters.',
      );
    }

    await _db.collection(feedbackCollection).add({
      typeField: type.value,
      messageField: trimmed,
      appVersionField: appVersion,
      createdAtField: FieldValue.serverTimestamp(),
    });
  }
}
