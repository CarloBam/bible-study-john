import 'package:material_ui/material_ui.dart';

import '../content/purpose_verse.dart';
import '../theme/app_theme.dart';
import '../widgets/soft_card.dart';

/// One-time welcome page shown the first time a member reaches Today after
/// joining a group (including existing members opening this version for the
/// first time).
class PurposeWelcomeScreen extends StatelessWidget {
  const PurposeWelcomeScreen({super.key, required this.onBegin});

  /// Local device-only flag in SharedPreferences so this page is shown once.
  static const String seenPrefKey = 'welcome_purpose_seen';

  final VoidCallback onBegin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);

    return Scaffold(
      key: const Key('purpose_welcome_screen'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ExcludeSemantics(
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: palette.primaryContainer,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.auto_stories_rounded,
                      size: 40,
                      color: palette.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Semantics(
                header: true,
                child: Text(
                  'Why John wrote this book',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 24),
              SoftCard(
                color: palette.isDark
                    ? theme.colorScheme.surfaceContainerHigh
                    : palette.primaryContainer.withValues(alpha: 0.45),
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      JOHN_20_31.text,
                      style: readingStyle.copyWith(
                        fontStyle: FontStyle.italic,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 12),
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
              const SizedBox(height: 22),
              Text(
                "Over 25 days, you'll read what John saw, so you can decide what you believe about Jesus.",
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
              const SizedBox(height: 32),
              FilledButton(
                key: const Key('purpose_welcome_begin_button'),
                onPressed: onBegin,
                child: const Text('Begin'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
