import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/study.dart';
import '../models/study_progress.dart';
import '../theme/app_theme.dart';
import '../widgets/skeleton_placeholders.dart';

/// Warm, inviting Today tab featuring a time-of-day greeting, a prominent
/// "Today's study" card (or before-start / caught-up / complete / closed card),
/// compact streak, group count, and progress badges, and a gentle encouraging
/// closing line.
class TodayScreen extends StatelessWidget {
  const TodayScreen({
    super.key,
    required this.studies,
    required this.progressController,
    required this.onOpenStudy,
    required this.onOpenProgress,
  });

  final List<Study> studies;
  final StudyProgressController progressController;
  final ValueChanged<Study> onOpenStudy;
  final VoidCallback onOpenProgress;

  /// Friendly time-of-day greeting using Cape Town (`Africa/Johannesburg`)
  /// wall-clock hour.
  static String greetingForInstant(DateTime nowUtc) {
    final hour = nowUtc.toUtc().add(capeTownUtcOffset).hour;
    if (hour >= 5 && hour < 12) {
      return 'Good morning';
    }
    if (hour >= 12 && hour < 18) {
      return 'Good afternoon';
    }
    return 'Good evening';
  }

  static String encouragementForState(StudyJourneyState state) {
    return switch (state) {
      StudyJourneyState.beforeStart =>
        'A quiet 25-day journey through the Gospel of John is just ahead.',
      StudyJourneyState.active =>
        "Take a quiet moment with God's Word today — there is no rush.",
      StudyJourneyState.caughtUp => "Rest in what you read today. Tomorrow's study will be waiting for you.",
      StudyJourneyState.complete =>
        'Thank you for walking through the Gospel of John over these 25 days.',
      StudyJourneyState.closed =>
        'You can return to reread any completed study whenever you like.',
    };
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: progressController,
      builder: (context, _) {
        if (progressController.status == MembershipLoadStatus.loading ||
            progressController.status == MembershipLoadStatus.signedOut ||
            studies.isEmpty) {
          return const TodayLoadingSkeleton();
        }
        final state = progressController.journeyState;
        final schedule = progressController.schedule;
        final greeting = greetingForInstant(progressController.clock.nowUtc());

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WarmGreetingHeader(
                greeting: greeting,
                progressController: progressController,
              ),
              if (progressController.hasSyncError) ...[
                const SizedBox(height: 12),
                _SyncErrorNotice(progressController: progressController),
              ],
              const SizedBox(height: 12),
              switch (state) {
                StudyJourneyState.beforeStart => _StateCard(
                  icon: Icons.event_outlined,
                  title: 'Study starts soon',
                  message: schedule != null
                      ? 'Your group begins on ${_formatDate(schedule.startsAt)}. Day 1 will unlock automatically on the start date.'
                      : 'Your group has not started yet. Day 1 will unlock automatically on the start date.',
                ),
                StudyJourneyState.closed => _StateCard(
                  icon: Icons.lock_clock,
                  title: 'Study group closed',
                  message:
                      'This 25-day study period has ended. You completed ${progressController.completedCount} of ${progressController.totalStudies} studies.',
                  actionLabel: progressController.completedCount > 0
                      ? 'View completed studies'
                      : null,
                  onAction: progressController.completedCount > 0
                      ? onOpenProgress
                      : null,
                ),
                StudyJourneyState.complete => _StateCard(
                  icon: Icons.emoji_events_outlined,
                  title: 'All 25 studies completed',
                  message:
                      'Well done! You have completed all ${progressController.totalStudies} studies in the Gospel of John. You can reread any study from Progress.',
                  actionLabel: 'View progress',
                  onAction: onOpenProgress,
                ),
                StudyJourneyState.caughtUp => _StateCard(
                  icon: Icons.check_circle_outline,
                  title: 'All caught up for today',
                  message:
                      'You have finished all unlocked studies through Day ${progressController.unlockedCount} of ${progressController.totalStudies}. Day ${progressController.unlockedCount + 1} unlocks tomorrow.',
                  actionLabel: 'View progress',
                  onAction: onOpenProgress,
                ),
                StudyJourneyState.active => _ActiveStudyCard(
                  study: studies[progressController.nextStudyNumber! - 1],
                  progressController: progressController,
                  onStart: () => onOpenStudy(
                    studies[progressController.nextStudyNumber! - 1],
                  ),
                ),
              },
              const SizedBox(height: 16),
              _TodayBadgesRow(progressController: progressController),
              const SizedBox(height: 16),
              _EncouragingLineCard(message: encouragementForState(state)),
            ],
          ),
        );
      },
    );
  }

  static String _formatDate(DateTime date) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }
}

class _WarmGreetingHeader extends StatelessWidget {
  const _WarmGreetingHeader({
    required this.greeting,
    required this.progressController,
  });

  final String greeting;
  final StudyProgressController progressController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final groupName = progressController.group?.name;
    final catchUp = progressController.catchUpCount;

    final String dayLabel;
    if (progressController.isBeforeStart) {
      dayLabel = 'Group has not started yet';
    } else if (progressController.isClosed) {
      dayLabel = 'Group study period closed';
    } else {
      dayLabel =
          'Group day ${progressController.groupCalendarDay} of ${progressController.totalStudies}';
    }

    final greetingSize =
        (theme.textTheme.headlineMedium?.fontSize ?? 28.0) + 3.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          greeting,
          key: const Key('today_greeting'),
          style: theme.textTheme.headlineMedium?.copyWith(
            fontSize: greetingSize,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (groupName != null)
              Container(
                key: const Key('today_group_name_chip'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: palette.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: palette.primary.withValues(alpha: 0.35),
                    width: 1.2,
                  ),
                ),
                child: Text(
                  groupName,
                  key: const Key('today_group_name_text'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: palette.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            Text(
              dayLabel,
              style: theme.textTheme.labelLarge?.copyWith(
                color: palette.secondaryInk,
              ),
            ),
          ],
        ),
        if (catchUp > 0) ...[
          const SizedBox(height: 8),
          Text(
            catchUp == 1
                ? 'You have 1 earlier study to catch up in order.'
                : 'You have $catchUp earlier studies to catch up in order.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: palette.secondaryInk,
            ),
          ),
        ],
      ],
    );
  }
}

class _ActiveStudyCard extends StatelessWidget {
  const _ActiveStudyCard({
    required this.study,
    required this.progressController,
    required this.onStart,
  });

  final Study study;
  final StudyProgressController progressController;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);
    final isCatchingUp = study.study < progressController.groupCalendarDay;
    final missedStyle = TileStatusStyle.forStatus(
      context,
      StudyTileStatus.missed,
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: palette.primary, width: 1.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: palette.primaryContainer,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Icons.auto_stories_outlined,
                        size: 22,
                        color: palette.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        "Today's study",
                        key: const Key('today_study_eyebrow'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: palette.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Day ${study.study} of ${progressController.totalStudies}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: palette.onPrimaryContainer,
                      ),
                    ),
                    if (isCatchingUp)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: missedStyle.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: missedStyle.border),
                        ),
                        child: Text(
                          'Next up',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: missedStyle.foreground,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(study.title, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 6),
                Text(
                  study.passage,
                  style: AppTheme.passageReferenceStyle(context)
                      .copyWith(color: palette.primary),
                ),
                const SizedBox(height: 12),
                Text(study.intro, style: readingStyle),
                const SizedBox(height: 18),
                FilledButton(
                  key: const Key('start_today_study_button'),
                  onPressed: onStart,
                  child: const Text("Start today's study"),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StateCard extends StatelessWidget {
  const _StateCard({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: palette.subtleBorder, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 32, color: palette.onPrimaryContainer),
              ),
            ),
            const SizedBox(height: 14),
            Text(title, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 10),
            Text(message, style: AppTheme.readingStyle(context)),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

class _TodayBadgesRow extends StatelessWidget {
  const _TodayBadgesRow({required this.progressController});

  final StudyProgressController progressController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final streak = progressController.streak;
    final streakDays = streak.currentStreak;
    final streakLabel = streakDays == 1 ? '1 day' : '$streakDays days';
    final dailyGroupCount = progressController.dailyGroupCount;

    final (
      IconData countIcon,
      Color countBg,
      Color countFg,
      Color countBorder,
      String countLabel,
    ) = switch (dailyGroupCount.status) {
      DailyGroupCountStatus.loading => (
        Icons.groups_outlined,
        palette.cardSurface,
        palette.secondaryInk,
        palette.subtleBorder,
        "Checking today's group count...",
      ),
      DailyGroupCountStatus.available => (
        Icons.groups_outlined,
        palette.primaryContainer,
        palette.onPrimaryContainer,
        palette.primary.withValues(alpha: 0.4),
        dailyGroupCount.count == 1
            ? '1 person from your group studied today'
            : '${dailyGroupCount.count} people from your group studied today',
      ),
      DailyGroupCountStatus.unavailable => (
        Icons.cloud_off_outlined,
        palette.cardSurface,
        palette.secondaryInk,
        palette.subtleBorder,
        'Count unavailable',
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _VisualBadge(
              key: const Key('today_streak_summary'),
              icon: Icons.local_fire_department_outlined,
              label: 'Streak: $streakLabel',
              textKey: const Key('today_streak_value'),
              background: palette.secondaryContainer,
              foreground: palette.onSecondaryContainer,
              borderColor: palette.secondary.withValues(alpha: 0.4),
            ),
            _VisualBadge(
              icon: Icons.bookmark_added_outlined,
              label:
                  '${progressController.completedCount} of ${progressController.totalStudies} studies completed',
              background: palette.cardSurface,
              foreground: palette.onSurface,
              borderColor: palette.subtleBorder,
            ),
            _VisualBadge(
              key: const Key('today_group_count_card'),
              icon: countIcon,
              label: countLabel,
              textKey: const Key('today_group_count'),
              background: countBg,
              foreground: countFg,
              borderColor: countBorder,
            ),
          ],
        ),
        if (streak.graceUsedThisWeek) ...[
          const SizedBox(height: 8),
          Text(
            'Grace day used this week (1 missed day bridged).',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: palette.secondaryInk,
            ),
          ),
        ],
      ],
    );
  }
}

class _VisualBadge extends StatelessWidget {
  const _VisualBadge({
    super.key,
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.borderColor,
    this.textKey,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final Color borderColor;
  final Key? textKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 20, color: foreground)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              key: textKey,
              style: theme.textTheme.labelLarge?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

class _EncouragingLineCard extends StatelessWidget {
  const _EncouragingLineCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Container(
      key: const Key('today_encouragement'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: palette.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.subtleBorder, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.spa_outlined, size: 22, color: palette.primary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: palette.secondaryInk,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncErrorNotice extends StatelessWidget {
  const _SyncErrorNotice({required this.progressController});

  final StudyProgressController progressController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final isSyncing = progressController.isSyncing;

    return Container(
      key: const Key('today_sync_error_notice'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.errorContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: palette.error.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.sync_problem_outlined,
                    size: 22,
                    color: palette.onErrorContainer,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Some progress couldn't sync",
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: palette.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'If this keeps happening, please send feedback from Settings.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.onErrorContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              key: const Key('today_sync_retry_button'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: palette.onErrorContainer,
                side: BorderSide(color: palette.onErrorContainer),
              ),
              onPressed: isSyncing
                  ? null
                  : () => unawaited(progressController.retryBlockedSync()),
              child: Text(isSyncing ? 'Trying again…' : 'Try again'),
            ),
          ),
        ],
      ),
    );
  }
}
