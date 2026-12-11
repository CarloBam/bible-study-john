import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/local_settings_controller.dart';
import '../models/study.dart';
import '../models/study_progress.dart';
import '../theme/app_theme.dart';
import '../widgets/skeleton_placeholders.dart';
import '../widgets/soft_card.dart';

/// Calm Progress tab: a summary card with all 25 studies as a 5 x 5 grid of
/// numbered day buttons (Done, Today, Missed, Locked, each with a text
/// legend and full screen reader labels), then Up next and Read again lists.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({
    super.key,
    required this.studies,
    required this.progressController,
    required this.onOpenStudy,
    this.onOpenJourneyComplete,
    this.settingsController,
  });

  final List<Study> studies;
  final StudyProgressController progressController;
  final ValueChanged<Study> onOpenStudy;
  final VoidCallback? onOpenJourneyComplete;
  final LocalSettingsController? settingsController;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  bool _showFavouritesOnly = false;

  void _handleTileTap(BuildContext context, Study study) {
    final progressController = widget.progressController;
    final status = progressController.statusForStudy(study.study);
    final messenger = ScaffoldMessenger.of(context);

    if (progressController.allLessonsOpenForReading ||
        status == StudyTileStatus.done ||
        progressController.canMarkDone(study.study)) {
      widget.onOpenStudy(study);
      return;
    }

    if (status == StudyTileStatus.locked) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Day ${study.study} unlocks on day ${study.study}.'),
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
              onPressed: () =>
                  widget.onOpenStudy(widget.studies[nextNumber - 1]),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final progressController = widget.progressController;
    final settingsController = widget.settingsController;
    final listenable = settingsController != null
        ? Listenable.merge([progressController, settingsController])
        : progressController;

    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        if (progressController.status == MembershipLoadStatus.loading ||
            progressController.status == MembershipLoadStatus.signedOut ||
            widget.studies.isEmpty) {
          return const ProgressLoadingSkeleton();
        }
        final doneStudies = [
          for (final study in widget.studies)
            if (progressController.statusForStudy(study.study) ==
                StudyTileStatus.done)
              study,
        ];
        final favouriteStudies = [
          for (final study in widget.studies)
            if (settingsController?.isFavourite(study.study) ?? false) study,
        ];

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (progressController.allLessonsOpenForReading) ...[
                _PreviewBanner(isReviewGroup: progressController.isReviewGroup),
                const SizedBox(height: 14),
              ],
              if (settingsController != null) ...[
                _ProgressFilterRow(
                  showFavouritesOnly: _showFavouritesOnly,
                  favouriteCount: favouriteStudies.length,
                  onSelectAll: () {
                    if (_showFavouritesOnly) {
                      setState(() => _showFavouritesOnly = false);
                    }
                  },
                  onSelectFavourites: () {
                    if (!_showFavouritesOnly) {
                      setState(() => _showFavouritesOnly = true);
                    }
                  },
                ),
                const SizedBox(height: 14),
              ],
              if (_showFavouritesOnly) ...[
                _FavouritesListCard(
                  studies: favouriteStudies,
                  progressController: progressController,
                  onTap: (study) => _handleTileTap(context, study),
                ),
              ] else ...[
                _GridCard(
                  studies: widget.studies,
                  progressController: progressController,
                  onTap: (study) => _handleTileTap(context, study),
                ),
                if (progressController.completedCount >=
                    progressController.totalStudies) ...[
                  const SizedBox(height: 14),
                  _JourneyCompleteRowCard(onTap: widget.onOpenJourneyComplete),
                ],
                const SizedBox(height: 14),
                _RhythmCard(progressController: progressController),
                const SizedBox(height: 14),
                _UpNextCard(
                  studies: widget.studies,
                  progressController: progressController,
                  doneStudies: doneStudies,
                  onOpen: (study) => _handleTileTap(context, study),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ProgressFilterRow extends StatelessWidget {
  const _ProgressFilterRow({
    required this.showFavouritesOnly,
    required this.favouriteCount,
    required this.onSelectAll,
    required this.onSelectFavourites,
  });

  final bool showFavouritesOnly;
  final int favouriteCount;
  final VoidCallback onSelectAll;
  final VoidCallback onSelectFavourites;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        ChoiceChip(
          key: const Key('progress_filter_all'),
          label: const Text('All days'),
          selected: !showFavouritesOnly,
          onSelected: (_) => onSelectAll(),
          showCheckmark: false,
          selectedColor: palette.primaryContainer,
          labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: !showFavouritesOnly
                ? palette.onPrimaryContainer
                : palette.secondaryInk,
          ),
        ),
        ChoiceChip(
          key: const Key('progress_filter_favourites'),
          avatar: Icon(
            showFavouritesOnly
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            size: 18,
            color: showFavouritesOnly
                ? palette.onPrimaryContainer
                : palette.secondaryInk,
          ),
          label: Text(
            favouriteCount > 0 ? 'Favourites ($favouriteCount)' : 'Favourites',
          ),
          selected: showFavouritesOnly,
          onSelected: (_) => onSelectFavourites(),
          showCheckmark: false,
          selectedColor: palette.primaryContainer,
          labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: showFavouritesOnly
                ? palette.onPrimaryContainer
                : palette.secondaryInk,
          ),
        ),
      ],
    );
  }
}

class _FavouritesListCard extends StatelessWidget {
  const _FavouritesListCard({
    required this.studies,
    required this.progressController,
    required this.onTap,
  });

  final List<Study> studies;
  final StudyProgressController progressController;
  final ValueChanged<Study> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);

    if (studies.isEmpty) {
      return SoftCard(
        key: const Key('progress_favourites_empty'),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Favourites', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'No favourite days yet. Tap the heart on any study to save it here.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: palette.secondaryInk,
              ),
            ),
          ],
        ),
      );
    }

    return SoftCard(
      key: const Key('progress_favourites_list'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
            child: Text('Favourite days', style: theme.textTheme.titleLarge),
          ),
          for (var i = 0; i < studies.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 18,
                endIndent: 18,
                color: theme.colorScheme.outlineVariant,
              ),
            ListTile(
              key: Key('progress_favourite_item_${studies[i].study}'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 4,
              ),
              leading: ExcludeSemantics(
                child: Icon(Icons.favorite_rounded, color: palette.primary),
              ),
              title: Text(
                'Day ${studies[i].study} · ${studies[i].title}',
                style: theme.textTheme.titleMedium,
              ),
              subtitle: Text(
                studies[i].passage,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => onTap(studies[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _GridCard extends StatelessWidget {
  const _GridCard({
    required this.studies,
    required this.progressController,
    required this.onTap,
  });

  final List<Study> studies;
  final StudyProgressController progressController;
  final ValueChanged<Study> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final streakDays = progressController.streak.currentStreak;

    final String groupLine;
    if (progressController.isBeforeStart) {
      groupLine = 'Group has not started yet';
    } else if (progressController.isClosed) {
      groupLine = 'Group study period closed';
    } else {
      groupLine =
          'Day ${progressController.memberCalendarDay} of ${progressController.totalStudies}';
    }

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text('All 25 studies', style: theme.textTheme.titleLarge),
              Text(
                '${progressController.completedCount} done · Streak ${streakDays == 1 ? '1 day' : '$streakDays days'}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            groupLine,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: palette.secondaryInk,
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 10.0;
              final cell = (constraints.maxWidth - gap * 4) / 5;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final study in studies)
                    SizedBox(
                      width: cell,
                      height: cell.clamp(48.0, 64.0),
                      child: _DayButton(
                        study: study,
                        status: progressController.statusForStudy(study.study),
                        isNextStudy:
                            progressController.nextStudyNumber == study.study,
                        onTap: () => onTap(study),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          const _Legend(),
        ],
      ),
    );
  }
}

class _DayButton extends StatelessWidget {
  const _DayButton({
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
      StudyTileStatus.locked => 'Locked. Unlocks on day ${study.study}.',
    };

    final isDashedMissed = status == StudyTileStatus.missed;
    final (Color fill, Color ink, BorderSide side) = switch (status) {
      StudyTileStatus.done => (
        style.border,
        style.filledForeground,
        BorderSide.none,
      ),
      StudyTileStatus.today => (
        style.background,
        style.foreground,
        BorderSide(color: style.border, width: isNextStudy ? 3.0 : 2.5),
      ),
      StudyTileStatus.missed => (
        style.background,
        style.foreground,
        BorderSide.none,
      ),
      StudyTileStatus.locked => (
        style.background,
        style.foreground,
        BorderSide.none,
      ),
    };

    final tileCircle = Material(
      color: fill,
      shape: CircleBorder(side: side),
      child: InkWell(
        key: Key('study_tile_${study.study}'),
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Text(
                '${study.study}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      label: 'Day ${study.study}, ${study.title}, $semanticsNote',
      excludeSemantics: true,
      child: Center(
        child: AspectRatio(
          aspectRatio: 1,
          child: isDashedMissed
              ? CustomPaint(
                  foregroundPainter: _DashedCirclePainter(
                    color: style.border,
                    strokeWidth: isNextStudy ? 2.6 : 2.2,
                    dashCount: 10,
                  ),
                  child: tileCircle,
                )
              : tileCircle,
        ),
      ),
    );
  }
}

class _DashedCirclePainter extends CustomPainter {
  const _DashedCirclePainter({
    required this.color,
    required this.strokeWidth,
    this.dashCount = 10,
  });

  final Color color;
  final double strokeWidth;
  final int dashCount;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0) {
      return;
    }
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: radius,
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final step = (2 * math.pi) / dashCount;
    final sweep = step * 0.52;
    for (var i = 0; i < dashCount; i++) {
      canvas.drawArc(rect, -math.pi / 2 + i * step, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedCirclePainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.dashCount != dashCount;
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    Widget item(StudyTileStatus status) {
      final style = TileStatusStyle.forStatus(context, status);
      final Widget swatch;
      if (status == StudyTileStatus.done) {
        swatch = Container(
          key: const Key('legend_swatch_done'),
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: style.border,
          ),
        );
      } else if (status == StudyTileStatus.today) {
        swatch = Container(
          key: const Key('legend_swatch_today'),
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: style.background,
            border: Border.all(color: style.border, width: 2),
          ),
        );
      } else if (status == StudyTileStatus.missed) {
        swatch = CustomPaint(
          key: const Key('legend_swatch_missed'),
          foregroundPainter: _DashedCirclePainter(
            color: style.border,
            strokeWidth: 1.8,
            dashCount: 6,
          ),
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: style.background,
            ),
          ),
        );
      } else {
        swatch = Container(
          key: const Key('legend_swatch_locked'),
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: style.background,
          ),
        );
      }
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          swatch,
          const SizedBox(width: 6),
          Text(
            style.label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.secondaryInk,
            ),
          ),
        ],
      );
    }

    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        item(StudyTileStatus.done),
        item(StudyTileStatus.today),
        item(StudyTileStatus.missed),
        item(StudyTileStatus.locked),
      ],
    );
  }
}

class _UpNextCard extends StatelessWidget {
  const _UpNextCard({
    required this.studies,
    required this.progressController,
    required this.doneStudies,
    required this.onOpen,
  });

  final List<Study> studies;
  final StudyProgressController progressController;
  final List<Study> doneStudies;
  final ValueChanged<Study> onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final next = progressController.nextStudyNumber;

    Widget? upNext;
    if (next != null && next <= studies.length) {
      final study = studies[next - 1];
      upNext = _ListRow(
        key: const Key('progress_up_next_row'),
        leading: '${study.study}',
        title: study.title,
        subtitle: study.study < progressController.memberCalendarDay
            ? 'Ready to catch up'
            : 'Ready today',
        trailing: Icon(Icons.chevron_right, color: palette.secondaryInk),
        onTap: () => onOpen(study),
      );
    } else {
      final nextLocked = progressController.unlockedCount + 1;
      final String subtitle;
      if (progressController.completedCount >=
          progressController.totalStudies) {
        subtitle = 'All 25 studies completed';
      } else if (progressController.isBeforeStart) {
        subtitle = 'Day 1 unlocks when the group starts';
      } else if (progressController.isClosed) {
        subtitle = 'Tap any finished study to reread it';
      } else {
        subtitle = 'Unlocks tomorrow';
      }
      final hasLockedStudy =
          !progressController.isClosed &&
          nextLocked >= 1 &&
          nextLocked <= studies.length &&
          progressController.completedCount < progressController.totalStudies;
      upNext = _ListRow(
        key: const Key('progress_up_next_row'),
        leading: hasLockedStudy ? '$nextLocked' : null,
        title: hasLockedStudy
            ? studies[nextLocked - 1].title
            : 'Nothing waiting right now',
        subtitle: subtitle,
        trailing: hasLockedStudy
            ? Icon(Icons.lock_outline, color: palette.secondaryInk)
            : null,
      );
    }

    return SoftCard(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 10, 20, 2),
            child: EyebrowLabel('Up next'),
          ),
          upNext,
          if (doneStudies.isNotEmpty) ...[
            Divider(
              height: 17,
              indent: 20,
              endIndent: 20,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 2, 20, 2),
              child: EyebrowLabel('Read again'),
            ),
            for (final study in doneStudies)
              _ListRow(
                leading: '${study.study}',
                leadingColor: TileStatusStyle.forStatus(
                  context,
                  StudyTileStatus.done,
                ).foreground,
                title: study.title,
                trailing: Icon(
                  Icons.chevron_right,
                  color: palette.secondaryInk,
                ),
                onTap: () => onOpen(study),
              ),
          ],
        ],
      ),
    );
  }
}

class _ListRow extends StatelessWidget {
  const _ListRow({
    super.key,
    required this.title,
    this.leading,
    this.leadingColor,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String? leading;
  final Color? leadingColor;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 14, 8),
        child: Row(
          children: [
            if (leading != null) ...[
              SizedBox(
                width: 28,
                child: Text(
                  leading!,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: leadingColor ?? palette.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.bodyLarge),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.secondaryInk,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
    if (onTap == null) {
      return content;
    }
    return InkWell(onTap: onTap, child: content);
  }
}

class _JourneyCompleteRowCard extends StatelessWidget {
  const _JourneyCompleteRowCard({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final doneStyle = TileStatusStyle.forStatus(context, StudyTileStatus.done);
    return SoftCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        key: const Key('progress_journey_complete_row'),
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: doneStyle.background,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.check_rounded,
                      size: 22,
                      color: doneStyle.foreground,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Journey complete',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'See John 20:31 and all 25 verses',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: palette.secondaryInk),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewBanner extends StatelessWidget {
  const _PreviewBanner({required this.isReviewGroup});

  final bool isReviewGroup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Container(
      key: const Key('preview_all_lessons_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: palette.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
        border: palette.isDark || MediaQuery.highContrastOf(context)
            ? Border.all(
                color: MediaQuery.highContrastOf(context)
                    ? palette.outline
                    : palette.subtleBorder,
                width: MediaQuery.highContrastOf(context) ? 2 : 1,
              )
            : null,
      ),
      child: Text(
        isReviewGroup
            ? "Review mode: every day is open for reading. Only today's study can be marked done."
            : "Preview mode: every lesson opens for testing. Only today's study can be marked done.",
        style: theme.textTheme.bodyMedium?.copyWith(
          color: palette.onSecondaryContainer,
        ),
      ),
    );
  }
}

/// Current streak, studies done, and a gentle word about grace. Grace is
/// unlimited and never counted.
class _RhythmCard extends StatelessWidget {
  const _RhythmCard({required this.progressController});

  final StudyProgressController progressController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final streak = progressController.streak;
    String days(int n) => n == 1 ? '1 day' : '$n days';

    Widget pill({
      required Key key,
      required String value,
      required String caption,
      required Color background,
      required Color foreground,
    }) {
      return Expanded(
        child: Semantics(
          container: true,
          label: '$caption: $value',
          excludeSemantics: true,
          child: Container(
            key: key,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  caption,
                  style: theme.textTheme.bodySmall?.copyWith(color: foreground),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SoftCard(
      key: const Key('progress_rhythm_card'),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const EyebrowLabel('Your rhythm'),
          const SizedBox(height: 12),
          Row(
            children: [
              pill(
                key: const Key('progress_current_streak'),
                value: days(streak.currentStreak),
                caption: 'current streak',
                background: palette.primaryContainer,
                foreground: palette.onPrimaryContainer,
              ),
              const SizedBox(width: 10),
              pill(
                key: const Key('progress_studies_done'),
                value:
                    '${progressController.completedCount} of ${progressController.totalStudies}',
                caption: 'studies done',
                background: palette.secondaryContainer,
                foreground: palette.onSecondaryContainer,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.favorite_rounded,
                  size: 18,
                  color: palette.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Grace is built in. Missed days never undo your streak. Just pick up where you left off.',
                  key: const Key('progress_grace_note'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: palette.secondaryInk,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
