import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'models/auth_consent_controller.dart';
import 'models/auth_models.dart';
import 'models/local_settings_controller.dart';
import 'models/study.dart';
import 'models/study_progress.dart';
import 'screens/consent_screen.dart';
import 'screens/home_shell.dart';
import 'screens/join_group_screen.dart';
import 'screens/remote_notice_screen.dart';
import 'screens/sign_in_screen.dart';
import 'services/app_config_repository.dart';
import 'services/auth_service.dart';
import 'services/consent_repository.dart';
import 'services/feedback_repository.dart';
import 'services/install_referrer_service.dart';
import 'services/legal_links.dart';
import 'services/membership_repository.dart';
import 'theme/app_theme.dart';
import 'widgets/passage_reader.dart';
import 'widgets/skeleton_placeholders.dart';
import 'widgets/themed_app_bar.dart';
import 'widgets/verse_share.dart';

Future<void> main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);
  if (!kIsWeb) {
    final views = widgetsBinding.platformDispatcher.views;
    final shortestSide = views.isNotEmpty
        ? views.first.physicalSize.shortestSide / views.first.devicePixelRatio
        : 0.0;
    if (shortestSide < 600) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }
  }
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (kIsWeb) {
    // Allow Firebase Auth web persistence to restore any existing session
    // before AuthConsentController reads currentUser on cold start.
    // App Check stays off on web so the web preview continues working.
    try {
      await FirebaseAuth.instance.authStateChanges().first.timeout(
        const Duration(seconds: 3),
      );
    } catch (_) {
      // Proceed with current auth state if restoration times out.
    }
  } else if (defaultTargetPlatform == TargetPlatform.android) {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kReleaseMode
          ? const AndroidPlayIntegrityProvider()
          : const AndroidDebugProvider(),
    );
  }
  // Milestone M7–M8: Firebase Auth + Firestore + hosted legal/deletion pages
  // with offline in-app fallbacks. M6 Analytics is deferred (no Analytics).
  runApp(const BibleStudyApp());
}

class BibleStudyApp extends StatefulWidget {
  const BibleStudyApp({
    super.key,
    this.studyRepository = const StudyRepository(),
    this.progressController,
    this.membershipRepository,
    this.studyClock,
    this.settingsController,
    this.authConsentController,
    this.authService,
    this.consentRepository,
    this.feedbackRepository,
    this.appConfigRepository,
    this.currentBuildNumber = currentAppBuildNumber,
    this.storeUrlLauncher,
    this.showPlayStoreButtonOverride,
    this.passageReaderAdapter,
    this.legalLinkLauncher,
    this.timePickerBuilder,
    this.onRemoveNativeSplash,
    this.verseSharer = const SystemVerseSharer(),
    this.appSharer,
    this.mailtoLauncher,
    this.installReferrerService,
  });

  final StudyRepository studyRepository;
  final StudyProgressController? progressController;
  final MembershipRepository? membershipRepository;
  final StudyClock? studyClock;
  final LocalSettingsController? settingsController;
  final AuthConsentController? authConsentController;
  final AuthService? authService;
  final ConsentRepository? consentRepository;
  final FeedbackRepository? feedbackRepository;
  final AppConfigRepository? appConfigRepository;
  final int currentBuildNumber;
  final StoreUrlLauncher? storeUrlLauncher;
  final bool? showPlayStoreButtonOverride;
  final PassageReaderAdapter? passageReaderAdapter;
  final LegalLinkLauncher? legalLinkLauncher;
  final Future<TimeOfDay?> Function(BuildContext context, TimeOfDay initial)?
  timePickerBuilder;
  final VoidCallback? onRemoveNativeSplash;
  final VerseSharer verseSharer;
  final Future<void> Function(String text)? appSharer;
  final Future<bool> Function(Uri uri)? mailtoLauncher;
  final InstallReferrerService? installReferrerService;

  @override
  State<BibleStudyApp> createState() => _BibleStudyAppState();
}

class _BibleStudyAppState extends State<BibleStudyApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  late final StudyProgressController _progressController;
  late final bool _ownsProgressController;
  late final LocalSettingsController _settingsController;
  late final bool _ownsSettingsController;
  late final AuthConsentController _authConsentController;
  late final bool _ownsAuthConsentController;
  late final PassageReaderAdapter _passageReaderAdapter;
  late final LegalLinkLauncher _legalLinkLauncher;
  late final FeedbackRepository _feedbackRepository;
  late final AppConfigRepository _appConfigRepository;
  late final InstallReferrerService _installReferrerService;
  late final ValueNotifier<int> _openTodaySignal;
  late final AppLifecycleListener _lifecycleListener;
  late Future<List<Study>> _studiesFuture;

  RemoteAppConfig? _remoteAppConfig;
  String? _prefilledInviteCode;
  bool _referrerLoaded = false;
  bool _autoJoinAttempted = false;
  bool _isAutoJoining = false;
  bool _remoteNoticeDismissed = false;
  bool _launchGreetingPlayed = false;
  AuthGateStatus? _lastAuthStatus;
  String? _loadedProgressUid;
  MembershipLoadStatus? _lastMembershipStatus;

  @override
  void initState() {
    super.initState();
    _ownsProgressController = widget.progressController == null;
    _progressController =
        widget.progressController ??
        StudyProgressController(
          repository:
              widget.membershipRepository ?? FirestoreMembershipRepository(),
          clock: widget.studyClock ?? const SystemCapeTownClock(),
        );
    _lastMembershipStatus = _progressController.status;
    _progressController.addListener(_handleMembershipStatusChanged);

    _ownsSettingsController = widget.settingsController == null;
    _settingsController =
        widget.settingsController ?? LocalSettingsController();
    _settingsController.addListener(_handleSettingsChanged);
    _progressController.setWatchDailyCountEnabled(
      _settingsController.showGroupActivity,
    );

    _ownsAuthConsentController = widget.authConsentController == null;
    _authConsentController =
        widget.authConsentController ??
        AuthConsentController(
          authService: widget.authService ?? FirebaseGoogleAuthService(),
          consentRepository:
              widget.consentRepository ?? FirestoreConsentRepository(),
          connectivityMonitor: _progressController.connectivityMonitor,
          onAccountCleared: _clearAccountState,
          onAccountDeleted: (uid) async {
            await _progressController.clearPendingCompletionsForUser(uid);
            await _settingsController.clearAllNotes();
          },
        );
    _lastAuthStatus = _authConsentController.status;
    _authConsentController.addListener(_handleAuthStatusChanged);

    _passageReaderAdapter =
        widget.passageReaderAdapter ?? EsvPassageReaderAdapter();
    _legalLinkLauncher = widget.legalLinkLauncher ?? const LegalLinkLauncher();
    _feedbackRepository =
        widget.feedbackRepository ?? FirestoreFeedbackRepository();
    _appConfigRepository =
        widget.appConfigRepository ?? FirestoreAppConfigRepository();
    _installReferrerService =
        widget.installReferrerService ??
        const PlayStoreInstallReferrerService();
    _openTodaySignal = ValueNotifier<int>(0);
    _lifecycleListener = AppLifecycleListener(
      onResume: _handleAppResumed,
      onPause: _handleAppPaused,
    );
    _studiesFuture = widget.studyRepository.loadStudies();

    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    final configFuture = _loadRemoteAppConfig();
    final referrerFuture = _loadInstallReferrer();
    final launchedFromReminder = await _settingsController.initialize(
      onReminderTap: _openTodayFromReminder,
      remainingActiveDays: _progressController.remainingActiveDays,
    );
    _progressController.setWatchDailyCountEnabled(
      _settingsController.showGroupActivity,
    );
    _progressController.setIncludeInGroupCount(
      _settingsController.includeInGroupCount,
    );
    await _authConsentController.initialize();
    await configFuture;
    await referrerFuture;
    if (launchedFromReminder && mounted) {
      _openTodayFromReminder();
    }
  }

  Future<void> _loadInstallReferrer() async {
    final code = await InstallReferrerStore.loadOrFetchInviteCode(
      service: _installReferrerService,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _referrerLoaded = true;
      if (code != null) {
        _prefilledInviteCode = code;
      }
    });
    _maybeAutoJoinWithReferrer();
  }

  void _maybeAutoJoinWithReferrer() {
    if (!mounted || !_referrerLoaded || _autoJoinAttempted || _isAutoJoining) {
      return;
    }
    final code = _prefilledInviteCode;
    if (code == null || code.isEmpty) {
      return;
    }
    if (_authConsentController.status != AuthGateStatus.ready ||
        _progressController.status != MembershipLoadStatus.needsGroup ||
        _progressController.isBusy) {
      return;
    }
    _autoJoinAttempted = true;
    setState(() {
      _isAutoJoining = true;
    });
    unawaited(_runAutoJoinWithReferrer(code));
  }

  Future<void> _runAutoJoinWithReferrer(String code) async {
    final joined = await _progressController.joinGroupWithCode(code);
    if (!mounted) {
      return;
    }
    if (joined) {
      _prefilledInviteCode = null;
      unawaited(InstallReferrerStore.clearSavedInviteCode());
    }
    setState(() {
      _isAutoJoining = false;
    });
  }

  Future<void> _loadRemoteAppConfig() async {
    try {
      final config = await _appConfigRepository.fetchAppConfig();
      if (!mounted || config == null) {
        return;
      }
      setState(() {
        _remoteAppConfig = config;
      });
    } catch (_) {
      // Never block normal startup if remote config cannot be read.
    }
  }

  void _handleSettingsChanged() {
    _progressController.setWatchDailyCountEnabled(
      _settingsController.showGroupActivity,
    );
    _progressController.setIncludeInGroupCount(
      _settingsController.includeInGroupCount,
    );
  }

  Future<void> _clearAccountState() async {
    _loadedProgressUid = null;
    _isAutoJoining = false;
    await _progressController.clearForSignOut();
    await _settingsController.cancelAllReminders();
  }

  void _handleAuthStatusChanged() {
    final nextStatus = _authConsentController.status;
    if (_lastAuthStatus == AuthGateStatus.ready &&
        nextStatus != AuthGateStatus.ready) {
      _scaffoldMessengerKey.currentState?.clearSnackBars();
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      _loadedProgressUid = null;
      unawaited(_progressController.clearForSignOut());
    }

    if (nextStatus == AuthGateStatus.ready) {
      if (!_settingsController.firstLaunchWelcomeSeen) {
        unawaited(_settingsController.markFirstLaunchWelcomeSeen());
      }
      final uid = _authConsentController.currentUser?.uid;
      if (uid != null && uid != _loadedProgressUid) {
        _loadedProgressUid = uid;
        unawaited(_progressController.loadForUser(uid));
      }
    }

    _lastAuthStatus = nextStatus;
  }

  void _handleMembershipStatusChanged() {
    final nextStatus = _progressController.status;
    if (_lastMembershipStatus == MembershipLoadStatus.ready &&
        nextStatus == MembershipLoadStatus.needsGroup) {
      _scaffoldMessengerKey.currentState?.clearSnackBars();
    }
    if (nextStatus == MembershipLoadStatus.needsGroup) {
      _maybeAutoJoinWithReferrer();
    }
    if (_lastMembershipStatus != MembershipLoadStatus.ready &&
        nextStatus == MembershipLoadStatus.ready) {
      _isAutoJoining = false;
      if (_prefilledInviteCode != null) {
        _prefilledInviteCode = null;
        unawaited(InstallReferrerStore.clearSavedInviteCode());
      }
      // Once the group's closesAt is loaded, refresh reminder bounds cleanly.
      unawaited(
        _settingsController.refreshOnResume(
          remainingActiveDays: _progressController.remainingActiveDays,
        ),
      );
    }
    _lastMembershipStatus = nextStatus;
  }

  void _openTodayFromReminder() {
    if (!mounted) {
      return;
    }
    _openTodaySignal.value = _openTodaySignal.value + 1;
  }

  void _handleAppResumed() {
    _progressController.onAppResumed();
    unawaited(
      _settingsController.refreshOnResume(
        remainingActiveDays: _progressController.remainingActiveDays,
      ),
    );
    unawaited(_authConsentController.recheckPolicyOnResume());
  }

  void _handleAppPaused() {
    _progressController.onAppPaused();
  }

  @override
  void dispose() {
    _settingsController.removeListener(_handleSettingsChanged);
    _progressController.removeListener(_handleMembershipStatusChanged);
    _authConsentController.removeListener(_handleAuthStatusChanged);
    _lifecycleListener.dispose();
    _openTodaySignal.dispose();
    if (_ownsAuthConsentController) {
      _authConsentController.dispose();
    }
    if (_ownsSettingsController) {
      _settingsController.dispose();
    }
    if (_ownsProgressController) {
      _progressController.dispose();
    }
    super.dispose();
  }

  void _retryLoadStudies() {
    setState(() {
      _studiesFuture = widget.studyRepository.loadStudies();
    });
  }

  Widget _buildAuthenticatedArea(AuthConsentController auth) {
    return ListenableBuilder(
      listenable: _progressController,
      builder: (context, _) {
        final uid = auth.currentUser?.uid;
        return switch (_progressController.status) {
          MembershipLoadStatus.signedOut ||
          MembershipLoadStatus.loading => Scaffold(
            appBar: buildThemedTabAppBar(
              context,
              title: const TodayAppBarTitle(),
              centerTitle: false,
              titleSpacing: 20,
              toolbarHeight: themedAppBarHeight(context),
            ),
            body: const SafeArea(child: TodayLoadingSkeleton()),
          ),
          MembershipLoadStatus.error => _LoadErrorScreen(
            title: 'Unable to load group',
            message:
                _progressController.errorMessage ??
                'Could not load your study group right now.',
            isSignedIn: true,
            isBusy: auth.isBusy || _progressController.isBusy,
            retryKey: const Key('membership_error_retry_button'),
            onRetry: uid != null
                ? () => _progressController.loadForUser(uid)
                : auth.initialize,
            onSignOut: auth.signOut,
          ),
          MembershipLoadStatus.needsGroup =>
            _isAutoJoining
                ? const _AutoJoiningGroupScreen()
                : JoinGroupScreen(
                    key: ValueKey<String>('join_${uid ?? 'none'}'),
                    progressController: _progressController,
                    authConsentController: auth,
                    initialInviteCode: _prefilledInviteCode,
                  ),
          MembershipLoadStatus.ready => FutureBuilder<List<Study>>(
            future: _studiesFuture,
            builder: (context, snapshot) {
              if (snapshot.hasData) {
                return HomeShell(
                  key: ValueKey<String>('home_${uid ?? 'ready'}'),
                  studies: snapshot.data!,
                  progressController: _progressController,
                  settingsController: _settingsController,
                  authConsentController: auth,
                  passageReaderAdapter: _passageReaderAdapter,
                  feedbackRepository: _feedbackRepository,
                  legalLinkLauncher: _legalLinkLauncher,
                  openTodaySignal: _openTodaySignal,
                  timePickerBuilder: widget.timePickerBuilder,
                  remoteNotice:
                      (_remoteAppConfig?.hasBannerNotice ?? false) &&
                          !_remoteNoticeDismissed
                      ? _remoteAppConfig
                      : null,
                  onDismissRemoteNotice: () {
                    setState(() {
                      _remoteNoticeDismissed = true;
                    });
                  },
                  verseSharer: widget.verseSharer,
                  playLaunchGreetingAnimation: !_launchGreetingPlayed,
                  onLaunchGreetingPlayed: () {
                    _launchGreetingPlayed = true;
                  },
                  shareUrl: _remoteAppConfig?.effectiveShareUrl,
                  appSharer: widget.appSharer,
                  mailtoLauncher: widget.mailtoLauncher,
                );
              }

              if (snapshot.hasError) {
                return Scaffold(
                  appBar: AppBar(title: const Text('Bible Study: John')),
                  body: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Could not load studies',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Please try loading the local Gospel of John studies again.',
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: _retryLoadStudies,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return Scaffold(
                appBar: buildThemedTabAppBar(
                  context,
                  title: const TodayAppBarTitle(),
                  centerTitle: false,
                  titleSpacing: 20,
                  toolbarHeight: themedAppBarHeight(context),
                ),
                body: const SafeArea(child: TodayLoadingSkeleton()),
              );
            },
          ),
        };
      },
    );
  }

  Widget _buildRootHome() {
    final remoteConfig = _remoteAppConfig;
    if (remoteConfig != null &&
        remoteConfig.requiresUpdate(widget.currentBuildNumber)) {
      return UpdateRequiredScreen(
        storeUrlLauncher: widget.storeUrlLauncher,
        showStoreButton: widget.showPlayStoreButtonOverride,
      );
    }
    if (remoteConfig != null && remoteConfig.hasBlockingNotice) {
      return BlockingNoticeScreen(
        title: remoteConfig.noticeTitle,
        message: remoteConfig.noticeMessage,
      );
    }
    return ListenableBuilder(
      listenable: _authConsentController,
      builder: (context, _) {
        final auth = _authConsentController;
        return switch (auth.status) {
          AuthGateStatus.loading => const Scaffold(
            body: Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Checking account and policy',
              ),
            ),
          ),
          AuthGateStatus.policyLoadError => _LoadErrorScreen(
            title: 'Unable to check policy',
            message:
                auth.errorMessage ??
                'Could not load the current Privacy Policy and Terms.',
            isSignedIn: auth.currentUser != null,
            isBusy: auth.isBusy,
            retryKey: const Key('policy_error_retry_button'),
            onRetry: auth.initialize,
            onSignOut: auth.signOut,
          ),
          AuthGateStatus.needsConsent => ConsentScreen(
            key: ValueKey<String>(
              'consent_${auth.currentUser?.uid ?? 'signed_out'}_${auth.currentPolicyVersion}',
            ),
            controller: auth,
            legalLinkLauncher: _legalLinkLauncher,
          ),
          AuthGateStatus.needsSignIn => SignInScreen(
            controller: auth,
            legalLinkLauncher: _legalLinkLauncher,
          ),
          AuthGateStatus.ready => _buildAuthenticatedArea(auth),
        };
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settingsController,
      builder: (context, _) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          scaffoldMessengerKey: _scaffoldMessengerKey,
          title: 'Bible Study: John',
          debugShowCheckedModeBanner: false,
          themeMode: ThemeMode.light,
          themeAnimationDuration: const Duration(milliseconds: 150),
          theme: AppTheme.light(
            textSize: _settingsController.textSize,
            colorTheme: _settingsController.colorTheme,
          ),
          builder: (context, child) {
            final palette = AppTheme.paletteOf(context);
            final appChild = child ?? const SizedBox.shrink();
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: AppTheme.systemOverlayStyleFor(palette),
              child: SplashFadeOverlay(
                onRemoveNativeSplash: widget.onRemoveNativeSplash,
                child: kIsWeb ? WebPhoneFrame(child: appChild) : appChild,
              ),
            );
          },
          home: _buildRootHome(),
        );
      },
    );
  }
}

class _AutoJoiningGroupScreen extends StatelessWidget {
  const _AutoJoiningGroupScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Scaffold(
      key: const Key('auto_joining_group_screen'),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(
                  semanticsLabel: 'Joining John Study Group',
                ),
                const SizedBox(height: 20),
                Text(
                  'Joining John Study Group...',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: palette.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadErrorScreen extends StatelessWidget {
  const _LoadErrorScreen({
    required this.title,
    required this.message,
    required this.isSignedIn,
    required this.isBusy,
    required this.retryKey,
    required this.onRetry,
    required this.onSignOut,
  });

  final String title;
  final String message;
  final bool isSignedIn;
  final bool isBusy;
  final Key retryKey;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Bible Study: John')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 12),
                  Text(message, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: retryKey,
                    onPressed: isBusy ? null : onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                  if (isSignedIn) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: isBusy ? null : onSignOut,
                      child: const Text('Sign out'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// On wide web viewports (> 600 lp, such as laptops and tablets), presents the
/// app as a floating rounded card centred on the page (up to 560 lp wide) with
/// vertical breathing room, a gentle theme-aware backdrop tint, a thin border,
/// and a soft shadow. On phone-width viewports (<= 600 lp, such as iPhone
/// Safari), renders full-bleed with no border, rounding, or margins.
class WebPhoneFrame extends StatelessWidget {
  const WebPhoneFrame({super.key, required this.child});

  static const double maxPhoneWidth = 560.0;
  static const double frameBreakpoint = 600.0;
  static const double cardBorderRadius = 28.0;
  static const double verticalMargin = 24.0;
  static const double horizontalMargin = 20.0;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= frameBreakpoint) {
          return child;
        }
        final colorScheme = Theme.of(context).colorScheme;
        final isDark = colorScheme.brightness == Brightness.dark;
        final mediaQuery = MediaQuery.of(context);
        final vMargin = constraints.maxHeight > verticalMargin * 3
            ? verticalMargin
            : 0.0;
        final cardWidth = (constraints.maxWidth - horizontalMargin * 2).clamp(
          0.0,
          maxPhoneWidth,
        );
        final cardHeight = (constraints.maxHeight - vMargin * 2).clamp(
          0.0,
          double.infinity,
        );
        final radius = BorderRadius.circular(cardBorderRadius);

        return ColoredBox(
          key: const Key('web_phone_frame_backdrop'),
          color: colorScheme.surfaceContainerHigh,
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: vMargin,
              horizontal: horizontalMargin,
            ),
            child: Center(
              child: Container(
                key: const Key('web_phone_frame_box'),
                width: cardWidth,
                height: cardHeight,
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: radius,
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.shadow.withValues(
                        alpha: isDark ? 0.42 : 0.12,
                      ),
                      blurRadius: 28,
                      offset: const Offset(0, 10),
                    ),
                    BoxShadow(
                      color: colorScheme.shadow.withValues(
                        alpha: isDark ? 0.24 : 0.06,
                      ),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: colorScheme.outlineVariant,
                    width: 1,
                  ),
                ),
                child: ClipRRect(
                  key: const Key('web_phone_frame_clip'),
                  borderRadius: radius,
                  child: MediaQuery(
                    data: mediaQuery.copyWith(
                      size: Size(cardWidth, cardHeight),
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Full-screen Flutter splash overlay matching the native launch screen
/// (`#FBF1D3` butter cream background with `assets/icon/splash_icon.png`
/// centred at 288x288 lp). Once painted on the first frame, removes the native
/// splash and fades out over 500 ms with an ease-out curve (or removes
/// immediately when reduce-motion / disable-animations is enabled).
class SplashFadeOverlay extends StatefulWidget {
  const SplashFadeOverlay({
    super.key,
    required this.child,
    this.onRemoveNativeSplash,
  });

  static const Color backgroundColor = Color(0xFFFBF1D3);
  static const String iconAssetPath = 'assets/icon/splash_icon.png';
  static const double iconSize = 288.0;
  static const Duration fadeDuration = Duration(milliseconds: 500);

  final Widget child;
  final VoidCallback? onRemoveNativeSplash;

  @override
  State<SplashFadeOverlay> createState() => _SplashFadeOverlayState();
}

class _SplashFadeOverlayState extends State<SplashFadeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: SplashFadeOverlay.fadeDuration,
    );
    _opacity = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _dismissed = true);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleFirstFramePainted();
    });
  }

  void _handleFirstFramePainted() {
    (widget.onRemoveNativeSplash ?? FlutterNativeSplash.remove)();
    if (!mounted) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _dismissed = true);
      return;
    }
    unawaited(_controller.forward());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (!_dismissed)
          Positioned.fill(
            child: IgnorePointer(
              child: FadeTransition(
                key: const Key('splash_fade_transition'),
                opacity: _opacity,
                child: ColoredBox(
                  key: const Key('splash_fade_overlay'),
                  color: SplashFadeOverlay.backgroundColor,
                  child: Center(
                    child: Image.asset(
                      SplashFadeOverlay.iconAssetPath,
                      key: const Key('splash_fade_icon'),
                      width: SplashFadeOverlay.iconSize,
                      height: SplashFadeOverlay.iconSize,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => const SizedBox(
                        width: SplashFadeOverlay.iconSize,
                        height: SplashFadeOverlay.iconSize,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
