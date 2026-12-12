import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/auth_consent_controller.dart';
import '../models/local_settings_controller.dart';
import '../models/study.dart';
import '../models/study_progress.dart';
import '../services/app_config_repository.dart';
import '../services/feedback_repository.dart';
import '../services/legal_links.dart';
import '../theme/app_theme.dart';
import '../widgets/passage_reader.dart';
import '../widgets/skeleton_placeholders.dart';
import '../widgets/themed_app_bar.dart';
import '../widgets/verse_share.dart';
import 'group_joined_welcome_screen.dart';
import 'journey_complete_screen.dart';
import 'progress_screen.dart';
import 'settings_screen.dart';
import 'study_screen.dart';
import 'today_screen.dart';

/// Main 3-tab shell providing labelled Today, Progress, and Settings
/// navigation with clean Android Back handling and reminder-tap routing.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.studies,
    required this.progressController,
    required this.settingsController,
    required this.authConsentController,
    required this.passageReaderAdapter,
    required this.feedbackRepository,
    this.legalLinkLauncher,
    this.openTodaySignal,
    this.timePickerBuilder,
    this.remoteNotice,
    this.onDismissRemoteNotice,
    this.verseSharer = const SystemVerseSharer(),
    this.playLaunchGreetingAnimation = true,
    this.onLaunchGreetingPlayed,
    this.shareUrl,
    this.appSharer,
    this.mailtoLauncher,
  });

  final List<Study> studies;
  final StudyProgressController progressController;
  final LocalSettingsController settingsController;
  final AuthConsentController authConsentController;
  final PassageReaderAdapter passageReaderAdapter;
  final FeedbackRepository feedbackRepository;
  final LegalLinkLauncher? legalLinkLauncher;

  /// Incremented whenever the user taps a reminder notification so the shell
  /// returns to the root Today tab from anywhere in the app.
  final ValueListenable<int>? openTodaySignal;

  /// Optional test hook forwarded to [SettingsScreen].
  final Future<TimeOfDay?> Function(BuildContext context, TimeOfDay initial)?
  timePickerBuilder;
  final RemoteAppConfig? remoteNotice;
  final VoidCallback? onDismissRemoteNotice;
  final VerseSharer verseSharer;
  final bool playLaunchGreetingAnimation;
  final VoidCallback? onLaunchGreetingPlayed;
  final String? shareUrl;
  final Future<void> Function(String text)? appSharer;
  final Future<bool> Function(Uri uri)? mailtoLauncher;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final ValueNotifier<int> _focusThemesSignal = ValueNotifier<int>(0);
  final List<bool> _tabScrolledUnder = [false, false, false];
  int _selectedIndex = 0;
  bool? _welcomeSeen;

  bool _handleTabScroll(int tabIndex, ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final scrolled = notification.metrics.pixels > 0.5;
    if (_tabScrolledUnder[tabIndex] != scrolled) {
      setState(() {
        _tabScrolledUnder[tabIndex] = scrolled;
      });
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    widget.openTodaySignal?.addListener(_handleOpenTodaySignal);
    _loadWelcomeSeen();
  }

  Future<void> _loadWelcomeSeen() async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getBool(GroupJoinedWelcomeScreen.seenPrefKey) ?? false;
    if (!mounted) {
      return;
    }
    setState(() {
      _welcomeSeen = seen;
    });
  }

  Future<void> _handleCompleteWelcome() async {
    final shouldOpenDay1 =
        widget.progressController.hasPendingJoinWelcome ||
        widget.progressController.completedCount == 0;
    if (_welcomeSeen != true) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(GroupJoinedWelcomeScreen.seenPrefKey, true);
      if (mounted) {
        setState(() {
          _welcomeSeen = true;
        });
      }
    }
    widget.progressController.consumeJoinWelcome();
    if (shouldOpenDay1 && mounted && widget.studies.isNotEmpty) {
      _openStudy(widget.studies.first);
    }
  }

  @override
  void didUpdateWidget(covariant HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openTodaySignal != widget.openTodaySignal) {
      oldWidget.openTodaySignal?.removeListener(_handleOpenTodaySignal);
      widget.openTodaySignal?.addListener(_handleOpenTodaySignal);
    }
  }

  @override
  void dispose() {
    widget.openTodaySignal?.removeListener(_handleOpenTodaySignal);
    _focusThemesSignal.dispose();
    super.dispose();
  }

  void _openThemePickerInSettings() {
    _selectTab(2);
    _focusThemesSignal.value = _focusThemesSignal.value + 1;
  }

  void _handleOpenTodaySignal() {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.of(context).popUntil((route) => route.isFirst);
    _selectTab(0);
  }

  void _openStudy(Study study) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => StudyScreen(
          study: study,
          progressController: widget.progressController,
          passageReaderAdapter: widget.passageReaderAdapter,
          feedbackRepository: widget.feedbackRepository,
          nextStudy: study.study < widget.studies.length
              ? widget.studies[study.study]
              : null,
          allStudies: widget.studies,
          settingsController: widget.settingsController,
          timePickerBuilder: widget.timePickerBuilder,
          verseSharer: widget.verseSharer,
          onOpenStudy: _openStudy,
          mailtoLauncher: widget.mailtoLauncher,
          textSharer: widget.appSharer,
        ),
      ),
    );
  }

  void _openJourneyComplete() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => JourneyCompleteScreen(
          studies: widget.studies,
          passageReaderAdapter: widget.passageReaderAdapter,
          sharer: widget.verseSharer,
          settingsController: widget.settingsController,
          feedbackRepository: widget.feedbackRepository,
          onOpenStudy: _openStudy,
          mailtoLauncher: widget.mailtoLauncher,
          notesSharer: widget.appSharer,
        ),
      ),
    );
  }

  void _selectTab(int index) {
    if (_selectedIndex == index) {
      return;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final highContrast = MediaQuery.highContrastOf(context);

    if (_welcomeSeen == null) {
      final toolbarHeight = themedAppBarHeight(context);
      return Scaffold(
        appBar: buildThemedTabAppBar(
          context,
          title: const TodayAppBarTitle(),
          centerTitle: false,
          titleSpacing: 20,
          toolbarHeight: toolbarHeight,
        ),
        body: const SafeArea(child: TodayLoadingSkeleton()),
      );
    }
    if (_welcomeSeen == false ||
        widget.progressController.hasPendingJoinWelcome) {
      return GroupJoinedWelcomeScreen(
        groupId: widget.progressController.group?.id,
        groupName: widget.progressController.group?.name,
        onStartDay1: _handleCompleteWelcome,
      );
    }

    final isToday = _selectedIndex == 0;
    final toolbarHeight = themedAppBarHeight(context, hasOrnament: !isToday);
    final tabAppBar = switch (_selectedIndex) {
      0 => buildThemedTabAppBar(
        context,
        title: const TodayAppBarTitle(),
        centerTitle: false,
        titleSpacing: 20,
        toolbarHeight: toolbarHeight,
        scrolledUnder: _tabScrolledUnder[0],
      ),
      1 => buildThemedTabAppBar(
        context,
        title: const CenteredOrnamentTitle(title: 'Progress'),
        centerTitle: true,
        toolbarHeight: toolbarHeight,
        scrolledUnder: _tabScrolledUnder[1],
      ),
      _ => buildThemedTabAppBar(
        context,
        title: const CenteredOrnamentTitle(title: 'Settings'),
        centerTitle: true,
        toolbarHeight: toolbarHeight,
        scrolledUnder: _tabScrolledUnder[2],
      ),
    };
    final navBorderColor = highContrast
        ? palette.outline
        : palette.subtleBorder;
    final navBorderWidth = highContrast ? 1.5 : 1.0;

    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedIndex != 0) {
          _selectTab(0);
        }
      },
      child: Scaffold(
        appBar: tabAppBar,
        body: SafeArea(
          top: false,
          bottom: false,
          child: IndexedStack(
            index: _selectedIndex,
            children: [
              NotificationListener<ScrollNotification>(
                onNotification: (n) => _handleTabScroll(0, n),
                child: TodayScreen(
                  studies: widget.studies,
                  progressController: widget.progressController,
                  onOpenStudy: _openStudy,
                  onOpenProgress: () => _selectTab(1),
                  settingsController: widget.settingsController,
                  onOpenThemes: _openThemePickerInSettings,
                  firstName: TodayScreen.firstNameFrom(
                    widget.authConsentController.currentUser?.displayName,
                  ),
                  remoteNotice: widget.remoteNotice,
                  onDismissRemoteNotice: widget.onDismissRemoteNotice,
                  playGreetingAnimation: widget.playLaunchGreetingAnimation,
                  onGreetingAnimationPlayed: widget.onLaunchGreetingPlayed,
                ),
              ),
              NotificationListener<ScrollNotification>(
                onNotification: (n) => _handleTabScroll(1, n),
                child: ProgressScreen(
                  studies: widget.studies,
                  progressController: widget.progressController,
                  onOpenStudy: _openStudy,
                  onOpenJourneyComplete: _openJourneyComplete,
                  settingsController: widget.settingsController,
                ),
              ),
              NotificationListener<ScrollNotification>(
                onNotification: (n) => _handleTabScroll(2, n),
                child: SettingsScreen(
                  progressController: widget.progressController,
                  settingsController: widget.settingsController,
                  authConsentController: widget.authConsentController,
                  feedbackRepository: widget.feedbackRepository,
                  legalLinkLauncher: widget.legalLinkLauncher,
                  timePickerBuilder: widget.timePickerBuilder,
                  focusThemesSignal: _focusThemesSignal,
                  shareUrl: widget.shareUrl,
                  appSharer: widget.appSharer,
                  studies: widget.studies,
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: DecoratedBox(
          key: const Key('bottom_nav_bar_frame'),
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: navBorderColor, width: navBorderWidth),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: _selectTab,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book),
                label: 'Today',
              ),
              NavigationDestination(
                icon: Icon(Icons.grid_view_outlined),
                selectedIcon: Icon(Icons.grid_view),
                label: 'Progress',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
