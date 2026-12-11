import 'package:material_ui/material_ui.dart';

import '../models/study.dart';
import '../models/study_progress.dart';
import '../theme/app_theme.dart';
import '../widgets/lesson_header.dart';
import '../widgets/soft_card.dart';
import '../widgets/verse_share.dart';

/// A quiet close after "Mark as done": a word of thanks, the verse to carry,
/// what comes next, and a way to share the verse.
class StudyFinishScreen extends StatelessWidget {
  const StudyFinishScreen({
    super.key,
    required this.study,
    this.nextStudy,
    this.savedOffline = false,
    this.isPreview = false,
    this.completedCount,
    this.totalStudies = 25,
    this.sharer = const SystemVerseSharer(),
  });

  static const String offlineMessage =
      "Saved on this phone. It will sync when you're back online.";

  static const String previewMessage = "Preview. This day isn't marked done.";

  /// Plain-language progress line using the member's real completed count.
  ///
  /// - Normally: `"7 of 25 done. 18 to go."`
  /// - 5 or fewer left: `"Only 3 days to go."`
  /// - 1 left: `"Just one day left."`
  static String progressLine({
    required int completedCount,
    int totalStudies = 25,
  }) {
    final clampedDone = completedCount.clamp(0, totalStudies);
    final remaining = totalStudies - clampedDone;
    if (remaining == 1) {
      return 'Just one day left.';
    }
    if (remaining >= 2 && remaining <= 5) {
      return 'Only $remaining days to go.';
    }
    if (remaining == 0) {
      return '$totalStudies of $totalStudies done.';
    }
    return '$clampedDone of $totalStudies done. $remaining to go.';
  }

  final Study study;
  final Study? nextStudy;
  final bool savedOffline;
  final bool isPreview;
  final int? completedCount;
  final int totalStudies;
  final VerseSharer sharer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final done = TileStatusStyle.forStatus(context, StudyTileStatus.done);
    final hasVerse = study.verseText != null && study.verseRef != null;
    final showProgress =
        !isPreview &&
        completedCount != null &&
        completedCount! > 0 &&
        totalStudies > 0;
    final progressValue = showProgress
        ? (completedCount! / totalStudies).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 40, 20, 24),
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
                      color: done.background,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.check_rounded,
                      size: 48,
                      color: done.foreground,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(
                  'Day ${study.study} done',
                  key: const Key('finish_title'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              if (showProgress) ...[
                const SizedBox(height: 14),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        key: const Key('finish_progress_bar'),
                        value: progressValue,
                        minHeight: 6,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        color: palette.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  progressLine(
                    completedCount: completedCount!,
                    totalStudies: totalStudies,
                  ),
                  key: const Key('finish_progress_text'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: palette.secondaryInk,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                savedOffline
                    ? offlineMessage
                    : 'Thank you for making time today.',
                key: const Key('finish_message'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
              if (isPreview) ...[
                const SizedBox(height: 12),
                const PreviewEndingNote(key: Key('finish_preview_note')),
              ],
              if (hasVerse) ...[
                const SizedBox(height: 24),
                CarryVerseCard(study: study),
              ],
              if (nextStudy != null) ...[
                const SizedBox(height: 14),
                SoftCard(
                  key: const Key('finish_up_next'),
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.primaryContainer,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            studyMotifIcon(nextStudy!.motif),
                            size: 24,
                            color: palette.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Up next · Day ${nextStudy!.study}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: palette.secondaryInk,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              nextStudy!.title,
                              style: theme.textTheme.titleMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 28),
              if (hasVerse) ...[
                OutlinedButton.icon(
                  key: const Key('finish_share_button'),
                  onPressed: () => VerseShareScreen.open(
                    context,
                    study: study,
                    sharer: sharer,
                  ),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('Share verse'),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton(
                key: const Key('finish_done_button'),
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

/// Small calm note shown on ending screens opened in review/preview mode.
class PreviewEndingNote extends StatelessWidget {
  const PreviewEndingNote({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.colorScheme.outlineVariant, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.visibility_outlined,
                size: 16,
                color: palette.secondaryInk,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                StudyFinishScreen.previewMessage,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
