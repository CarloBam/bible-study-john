import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Warm, one-time welcome screen shown on first launch before the privacy and
/// consent screen.
class FirstLaunchWelcomeScreen extends StatelessWidget {
  const FirstLaunchWelcomeScreen({super.key, required this.onGetStarted});

  /// Local device-only flag in SharedPreferences so this screen is shown once
  /// per install.
  static const String seenPrefKey = 'first_launch_welcome_seen';

  static const String iconAssetPath = 'assets/icon/splash_icon.png';

  final VoidCallback onGetStarted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);

    return Scaffold(
      key: const Key('first_launch_welcome_screen'),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 64).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ExcludeSemantics(
                        child: Image.asset(
                          iconAssetPath,
                          key: const Key('first_launch_welcome_icon'),
                          width: 144,
                          height: 144,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => Container(
                            width: 96,
                            height: 96,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: palette.primaryContainer,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.auto_stories_rounded,
                              size: 48,
                              color: palette.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Semantics(
                      header: true,
                      child: Text(
                        'Welcome to Bible Study: John',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      "Thank you for joining. Over 25 days you'll pray, read and reflect through the Gospel of John, one short study at a time.",
                      textAlign: TextAlign.center,
                      style: readingStyle.copyWith(color: palette.secondaryInk),
                    ),
                    const SizedBox(height: 36),
                    FilledButton(
                      key: const Key('first_launch_get_started_button'),
                      onPressed: onGetStarted,
                      child: const Text('Get started'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
