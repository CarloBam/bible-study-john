import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/feedback_repository.dart';
import '../theme/app_theme.dart';

/// Accessible in-app feedback form saving anonymous feedback (`type`,
/// `message`, `appVersion`, server `createdAt`) to `feedback/{autoId}`.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({
    super.key,
    required this.repository,
    this.initialType = FeedbackType.bug,
    this.appVersion = currentAppVersion,
  });

  final FeedbackRepository repository;
  final FeedbackType initialType;
  final String appVersion;

  static Future<void> open(
    BuildContext context, {
    required FeedbackRepository repository,
    FeedbackType initialType = FeedbackType.bug,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) =>
            FeedbackScreen(repository: repository, initialType: initialType),
      ),
    );
  }

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final TextEditingController _messageController = TextEditingController();

  late FeedbackType _selectedType;
  bool _sending = false;
  bool _sent = false;
  bool _allowPop = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType;
    _messageController.addListener(_onMessageChanged);
  }

  @override
  void dispose() {
    _messageController.removeListener(_onMessageChanged);
    _messageController.dispose();
    super.dispose();
  }

  void _onMessageChanged() {
    setState(() {
      if (_errorMessage != null) {
        _errorMessage = null;
      }
    });
  }

  bool get _hasUnsavedMessage =>
      !_sent && _messageController.text.trim().isNotEmpty;

  bool get _canSubmit {
    final trimmed = _messageController.text.trim();
    return !_sending &&
        trimmed.isNotEmpty &&
        trimmed.length <= maxFeedbackMessageLength;
  }

  Future<void> _confirmDiscard() async {
    final shouldDiscard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard your feedback?'),
        content: const Text('Your message has not been sent yet.'),
        actions: [
          TextButton(
            key: const Key('discard_feedback_keep_editing_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            key: const Key('discard_feedback_confirm_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (shouldDiscard == true && mounted) {
      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    }
  }

  Future<void> _submit() async {
    if (_sending || !_canSubmit) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _errorMessage = null;
    });

    try {
      await widget.repository.submitFeedback(
        type: _selectedType,
        message: _messageController.text.trim(),
        appVersion: widget.appVersion,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _sent = true;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _errorMessage = 'Could not send your feedback right now. Check your internet connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);

    return PopScope(
      canPop: _allowPop || !_hasUnsavedMessage,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _confirmDiscard();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Send feedback')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            child: _sent
                ? _ConfirmationCard(onDone: () => Navigator.of(context).pop())
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  'Feedback type',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: palette.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              for (
                                var i = 0;
                                i < FeedbackType.values.length;
                                i++
                              ) ...[
                                if (i > 0) const SizedBox(height: 10),
                                _FeedbackTypeTile(
                                  type: FeedbackType.values[i],
                                  selected:
                                      FeedbackType.values[i] == _selectedType,
                                  enabled: !_sending,
                                  onTap: () {
                                    setState(() {
                                      _selectedType = FeedbackType.values[i];
                                    });
                                  },
                                ),
                              ],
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
                                  'Message',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: palette.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Feedback is saved without your name, email, or device details. Please avoid including personal information.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: palette.secondaryInk,
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                key: const Key('feedback_message_field'),
                                controller: _messageController,
                                enabled: !_sending,
                                minLines: 4,
                                maxLines: 8,
                                maxLength: maxFeedbackMessageLength,
                                maxLengthEnforcement:
                                    MaxLengthEnforcement.enforced,
                                style: readingStyle,
                                decoration: InputDecoration(
                                  hintText: 'Describe the problem or idea…',
                                  counterText: '',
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
                                  contentPadding: const EdgeInsets.all(16),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: Text(
                                  '${_messageController.text.length} / $maxFeedbackMessageLength',
                                  key: const Key('feedback_char_counter'),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: palette.secondaryInk,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          key: const Key('feedback_error_notice'),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: palette.errorContainer,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: palette.error,
                              width: 1.5,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                _errorMessage!,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: palette.onErrorContainer,
                                ),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                key: const Key('feedback_retry_button'),
                                onPressed: (!_sending && _canSubmit)
                                    ? _submit
                                    : null,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.error,
                                  side: BorderSide(
                                    color: palette.error,
                                    width: 2,
                                  ),
                                ),
                                icon: const Icon(Icons.refresh),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        key: const Key('feedback_send_button'),
                        onPressed: (!_sending && _canSubmit) ? _submit : null,
                        child: Text(_sending ? 'Sending…' : 'Send'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _FeedbackTypeTile extends StatelessWidget {
  const _FeedbackTypeTile({
    required this.type,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final FeedbackType type;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '${type.label}${selected ? ', selected' : ''}',
      child: Material(
        color: selected ? palette.primaryContainer : palette.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? palette.primary : palette.subtleBorder,
            width: selected ? 2.5 : 1.5,
          ),
        ),
        child: InkWell(
          key: Key('feedback_type_${type.value}'),
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: selected ? palette.primary : palette.secondaryInk,
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      type.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: selected
                            ? palette.onPrimaryContainer
                            : palette.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConfirmationCard extends StatelessWidget {
  const _ConfirmationCard({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Card(
      key: const Key('feedback_confirmation_card'),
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
              'Thanks, your feedback was sent.',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('feedback_done_button'),
              onPressed: onDone,
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}
