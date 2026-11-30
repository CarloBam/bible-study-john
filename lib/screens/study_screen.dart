import 'package:material_ui/material_ui.dart';

import '../models/study.dart';
import '../models/study_progress.dart';
import '../theme/app_theme.dart';
import '../widgets/passage_reader.dart';

/// Displays a single Gospel of John study in the required order:
/// Read, Pray, Intro, What does it say?, What does it mean?, So what? (both
/// questions), and Mark as done.
class StudyScreen extends StatefulWidget {
  const StudyScreen({
    super.key,
    required this.study,
    required this.progressController,
    required this.passageReaderAdapter,
  });

  final Study study;
  final LocalStudyProgressController progressController;
  final PassageReaderAdapter passageReaderAdapter;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _submitting = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _handleMarkAsDone() {
    if (_submitting) {
      return;
    }
    _submitting = true;
    final marked = widget.progressController.markStudyDone(widget.study.study);
    if (!mounted) {
      return;
    }
    if (marked) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Day ${widget.study.study} marked as done.')),
        );
      Navigator.of(context).pop();
    } else {
      _submitting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final readingStyle = AppTheme.readingStyle(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Day ${widget.study.study} of ${widget.progressController.totalStudies}',
        ),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.progressController,
          builder: (context, _) {
            final isCompleted = widget.progressController.isCompleted(
              widget.study.study,
            );
            final canMarkDone = widget.progressController.canMarkDone(
              widget.study.study,
            );

            return SingleChildScrollView(
              key: PageStorageKey<String>('study_scroll_${widget.study.study}'),
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Day ${widget.study.study} of ${widget.progressController.totalStudies}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.study.title,
                    style: theme.textTheme.headlineMedium,
                  ),
                  if (isCompleted) ...[
                    const SizedBox(height: 12),
                    _StatusBanner(
                      icon: Icons.check_circle,
                      text: 'Completed — reading again',
                      background: TileStatusStyle.forStatus(
                        StudyTileStatus.done,
                      ).background,
                      foreground: TileStatusStyle.forStatus(
                        StudyTileStatus.done,
                      ).foreground,
                      border: TileStatusStyle.forStatus(StudyTileStatus.done)
                          .border,
                    ),
                  ],
                  const SizedBox(height: 20),

                  // 1. Read
                  PassageReaderSection(
                    passage: widget.study.passage,
                    adapter: widget.passageReaderAdapter,
                  ),
                  const SizedBox(height: 16),

                  // 2. Pray
                  _StudySectionCard(
                    heading: 'Pray',
                    body: Text(
                      'Before you begin, ask God to help you understand this passage and respond to Jesus with faith and obedience.',
                      style: readingStyle,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 3. Intro
                  _StudySectionCard(
                    heading: 'Intro',
                    body: Text(widget.study.intro, style: readingStyle),
                  ),
                  const SizedBox(height: 16),

                  // 4. What does it say?
                  _StudySectionCard(
                    heading: 'What does it say?',
                    body: Text(widget.study.whatDoesItSay, style: readingStyle),
                  ),
                  const SizedBox(height: 16),

                  // 5. What does it mean?
                  _StudySectionCard(
                    heading: 'What does it mean?',
                    body: Text(
                      widget.study.whatDoesItMean,
                      style: readingStyle,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 6. So what? (both questions)
                  _StudySectionCard(
                    heading: 'So what?',
                    body: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          var i = 0;
                          i < widget.study.soWhat.length;
                          i++
                        ) ...[
                          if (i > 0) const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${i + 1}. ',
                                style: readingStyle.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primary,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  widget.study.soWhat[i],
                                  style: readingStyle,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // 7. Mark as done (or Completed confirmation when rereading)
                  if (canMarkDone)
                    FilledButton.icon(
                      key: const Key('mark_as_done_button'),
                      onPressed: _handleMarkAsDone,
                      icon: const Icon(Icons.check),
                      label: const Text('Mark as done'),
                    )
                  else if (isCompleted)
                    _StatusBanner(
                      icon: Icons.check_circle,
                      text: 'Study completed',
                      background: TileStatusStyle.forStatus(
                        StudyTileStatus.done,
                      ).background,
                      foreground: TileStatusStyle.forStatus(
                        StudyTileStatus.done,
                      ).foreground,
                      border: TileStatusStyle.forStatus(StudyTileStatus.done)
                          .border,
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StudySectionCard extends StatelessWidget {
  const _StudySectionCard({required this.heading, required this.body});

  final String heading;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                heading,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppTheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 10),
            body,
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.icon,
    required this.text,
    required this.background,
    required this.foreground,
    required this.border,
  });

  final IconData icon;
  final String text;
  final Color background;
  final Color foreground;
  final Color border;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(icon, color: foreground, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.labelLarge?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}
