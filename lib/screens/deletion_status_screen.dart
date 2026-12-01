import 'package:material_ui/material_ui.dart';

import '../models/auth_consent_controller.dart';
import '../theme/app_theme.dart';
import 'policy_document_screen.dart';

/// Shown when a user has just submitted an account deletion request (receipt
/// confirmation after sign-out) or when an account with a pending deletion
/// request signs back in (access frozen during cleanup).
class DeletionStatusScreen extends StatelessWidget {
  const DeletionStatusScreen({
    super.key,
    required this.controller,
    this.legalLinkLauncher,
  });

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
        final isReceipt = controller.isDeletionReceipt;

        return Scaffold(
          appBar: AppBar(title: const Text('Bible Study: John')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: Card(
                key: const Key('deletion_status_card'),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(
                          Icons.check_circle_outline,
                          size: 36,
                          color: palette.primary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        isReceipt
                            ? 'Deletion request received'
                            : 'Account deletion in progress',
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        isReceipt
                            ? 'We have received your request to delete your account and data. Your access is now disabled, you have been signed out, and any local reminders on this phone have been cancelled.'
                            : 'A deletion request for this account is currently pending. Access remains disabled while your account and associated records are removed.',
                        style: readingStyle,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Carlo Bam verifies and completes deletion requests within 30 days. For help, email $publicSupportEmail.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: palette.secondaryInk,
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (isReceipt)
                        FilledButton(
                          key: const Key('deletion_receipt_done_button'),
                          onPressed: controller.isBusy
                              ? null
                              : controller.returnToConsent,
                          child: const Text('Done'),
                        )
                      else
                        FilledButton(
                          key: const Key('deletion_frozen_sign_out_button'),
                          onPressed: controller.isBusy
                              ? null
                              : controller.signOut,
                          child: const Text('Sign out'),
                        ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('deletion_status_web_link_button'),
                        onPressed: () => PolicyDocumentScreen.open(
                          context,
                          type: PolicyDocumentType.deleteAccount,
                          policyVersion: controller.currentPolicyVersion,
                          launcher: legalLinkLauncher,
                        ),
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Account deletion guide'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
