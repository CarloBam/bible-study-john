import 'package:material_ui/material_ui.dart';

import '../models/auth_consent_controller.dart';
import '../models/study_progress.dart';
import '../theme/app_theme.dart';

/// Prompts a newly signed-in user to paste their single `groupId.secret`
/// invite code to join a Gospel of John study group.
class JoinGroupScreen extends StatefulWidget {
  const JoinGroupScreen({
    super.key,
    required this.progressController,
    required this.authConsentController,
  });

  final StudyProgressController progressController;
  final AuthConsentController authConsentController;

  @override
  State<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  final TextEditingController _codeController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    await widget.progressController.joinGroupWithCode(_codeController.text);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.progressController,
        widget.authConsentController,
      ]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final palette = AppTheme.paletteOf(context);
        final readingStyle = AppTheme.readingStyle(context);
        final progress = widget.progressController;
        final auth = widget.authConsentController;
        final busy = progress.isBusy || auth.isBusy;

        return Scaffold(
          appBar: AppBar(title: const Text('Join your group')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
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
                            'Enter your invite code',
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Paste the invite code shared by your group leader to open your 25-day Gospel of John study.',
                            style: readingStyle,
                          ),
                          const SizedBox(height: 20),
                          TextField(
                            key: const Key('invite_code_field'),
                            controller: _codeController,
                            enabled: !busy,
                            autocorrect: false,
                            enableSuggestions: false,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _submit(),
                            style: theme.textTheme.bodyLarge,
                            decoration: InputDecoration(
                              labelText: 'Invite code',
                              hintText: 'group.code',
                              labelStyle: theme.textTheme.labelLarge,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(
                                  color: palette.outline,
                                  width: 1.5,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(
                                  color: palette.outline,
                                  width: 1.5,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(
                                  color: palette.primary,
                                  width: 2.5,
                                ),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 16,
                              ),
                            ),
                          ),
                          if (progress.joinErrorMessage != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              key: const Key('join_group_error_notice'),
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
                                progress.joinErrorMessage!,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: palette.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          FilledButton(
                            key: const Key('join_group_button'),
                            onPressed: busy ? null : _submit,
                            child: Text(
                              progress.isBusy ? 'Joining…' : 'Join group',
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            key: const Key('join_group_sign_out_button'),
                            onPressed: busy ? null : auth.signOut,
                            child: const Text('Sign out'),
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
