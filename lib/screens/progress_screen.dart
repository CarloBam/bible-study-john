import 'package:material_ui/material_ui.dart';

import '../models/study.dart';
import '../models/study_progress.dart';
import '../theme/app_theme.dart';
import '../widgets/skeleton_placeholders.dart';

/// Displays all 25 studies as clearly labelled tiles (`Done`, `Today`,
/// `Missed`, `Locked`) with clear text alongside colour and 48dp+ tap targets.
class ProgressScreen extends StatelessWidget {
  const ProgressScreen({
    super.key,
    required this.studies,
    required this.progressController,
    required this.onOpenStudy,
  });

  final List<Study> studies;
  final StudyProgressController progressController;
  final ValueChanged<Study> onOpenStudy;

  void _handleTileTap(BuildContext context, Study study) {
    final status = progressController.statusForStudy(study.study);
    final messenger = ScaffoldMessenger.of(context);

    if (status == StudyTileStatus.done ||
        progressController.canMarkDone(study.study)) {
      onOpenStudy(study);
      return;
    }

    if (status == StudyTileStatus.locked) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Day ${study.study} unlocks on group day ${study.study}.',
            ),
          ),
        );
      return;
    }

    if (progressController.isClosed) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('This study group has closed.')),
        );
      return;
    }

    // Unlocked later study while an earlier study still needs to be caught up.
    final nextNumber = progressController.nextStudyNumber;
    if (nextNumber != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Finish Day $nextNumber first to stay in order.'),
            action: SnackBarAction(
              label: 'Open Day $nextNumber',
              onPressed: () => onOpenStudy(studies[nextNumber - 1]),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: progressController,
      builder: (context, _) {
        if (progressController.status == MembershipLoadStatus.loading ||
            progressController.status == MembershipLoadStatus.signedOut ||
            studies.isEmpty) {
          return const ProgressLoadingSkeleton();
        }
        final theme = Theme.of(context);
        final bodySize = AppTheme.metricsOf(context).bodyFontSize;
        final effectiveScale =
            MediaQuery.textScalerOf(context).scale(bodySize) / 18.0;

        return LayoutBuilder(
          builder: (context, constraints) {
            // Switch to a single column on small handsets, larger app text
            // levels, or high system text scaling (e.g. 200%) so every tile
            // stays readable with zero overflow.
            final useTwoColumns =
                constraints.maxWidth >= 380 && effectiveScale < 1.35;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ProgressHeader(progressController: progressController),
                  const SizedBox(height: 16),
                  Text('All 25 studies', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (useTwoColumns)
                    _TwoColumnTileList(
                      studies: studies,
                      progressController: progressController,
                      onTap: (study) => _handleTileTap(context, study),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < studies.length; i++) ...[
                          if (i > 0) const SizedBox(height: 12),
                          _StudyTile(
                            study: studies[i],
                            status: progressController.statusForStudy(
                              studies[i].study,
                            ),
                            isNextStudy:
                                progressController.nextStudyNumber ==
                                studies[i].study,
                            onTap: () => _handleTileTap(context, studies[i]),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.progressController});

  final StudyProgressController progressController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final next = progressController.nextStudyNumber;
    final streak = progressController.streak;
    final streakLabel = streak.currentStreak == 1
        ? '1 day'
        : '${streak.currentStreak} days';
    final ratio = progressController.totalStudies > 0
        ? (progressController.completedCount / progressController.totalStudies)
              .clamp(0.0, 1.0)
        : 0.0;

    final String groupLine;
    if (progressController.isBeforeStart) {
      groupLine = 'Group has not started yet';
    } else if (progressController.isClosed) {
      groupLine = 'Group study period closed';
    } else {
      groupLine =
          'Group day ${progressController.groupCalendarDay} of ${progressController.totalStudies}';
    }

    final String nextLine;
    if (next != null) {
      nextLine = 'Your next study: Day $next';
    } else if (progressController.completedCount >=
        progressController.totalStudies) {
      nextLine = 'All 25 studies completed';
    } else if (progressController.isBeforeStart) {
      nextLine = 'Day 1 unlocks when the group starts';
    } else if (progressController.isClosed) {
      nextLine = 'Tap any finished study to reread it';
    } else {
      nextLine = 'All caught up for today';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              groupLine,
              style: theme.textTheme.titleMedium?.copyWith(
                color: palette.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${progressController.completedCount} of ${progressController.totalStudies} completed · Streak: $streakLabel',
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: palette.primaryContainer,
                valueColor: AlwaysStoppedAnimation<Color>(palette.primary),
                semanticsLabel:
                    '${progressController.completedCount} of ${progressController.totalStudies} studies completed',
              ),
            ),
            const SizedBox(height: 10),
            Text(
              nextLine,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: palette.secondaryInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TwoColumnTileList extends StatelessWidget {
  const _TwoColumnTileList({
    required this.studies,
    required this.progressController,
    required this.onTap,
  });

  final List<Study> studies;
  final StudyProgressController progressController;
  final ValueChanged<Study> onTap;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < studies.length; i += 2) {
      final first = studies[i];
      final second = (i + 1 < studies.length) ? studies[i + 1] : null;
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _StudyTile(
                  study: first,
                  status: progressController.statusForStudy(first.study),
                  isNextStudy:
                      progressController.nextStudyNumber == first.study,
                  onTap: () => onTap(first),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: second != null
                    ? _StudyTile(
                        study: second,
                        status: progressController.statusForStudy(second.study),
                        isNextStudy:
                            progressController.nextStudyNumber == second.study,
                        onTap: () => onTap(second),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
      if (i + 2 < studies.length) {
        rows.add(const SizedBox(height: 12));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _StudyTile extends StatelessWidget {
  const _StudyTile({
    required this.study,
    required this.status,
    required this.isNextStudy,
    required this.onTap,
  });

  final Study study;
  final StudyTileStatus status;
  final bool isNextStudy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final style = TileStatusStyle.forStatus(context, status);
    final semanticsNote = switch (status) {
      StudyTileStatus.done => 'Done. Tap to reread.',
      StudyTileStatus.today =>
        isNextStudy
            ? 'Today. Your next study. Tap to open.'
            : 'Today. Complete earlier missed studies first.',
      StudyTileStatus.missed =>
        isNextStudy
            ? 'Missed. Your next study to catch up. Tap to open.'
            : 'Missed. Complete earlier studies first.',
      StudyTileStatus.locked => 'Locked. Unlocks on group day ${study.study}.',
    };

    return Semantics(
      button: true,
      label: 'Day ${study.study}, ${study.title}, $semanticsNote',
      child: Material(
        color: style.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: style.border, width: style.borderWidth),
        ),
        child: InkWell(
          key: Key('study_tile_${study.study}'),
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          'Day ${study.study}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: style.foreground,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(style.icon, size: 22, color: style.foreground),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    study.title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        style.label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: style.foreground,
                        ),
                      ),
                      if (isNextStudy)
                        Text(
                          '· Next',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: palette.primary,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
