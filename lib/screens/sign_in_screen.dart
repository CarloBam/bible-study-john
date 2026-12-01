import 'package:material_ui/material_ui.dart';

import '../models/auth_consent_controller.dart';
import '../theme/app_theme.dart';

/// Google-only sign-in screen shown immediately after Consent is accepted.
class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key, required this.controller});

  final AuthConsentController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final palette = AppTheme.paletteOf(context);
        final readingStyle = AppTheme.readingStyle(context);

        return Scaffold(
          appBar: AppBar(title: const Text('Sign in')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Sign in with Google',
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Use your Google account to save your agreement and open your 25-day Gospel of John study.',
                            style: readingStyle,
                          ),
                          if (controller.signInNotice != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              key: const Key('sign_in_cancelled_notice'),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: palette.primaryContainer,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: palette.primary,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                controller.signInNotice!,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: palette.onPrimaryContainer,
                                ),
                              ),
                            ),
                          ],
                          if (controller.errorMessage != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              key: const Key('sign_in_error_notice'),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: palette.errorContainer,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: palette.error,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                controller.errorMessage!,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: palette.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            key: const Key('google_sign_in_button'),
                            onPressed: controller.isBusy
                                ? null
                                : controller.signInWithGoogle,
                            icon: const Icon(Icons.login),
                            label: Text(
                              controller.isBusy
                                  ? 'Signing in…'
                                  : 'Continue with Google',
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            key: const Key('back_to_consent_button'),
                            onPressed: controller.isBusy
                                ? null
                                : controller.returnToConsent,
                            child: const Text('Back to consent'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
