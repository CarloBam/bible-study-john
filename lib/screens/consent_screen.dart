import 'package:material_ui/material_ui.dart';

import '../models/auth_consent_controller.dart';
import '../theme/app_theme.dart';
import 'policy_document_screen.dart';

/// Consent gate shown before Google sign-in (and re-shown whenever
/// `config/policy` changes).
///
/// The "I'm 18 or older and agree" checkbox always starts unticked, and
/// Continue is enabled only when ticked.
class ConsentScreen extends StatefulWidget {
  const ConsentScreen({
    super.key,
    required this.controller,
    this.legalLinkLauncher,
  });

  final AuthConsentController controller;
  final LegalLinkLauncher? legalLinkLauncher;

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  bool _agreed = false;

  @override
  void didUpdateWidget(covariant ConsentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller.currentPolicyVersion !=
        widget.controller.currentPolicyVersion) {
      _agreed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final palette = AppTheme.paletteOf(context);
        final readingStyle = AppTheme.readingStyle(context);
        final controller = widget.controller;
        final isPolicyUpdate = controller.isPolicyUpdatePrompt;
        final signedInUser = controller.currentUser;

        return Scaffold(
          appBar: AppBar(title: const Text('Bible Study: John')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    isPolicyUpdate
                        ? 'Updated Privacy Policy & Terms'
                        : 'A quick note on your privacy',
                    style: theme.textTheme.headlineMedium,
                  ),
                  if (!isPolicyUpdate) ...[
                    const SizedBox(height: 8),
                    Text(
                      "We keep this simple. Here's exactly what the app stores, and nothing more.",
                      key: const Key('consent_friendly_intro'),
                      style: readingStyle.copyWith(color: palette.secondaryInk),
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (controller.accountDeletedNotice != null) ...[
                    Container(
                      key: const Key('account_deleted_notice'),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: palette.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.primary, width: 1.5),
                      ),
                      child: Text(
                        controller.accountDeletedNotice!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: palette.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (isPolicyUpdate) ...[
                    Container(
                      key: const Key('policy_updated_banner'),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: palette.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.primary, width: 1.5),
                      ),
                      child: Text(
                        'Our Privacy Policy or Terms have been updated to version ${controller.currentPolicyVersion}. Please review and agree to continue.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: palette.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (signedInUser != null) ...[
                    Text(
                      'Signed in as ${signedInUser.email ?? signedInUser.displayName ?? 'your Google account'}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.secondaryInk,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'What this app collects',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: palette.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _BulletItem(
                            text: 'Your Google name and email address (via Firebase Authentication) to identify your account when you sign in.',
                            style: readingStyle,
                          ),
                          const SizedBox(height: 10),
                          _BulletItem(
                            text: 'Your accepted policy version and date, group membership and invite code, and study completion times so you can pick up where you left off.',
                            style: readingStyle,
                          ),
                          const SizedBox(height: 10),
                          _BulletItem(
                            text: 'Your group\'s daily total count (a number only, with no names or attendance lists) and any optional anonymous feedback you choose to send.',
                            style: readingStyle,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'No Analytics, ads, payments, or member directory in this version. Bible passages open externally on ESV.org in your browser.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: palette.secondaryInk,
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
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'Read our policies',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: palette.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            key: const Key('consent_privacy_button'),
                            onPressed: () => PolicyDocumentScreen.open(
                              context,
                              type: PolicyDocumentType.privacy,
                              policyVersion: controller.currentPolicyVersion,
                              launcher: widget.legalLinkLauncher,
                            ),
                            icon: const Icon(Icons.privacy_tip_outlined),
                            label: const Text('Read Privacy Policy'),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            key: const Key('consent_terms_button'),
                            onPressed: () => PolicyDocumentScreen.open(
                              context,
                              type: PolicyDocumentType.terms,
                              policyVersion: controller.currentPolicyVersion,
                              launcher: widget.legalLinkLauncher,
                            ),
                            icon: const Icon(Icons.description_outlined),
                            label: const Text('Read Terms of Use'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: CheckboxListTile(
                      key: const Key('consent_checkbox'),
                      value: _agreed,
                      onChanged: controller.isBusy
                          ? null
                          : (checked) {
                              setState(() {
                                _agreed = checked ?? false;
                              });
                            },
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      title: Text(
                        "I'm 18 or older and agree",
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                  ),
                  if (controller.errorMessage != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      key: const Key('consent_error_notice'),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: palette.errorContainer,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.error, width: 1.5),
                      ),
                      child: Text(
                        controller.errorMessage!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: palette.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    key: const Key('consent_continue_button'),
                    onPressed: (_agreed && !controller.isBusy)
                        ? controller.acceptConsent
                        : null,
                    child: Text(controller.isBusy ? 'Saving…' : 'Continue'),
                  ),
                  if (signedInUser != null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(
                      key: const Key('consent_sign_out_button'),
                      onPressed: controller.isBusy ? null : controller.signOut,
                      child: const Text('Sign out'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('consent_delete_account_button'),
                      onPressed: controller.isBusy
                          ? null
                          : () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                  title: const Text(
                                    'Delete my account and data',
                                  ),
                                  content: const Text(
                                    'This permanently deletes your progress and your sign-in. You can rejoin later with an invite code.',
                                  ),
                                  actions: [
                                    TextButton(
                                      key: const Key(
                                        'cancel_delete_account_button',
                                      ),
                                      onPressed: () =>
                                          Navigator.of(dialogContext)
                                              .pop(false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      key: const Key(
                                        'confirm_delete_account_button',
                                      ),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: palette.error,
                                        foregroundColor: palette.onError,
                                      ),
                                      onPressed: () =>
                                          Navigator.of(dialogContext).pop(true),
                                      child: const Text('Delete my account'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed != true || !context.mounted) {
                                return;
                              }
                              final ok = await controller.deleteAccount();
                              if (!ok && context.mounted) {
                                final msg =
                                    controller.errorMessage ??
                                    'Could not delete your account right now. Please try again.';
                                ScaffoldMessenger.of(context)
                                  ..hideCurrentSnackBar()
                                  ..showSnackBar(
                                    SnackBar(
                                      content: Text(msg),
                                      action: SnackBarAction(
                                        label: 'Retry',
                                        onPressed: controller.deleteAccount,
                                      ),
                                    ),
                                  );
                              }
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.error,
                        side: BorderSide(color: palette.error, width: 2),
                      ),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete my account and data'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BulletItem extends StatelessWidget {
  const _BulletItem({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '• ',
          style: style.copyWith(
            fontWeight: FontWeight.w700,
            color: palette.primary,
          ),
        ),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }
}
