/// A short Scripture quotation with its reference and translation label.
class PurposeVerse {
  const PurposeVerse({
    required this.text,
    required this.ref,
    this.translation = 'ESV',
  });

  final String text;
  final String ref;
  final String translation;

  String get referenceLabel => '$ref · $translation';
}

/// John's stated purpose for writing his Gospel (ESV).
// ignore: constant_identifier_names
const PurposeVerse JOHN_20_31 = PurposeVerse(
  text:
      'but these are written so that you may believe that Jesus is the Christ, '
      'the Son of God, and that by believing you may have life in his name.',
  ref: 'John 20:31',
);
