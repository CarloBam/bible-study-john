/// Lets the developer open every lesson to test it, without changing what
/// testers see.
///
/// Off unless the app is run with:
/// `flutter run --release --dart-define=PREVIEW_ALL_LESSONS=true`
///
/// Only opening lessons is affected. Marking a study done still follows the
/// group calendar and the Firestore rules.
const bool previewAllLessons = bool.fromEnvironment('PREVIEW_ALL_LESSONS');
