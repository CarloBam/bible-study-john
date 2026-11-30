import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'models/local_settings_controller.dart';
import 'models/study.dart';
import 'models/study_progress.dart';
import 'screens/home_shell.dart';
import 'theme/app_theme.dart';
import 'widgets/passage_reader.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Milestone M2: Zero Firebase initialization.
  runApp(const BibleStudyApp());
}

class BibleStudyApp extends StatefulWidget {
  const BibleStudyApp({
    super.key,
    this.studyRepository = const StudyRepository(),
    this.progressController,
    this.settingsController,
    this.passageReaderAdapter,
    this.timePickerBuilder,
  });

  final StudyRepository studyRepository;
  final LocalStudyProgressController? progressController;
  final LocalSettingsController? settingsController;
  final PassageReaderAdapter? passageReaderAdapter;
  final Future<TimeOfDay?> Function(BuildContext context, TimeOfDay initial)?
  timePickerBuilder;

  @override
  State<BibleStudyApp> createState() => _BibleStudyAppState();
}

class _BibleStudyAppState extends State<BibleStudyApp> {
  late final LocalStudyProgressController _progressController;
  late final bool _ownsProgressController;
  late final LocalSettingsController _settingsController;
  late final bool _ownsSettingsController;
  late final PassageReaderAdapter _passageReaderAdapter;
  late final ValueNotifier<int> _openTodaySignal;
  late final AppLifecycleListener _lifecycleListener;
  late Future<List<Study>> _studiesFuture;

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
    _passageReaderAdapter =
        widget.passageReaderAdapter ?? EsvPassageReaderAdapter();
    _openTodaySignal = ValueNotifier<int>(0);
    _lifecycleListener = AppLifecycleListener(onResume: _handleAppResumed);
    _studiesFuture = widget.studyRepository.loadStudies();

    unawaited(_initSettings());
  }

  Future<void> _initSettings() async {
    final launchedFromReminder = await _settingsController.initialize(
      onReminderTap: _openTodayFromReminder,
      remainingActiveDays: _progressController.remainingActiveDays,
    );
    if (launchedFromReminder && mounted) {
      _openTodayFromReminder();
    }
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
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _openTodaySignal.dispose();
    if (_ownsSettingsController) {
      _settingsController.dispose();
    }
    if (_ownsProgressController) {
      _progressController.dispose();
    }
    super.dispose();
  }

  void _retryLoad() {
    setState(() {
      _studiesFuture = widget.studyRepository.loadStudies();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settingsController,
      builder: (context, _) {
        return MaterialApp(
          title: 'John: 25 Days',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(textSize: _settingsController.textSize),
          home: FutureBuilder<List<Study>>(
            future: _studiesFuture,
            builder: (context, snapshot) {
              if (snapshot.hasData) {
                return HomeShell(
                  studies: snapshot.data!,
                  progressController: _progressController,
                  settingsController: _settingsController,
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
                            onPressed: _retryLoad,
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
        );
      },
    );
  }
}
