import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/study.dart';
import '../models/study_progress.dart';
import '../services/feedback_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/passage_reader.dart';
import 'feedback_screen.dart';

/// Displays a single Gospel of John study in the required order:
/// Pray, Read, Intro, What does it say?, What does it mean?, So what? (both
/// questions), and Mark as done.
///
/// Unfinished studies follow a calm guided pace, revealing one section at a
/// time with an 8-second pause before each "Continue" step becomes enabled.
/// Completed studies display every section immediately with no pacing.
class StudyScreen extends StatefulWidget {
  const StudyScreen({
    super.key,
    required this.study,
    required this.progressController,
    required this.passageReaderAdapter,
    required this.feedbackRepository,
  });

  /// Seconds to pause before "Continue" becomes enabled on each guided step.
  static const int paceDelaySeconds = 8;

  /// Total steps in a guided unfinished study:
  /// 1 Pray, 2 Read, 3 Intro, 4 What does it say?, 5 What does it mean?,
  /// 6 So what? (both questions), 7 Mark as done.
  static const int totalGuidedSteps = 7;

  final Study study;
  final StudyProgressController progressController;
  final PassageReaderAdapter passageReaderAdapter;
  final FeedbackRepository feedbackRepository;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _submitting = false;

  // Ephemeral guided-pace state for unfinished studies. Always starts at step 1
  // (Pray) whenever an unfinished study is opened.
  int _revealedSteps = 1;
  int _remainingSeconds = StudyScreen.paceDelaySeconds;
  Timer? _paceTimer;

  @override
  void initState() {
    super.initState();
    final isCompleted = widget.progressController.isCompleted(
      widget.study.study,
    );
    if (isCompleted) {
      _revealedSteps = StudyScreen.totalGuidedSteps;
      _remainingSeconds = 0;
    } else {
      _startPaceTimer();
    }
  }

  @override
  void dispose() {
    _paceTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _startPaceTimer() {
    _paceTimer?.cancel();
    _remainingSeconds = StudyScreen.paceDelaySeconds;
    _paceTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _remainingSeconds = 0;
        });
      } else {
        setState(() {
          _remainingSeconds--;
        });
      }
    });
  }

  void _handleContinue() {
    if (_remainingSeconds > 0 ||
        _revealedSteps >= StudyScreen.totalGuidedSteps) {
      return;
    }
    setState(() {
      _revealedSteps++;
      if (_revealedSteps < StudyScreen.totalGuidedSteps) {
        _startPaceTimer();
      } else {
        _paceTimer?.cancel();
        _remainingSeconds = 0;
      }
    });
  }

  Future<void> _handleMarkAsDone() async {
    if (_submitting) {
      return;
    }
    setState(() => _submitting = true);

    final result = await widget.progressController.markStudyDone(
      widget.study.study,
    );
    if (!mounted) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    switch (result) {
      case MarkStudyDoneResult.completed:
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Day ${widget.study.study} marked as done.'),
            ),
          );
        Navigator.of(context).pop();
      case MarkStudyDoneResult.alreadyCompleted:
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Day ${widget.study.study} was already completed.'),
            ),
          );
        Navigator.of(context).pop();
      case MarkStudyDoneResult.notAllowed:
      case MarkStudyDoneResult.failed:
        setState(() => _submitting = false);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Could not save your completion right now. Check your connection and try again.',
              ),
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);
    final doneStyle = TileStatusStyle.forStatus(context, StudyTileStatus.done);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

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
            final isPaced = !isCompleted;
            final visibleSteps = isPaced
                ? _revealedSteps
                : StudyScreen.totalGuidedSteps;
            final animateSections = isPaced && !reduceMotion;

            if (!isPaced && _paceTimer != null) {
              _paceTimer?.cancel();
              _paceTimer = null;
            }

            final showContinue =
                isPaced && visibleSteps < StudyScreen.totalGuidedSteps;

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
                      color: palette.primary,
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
                      background: doneStyle.background,
                      foreground: doneStyle.foreground,
                      border: doneStyle.border,
                    ),
                  ],
                  const SizedBox(height: 20),

                  // 1. Pray
                  _PacedSection(
                    key: const ValueKey<String>('study_section_pray'),
                    animate: animateSections,
                    child: _StudySectionCard(
                      heading: 'Pray',
                      icon: Icons.volunteer_activism_outlined,
                      body: Text(
                        'Before you begin, ask God to help you understand this passage and respond to Jesus with faith and obedience.',
                        style: readingStyle,
                      ),
                    ),
                  ),

                  // 2. Read (available from step 2 onward and never locks)
                  if (visibleSteps >= 2) ...[
                    const SizedBox(height: 16),
                    _PacedSection(
                      key: const ValueKey<String>('study_section_read'),
                      animate: animateSections,
                      child: PassageReaderSection(
                        passage: widget.study.passage,
                        adapter: widget.passageReaderAdapter,
                      ),
                    ),
                  ],

                  // 3. Intro
                  if (visibleSteps >= 3) ...[
                    const SizedBox(height: 16),
                    _PacedSection(
                      key: const ValueKey<String>('study_section_intro'),
                      animate: animateSections,
                      child: _StudySectionCard(
                        heading: 'Intro',
                        icon: Icons.lightbulb_outline,
                        body: Text(widget.study.intro, style: readingStyle),
                      ),
                    ),
                  ],

                  // 4. What does it say?
                  if (visibleSteps >= 4) ...[
                    const SizedBox(height: 16),
                    _PacedSection(
                      key: const ValueKey<String>('study_section_say'),
                      animate: animateSections,
                      child: _StudySectionCard(
                        heading: 'What does it say?',
                        icon: Icons.menu_book_outlined,
                        body: Text(
                          widget.study.whatDoesItSay,
                          style: readingStyle,
                        ),
                      ),
                    ),
                  ],

                  // 5. What does it mean?
                  if (visibleSteps >= 5) ...[
                    const SizedBox(height: 16),
                    _PacedSection(
                      key: const ValueKey<String>('study_section_mean'),
                      animate: animateSections,
                      child: _StudySectionCard(
                        heading: 'What does it mean?',
                        icon: Icons.psychology_alt_outlined,
                        body: Text(
                          widget.study.whatDoesItMean,
                          style: readingStyle,
                        ),
                      ),
                    ),
                  ],

                  // 6. So what? (both questions)
                  if (visibleSteps >= 6) ...[
                    const SizedBox(height: 16),
                    _PacedSection(
                      key: const ValueKey<String>('study_section_so_what'),
                      animate: animateSections,
                      child: _StudySectionCard(
                        heading: 'So what?',
                        icon: Icons.favorite_outline,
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
                                      color: palette.primary,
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
                    ),
                  ],

                  // Guided-pace Continue button below the newest section
                  if (showContinue) ...[
                    const SizedBox(height: 20),
                    _GuidedContinueControls(
                      remainingSeconds: _remainingSeconds,
                      totalSeconds: StudyScreen.paceDelaySeconds,
                      onContinue: _handleContinue,
                    ),
                  ],

                  // 7. Mark as done (or Completed confirmation when rereading)
                  if (visibleSteps >= StudyScreen.totalGuidedSteps) ...[
                    const SizedBox(height: 24),
                    if (canMarkDone)
                      _PacedSection(
                        key: const ValueKey<String>('study_section_done'),
                        animate: animateSections,
                        child: FilledButton.icon(
                          key: const Key('mark_as_done_button'),
                          onPressed: _submitting ? null : _handleMarkAsDone,
                          icon: const Icon(Icons.check),
                          label: Text(_submitting ? 'Saving…' : 'Mark as done'),
                        ),
                      )
                    else if (isCompleted)
                      _StatusBanner(
                        icon: Icons.check_circle,
                        text: 'Study completed',
                        background: doneStyle.background,
                        foreground: doneStyle.foreground,
                        border: doneStyle.border,
                      ),
                  ],

                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.center,
                    child: TextButton(
                      key: const Key('study_report_problem_button'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: palette.secondaryInk,
                      ),
                      onPressed: () => FeedbackScreen.open(
                        context,
                        repository: widget.feedbackRepository,
                        initialType: FeedbackType.bug,
                      ),
                      child: const Text('Report a problem'),
                    ),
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

/// Fades a newly revealed study section in when motion is enabled, or renders
/// it immediately with no animation when system reduce-motion / remove-animations
/// is enabled (or on completed studies).
class _PacedSection extends StatefulWidget {
  const _PacedSection({super.key, required this.animate, required this.child});

  static const Duration fadeDuration = Duration(milliseconds: 450);

  final bool animate;
  final Widget child;

  @override
  State<_PacedSection> createState() => _PacedSectionState();
}

class _PacedSectionState extends State<_PacedSection>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _opacity;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      final controller = AnimationController(
        vsync: this,
        duration: _PacedSection.fadeDuration,
      );
      _controller = controller;
      _opacity = CurvedAnimation(parent: controller, curve: Curves.easeOut);
      controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _PacedSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.animate && _controller != null) {
      _controller?.dispose();
      _controller = null;
      _opacity = null;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final opacity = _opacity;
    if (!widget.animate || opacity == null) {
      return widget.child;
    }
    return FadeTransition(opacity: opacity, child: widget.child);
  }
}

class _GuidedContinueControls extends StatelessWidget {
  const _GuidedContinueControls({
    required this.remainingSeconds,
    required this.totalSeconds,
    required this.onContinue,
  });

  final int remainingSeconds;
  final int totalSeconds;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final isReady = remainingSeconds <= 0;
    final progress = totalSeconds > 0
        ? ((totalSeconds - remainingSeconds) / totalSeconds).clamp(0.0, 1.0)
        : 1.0;

    return Column(
      key: const Key('study_pace_controls'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            key: const Key('study_pace_progress'),
            value: progress,
            minHeight: 6,
            backgroundColor: palette.primaryContainer,
            valueColor: AlwaysStoppedAnimation<Color>(palette.primary),
            semanticsLabel: isReady
                ? 'Ready to continue'
                : 'Continue available in $remainingSeconds seconds',
          ),
        ),
        const SizedBox(height: 8),
        Text(
          isReady
              ? 'Ready when you are'
              : 'Continue available in ${remainingSeconds}s',
          key: const Key('study_pace_hint'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isReady ? palette.primary : palette.secondaryInk,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('study_continue_button'),
          onPressed: isReady ? onContinue : null,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}

class _StudySectionCard extends StatelessWidget {
  const _StudySectionCard({
    required this.heading,
    required this.icon,
    required this.body,
  });

  final String heading;
  final IconData icon;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ExcludeSemantics(
                  child: Icon(icon, size: 22, color: palette.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      heading,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: palette.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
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
        borderRadius: BorderRadius.circular(14),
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
