import 'package:material_ui/material_ui.dart';

import 'models/study.dart';
import 'models/study_progress.dart';
import 'screens/home_shell.dart';
import 'theme/app_theme.dart';
import 'widgets/passage_reader.dart';

void main() {
  // Milestone M1: Zero Firebase initialization.
  runApp(const BibleStudyApp());
}

class BibleStudyApp extends StatefulWidget {
  const BibleStudyApp({
    super.key,
    this.studyRepository = const StudyRepository(),
    this.progressController,
    this.passageReaderAdapter,
  });

  final StudyRepository studyRepository;
  final LocalStudyProgressController? progressController;
  final PassageReaderAdapter? passageReaderAdapter;

  @override
  State<BibleStudyApp> createState() => _BibleStudyAppState();
}

class _BibleStudyAppState extends State<BibleStudyApp> {
  late final LocalStudyProgressController _progressController;
  late final bool _ownsProgressController;
  late final PassageReaderAdapter _passageReaderAdapter;
  late Future<List<Study>> _studiesFuture;

  @override
  void initState() {
    super.initState();
    _ownsProgressController = widget.progressController == null;
    _progressController =
        widget.progressController ??
        LocalStudyProgressController.m1Development();
    _passageReaderAdapter =
        widget.passageReaderAdapter ?? EsvPassageReaderAdapter();
    _studiesFuture = widget.studyRepository.loadStudies();
  }

  @override
  void dispose() {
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
    return MaterialApp(
      title: 'John: 25 Days',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: FutureBuilder<List<Study>>(
        future: _studiesFuture,
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return HomeShell(
              studies: snapshot.data!,
              progressController: _progressController,
              passageReaderAdapter: _passageReaderAdapter,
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
  }
}
