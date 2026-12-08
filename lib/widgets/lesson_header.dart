import 'package:material_ui/material_ui.dart';

import '../models/study.dart';
import '../theme/app_theme.dart';

/// Accent colour for each section of John's Gospel. The main central section,
/// which holds most of the days, follows the reader's chosen theme.
Color studyPartColor(BuildContext context, StudyPart part) {
  return AppTheme.partAccentColor(context, part);
}

/// Maps a study's motif key to a quiet line icon.
IconData studyMotifIcon(String? motif) {
  switch (motif) {
    case 'dawn_light':
      return Icons.wb_twilight_rounded;
    case 'water':
      return Icons.water_rounded;
    case 'path':
      return Icons.directions_walk_rounded;
    case 'wine':
      return Icons.wine_bar_rounded;
    case 'moon':
      return Icons.bedtime_rounded;
    case 'light':
      return Icons.light_mode_rounded;
    case 'well':
      return Icons.water_drop_rounded;
    case 'harvest':
      return Icons.grass_rounded;
    case 'pool':
      return Icons.waves_rounded;
    case 'bread':
      return Icons.bakery_dining_rounded;
    case 'paths':
      return Icons.alt_route_rounded;
    case 'lamp':
      return Icons.flare_rounded;
    case 'flame':
      return Icons.local_fire_department_rounded;
    case 'fold':
      return Icons.fence_rounded;
    case 'sunrise':
      return Icons.wb_sunny_rounded;
    case 'tear':
      return Icons.opacity_rounded;
    case 'basin':
      return Icons.wash_rounded;
    case 'hands':
      return Icons.handshake_rounded;
    case 'door':
      return Icons.door_front_door_rounded;
    case 'vine':
      return Icons.eco_rounded;
    case 'storm':
      return Icons.thunderstorm_rounded;
    case 'wind':
      return Icons.air_rounded;
    case 'people':
      return Icons.groups_rounded;
    case 'cross':
      return Icons.church_rounded;
    case 'fish':
      return Icons.set_meal_rounded;
    default:
      return Icons.auto_stories_rounded;
  }
}

class _HeaderColours {
  const _HeaderColours({
    required this.background,
    required this.title,
    required this.eyebrow,
    required this.secondary,
    required this.motif,
    required this.motifBackground,
    required this.chipBackground,
    required this.chipText,
    this.chipBorder,
  });

  final Color? background;
  final Color title;
  final Color eyebrow;
  final Color secondary;
  final Color motif;
  final Color motifBackground;
  final Color chipBackground;
  final Color chipText;
  final Color? chipBorder;
}

/// The top of a lesson: part of the Gospel, day, title, the scene line, a
/// motif, and an optional thread badge. When John names the time of day,
/// the header borrows that light (night, noon or dawn) in light mode.
class LessonHeader extends StatelessWidget {
  const LessonHeader({
    super.key,
    required this.study,
    required this.totalStudies,
  });

  final Study study;
  final int totalStudies;

  _HeaderColours _colours(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final accent = studyPartColor(context, study.part);
    final highContrast = MediaQuery.highContrastOf(context);
    final tinted = !palette.isDark && !highContrast;
    final light = tinted ? study.light : null;

    switch (light) {
      case StudyLight.night:
        // A soft twilight, not a dark night: readable and still pastel.
        return _HeaderColours(
          background: const Color(0xFFE6E4F7),
          title: const Color(0xFF1F2328),
          eyebrow: accent,
          secondary: const Color(0xFF3E4266),
          motif: const Color(0xFF4F4596),
          motifBackground: const Color(0x8CFFFFFF),
          chipBackground: const Color(0xFFD6D3F0),
          chipText: const Color(0xFF2C2858),
        );
      case StudyLight.noon:
        return _HeaderColours(
          background: const Color(0xFFFFF1CF),
          title: const Color(0xFF1F2328),
          eyebrow: accent,
          secondary: const Color(0xFF5E4B1C),
          motif: const Color(0xFF9A6A0C),
          motifBackground: const Color(0x8CFFFFFF),
          chipBackground: const Color(0xFFF7E2A8),
          chipText: const Color(0xFF4F3E12),
        );
      case StudyLight.dawn:
        return _HeaderColours(
          background: const Color(0xFFFBE3D5),
          title: const Color(0xFF1F2328),
          eyebrow: accent,
          secondary: const Color(0xFF5F4033),
          motif: const Color(0xFFB4532A),
          motifBackground: const Color(0x8CFFFFFF),
          chipBackground: const Color(0xFFF5CDB8),
          chipText: const Color(0xFF4E2F22),
        );
      case null:
        return _HeaderColours(
          background: null,
          title: theme.colorScheme.onSurface,
          eyebrow: accent,
          secondary: palette.secondaryInk,
          motif: accent,
          motifBackground: palette.isDark
              ? theme.colorScheme.surfaceContainerHigh
              : accent.withValues(alpha: 0.12),
          chipBackground: palette.isDark
              ? theme.colorScheme.surfaceContainerHigh
              : accent.withValues(alpha: 0.12),
          chipText: palette.isDark
              ? (highContrast ? palette.onSurface : accent)
              : accent,
          chipBorder: palette.isDark
              ? (highContrast ? palette.outline : palette.subtleBorder)
              : null,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colours = _colours(context);
    final hasBand = colours.background != null;
    final eyebrow = 'Day ${study.study} of $totalStudies'.toUpperCase();

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    eyebrow,
                    key: const Key('lesson_header_eyebrow'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colours.eyebrow,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Semantics(
                    header: true,
                    child: Text(
                      study.title,
                      key: const Key('lesson_header_title'),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: colours.title,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ExcludeSemantics(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colours.motifBackground,
                  border: colours.chipBorder != null
                      ? Border.all(color: colours.chipBorder!, width: 1)
                      : null,
                ),
                alignment: Alignment.center,
                child: Icon(
                  studyMotifIcon(study.motif),
                  key: const Key('lesson_header_motif'),
                  size: 34,
                  color: colours.motif,
                ),
              ),
            ),
          ],
        ),
        if (study.scene != null) ...[
          const SizedBox(height: 10),
          Row(
            key: const Key('lesson_header_scene'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: ExcludeSemantics(
                  child: Icon(
                    Icons.place_outlined,
                    size: 18,
                    color: colours.secondary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  study.scene!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colours.secondary,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (study.thread != null) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: _ThreadBadge(
              label: study.thread!,
              note: study.threadNote,
              background: colours.chipBackground,
              foreground: colours.chipText,
              borderColor: colours.chipBorder,
            ),
          ),
        ],
      ],
    );

    if (!hasBand) {
      return content;
    }
    return Container(
      key: const Key('lesson_header_band'),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        color: colours.background,
        borderRadius: BorderRadius.circular(22),
      ),
      child: content,
    );
  }
}

class _ThreadBadge extends StatelessWidget {
  const _ThreadBadge({
    required this.label,
    required this.note,
    required this.background,
    required this.foreground,
    this.borderColor,
  });

  final String label;
  final String? note;
  final Color background;
  final Color foreground;
  final Color? borderColor;

  Future<void> _showExplanation(BuildContext context, String explanation) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final palette = AppTheme.paletteOf(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              key: const Key('thread_note_sheet'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                Text(
                  explanation,
                  style: AppTheme.readingStyle(sheetContext)
                      .copyWith(color: palette.secondaryInk),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  key: const Key('thread_note_close_button'),
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metrics = AppTheme.metricsOf(context);
    final explanation = note;
    final labelStyle = (theme.textTheme.labelLarge ?? const TextStyle())
        .copyWith(
          fontSize: metrics.bodyFontSize,
          color: foreground,
          fontWeight: FontWeight.w600,
        );
    final iconSize = metrics.bodyFontSize;
    final pillContent = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(label, style: labelStyle)),
        if (explanation != null) ...[
          const SizedBox(width: 6),
          ExcludeSemantics(
            child: Icon(
              Icons.info_outline_rounded,
              size: iconSize,
              applyTextScaling: true,
              color: foreground,
            ),
          ),
        ],
      ],
    );

    final pillDecoration = BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(14),
      border: borderColor != null
          ? Border.all(color: borderColor!, width: 1)
          : null,
    );

    if (explanation == null) {
      return Container(
        key: const Key('lesson_header_thread'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: pillDecoration,
        child: pillContent,
      );
    }

    return Semantics(
      button: true,
      label: '$label. Tap for a short explanation.',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('lesson_header_thread'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => _showExplanation(context, explanation),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: pillDecoration,
                child: pillContent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A verse to take into the day, shown once a study is completed.
class CarryVerseCard extends StatelessWidget {
  const CarryVerseCard({super.key, required this.study, this.onShare});

  final Study study;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final accent = studyPartColor(context, study.part);
    final readingStyle = AppTheme.readingStyle(context);
    return Card(
      key: const Key('carry_verse_card'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'CARRY THIS VERSE TODAY',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              study.verseText!,
              style: readingStyle.copyWith(
                fontStyle: FontStyle.italic,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  '${study.verseRef} · ESV',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.secondaryInk,
                  ),
                ),
                if (onShare != null)
                  TextButton.icon(
                    key: const Key('carry_verse_share_button'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: accent,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: onShare,
                    icon: const Icon(Icons.ios_share_rounded, size: 18),
                    label: const Text('Share verse'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
