import 'package:material_ui/material_ui.dart';

import '../models/study_progress.dart';
import '../theme/app_theme.dart';

/// Short one-time welcome screen shown immediately after a member's invite
/// code is accepted so they can jump straight into Day 1.
class GroupJoinedWelcomeScreen extends StatelessWidget {
  const GroupJoinedWelcomeScreen({
    super.key,
    required this.groupName,
    required this.onStartDay1,
  });

  final String? groupName;
  final VoidCallback onStartDay1;

  String get _welcomeMessage {
    final trimmed = groupName?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Welcome to your study group. Day 1 is ready when you are.';
    }
    return 'Welcome to $trimmed. Day 1 is ready when you are.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final doneStyle = TileStatusStyle.forStatus(context, StudyTileStatus.done);

    return Scaffold(
      key: const Key('group_joined_welcome_screen'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ExcludeSemantics(
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: doneStyle.background,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.check_rounded,
                      size: 48,
                      color: doneStyle.foreground,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Semantics(
                header: true,
                child: Text(
                  "You're in",
                  key: const Key('group_joined_title'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _welcomeMessage,
                key: const Key('group_joined_message'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
              const SizedBox(height: 32),
              FilledButton(
                key: const Key('group_joined_start_day1_button'),
                onPressed: onStartDay1,
                child: const Text('Start Day 1'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
