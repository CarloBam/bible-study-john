import 'package:material_ui/material_ui.dart';

import '../models/auth_consent_controller.dart';
import '../theme/app_theme.dart';
import 'policy_document_screen.dart';

/// Combined welcome and Google-only sign-in screen shown to signed-out users.
///
/// Displays the warm first-run introduction alongside the Sign in with Google
/// action, keeping the separate explicit Consent screen right after sign-in
/// for accounts that have not yet agreed to the current policy version.
class SignInScreen extends StatelessWidget {
  const SignInScreen({
    super.key,
    required this.controller,
    this.legalLinkLauncher,
  });

  static const String iconAssetPath = 'assets/icon/splash_icon.png';

  final AuthConsentController controller;
  final LegalLinkLauncher? legalLinkLauncher;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final palette = AppTheme.paletteOf(context);
        final readingStyle = AppTheme.readingStyle(context);

        return Scaffold(
          key: const Key('sign_in_screen'),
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
                          style: readingStyle.copyWith(
                            color: palette.secondaryInk,
                          ),
                        ),
                        if (controller.accountDeletedNotice != null) ...[
                          const SizedBox(height: 20),
                          Container(
                            key: const Key('account_deleted_notice'),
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
                              controller.accountDeletedNotice!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: palette.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                        if (controller.signInNotice != null) ...[
                          const SizedBox(height: 20),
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
                          const SizedBox(height: 20),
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
                        const SizedBox(height: 32),
                        FilledButton.icon(
                          key: const Key('google_sign_in_button'),
                          onPressed: controller.isBusy
                              ? null
                              : controller.signInWithGoogle,
                          icon: const Icon(Icons.login),
                          label: Text(
                            controller.isBusy
                                ? 'Signing in…'
                                : 'Sign in with Google',
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text.rich(
                          TextSpan(
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: palette.secondaryInk,
                            ),
                            children: [
                              const TextSpan(
                                text: "Next, you'll review and agree to our ",
                              ),
                              WidgetSpan(
                                alignment: PlaceholderAlignment.baseline,
                                baseline: TextBaseline.alphabetic,
                                child: Semantics(
                                  link: true,
                                  child: InkWell(
                                    key: const Key('sign_in_privacy_link'),
                                    borderRadius: BorderRadius.circular(4),
                                    onTap: () => PolicyDocumentScreen.open(
                                      context,
                                      type: PolicyDocumentType.privacy,
                                      policyVersion:
                                          controller.currentPolicyVersion,
                                      launcher: legalLinkLauncher,
                                    ),
                                    child: Text(
                                      'Privacy Policy',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: palette.primary,
                                            decoration:
                                                TextDecoration.underline,
                                            decorationColor: palette.primary,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                              const TextSpan(text: ' and '),
                              WidgetSpan(
                                alignment: PlaceholderAlignment.baseline,
                                baseline: TextBaseline.alphabetic,
                                child: Semantics(
                                  link: true,
                                  child: InkWell(
                                    key: const Key('sign_in_terms_link'),
                                    borderRadius: BorderRadius.circular(4),
                                    onTap: () => PolicyDocumentScreen.open(
                                      context,
                                      type: PolicyDocumentType.terms,
                                      policyVersion:
                                          controller.currentPolicyVersion,
                                      launcher: legalLinkLauncher,
                                    ),
                                    child: Text(
                                      'Terms of Use',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: palette.primary,
                                            decoration:
                                                TextDecoration.underline,
                                            decorationColor: palette.primary,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                              const TextSpan(text: '.'),
                            ],
                          ),
                          key: const Key('sign_in_privacy_note'),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
