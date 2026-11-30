import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'models/auth_consent_controller.dart';
import 'models/auth_models.dart';
import 'models/local_settings_controller.dart';
import 'models/study.dart';
import 'models/study_progress.dart';
import 'screens/consent_screen.dart';
import 'screens/home_shell.dart';
import 'screens/sign_in_screen.dart';
import 'services/auth_service.dart';
import 'services/consent_repository.dart';
import 'theme/app_theme.dart';
import 'widgets/passage_reader.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Milestone M3: Firebase Auth + Firestore consent; no Analytics yet.
  runApp(const BibleStudyApp());
}

class BibleStudyApp extends StatefulWidget {
  const BibleStudyApp({
    super.key,
    this.studyRepository = const StudyRepository(),
    this.progressController,
    this.settingsController,
    this.authConsentController,
    this.authService,
    this.consentRepository,
    this.passageReaderAdapter,
    this.timePickerBuilder,
  });

  final StudyRepository studyRepository;
  final LocalStudyProgressController? progressController;
  final LocalSettingsController? settingsController;
  final AuthConsentController? authConsentController;
  final AuthService? authService;
  final ConsentRepository? consentRepository;
  final PassageReaderAdapter? passageReaderAdapter;
  final Future<TimeOfDay?> Function(BuildContext context, TimeOfDay initial)?
  timePickerBuilder;

  @override
  State<BibleStudyApp> createState() => _BibleStudyAppState();
}

class _BibleStudyAppState extends State<BibleStudyApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  late final LocalStudyProgressController _progressController;
  late final bool _ownsProgressController;
  late final LocalSettingsController _settingsController;
  late final bool _ownsSettingsController;
  late final AuthConsentController _authConsentController;
  late final bool _ownsAuthConsentController;
  late final PassageReaderAdapter _passageReaderAdapter;
  late final ValueNotifier<int> _openTodaySignal;
  late final AppLifecycleListener _lifecycleListener;
  late Future<List<Study>> _studiesFuture;
  AuthGateStatus? _lastAuthStatus;

  @override
  void initState() {
    super.initState();
    _ownsProgressController = widget.progressController == null;
    _progressController =
        widget.progressController ??
        LocalStudyProgressController.m1Development();

    _ownsSettingsController = widget.settingsController == null;
    _settingsController =
        widget.settingsController ?? LocalSettingsController();

    _ownsAuthConsentController = widget.authConsentController == null;
    _authConsentController =
        widget.authConsentController ??
        AuthConsentController(
          authService: widget.authService ?? FirebaseGoogleAuthService(),
          consentRepository:
              widget.consentRepository ?? FirestoreConsentRepository(),
          onAccountCleared: _clearAccountState,
        );
    _lastAuthStatus = _authConsentController.status;
    _authConsentController.addListener(_handleAuthStatusChanged);

    _passageReaderAdapter =
        widget.passageReaderAdapter ?? EsvPassageReaderAdapter();
    _openTodaySignal = ValueNotifier<int>(0);
    _lifecycleListener = AppLifecycleListener(onResume: _handleAppResumed);
    _studiesFuture = widget.studyRepository.loadStudies();

    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    final launchedFromReminder = await _settingsController.initialize(
      onReminderTap: _openTodayFromReminder,
      remainingActiveDays: _progressController.remainingActiveDays,
    );
    await _authConsentController.initialize();
    if (launchedFromReminder && mounted) {
      _openTodayFromReminder();
    }
  }

  Future<void> _clearAccountState() async {
    _progressController.resetForAccountChange();
    await _settingsController.cancelAllReminders();
  }

  void _handleAuthStatusChanged() {
    final nextStatus = _authConsentController.status;
    if (_lastAuthStatus == AuthGateStatus.ready &&
        nextStatus != AuthGateStatus.ready) {
      // Clear any account-scoped SnackBars and pop pushed routes so nothing
      // remains above the Consent or Sign-in gate after sign-out or policy
      // version changes.
      _scaffoldMessengerKey.currentState?.clearSnackBars();
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
    _lastAuthStatus = nextStatus;
  }

  void _openTodayFromReminder() {
    if (!mounted) {
      return;
    }
    _openTodaySignal.value = _openTodaySignal.value + 1;
  }

  void _handleAppResumed() {
    unawaited(
      _settingsController.refreshOnResume(
        remainingActiveDays: _progressController.remainingActiveDays,
      ),
    );
    unawaited(_authConsentController.recheckPolicyOnResume());
  }

  @override
  void dispose() {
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

  Widget _buildRootHome() {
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
          AuthGateStatus.policyLoadError => _PolicyLoadErrorScreen(
            message:
                auth.errorMessage ??
                'Could not load the current Privacy Policy and Terms.',
            isSignedIn: auth.currentUser != null,
            isBusy: auth.isBusy,
            onRetry: auth.initialize,
            onSignOut: auth.signOut,
          ),
          AuthGateStatus.needsConsent => ConsentScreen(
            key: ValueKey<String>(
              'consent_${auth.currentUser?.uid ?? 'signed_out'}_${auth.currentPolicyVersion}',
            ),
            controller: auth,
          ),
          AuthGateStatus.needsSignIn => SignInScreen(controller: auth),
          AuthGateStatus.ready => FutureBuilder<List<Study>>(
            future: _studiesFuture,
            builder: (context, snapshot) {
              if (snapshot.hasData) {
                return HomeShell(
                  key: ValueKey<String>(
                    'home_${auth.currentUser?.uid ?? 'ready'}',
                  ),
                  studies: snapshot.data!,
                  progressController: _progressController,
                  settingsController: _settingsController,
                  authConsentController: auth,
                  passageReaderAdapter: _passageReaderAdapter,
                  openTodaySignal: _openTodaySignal,
                  timePickerBuilder: widget.timePickerBuilder,
                );
              }

              if (snapshot.hasError) {
                return Scaffold(
                  appBar: AppBar(title: const Text('John: 25 Days')),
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

              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Loading studies',
                  ),
                ),
              );
            },
          ),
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
          title: 'John: 25 Days',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(textSize: _settingsController.textSize),
          home: _buildRootHome(),
        );
      },
    );
  }
}

class _PolicyLoadErrorScreen extends StatelessWidget {
  const _PolicyLoadErrorScreen({
    required this.message,
    required this.isSignedIn,
    required this.isBusy,
    required this.onRetry,
    required this.onSignOut,
  });

  final String message;
  final bool isSignedIn;
  final bool isBusy;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('John: 25 Days')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Unable to check policy',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(message, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: const Key('policy_error_retry_button'),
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
