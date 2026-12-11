import 'package:material_ui/material_ui.dart';

import '../content/purpose_verse.dart';
import '../models/study.dart';
import '../models/study_progress.dart';
import '../theme/app_theme.dart';
import '../widgets/lesson_header.dart';
import '../widgets/passage_reader.dart';
import '../widgets/soft_card.dart';
import '../widgets/verse_share.dart';
import 'study_finish_screen.dart';

/// Celebratory finale shown after completing Day 25 (and reopenable from
/// Progress once all 25 studies are done).
class JourneyCompleteScreen extends StatelessWidget {
  const JourneyCompleteScreen({
    super.key,
    required this.studies,
    required this.passageReaderAdapter,
    this.savedOffline = false,
    this.isPreview = false,
    this.sharer = const SystemVerseSharer(),
  });

  static const String defaultJohn20Text =
      'Between yesterday and today, Jesus rose from the dead. John 20 tells of the empty tomb, and of Thomas coming to believe.';

  static const String closingVerseText =
      'Now there are also many other things that Jesus did. Were every one of them to be written, I suppose that the world itself could not contain the books that would be written.';

  static const String closingVerseRefLabel = 'John 21:25 · ESV';

  static const String thankYouMessage =
      'Thank you for walking through the Gospel of John these 25 days. Showing up to pray and read, day after day, is no small thing. May these words stay with you, and may you keep believing and find life in his name.';

  final List<Study> studies;
  final PassageReaderAdapter passageReaderAdapter;
  final bool savedOffline;
  final bool isPreview;
  final VerseSharer sharer;

  BeforeReading get _john20Info {
    for (final study in studies.reversed) {
      final info = study.beforeReading;
      if (info != null) {
        return info;
      }
    }
    return const BeforeReading(
      title: 'Read first: John 20',
      text: defaultJohn20Text,
      passage: 'John 20',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);
    final doneStyle = TileStatusStyle.forStatus(context, StudyTileStatus.done);
    final john20 = _john20Info;

    return Scaffold(
      key: const Key('journey_complete_screen'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 36, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ExcludeSemantics(
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: doneStyle.background,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.check_rounded,
                      size: 48,
                      color: doneStyle.foreground,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Semantics(
                header: true,
                child: Text(
                  "You've read through John.",
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              if (savedOffline) ...[
                const SizedBox(height: 8),
                Text(
                  StudyFinishScreen.offlineMessage,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: palette.secondaryInk,
                  ),
                ),
              ],
              if (isPreview) ...[
                const SizedBox(height: 12),
                const PreviewEndingNote(key: Key('journey_preview_note')),
              ],
              const SizedBox(height: 20),
              SoftCard(
                color: palette.isDark
                    ? theme.colorScheme.surfaceContainerHigh
                    : palette.primaryContainer.withValues(alpha: 0.45),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      JOHN_20_31.text,
                      style: readingStyle.copyWith(
                        fontStyle: FontStyle.italic,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      JOHN_20_31.referenceLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.secondaryInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      "This is why John wrote it, and now you've seen it for yourself.",
                      style: theme.textTheme.bodyLarge,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Semantics(
                header: true,
                child: Text(
                  'Your 25 verses',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 12),
              SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < studies.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 20,
                          endIndent: 20,
                          color: theme.colorScheme.outlineVariant,
                        ),
                      _JourneyVerseRow(
                        study: studies[i],
                        onShare: () => VerseShareScreen.open(
                          context,
                          study: studies[i],
                          sharer: sharer,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              BeforeReadingCard(
                title: "If you haven't yet, read John 20",
                text: john20.text,
                passage: john20.passage,
                adapter: passageReaderAdapter,
                buttonKey: const Key('journey_john20_button'),
              ),
              const SizedBox(height: 20),
              SoftCard(
                key: const Key('journey_closing_verse_card'),
                color: palette.isDark
                    ? theme.colorScheme.surfaceContainerHigh
                    : palette.primaryContainer.withValues(alpha: 0.45),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      closingVerseText,
                      style: readingStyle.copyWith(
                        fontStyle: FontStyle.italic,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      closingVerseRefLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.secondaryInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SoftCard(
                key: const Key('journey_thank_you_card'),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Thank you',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: palette.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(thankYouMessage, style: readingStyle),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('journey_done_button'),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JourneyVerseRow extends StatelessWidget {
  const _JourneyVerseRow({required this.study, required this.onShare});

  final Study study;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);
    final accent = studyPartColor(context, study.part);
    final hasVerse = study.verseText != null && study.verseRef != null;

    return Padding(
      key: Key('journey_verse_row_${study.study}'),
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  'Day ${study.study} · ${study.title}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (hasVerse)
                IconButton(
                  key: Key('journey_verse_share_${study.study}'),
                  tooltip: 'Share Day ${study.study} verse',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: onShare,
                  icon: Icon(Icons.ios_share_rounded, size: 20, color: accent),
                ),
            ],
          ),
          if (hasVerse) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                study.verseText!,
                style: readingStyle.copyWith(
                  fontStyle: FontStyle.italic,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${study.verseRef} · ESV',
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.secondaryInk,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
