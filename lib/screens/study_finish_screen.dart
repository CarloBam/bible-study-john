import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../models/local_settings_controller.dart';
import '../models/study.dart';
import '../models/study_progress.dart';
import '../theme/app_theme.dart';
import '../widgets/favourite_button.dart';
import '../widgets/lesson_header.dart';
import '../widgets/soft_card.dart';
import '../widgets/verse_share.dart';

/// A quiet close after "Mark as done": a word of thanks, the verse to carry,
/// what comes next, and a way to share the verse.
class StudyFinishScreen extends StatefulWidget {
  const StudyFinishScreen({
    super.key,
    required this.study,
    this.nextStudy,
    this.savedOffline = false,
    this.isPreview = false,
    this.completedCount,
    this.totalStudies = 25,
    this.remainingActiveDays = 0,
    this.settingsController,
    this.timePickerBuilder,
    this.sharer = const SystemVerseSharer(),
  });

  static const String offlineMessage =
      "Saved on this phone. It will sync when you're back online.";

  static const String previewMessage = "Preview. This day isn't marked done.";

  static const String reminderOfferMessage =
      'Would a daily reminder help? You can change this anytime in Settings.';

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
  final int remainingActiveDays;
  final LocalSettingsController? settingsController;
  final Future<TimeOfDay?> Function(BuildContext context, TimeOfDay initial)?
  timePickerBuilder;
  final VerseSharer sharer;

  @override
  State<StudyFinishScreen> createState() => _StudyFinishScreenState();
}

class _StudyFinishScreenState extends State<StudyFinishScreen> {
  bool _showReminderOffer = false;
  bool _settingUpReminder = false;

  @override
  void initState() {
    super.initState();
    final settings = widget.settingsController;
    final shouldOffer =
        !widget.isPreview &&
        widget.completedCount == 1 &&
        settings != null &&
        settings.remindersSupported &&
        !settings.reminderEnabled &&
        !settings.finishReminderOfferSeen &&
        widget.remainingActiveDays > 0;
    _showReminderOffer = shouldOffer;
    if (shouldOffer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(settings.markFinishReminderOfferSeen());
      });
    }
  }

  Future<TimeOfDay?> _pickTime(TimeOfDay initial) {
    final override = widget.timePickerBuilder;
    if (override != null) {
      return override(context, initial);
    }
    return showTimePicker(
      context: context,
      initialTime: initial,
      helpText: 'Select daily reminder time',
    );
  }

  Future<void> _handleAcceptReminder() async {
    final settings = widget.settingsController;
    if (settings == null || _settingUpReminder) {
      return;
    }
    setState(() => _settingUpReminder = true);
    try {
      final result = await settings.setReminderEnabled(
        true,
        remainingActiveDays: widget.remainingActiveDays,
      );
      if (!mounted) {
        return;
      }

      if (result == ReminderEnableResult.closed) {
        setState(() => _showReminderOffer = false);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Reminders are unavailable because this study group has closed.',
              ),
            ),
          );
        return;
      }

      if (result == ReminderEnableResult.permissionDenied) {
        setState(() => _showReminderOffer = false);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Notifications are off. You can turn on reminders anytime in Settings.',
              ),
            ),
          );
        return;
      }

      if (result != ReminderEnableResult.enabled) {
        setState(() => _showReminderOffer = false);
        return;
      }

      final picked = await _pickTime(settings.reminderTime.toTimeOfDay());
      if (!mounted) {
        return;
      }
      if (picked != null) {
        final chosen = ReminderTime.fromTimeOfDay(picked);
        await settings.setReminderTime(
          chosen,
          remainingActiveDays: widget.remainingActiveDays,
        );
      }
      if (!mounted) {
        return;
      }
      setState(() => _showReminderOffer = false);
      final formatted = settings.reminderTime.format24Hour();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Daily reminder set for around $formatted.')),
        );
    } finally {
      if (mounted) {
        setState(() => _settingUpReminder = false);
      }
    }
  }

  void _handleDismissReminder() {
    setState(() => _showReminderOffer = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final done = TileStatusStyle.forStatus(context, StudyTileStatus.done);
    final hasVerse =
        widget.study.verseText != null && widget.study.verseRef != null;
    final isHalfway = !widget.isPreview && widget.study.study == 13;
    final effectiveCompleted = widget.completedCount ?? (isHalfway ? 13 : null);
    final showProgress =
        !widget.isPreview &&
        effectiveCompleted != null &&
        effectiveCompleted > 0 &&
        widget.totalStudies > 0;
    final progressValue = showProgress
        ? (effectiveCompleted / widget.totalStudies).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            widget.settingsController != null ? 12 : 40,
            20,
            24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.settingsController != null) ...[
                Align(
                  alignment: Alignment.centerRight,
                  child: FavouriteStudyButton(
                    key: const Key('finish_favourite_button'),
                    studyNumber: widget.study.study,
                    settingsController: widget.settingsController,
                  ),
                ),
                const SizedBox(height: 4),
              ],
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
                  isHalfway
                      ? 'Halfway through John'
                      : 'Day ${widget.study.study} done',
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
                  isHalfway
                      ? "13 of 25 done. You're more than halfway there."
                      : StudyFinishScreen.progressLine(
                          completedCount: effectiveCompleted,
                          totalStudies: widget.totalStudies,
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
                widget.savedOffline
                    ? StudyFinishScreen.offlineMessage
                    : 'Thank you for making time today.',
                key: const Key('finish_message'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
              if (widget.isPreview) ...[
                const SizedBox(height: 12),
                const PreviewEndingNote(key: Key('finish_preview_note')),
              ],
              if (_showReminderOffer) ...[
                const SizedBox(height: 20),
                SoftCard(
                  key: const Key('finish_reminder_offer_card'),
                  color: palette.isDark
                      ? theme.colorScheme.surfaceContainerHigh
                      : palette.primaryContainer.withValues(alpha: 0.45),
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ExcludeSemantics(
                            child: Icon(
                              Icons.notifications_none_rounded,
                              size: 22,
                              color: palette.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              StudyFinishScreen.reminderOfferMessage,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      FilledButton.tonal(
                        key: const Key('finish_reminder_accept_button'),
                        onPressed: _settingUpReminder
                            ? null
                            : _handleAcceptReminder,
                        child: const Text('Yes, remind me'),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        key: const Key('finish_reminder_dismiss_button'),
                        onPressed: _settingUpReminder
                            ? null
                            : _handleDismissReminder,
                        child: const Text('Not now'),
                      ),
                    ],
                  ),
                ),
              ],
              if (hasVerse) ...[
                const SizedBox(height: 24),
                CarryVerseCard(study: widget.study),
              ],
              if (widget.nextStudy != null) ...[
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
                            studyMotifIcon(widget.nextStudy!.motif),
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
                              'Up next · Day ${widget.nextStudy!.study}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: palette.secondaryInk,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.nextStudy!.title,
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
                    study: widget.study,
                    sharer: widget.sharer,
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
