import 'package:material_ui/material_ui.dart';

import '../models/study.dart';
import '../theme/app_theme.dart';

/// Accent colour for each part of John's Gospel. The Book of Signs, which
/// holds most of the days, follows the reader's chosen theme.
Color studyPartColor(BuildContext context, StudyPart part) {
  final palette = AppTheme.paletteOf(context);
  final dark = palette.isDark;
  switch (part) {
    case StudyPart.prologue:
      return dark ? const Color(0xFFE3BC6A) : const Color(0xFF8A5E10);
    case StudyPart.signs:
      return palette.primary;
    case StudyPart.glory:
      return dark ? const Color(0xFFC3B4EE) : const Color(0xFF4E3D80);
    case StudyPart.epilogue:
      return dark ? const Color(0xFF86C9CE) : const Color(0xFF22595E);
  }
}

/// Maps a study's motif key to a quiet line icon.
IconData studyMotifIcon(String? motif) {
  switch (motif) {
    case 'dawn_light':
      return Icons.wb_twilight;
    case 'water':
      return Icons.water;
    case 'path':
      return Icons.directions_walk;
    case 'wine':
      return Icons.wine_bar_outlined;
    case 'moon':
      return Icons.bedtime_outlined;
    case 'light':
      return Icons.light_mode_outlined;
    case 'well':
      return Icons.water_drop_outlined;
    case 'harvest':
      return Icons.grass;
    case 'pool':
      return Icons.waves;
    case 'bread':
      return Icons.bakery_dining_outlined;
    case 'paths':
      return Icons.alt_route;
    case 'lamp':
      return Icons.flare;
    case 'flame':
      return Icons.local_fire_department_outlined;
    case 'fold':
      return Icons.fence;
    case 'sunrise':
      return Icons.wb_sunny_outlined;
    case 'tear':
      return Icons.opacity;
    case 'basin':
      return Icons.wash_outlined;
    case 'hands':
      return Icons.handshake_outlined;
    case 'door':
      return Icons.door_front_door_outlined;
    case 'vine':
      return Icons.eco_outlined;
    case 'storm':
      return Icons.thunderstorm_outlined;
    case 'wind':
      return Icons.air;
    case 'people':
      return Icons.groups_outlined;
    case 'cross':
      return Icons.church_outlined;
    case 'fish':
      return Icons.set_meal_outlined;
    default:
      return Icons.auto_stories_outlined;
  }
}

class _HeaderColours {
  const _HeaderColours({
    required this.background,
    required this.title,
    required this.eyebrow,
    required this.secondary,
    required this.motif,
    required this.chipBackground,
    required this.chipText,
  });

  final Color? background;
  final Color title;
  final Color eyebrow;
  final Color secondary;
  final Color motif;
  final Color chipBackground;
  final Color chipText;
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
        return const _HeaderColours(
          background: Color(0xFF1D2742),
          title: Color(0xFFF7F2EA),
          eyebrow: Color(0xFFF0C9D5),
          secondary: Color(0xFFD3D8E4),
          motif: Color(0xFFEBCB82),
          chipBackground: Color(0xFF2E3A5C),
          chipText: Color(0xFFE6E9F2),
        );
      case StudyLight.noon:
        return _HeaderColours(
          background: const Color(0xFFFFF1CF),
          title: const Color(0xFF1F2328),
          eyebrow: accent,
          secondary: const Color(0xFF5E4B1C),
          motif: const Color(0xFF9A6A0C),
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
          chipBackground: accent.withValues(
            alpha: palette.isDark ? 0.22 : 0.12,
          ),
          chipText: palette.isDark ? palette.onSurface : accent,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colours = _colours(context);
    final hasBand = colours.background != null;
    final eyebrow = 'Day ${study.study} of $totalStudies · ${study.part.label}'
        .toUpperCase();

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
              child: Icon(
                studyMotifIcon(study.motif),
                key: const Key('lesson_header_motif'),
                size: 40,
                color: colours.motif,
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
            child: Container(
              key: const Key('lesson_header_thread'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colours.chipBackground,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                study.thread!,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colours.chipText,
                  fontWeight: FontWeight.w600,
                ),
              ),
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

/// A verse to take into the day, shown once a study is completed.
class CarryVerseCard extends StatelessWidget {
  const CarryVerseCard({super.key, required this.study});

  final Study study;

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
            Text(
              '${study.verseRef} · WEB',
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.secondaryInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
