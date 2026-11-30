import 'package:material_ui/material_ui.dart';

import '../models/study_progress.dart';
import '../theme/app_theme.dart';

/// Minimal Settings tab for Milestone M1.
///
/// Text size levels, local reminders, consent, and account controls are
/// intentionally deferred to Milestones M2, M3, and M7.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.progressController});

  final LocalStudyProgressController progressController;

  static const String sourceCredit =
      'Study questions by [church name], used with permission.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'About and credit',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('John: 25 Days', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(sourceCredit, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 12),
                  Text(
                    'Bible passages open externally on ESV.org in your device browser.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppTheme.secondaryInk,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Local reader preview',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Running locally on Group day ${progressController.groupCalendarDay} of ${progressController.totalStudies} with sample progress and no cloud services initialised.',
                    style: theme.textTheme.bodyLarge,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
