import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/local_settings_controller.dart';
import '../models/study.dart';
import '../models/study_notes.dart';
import '../models/study_progress.dart';
import '../services/feedback_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/favourite_button.dart';
import '../widgets/lesson_header.dart';
import '../widgets/passage_reader.dart';
import '../widgets/share_question_sheet.dart';
import '../widgets/study_note_field.dart';
import '../widgets/verse_share.dart';
import 'feedback_screen.dart';
import 'journey_complete_screen.dart';
import 'study_finish_screen.dart';

/// Displays a single Gospel of John study in the required order:
/// Pray, Intro, Read, What does it say?, What does it mean?, So what? (both
/// questions), and Mark as done.
///
/// Unfinished studies follow a guided pace, revealing one section at a time
/// when the user taps "Continue". Completed studies display every section
/// immediately with no pacing.
class StudyScreen extends StatefulWidget {
  const StudyScreen({
    super.key,
    required this.study,
    required this.progressController,
    required this.passageReaderAdapter,
    required this.feedbackRepository,
    this.nextStudy,
    this.allStudies,
    this.settingsController,
    this.timePickerBuilder,
    this.verseSharer = const SystemVerseSharer(),
    this.onOpenStudy,
    this.mailtoLauncher,
    this.textSharer,
  });

  /// Total steps in a guided unfinished study:
  /// 1 Pray, 2 Intro, 3 Read, 4 What does it say?, 5 What does it mean?,
  /// 6 So what? (both questions), 7 Mark as done.
  static const int totalGuidedSteps = 7;

  final Study study;
  final StudyProgressController progressController;
  final PassageReaderAdapter passageReaderAdapter;
  final FeedbackRepository feedbackRepository;

  /// The following lesson, shown on the finish screen as "Up next".
  final Study? nextStudy;

  /// Full ordered list of all 25 studies, passed to [JourneyCompleteScreen]
  /// when the final day is completed.
  final List<Study>? allStudies;

  final LocalSettingsController? settingsController;
  final Future<TimeOfDay?> Function(BuildContext context, TimeOfDay initial)?
  timePickerBuilder;
  final VerseSharer verseSharer;
  final ValueChanged<Study>? onOpenStudy;
  final Future<bool> Function(Uri uri)? mailtoLauncher;
  final Future<void> Function(String text)? textSharer;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _soWhatSecondKey = GlobalKey();
  late final List<GlobalKey> _sectionKeys;
  late final AppLifecycleListener _lifecycleListener;

  static const Duration _continueCooldown = Duration(milliseconds: 250);

  bool _submitting = false;
  bool _awaitingEsvResume = false;
  Timer? _continueCooldownTimer;

  // Ephemeral guided-pace state for unfinished studies. Always starts at step 1
  // (Pray) whenever an unfinished study is opened.
  int _revealedSteps = 1;
  bool _soWhatSecondRevealed = false;

  @override
  void initState() {
    super.initState();
    _sectionKeys = List<GlobalKey>.generate(6, (_) => GlobalKey());
    _lifecycleListener = AppLifecycleListener(onResume: _handleAppResumed);
    if (widget.progressController.isCompleted(widget.study.study)) {
      _revealedSteps = StudyScreen.totalGuidedSteps;
      _soWhatSecondRevealed = true;
    } else if (widget.study.soWhat.length <= 1) {
      _soWhatSecondRevealed = true;
    }
  }

  @override
  void dispose() {
    _continueCooldownTimer?.cancel();
    _lifecycleListener.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool get _isContinueCoolingDown => _continueCooldownTimer?.isActive ?? false;

  void _startContinueCooldown() {
    _continueCooldownTimer?.cancel();
    _continueCooldownTimer = Timer(_continueCooldown, () {
      _continueCooldownTimer = null;
    });
  }

  void _handlePassageOpened() {
    _awaitingEsvResume = true;
  }

  void _scrollToSection(int index, {int durationMs = 350}) {
    if (!mounted || index < 0 || index >= _sectionKeys.length) {
      return;
    }
    final targetContext = _sectionKeys[index].currentContext;
    if (targetContext == null) {
      return;
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Scrollable.ensureVisible(
      targetContext,
      duration: reduceMotion
          ? Duration.zero
          : Duration(milliseconds: durationMs),
      curve: Curves.easeOut,
      alignment: 0.1,
    );
  }

  void _handleAppResumed() {
    if (!_awaitingEsvResume || !mounted) {
      return;
    }
    _awaitingEsvResume = false;
    final isCompleted = widget.progressController.isCompleted(
      widget.study.study,
    );
    final visibleSteps = isCompleted
        ? StudyScreen.totalGuidedSteps
        : _revealedSteps;
    final newestIndex = (visibleSteps - 1).clamp(0, _sectionKeys.length - 1);
    _scrollToSection(newestIndex, durationMs: 300);
  }

  void _handleRevealSecondSoWhat() {
    if (_soWhatSecondRevealed || _isContinueCoolingDown) {
      return;
    }
    _startContinueCooldown();
    setState(() {
      _soWhatSecondRevealed = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final targetContext = _soWhatSecondKey.currentContext;
      if (targetContext == null) {
        return;
      }
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      Scrollable.ensureVisible(
        targetContext,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        alignment: 0.2,
      );
    });
  }

  void _handleContinue() {
    if (_revealedSteps >= StudyScreen.totalGuidedSteps ||
        _isContinueCoolingDown) {
      return;
    }
    _startContinueCooldown();
    setState(() {
      _revealedSteps++;
    });
    final revealedIndex = _revealedSteps - 1;
    if (revealedIndex >= 1 && revealedIndex < _sectionKeys.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToSection(revealedIndex);
      });
    }
  }

  void _handlePreviewEnding() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final isFinalDay =
        widget.study.study == widget.progressController.totalStudies;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => isFinalDay
            ? JourneyCompleteScreen(
                studies: widget.allStudies ?? [widget.study],
                passageReaderAdapter: widget.passageReaderAdapter,
                isPreview: true,
                sharer: widget.verseSharer,
                settingsController: widget.settingsController,
                feedbackRepository: widget.feedbackRepository,
                onOpenStudy: widget.onOpenStudy,
                mailtoLauncher: widget.mailtoLauncher,
                notesSharer: widget.textSharer,
              )
            : StudyFinishScreen(
                study: widget.study,
                nextStudy: widget.nextStudy,
                isPreview: true,
                settingsController: widget.settingsController,
                sharer: widget.verseSharer,
              ),
      ),
    );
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
      case MarkStudyDoneResult.savedOffline:
        messenger.hideCurrentSnackBar();
        final savedOffline = result == MarkStudyDoneResult.savedOffline;
        final isFinalDay =
            widget.study.study == widget.progressController.totalStudies;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => isFinalDay
                ? JourneyCompleteScreen(
                    studies: widget.allStudies ?? [widget.study],
                    passageReaderAdapter: widget.passageReaderAdapter,
                    savedOffline: savedOffline,
                    sharer: widget.verseSharer,
                    settingsController: widget.settingsController,
                    feedbackRepository: widget.feedbackRepository,
                    onOpenStudy: widget.onOpenStudy,
                    mailtoLauncher: widget.mailtoLauncher,
                    notesSharer: widget.textSharer,
                  )
                : StudyFinishScreen(
                    study: widget.study,
                    nextStudy: widget.nextStudy,
                    savedOffline: savedOffline,
                    completedCount: widget.progressController.completedCount,
                    totalStudies: widget.progressController.totalStudies,
                    remainingActiveDays:
                        widget.progressController.remainingActiveDays,
                    settingsController: widget.settingsController,
                    timePickerBuilder: widget.timePickerBuilder,
                    sharer: widget.verseSharer,
                  ),
          ),
        );
      case MarkStudyDoneResult.alreadyCompleted:
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Day ${widget.study.study} was already completed.'),
            ),
          );
        Navigator.of(context).pop();
      case MarkStudyDoneResult.networkError:
        setState(() => _submitting = false);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Could not save right now. Check your connection and try again.',
              ),
            ),
          );
      case MarkStudyDoneResult.groupClosed:
        setState(() => _submitting = false);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'This study group has closed. Your progress so far is still here.',
              ),
            ),
          );
      case MarkStudyDoneResult.notAllowed:
      case MarkStudyDoneResult.failed:
        setState(() => _submitting = false);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                "Couldn't save this study. Please try again later, or send feedback from Settings.",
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

    return ListenableBuilder(
      listenable: widget.progressController,
      builder: (context, _) {
        final isCompleted = widget.progressController.isCompleted(
          widget.study.study,
        );
        final canMarkDone = widget.progressController.canMarkDone(
          widget.study.study,
        );
        final canPreviewEnding =
            !canMarkDone &&
            !isCompleted &&
            widget.progressController.allLessonsOpenForReading;
        final isPaced = !isCompleted;
        final visibleSteps = isPaced
            ? _revealedSteps
            : StudyScreen.totalGuidedSteps;
        final animateSections = isPaced && !reduceMotion;
        final soWhatHasSecond = widget.study.soWhat.length > 1;
        final showSecondSoWhat =
            !isPaced || _soWhatSecondRevealed || !soWhatHasSecond;
        final waitingForSoWhatContinue =
            isPaced && visibleSteps == 6 && !showSecondSoWhat;
        final showContinue =
            isPaced &&
            visibleSteps < StudyScreen.totalGuidedSteps &&
            !waitingForSoWhatContinue;

        Widget? pinnedActionButton;
        if (waitingForSoWhatContinue) {
          pinnedActionButton = FilledButton(
            key: const Key('so_what_continue_button'),
            onPressed: _handleRevealSecondSoWhat,
            child: const Text('Continue'),
          );
        } else if (showContinue) {
          pinnedActionButton = FilledButton(
            key: const Key('study_continue_button'),
            onPressed: _handleContinue,
            child: const Text('Continue'),
          );
        } else if (visibleSteps >= StudyScreen.totalGuidedSteps) {
          if (canMarkDone) {
            pinnedActionButton = FilledButton.icon(
              key: const Key('mark_as_done_button'),
              onPressed: _submitting ? null : _handleMarkAsDone,
              icon: const Icon(Icons.check),
              label: Text(_submitting ? 'Saving…' : 'Mark as done'),
            );
          } else if (canPreviewEnding) {
            pinnedActionButton = FilledButton.icon(
              key: const Key('preview_ending_button'),
              onPressed: _handlePreviewEnding,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: const Text('See the ending'),
            );
          }
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(
              'Day ${widget.study.study} of ${widget.progressController.totalStudies}',
            ),
            actions: [
              FavouriteStudyButton(
                key: const Key('study_favourite_button'),
                studyNumber: widget.study.study,
                settingsController: widget.settingsController,
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: SafeArea(
            bottom: pinnedActionButton == null,
            child: SingleChildScrollView(
              key: PageStorageKey<String>('study_scroll_${widget.study.study}'),
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LessonHeader(
                    study: widget.study,
                    totalStudies: widget.progressController.totalStudies,
                  ),
                  if (isCompleted) ...[
                    const SizedBox(height: 12),
                    _StatusBanner(
                      icon: Icons.check_circle,
                      text: 'Completed, reading again',
                      background: doneStyle.background,
                      foreground: doneStyle.foreground,
                      border: doneStyle.border,
                    ),
                  ],
                  const SizedBox(height: 20),

                  // Optional bridge reading (e.g. John 20 before Day 25).
                  if (widget.study.beforeReading != null) ...[
                    BeforeReadingCard(
                      key: const Key('study_before_reading_card'),
                      title: widget.study.beforeReading!.title,
                      text: widget.study.beforeReading!.text,
                      passage: widget.study.beforeReading!.passage,
                      adapter: widget.passageReaderAdapter,
                      buttonKey: const Key('study_before_reading_button'),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // 1. Pray
                  KeyedSubtree(
                    key: _sectionKeys[0],
                    child: _PacedSection(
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
                  ),

                  // 2. Intro
                  if (visibleSteps >= 2) ...[
                    const SizedBox(height: 16),
                    KeyedSubtree(
                      key: _sectionKeys[1],
                      child: _PacedSection(
                        key: const ValueKey<String>('study_section_intro'),
                        animate: animateSections,
                        child: _StudySectionCard(
                          heading: 'Intro',
                          icon: Icons.lightbulb_outline,
                          body: Text(widget.study.intro, style: readingStyle),
                        ),
                      ),
                    ),
                  ],

                  // 3. Read (available from step 3 onward and never locks)
                  if (visibleSteps >= 3) ...[
                    const SizedBox(height: 16),
                    KeyedSubtree(
                      key: _sectionKeys[2],
                      child: _PacedSection(
                        key: const ValueKey<String>('study_section_read'),
                        animate: animateSections,
                        child: PassageReaderSection(
                          passage: widget.study.passage,
                          adapter: widget.passageReaderAdapter,
                          onPassageOpened: _handlePassageOpened,
                        ),
                      ),
                    ),
                  ],

                  // 4. What does it say?
                  if (visibleSteps >= 4) ...[
                    const SizedBox(height: 16),
                    KeyedSubtree(
                      key: _sectionKeys[3],
                      child: _PacedSection(
                        key: const ValueKey<String>('study_section_say'),
                        animate: animateSections,
                        child: _StudySectionCard(
                          heading: 'What does it say?',
                          icon: Icons.menu_book_outlined,
                          trailing: ShareQuestionButton(
                            key: const Key('share_question_say'),
                            question: widget.study.whatDoesItSay,
                            passage: widget.study.passage,
                            settingsController: widget.settingsController,
                            questionSharer: widget.textSharer,
                          ),
                          body: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                widget.study.whatDoesItSay,
                                style: readingStyle,
                              ),
                              if (widget.settingsController != null) ...[
                                const SizedBox(height: 10),
                                StudyNoteField(
                                  studyNumber: widget.study.study,
                                  question: StudyQuestionKey.say,
                                  settingsController: widget.settingsController,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],

                  // 5. What does it mean?
                  if (visibleSteps >= 5) ...[
                    const SizedBox(height: 16),
                    KeyedSubtree(
                      key: _sectionKeys[4],
                      child: _PacedSection(
                        key: const ValueKey<String>('study_section_mean'),
                        animate: animateSections,
                        child: _StudySectionCard(
                          heading: 'What does it mean?',
                          icon: Icons.psychology_alt_outlined,
                          trailing: ShareQuestionButton(
                            key: const Key('share_question_mean'),
                            question: widget.study.whatDoesItMean,
                            passage: widget.study.passage,
                            settingsController: widget.settingsController,
                            questionSharer: widget.textSharer,
                          ),
                          body: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                widget.study.whatDoesItMean,
                                style: readingStyle,
                              ),
                              if (widget.settingsController != null) ...[
                                const SizedBox(height: 10),
                                StudyNoteField(
                                  studyNumber: widget.study.study,
                                  question: StudyQuestionKey.mean,
                                  settingsController: widget.settingsController,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],

                  // 6. So what? (first question first, then pinned Continue
                  // reveals the second question; completed studies show both).
                  if (visibleSteps >= 6) ...[
                    const SizedBox(height: 16),
                    KeyedSubtree(
                      key: _sectionKeys[5],
                      child: _PacedSection(
                        key: const ValueKey<String>('study_section_so_what'),
                        animate: animateSections,
                        child: _StudySectionCard(
                          heading: 'So what?',
                          icon: Icons.favorite_outline,
                          body: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.study.soWhat.isNotEmpty) ...[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '1. ',
                                      style: readingStyle.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: palette.primary,
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        widget.study.soWhat.first,
                                        style: readingStyle,
                                      ),
                                    ),
                                    ShareQuestionButton(
                                      key: const Key(
                                        'share_question_so_what_1',
                                      ),
                                      question: widget.study.soWhat.first,
                                      passage: widget.study.passage,
                                      settingsController:
                                          widget.settingsController,
                                      questionSharer: widget.textSharer,
                                    ),
                                  ],
                                ),
                                if (widget.settingsController != null) ...[
                                  const SizedBox(height: 8),
                                  StudyNoteField(
                                    studyNumber: widget.study.study,
                                    question: StudyQuestionKey.soWhat1,
                                    settingsController:
                                        widget.settingsController,
                                  ),
                                ],
                              ],
                              if (soWhatHasSecond && showSecondSoWhat)
                                for (
                                  var i = 1;
                                  i < widget.study.soWhat.length;
                                  i++
                                ) ...[
                                  const SizedBox(height: 14),
                                  KeyedSubtree(
                                    key: i == 1 ? _soWhatSecondKey : null,
                                    child: _PacedSection(
                                      key: ValueKey<String>(
                                        'study_so_what_question_${i + 1}',
                                      ),
                                      animate: animateSections,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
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
                                              ShareQuestionButton(
                                                key: Key(
                                                  'share_question_so_what_${i + 1}',
                                                ),
                                                question:
                                                    widget.study.soWhat[i],
                                                passage: widget.study.passage,
                                                settingsController:
                                                    widget.settingsController,
                                                questionSharer:
                                                    widget.textSharer,
                                              ),
                                            ],
                                          ),
                                          if (i == 1 &&
                                              widget.settingsController !=
                                                  null) ...[
                                            const SizedBox(height: 8),
                                            StudyNoteField(
                                              studyNumber: widget.study.study,
                                              question:
                                                  StudyQuestionKey.soWhat2,
                                              settingsController:
                                                  widget.settingsController,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],

                  // Carry this verse, shown inline when rereading a completed study
                  if (visibleSteps >= StudyScreen.totalGuidedSteps &&
                      !canMarkDone &&
                      !canPreviewEnding &&
                      widget.study.verseText != null &&
                      widget.study.verseRef != null) ...[
                    const SizedBox(height: 16),
                    _PacedSection(
                      key: const ValueKey<String>('study_section_verse'),
                      animate: animateSections,
                      child: CarryVerseCard(
                        study: widget.study,
                        onShare: () => VerseShareScreen.open(
                          context,
                          study: widget.study,
                          sharer: widget.verseSharer,
                        ),
                      ),
                    ),
                  ],

                  // Completed confirmation when rereading
                  if (visibleSteps >= StudyScreen.totalGuidedSteps &&
                      isCompleted &&
                      !canMarkDone) ...[
                    const SizedBox(height: 24),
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
            ),
          ),
          bottomNavigationBar: pinnedActionButton == null
              ? null
              : DecoratedBox(
                  key: const Key('study_bottom_action_bar'),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    border: Border(
                      top: BorderSide(
                        color: theme.colorScheme.outlineVariant,
                        width: 1,
                      ),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                      child: SizedBox(
                        width: double.infinity,
                        child: pinnedActionButton,
                      ),
                    ),
                  ),
                ),
        );
      },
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

class _StudySectionCard extends StatelessWidget {
  const _StudySectionCard({
    required this.heading,
    required this.icon,
    required this.body,
    this.trailing,
  });

  final String heading;
  final IconData icon;
  final Widget body;
  final Widget? trailing;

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
                ?trailing,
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
