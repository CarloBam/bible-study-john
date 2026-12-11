import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/auth_consent_controller.dart';
import '../models/study_progress.dart';
import '../services/install_referrer_service.dart';
import '../theme/app_theme.dart';

/// Prompts a newly signed-in user to paste their single `groupId.secret`
/// invite code to join a Gospel of John study group.
class JoinGroupScreen extends StatefulWidget {
  const JoinGroupScreen({
    super.key,
    required this.progressController,
    required this.authConsentController,
    this.initialInviteCode,
    this.installReferrerService,
    this.clipboardReader,
  });

  final StudyProgressController progressController;
  final AuthConsentController authConsentController;

  /// Optional invite code already resolved from the Google Play install
  /// referrer. Pre-fills the field without auto-joining.
  final String? initialInviteCode;

  /// Optional referrer service used when [initialInviteCode] is not passed
  /// directly (for example in standalone widget tests).
  final InstallReferrerService? installReferrerService;

  /// Optional clipboard reader override for deterministic tests. Only called
  /// when the user taps the Paste button.
  final Future<String?> Function()? clipboardReader;

  static const String prefilledMessage =
      'Your group code is filled in. Tap Join.';

  @override
  State<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  final TextEditingController _codeController = TextEditingController();
  bool _allowPop = false;
  bool _prefilledFromReferrer = false;

  @override
  void initState() {
    super.initState();
    _applyPrefilledCode(widget.initialInviteCode);
    _codeController.addListener(_onCodeChanged);
    if (widget.initialInviteCode == null &&
        widget.installReferrerService != null) {
      unawaited(_loadReferrerCode());
    }
  }

  @override
  void didUpdateWidget(covariant JoinGroupScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialInviteCode != widget.initialInviteCode &&
        _codeController.text.trim().isEmpty) {
      _applyPrefilledCode(widget.initialInviteCode);
    }
  }

  void _applyPrefilledCode(String? rawCode) {
    if (rawCode == null) {
      return;
    }
    final parsed = InviteCodeParts.tryParse(rawCode);
    if (parsed == null) {
      return;
    }
    final formatted = '${parsed.groupId}.${parsed.secret}';
    _codeController.text = formatted;
    _codeController.selection = TextSelection.collapsed(
      offset: formatted.length,
    );
    _prefilledFromReferrer = true;
  }

  Future<void> _loadReferrerCode() async {
    final service = widget.installReferrerService;
    if (service == null) {
      return;
    }
    final code = await InstallReferrerStore.loadOrFetchInviteCode(
      service: service,
    );
    if (!mounted || code == null || _codeController.text.trim().isNotEmpty) {
      return;
    }
    setState(() {
      _applyPrefilledCode(code);
    });
  }

  Future<void> _pasteFromClipboard() async {
    String? raw;
    try {
      if (widget.clipboardReader != null) {
        raw = await widget.clipboardReader!();
      } else {
        final data = await Clipboard.getData(Clipboard.kTextPlain);
        raw = data?.text;
      }
    } catch (_) {
      return;
    }
    if (!mounted || raw == null) {
      return;
    }
    final cleaned = InviteCodeParts.cleanRawInput(raw);
    if (cleaned.isEmpty) {
      return;
    }
    setState(() {
      _prefilledFromReferrer = false;
      _codeController.text = cleaned;
      _codeController.selection = TextSelection.collapsed(
        offset: cleaned.length,
      );
    });
  }

  @override
  void dispose() {
    _codeController.removeListener(_onCodeChanged);
    _codeController.dispose();
    super.dispose();
  }

  void _onCodeChanged() {
    setState(() {});
  }

  bool get _hasTypedCode => _codeController.text.trim().isNotEmpty;

  Future<void> _confirmDiscard() async {
    final shouldDiscard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard your invite code?'),
        content: const Text(
          'The invite code you typed has not been submitted yet.',
        ),
        actions: [
          TextButton(
            key: const Key('discard_join_code_keep_editing_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            key: const Key('discard_join_code_confirm_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (shouldDiscard == true && mounted) {
      setState(() => _allowPop = true);
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop();
      } else {
        _codeController.clear();
        await SystemNavigator.pop();
      }
    }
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

        return PopScope(
          canPop: _allowPop || !_hasTypedCode,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              _confirmDiscard();
            }
          },
          child: Scaffold(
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
                                suffixIcon: Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: TextButton(
                                    key: const Key('paste_invite_code_button'),
                                    onPressed: busy
                                        ? null
                                        : _pasteFromClipboard,
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                    ),
                                    child: const Text('Paste'),
                                  ),
                                ),
                              ),
                            ),
                            if (_prefilledFromReferrer &&
                                progress.joinErrorMessage == null) ...[
                              const SizedBox(height: 12),
                              Container(
                                key: const Key('join_prefilled_notice'),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: palette.primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: palette.subtleBorder,
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  JoinGroupScreen.prefilledMessage,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: palette.onPrimaryContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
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
          ),
        );
      },
    );
  }
}
