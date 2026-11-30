import 'package:material_ui/material_ui.dart';

import '../models/study.dart';
import '../models/study_progress.dart';
import '../widgets/passage_reader.dart';
import 'progress_screen.dart';
import 'settings_screen.dart';
import 'study_screen.dart';
import 'today_screen.dart';

/// Main 3-tab shell providing labelled Today, Progress, and Settings
/// navigation with clean Android Back handling.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.studies,
    required this.progressController,
    required this.passageReaderAdapter,
  });

  final List<Study> studies;
  final LocalStudyProgressController progressController;
  final PassageReaderAdapter passageReaderAdapter;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  static const _titles = ['John: 25 Days', 'Progress', 'Settings'];

  void _openStudy(Study study) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => StudyScreen(
          study: study,
          progressController: widget.progressController,
          passageReaderAdapter: widget.passageReaderAdapter,
        ),
      ),
    );
  }

  void _selectTab(int index) {
    if (_selectedIndex == index) {
      return;
    }
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedIndex != 0) {
          _selectTab(0);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_titles[_selectedIndex])),
        body: SafeArea(
          child: IndexedStack(
            index: _selectedIndex,
            children: [
              TodayScreen(
                studies: widget.studies,
                progressController: widget.progressController,
                onOpenStudy: _openStudy,
                onOpenProgress: () => _selectTab(1),
              ),
              ProgressScreen(
                studies: widget.studies,
                progressController: widget.progressController,
                onOpenStudy: _openStudy,
              ),
              SettingsScreen(progressController: widget.progressController),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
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
    );
  }
}
