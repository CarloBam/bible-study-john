import 'study.dart';

/// Maximum allowed length for a single private study note.
const int maxStudyNoteLength = 5000;

/// Stable per-question key used to store optional private notes on the device.
enum StudyQuestionKey {
  say(storageKey: 'say', heading: 'What does it say?'),
  mean(storageKey: 'mean', heading: 'What does it mean?'),
  soWhat1(storageKey: 'so_what_1', heading: 'So what? (1)'),
  soWhat2(storageKey: 'so_what_2', heading: 'So what? (2)');

  const StudyQuestionKey({required this.storageKey, required this.heading});

  final String storageKey;
  final String heading;
}

/// Share templates offered when sharing a single study question.
enum QuestionShareStyle {
  justQuestion(storageKey: 'just_question', label: 'Just the question'),
  askWhatTheyThink(
    storageKey: 'ask_what_they_think',
    label: 'Ask what they think',
  ),
  askForThoughts(
    storageKey: 'ask_for_thoughts',
    label: 'Ask for their thoughts',
  );

  const QuestionShareStyle({required this.storageKey, required this.label});

  final String storageKey;
  final String label;

  /// Formats the exact plain-text message for [question] and [passage].
  /// Contains no links and no extra words.
  String formatMessage({required String question, required String passage}) {
    return switch (this) {
      QuestionShareStyle.justQuestion => '$question\n$passage',
      QuestionShareStyle.askWhatTheyThink =>
        'What do you think?\n$question\n$passage',
      QuestionShareStyle.askForThoughts =>
        "I'd love your thoughts on this one:\n$question ($passage)",
    };
  }

  static QuestionShareStyle? fromStorageKey(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    for (final value in QuestionShareStyle.values) {
      if (value.storageKey == raw) {
        return value;
      }
    }
    return null;
  }
}

/// Builds a single plain-text export containing every day that has at least one
/// non-empty private note, with each day's title, passage, questions, and notes.
///
/// Days without notes are left out. Returns an empty string if no notes exist.
String formatStudyNotesExport({
  required List<Study> studies,
  required String Function(int studyNumber, StudyQuestionKey question)
  noteLookup,
}) {
  final dayBlocks = <String>[];

  for (final study in studies) {
    final questionEntries = <({StudyQuestionKey key, String text})>[
      (key: StudyQuestionKey.say, text: study.whatDoesItSay),
      (key: StudyQuestionKey.mean, text: study.whatDoesItMean),
      if (study.soWhat.isNotEmpty)
        (key: StudyQuestionKey.soWhat1, text: study.soWhat[0]),
      if (study.soWhat.length > 1)
        (key: StudyQuestionKey.soWhat2, text: study.soWhat[1]),
    ];

    final answeredSections = <String>[];
    for (final entry in questionEntries) {
      final rawNote = noteLookup(study.study, entry.key);
      if (rawNote.trim().isEmpty) {
        continue;
      }
      answeredSections.add(
        '${entry.key.heading}\n'
        '${entry.text}\n'
        'Note:\n'
        '${rawNote.trimRight()}',
      );
    }

    if (answeredSections.isEmpty) {
      continue;
    }

    final buffer = StringBuffer()
      ..writeln('Day ${study.study}: ${study.title}')
      ..writeln(study.passage)
      ..writeln()
      ..write(answeredSections.join('\n\n'));
    dayBlocks.add(buffer.toString());
  }

  if (dayBlocks.isEmpty) {
    return '';
  }

  return 'Bible Study: John notes\n\n${dayBlocks.join('\n\n---\n\n')}';
}
