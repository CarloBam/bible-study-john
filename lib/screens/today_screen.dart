import 'package:material_ui/material_ui.dart';

import '../models/study.dart';
import '../models/study_progress.dart';
import '../theme/app_theme.dart';

/// Today tab showing Day X of 25, title, passage reference, intro, and the
/// single primary action "Start today's study", plus before-start, caught-up,
/// complete, and closed states and streak summary.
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: progressController,
      builder: (context, _) {
        final state = progressController.journeyState;
        final schedule = progressController.schedule;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _GroupCalendarBanner(progressController: progressController),
              const SizedBox(height: 16),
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
              _GroupDailyCountCard(
                dailyGroupCount: progressController.dailyGroupCount,
              ),
              const SizedBox(height: 16),
              _ProgressSummaryFooter(progressController: progressController),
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

class _GroupCalendarBanner extends StatelessWidget {
  const _GroupCalendarBanner({required this.progressController});

  final StudyProgressController progressController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groupName = progressController.group?.name;
    final String label;
    if (progressController.isBeforeStart) {
      label = 'Group has not started yet';
    } else if (progressController.isClosed) {
      label = 'Group study period closed';
    } else {
      label =
          'Group day ${progressController.groupCalendarDay} of ${progressController.totalStudies}';
    }

    final catchUp = progressController.catchUpCount;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (groupName != null) ...[
            Text(
              groupName,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
          ],
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppTheme.onPrimaryContainer,
            ),
          ),
          if (catchUp > 0) ...[
            const SizedBox(height: 4),
            Text(
              catchUp == 1
                  ? 'You have 1 earlier study to catch up in order.'
                  : 'You have $catchUp earlier studies to catch up in order.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.onPrimaryContainer,
              ),
            ),
          ],
        ],
      ),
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
    final readingStyle = AppTheme.readingStyle(context);
    final isCatchingUp = study.study < progressController.groupCalendarDay;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Day ${study.study} of ${progressController.totalStudies}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppTheme.primary,
                  ),
                ),
                if (isCatchingUp)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: TileStatusStyle.forStatus(StudyTileStatus.missed)
                          .background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: TileStatusStyle.forStatus(StudyTileStatus.missed)
                            .border,
                      ),
                    ),
                    child: Text(
                      'Next up',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: TileStatusStyle.forStatus(StudyTileStatus.missed)
                            .foreground,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(study.title, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(study.passage, style: AppTheme.passageReferenceStyle(context)),
            const SizedBox(height: 16),
            Text(study.intro, style: readingStyle),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('start_today_study_button'),
              onPressed: onStart,
              child: const Text("Start today's study"),
            ),
          ],
        ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Icon(icon, size: 36, color: AppTheme.primary),
            ),
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 12),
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

class _GroupDailyCountCard extends StatelessWidget {
  const _GroupDailyCountCard({required this.dailyGroupCount});

  final DailyGroupCountState dailyGroupCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (
      IconData icon,
      Color iconColor,
      String label,
      TextStyle? textStyle,
    ) = switch (dailyGroupCount.status) {
      DailyGroupCountStatus.loading => (
        Icons.groups_outlined,
        AppTheme.secondaryInk,
        "Checking today's group count...",
        theme.textTheme.bodyMedium?.copyWith(color: AppTheme.secondaryInk),
      ),
      DailyGroupCountStatus.available => (
        Icons.groups_outlined,
        AppTheme.primary,
        dailyGroupCount.count == 1
            ? '1 person from your group studied today'
            : '${dailyGroupCount.count} people from your group studied today',
        theme.textTheme.bodyLarge?.copyWith(
          color: AppTheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
      DailyGroupCountStatus.unavailable => (
        Icons.cloud_off_outlined,
        AppTheme.secondaryInk,
        'Count unavailable',
        theme.textTheme.bodyMedium?.copyWith(color: AppTheme.secondaryInk),
      ),
    };

    return Card(
      key: const Key('today_group_count_card'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 28, color: iconColor)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                key: const Key('today_group_count'),
                style: textStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressSummaryFooter extends StatelessWidget {
  const _ProgressSummaryFooter({required this.progressController});

  final StudyProgressController progressController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final streak = progressController.streak;
    final streakDays = streak.currentStreak;
    final streakLabel = streakDays == 1 ? '1 day' : '$streakDays days';

    return Card(
      key: const Key('today_streak_summary'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Streak: $streakLabel',
              key: const Key('today_streak_value'),
              style: theme.textTheme.labelLarge?.copyWith(
                color: AppTheme.primary,
              ),
            ),
            if (streak.graceUsedThisWeek) ...[
              const SizedBox(height: 4),
              Text(
                'Grace day used this week (1 missed day bridged).',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.secondaryInk,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              '${progressController.completedCount} of ${progressController.totalStudies} studies completed',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.secondaryInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
