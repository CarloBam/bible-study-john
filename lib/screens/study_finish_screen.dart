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
    this.sharer = const SystemVerseSharer(),
  });

  static const String offlineMessage =
      "Saved on this phone. It will sync when you're back online.";

  final Study study;
  final Study? nextStudy;
  final bool savedOffline;
  final VerseSharer sharer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final done = TileStatusStyle.forStatus(context, StudyTileStatus.done);
    final hasVerse = study.verseText != null && study.verseRef != null;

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
