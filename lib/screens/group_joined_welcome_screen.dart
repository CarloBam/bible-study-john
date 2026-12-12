import 'package:material_ui/material_ui.dart';

import '../content/purpose_verse.dart';
import '../models/study_progress.dart';
import '../theme/app_theme.dart';
import '../widgets/soft_card.dart';

/// Combined one-time welcome screen shown after joining a group (and once for
/// existing members who have not yet seen `welcome_purpose_seen`).
///
/// Combines the "You're in" group confirmation (with the Testers thank-you
/// when applicable), John 20:31 purpose verse, and a single "Start Day 1"
/// action.
class GroupJoinedWelcomeScreen extends StatelessWidget {
  const GroupJoinedWelcomeScreen({
    super.key,
    required this.groupName,
    required this.onStartDay1,
    this.groupId,
  });

  /// Preserved SharedPreferences key so returning users who already saw the
  /// purpose welcome screen never see this welcome screen again.
  static const String seenPrefKey = 'welcome_purpose_seen';

  final String? groupName;
  final String? groupId;
  final VoidCallback onStartDay1;

  static const String testerWelcomeNote =
      'Thank you for being an early tester. Please keep the app installed for at least 14 days. If anything looks wrong, use Report a problem in Settings.';

  bool get isTestersGroup {
    final normalizedId = groupId?.trim().toLowerCase() ?? '';
    final normalizedName = groupName?.trim().toLowerCase() ?? '';
    return normalizedId == 'testers' || normalizedName == 'testers';
  }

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
    final readingStyle = AppTheme.readingStyle(context);
    final doneStyle = TileStatusStyle.forStatus(context, StudyTileStatus.done);

    return Scaffold(
      key: const Key('group_joined_welcome_screen'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ExcludeSemantics(
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: doneStyle.background,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.check_rounded,
                      size: 38,
                      color: doneStyle.foreground,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(
                  "You're in",
                  key: const Key('group_joined_title'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _welcomeMessage,
                key: const Key('group_joined_message'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
              if (isTestersGroup) ...[
                const SizedBox(height: 16),
                Container(
                  key: const Key('group_joined_tester_note'),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: palette.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.subtleBorder, width: 1),
                  ),
                  child: Text(
                    testerWelcomeNote,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SoftCard(
                key: const Key('group_joined_purpose_verse'),
                color: palette.primaryContainer.withValues(alpha: 0.45),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      JOHN_20_31.text,
                      style: readingStyle.copyWith(
                        fontStyle: FontStyle.italic,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      JOHN_20_31.referenceLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.secondaryInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                "Over 25 days, you'll read what John saw, so you can decide what you believe about Jesus.",
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
              const SizedBox(height: 22),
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
