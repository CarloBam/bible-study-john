import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../models/local_settings_controller.dart';
import '../models/study.dart';
import '../models/study_progress.dart';
import '../services/app_config_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/skeleton_placeholders.dart';
import '../widgets/soft_card.dart';
import '../widgets/today_header_art.dart';
import 'remote_notice_screen.dart';

/// Calm Today tab: a quiet date and greeting header, one main card for
/// today's study (or the before-start / caught-up / complete / closed state),
/// a single three-column stats card, and a gentle closing line.
class TodayScreen extends StatelessWidget {
  const TodayScreen({
    super.key,
    required this.studies,
    required this.progressController,
    required this.onOpenStudy,
    required this.onOpenProgress,
    this.settingsController,
    this.onOpenThemes,
    this.firstName,
    this.remoteNotice,
    this.onDismissRemoteNotice,
    this.playGreetingAnimation = true,
    this.onGreetingAnimationPlayed,
    this.topBarInset = 0.0,
  });

  final List<Study> studies;
  final StudyProgressController progressController;
  final ValueChanged<Study> onOpenStudy;
  final VoidCallback onOpenProgress;
  final LocalSettingsController? settingsController;
  final VoidCallback? onOpenThemes;

  /// First name from the signed-in Google account, used only for the
  /// on-screen greeting. Null or empty shows the plain greeting.
  final String? firstName;
  final RemoteAppConfig? remoteNotice;
  final VoidCallback? onDismissRemoteNotice;
  final bool playGreetingAnimation;
  final VoidCallback? onGreetingAnimationPlayed;

  /// Top inset reserved for the translucent AppBar when [Scaffold.extendBodyBehindAppBar]
  /// is enabled on the Today tab so header art can extend slightly behind the
  /// top bar without ever overlapping the title.
  final double topBarInset;

  /// First word of a display name, or null when there is nothing usable.
  static String? firstNameFrom(String? displayName) {
    final trimmed = displayName?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    return trimmed.split(RegExp(r'\s+')).first;
  }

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
        "Take a quiet moment with God's Word today. There is no rush.",
      StudyJourneyState.caughtUp => "Rest in what you read today. Tomorrow's study will be waiting for you.",
      StudyJourneyState.complete =>
        'Thank you for walking through the Gospel of John over these 25 days.',
      StudyJourneyState.closed =>
        'You can return to reread any completed study whenever you like.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final listenable = settingsController != null
        ? Listenable.merge([progressController, settingsController!])
        : progressController;
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        if (progressController.status == MembershipLoadStatus.loading ||
            progressController.status == MembershipLoadStatus.signedOut ||
            studies.isEmpty) {
          return topBarInset > 0
              ? Padding(
                  padding: EdgeInsets.only(top: topBarInset),
                  child: const TodayLoadingSkeleton(),
                )
              : const TodayLoadingSkeleton();
        }
        final state = progressController.journeyState;
        final schedule = progressController.schedule;
        final greeting = greetingForInstant(progressController.clock.nowUtc());
        final settings = settingsController;
        final showThemeTip =
            settings != null &&
            !settings.themeTipSeen &&
            settings.colorTheme == AppColorTheme.defaultTheme &&
            progressController.completedCount >= 3 &&
            !progressController.allLessonsOpenForReading;

        return SingleChildScrollView(
          key: const Key('today_scroll_view'),
          padding: EdgeInsets.fromLTRB(
            20,
            topBarInset > 0 ? topBarInset + 18 : 10,
            20,
            28,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TodayHeader(
                greeting: greeting,
                firstName: firstName,
                progressController: progressController,
                playGreetingAnimation: playGreetingAnimation,
                onGreetingAnimationPlayed: onGreetingAnimationPlayed,
                canLiftArtIntoAppBar: topBarInset > 0,
              ),
              if (progressController.showWelcomeBackCard &&
                  progressController.nextStudyNumber != null) ...[
                const SizedBox(height: 16),
                _WelcomeBackCard(
                  nextStudyNumber: progressController.nextStudyNumber!,
                  onContinue: () {
                    final nextDay = progressController.nextStudyNumber;
                    progressController.dismissWelcomeBack();
                    if (nextDay != null &&
                        nextDay >= 1 &&
                        nextDay <= studies.length) {
                      onOpenStudy(studies[nextDay - 1]);
                    }
                  },
                ),
              ],
              if (remoteNotice != null && remoteNotice!.hasBannerNotice) ...[
                const SizedBox(height: 14),
                RemoteNoticeBanner(
                  title: remoteNotice!.noticeTitle,
                  message: remoteNotice!.noticeMessage,
                  onDismiss: onDismissRemoteNotice ?? () {},
                ),
              ],
              if (progressController.hasSyncError) ...[
                const SizedBox(height: 14),
                _SyncErrorNotice(progressController: progressController),
              ],
              const SizedBox(height: 18),
              switch (state) {
                StudyJourneyState.beforeStart => _StateCard(
                  icon: Icons.event_outlined,
                  eyebrow: 'Starting soon',
                  title: 'Study starts soon',
                  message: schedule != null
                      ? 'Your group begins on ${_formatDate(schedule.startsAt)}. Day 1 will unlock automatically on the start date.'
                      : 'Your group has not started yet. Day 1 will unlock automatically on the start date.',
                ),
                StudyJourneyState.closed => _StateCard(
                  icon: Icons.lock_clock,
                  eyebrow: 'Study closed',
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
                  eyebrow: 'Finished',
                  title: 'All 25 studies completed',
                  message:
                      'Well done! You have completed all ${progressController.totalStudies} studies in the Gospel of John. You can reread any study from Progress.',
                  actionLabel: 'View progress',
                  onAction: onOpenProgress,
                ),
                StudyJourneyState.caughtUp => _StateCard(
                  icon: Icons.check_circle_outline,
                  eyebrow: 'Done for today',
                  title: 'All caught up for today',
                  message: _caughtUpMessage(),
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
              if (showThemeTip) ...[
                const SizedBox(height: 14),
                _ThemeTipCard(
                  onSeeThemes: () {
                    unawaited(settings.markThemeTipSeen());
                    onOpenThemes?.call();
                  },
                  onNotNow: () {
                    unawaited(settings.markThemeTipSeen());
                  },
                ),
              ],
              const SizedBox(height: 14),
              _StatsCard(progressController: progressController),
              const SizedBox(height: 22),
              _EncouragingLine(message: encouragementForState(state)),
            ],
          ),
        );
      },
    );
  }

  String _caughtUpMessage() {
    final nextDay = progressController.unlockedCount + 1;
    if (nextDay > progressController.totalStudies || nextDay > studies.length) {
      return 'You have finished every unlocked study.';
    }
    return 'Day $nextDay, ${studies[nextDay - 1].title}, unlocks tomorrow.';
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

class _TodayHeader extends StatefulWidget {
  const _TodayHeader({
    required this.greeting,
    required this.firstName,
    required this.progressController,
    required this.playGreetingAnimation,
    this.onGreetingAnimationPlayed,
    this.canLiftArtIntoAppBar = false,
  });

  final String greeting;
  final String? firstName;
  final StudyProgressController progressController;
  final bool playGreetingAnimation;
  final VoidCallback? onGreetingAnimationPlayed;
  final bool canLiftArtIntoAppBar;

  @override
  State<_TodayHeader> createState() => _TodayHeaderState();
}

class _TodayHeaderState extends State<_TodayHeader>
    with SingleTickerProviderStateMixin {
  static const Duration _scriptWriteDuration = Duration(milliseconds: 1400);
  static const Duration _strongRiseDuration = Duration(milliseconds: 600);
  static const double _inkFeatherWidth = 0.22;

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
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

  AnimationController? _controller;
  Animation<double>? _curve;
  bool _initialized = false;
  bool _animating = false;
  bool _animatingScript = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) {
      return;
    }
    _initialized = true;

    final palette = AppTheme.paletteOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    if (widget.playGreetingAnimation) {
      widget.onGreetingAnimationPlayed?.call();
    }

    if (!widget.playGreetingAnimation || reduceMotion) {
      _animating = false;
      return;
    }

    _animating = true;
    _animatingScript = palette.colorTheme.usesScriptGreeting;
    final controller = AnimationController(
      vsync: this,
      duration: _animatingScript ? _scriptWriteDuration : _strongRiseDuration,
    );
    _controller = controller;
    _curve = CurvedAnimation(
      parent: controller,
      curve: _animatingScript ? Curves.easeInOutCubic : Curves.easeOutCubic,
    );
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _animating = false);
      }
    });
    unawaited(controller.forward());
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Widget _buildGreeting(
    String greetingText,
    TextStyle? greetingStyle,
    double progress,
  ) {
    final textWidget = Text(
      greetingText,
      key: const Key('today_greeting'),
      style: greetingStyle,
    );
    if (!_animating) {
      return textWidget;
    }
    if (_animatingScript) {
      final lead = progress * (1.0 + _inkFeatherWidth);
      final tail = (lead - _inkFeatherWidth).clamp(0.0, 1.0);
      final head = lead.clamp(0.0, 1.0);
      return ShaderMask(
        key: const Key('today_greeting_ink_mask'),
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: const [
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [0.0, tail, head],
        ).createShader(bounds),
        child: textWidget,
      );
    }
    return Transform.translate(
      key: const Key('today_greeting_rise'),
      offset: Offset(0, 6.0 * (1.0 - progress)),
      child: Opacity(
        key: const Key('today_greeting_fade'),
        opacity: progress.clamp(0.0, 1.0),
        alwaysIncludeSemantics: true,
        child: textWidget,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final groupName = widget.progressController.group?.name;
    final catchUp = widget.progressController.catchUpCount;
    final local = widget.progressController.clock.nowUtc().toUtc().add(
      capeTownUtcOffset,
    );
    final dateLine =
        '${_weekdays[local.weekday - 1]} ${local.day} ${_months[local.month - 1]}';
    final name = widget.firstName?.trim() ?? '';
    final greetingText = name.isEmpty
        ? widget.greeting
        : '${widget.greeting}, $name';

    final String dayLabel;
    if (widget.progressController.isBeforeStart) {
      dayLabel = 'Group has not started yet';
    } else if (widget.progressController.isClosed) {
      dayLabel = 'Group study period closed';
    } else {
      dayLabel =
          'Day ${widget.progressController.memberCalendarDay} of ${widget.progressController.totalStudies}';
    }
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: palette.secondaryInk,
    );
    final greetingStyle = palette.colorTheme.usesScriptGreeting
        ? theme.textTheme.headlineMedium?.copyWith(
            fontFamily: 'DancingScript',
            fontWeight: FontWeight.w600,
            fontSize: (theme.textTheme.headlineMedium?.fontSize ?? 23) * 1.25,
            height: 1.15,
            letterSpacing: 0,
          )
        : theme.textTheme.headlineMedium?.copyWith(
            fontFamily: 'serif',
            letterSpacing: -0.3,
          );
    final hasHeaderArt =
        palette.colorTheme.headerArt != TodayHeaderArtKind.none;

    Widget buildHeaderRow(double progress) {
      final artProgress = (_animating && !_animatingScript) ? progress : 1.0;
      return LayoutBuilder(
        builder: (context, constraints) {
          final compactArt = constraints.maxWidth < 300;
          final titleFontSize =
              theme.appBarTheme.titleTextStyle?.fontSize ?? 22.0;
          final scaledTitle = MediaQuery.textScalerOf(
            context,
          ).scale(titleFontSize);
          final liftArtIntoAppBar =
              widget.canLiftArtIntoAppBar &&
              constraints.maxWidth >= 340 &&
              scaledTitle <= 26.0;
          final artWidget = TodayHeaderArt(
            palette: palette,
            width: compactArt ? 64 : 84,
            height: compactArt ? 52 : 68,
            entranceProgress: artProgress,
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateLine,
                      key: const Key('today_date_line'),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: palette.secondaryInk,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _buildGreeting(greetingText, greetingStyle, progress),
                    const SizedBox(height: 6),
                    Wrap(
                      key: const Key('today_group_name_chip'),
                      spacing: 6,
                      runSpacing: 2,
                      children: [
                        Text(
                          dayLabel,
                          key: const Key('today_day_label'),
                          style: quiet,
                        ),
                        if (groupName != null &&
                            groupName.trim().isNotEmpty) ...[
                          ExcludeSemantics(child: Text('·', style: quiet)),
                          Text(
                            groupName,
                            key: const Key('today_group_name_text'),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: quiet,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (hasHeaderArt) ...[
                const SizedBox(width: 12),
                if (liftArtIntoAppBar)
                  Transform.translate(
                    offset: const Offset(0, -24),
                    child: artWidget,
                  )
                else
                  artWidget,
              ],
            ],
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_animating && _curve != null)
          AnimatedBuilder(
            animation: _curve!,
            builder: (context, _) => buildHeaderRow(_curve!.value),
          )
        else
          buildHeaderRow(1.0),
        if (catchUp > 0) ...[
          const SizedBox(height: 8),
          Text(
            catchUp == 1
                ? 'You have 1 earlier study to catch up in order.'
                : 'You have $catchUp earlier studies to catch up in order.',
            style: quiet,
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
    final isCatchingUp = study.study < progressController.memberCalendarDay;

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.auto_stories_outlined,
                      size: 20,
                      color: palette.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isCatchingUp ? 'NEXT UP' : "TODAY'S STUDY",
                    key: const Key('today_study_eyebrow'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: palette.primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              Text(
                'Day ${study.study} of ${progressController.totalStudies}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(study.title, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            study.passage,
            style: AppTheme.passageReferenceStyle(context)
                .copyWith(color: palette.primary),
          ),
          const SizedBox(height: 10),
          Text(
            study.intro,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.readingStyle(context)
                .copyWith(color: palette.secondaryInk),
          ),
          const SizedBox(height: 18),
          FilledButton(
            key: const Key('start_today_study_button'),
            onPressed: onStart,
            child: const Text("Start today's study"),
          ),
        ],
      ),
    );
  }
}

class _StateCard extends StatelessWidget {
  const _StateCard({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String eyebrow;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final done = TileStatusStyle.forStatus(context, StudyTileStatus.done);
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: Icon(icon, size: 20, color: done.foreground),
              ),
              const SizedBox(width: 8),
              Expanded(child: EyebrowLabel(eyebrow, color: done.foreground)),
            ],
          ),
          const SizedBox(height: 12),
          Text(title, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            message,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: palette.secondaryInk,
              height: 1.5,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onAction,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_forward, size: 18),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                label: Text(actionLabel!),
              ),
            ),
          ] else
            const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.progressController});

  final StudyProgressController progressController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final streak = progressController.streak;
    final streakDays = streak.currentStreak;
    final streakLabel = streakDays == 1 ? '1 day' : '$streakDays days';
    final dailyGroupCount = progressController.dailyGroupCount;
    final total = progressController.totalStudies;
    final completed = progressController.completedCount;

    final (
      String countValue,
      String countCaption,
      String countSemantics,
    ) = switch (dailyGroupCount.status) {
      DailyGroupCountStatus.loading => (
        '…',
        'checking',
        "Checking today's group count...",
      ),
      DailyGroupCountStatus.available => (
        '${dailyGroupCount.count}',
        'studied today',
        dailyGroupCount.count == 1
            ? '1 person from your group studied today'
            : '${dailyGroupCount.count} people from your group studied today',
      ),
      DailyGroupCountStatus.unavailable => (
        '–',
        'count unavailable',
        'Count unavailable',
      ),
    };

    final divider = VerticalDivider(
      width: 1,
      thickness: 1,
      color: theme.colorScheme.outlineVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Stat(
                    key: const Key('today_streak_summary'),
                    valueKey: const Key('today_streak_value'),
                    icon: Icons.local_fire_department_outlined,
                    iconColor: palette.secondary,
                    value: '$streakDays',
                    caption: 'day streak',
                    semanticsLabel: 'Streak: $streakLabel',
                  ),
                ),
                divider,
                Expanded(
                  child: _Stat(
                    key: const Key('today_completed_summary'),
                    icon: Icons.bookmark_added_outlined,
                    iconColor: palette.primary,
                    value: '$completed',
                    suffix: '/$total',
                    caption: 'studies done',
                    semanticsLabel: '$completed of $total studies completed',
                  ),
                ),
                if (progressController.watchDailyCountEnabled) ...[
                  divider,
                  Expanded(
                    child: _Stat(
                      key: const Key('today_group_count_card'),
                      valueKey: const Key('today_group_count'),
                      icon:
                          dailyGroupCount.status ==
                              DailyGroupCountStatus.unavailable
                          ? Icons.cloud_off_outlined
                          : Icons.groups_outlined,
                      iconColor: TileStatusStyle.forStatus(
                        context,
                        StudyTileStatus.done,
                      ).foreground,
                      value: countValue,
                      caption: countCaption,
                      semanticsLabel: countSemantics,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (streak.graceUsedThisWeek) ...[
          const SizedBox(height: 8),
          Text(
            'Grace covered a missed day. Your streak is still going.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.secondaryInk,
            ),
          ),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.caption,
    required this.semanticsLabel,
    this.suffix,
    this.valueKey,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String? suffix;
  final String caption;
  final String semanticsLabel;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Semantics(
      container: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(
                text: value,
                children: [
                  if (suffix != null)
                    TextSpan(
                      text: suffix,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.secondaryInk,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
              key: valueKey,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              textAlign: TextAlign.center,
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

class _EncouragingLine extends StatelessWidget {
  const _EncouragingLine({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Padding(
      key: const Key('today_encouragement'),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: palette.secondaryInk,
          fontStyle: FontStyle.italic,
          height: 1.5,
        ),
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
        border: Border.all(color: palette.error, width: 1.5),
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

class _ThemeTipCard extends StatelessWidget {
  const _ThemeTipCard({required this.onSeeThemes, required this.onNotNow});

  final VoidCallback onSeeThemes;
  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return SoftCard(
      key: const Key('today_theme_tip_card'),
      color: palette.isDark
          ? theme.colorScheme.surfaceContainerHigh
          : palette.primaryContainer.withValues(alpha: 0.45),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.palette_outlined,
                  size: 20,
                  color: palette.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Make it yours',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: palette.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'There are new themes to choose from, soft and floral or simple and strong.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: palette.onSurface,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.tonal(
            key: const Key('today_theme_tip_see_button'),
            onPressed: onSeeThemes,
            child: const Text('See themes'),
          ),
          const SizedBox(height: 6),
          TextButton(
            key: const Key('today_theme_tip_dismiss_button'),
            onPressed: onNotNow,
            child: const Text('Not now'),
          ),
        ],
      ),
    );
  }
}

class _WelcomeBackCard extends StatelessWidget {
  const _WelcomeBackCard({
    required this.nextStudyNumber,
    required this.onContinue,
  });

  final int nextStudyNumber;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return SoftCard(
      key: const Key('today_welcome_back_card'),
      color: palette.isDark
          ? theme.colorScheme.surfaceContainerHigh
          : palette.primaryContainer.withValues(alpha: 0.45),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Welcome back',
              style: theme.textTheme.titleMedium?.copyWith(
                color: palette.primary,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Grace covers the days you missed. Pick up where you left off.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: palette.onSurface,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.tonal(
            key: const Key('today_welcome_back_button'),
            onPressed: onContinue,
            child: Text('Continue with Day $nextStudyNumber'),
          ),
        ],
      ),
    );
  }
}
