import 'package:material_ui/material_ui.dart';

import '../models/app_settings.dart';
import '../models/auth_consent_controller.dart';
import '../models/local_settings_controller.dart';
import '../models/study_progress.dart';
import '../services/feedback_repository.dart';
import '../theme/app_theme.dart';
import 'feedback_screen.dart';
import 'policy_document_screen.dart';

/// Settings tab providing app-wide text size controls with live preview,
/// Android-only daily local reminders (hidden on web), Privacy & Terms,
/// Send feedback, account Sign out / Delete, and source credit.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.progressController,
    required this.settingsController,
    required this.authConsentController,
    required this.feedbackRepository,
    this.legalLinkLauncher,
    this.timePickerBuilder,
  });

  final StudyProgressController progressController;
  final LocalSettingsController settingsController;
  final AuthConsentController authConsentController;
  final FeedbackRepository feedbackRepository;
  final LegalLinkLauncher? legalLinkLauncher;

  /// Optional override used by tests to simulate picking a time without
  /// interacting with the modal clock dial.
  final Future<TimeOfDay?> Function(BuildContext context, TimeOfDay initial)?
  timePickerBuilder;

  static const String sourceCredit =
      "Study questions by St Luke's, used with permission.";

  static const String previewSentence =
      'The Word became flesh and made his dwelling among us — adjust the size until reading feels comfortable.';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _updatingReminder = false;

  Future<TimeOfDay?> _pickTime(TimeOfDay initial) {
    final override = widget.timePickerBuilder;
    if (override != null) {
      return override(context, initial);
    }
    return showTimePicker(
      context: context,
      initialTime: initial,
      helpText: 'Select daily reminder time',
    );
  }

  Future<void> _handleReminderToggle(bool enable) async {
    if (_updatingReminder) {
      return;
    }
    setState(() => _updatingReminder = true);
    try {
      final remainingDays = widget.progressController.remainingActiveDays;
      final result = await widget.settingsController.setReminderEnabled(
        enable,
        remainingActiveDays: remainingDays,
      );
      if (!mounted) {
        return;
      }

      if (!enable) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Daily reminder turned off.')),
          );
        return;
      }

      if (result == ReminderEnableResult.closed) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Reminders are unavailable because this study group has closed.',
              ),
            ),
          );
        return;
      }

      if (result != ReminderEnableResult.enabled) {
        return;
      }

      // Ask the user to confirm or choose their reminder time right after
      // enabling (default 07:00 is already scheduled if they cancel the picker).
      final picked = await _pickTime(
        widget.settingsController.reminderTime.toTimeOfDay(),
      );
      if (!mounted) {
        return;
      }
      if (picked != null) {
        final chosen = ReminderTime.fromTimeOfDay(picked);
        await widget.settingsController.setReminderTime(
          chosen,
          remainingActiveDays: remainingDays,
        );
      }
      if (!mounted) {
        return;
      }
      final formatted = widget.settingsController.reminderTime.format24Hour();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Daily reminder set for around $formatted.')),
        );
    } finally {
      if (mounted) {
        setState(() => _updatingReminder = false);
      }
    }
  }

  Future<void> _handleChangeTime() async {
    if (_updatingReminder) {
      return;
    }
    final picked = await _pickTime(
      widget.settingsController.reminderTime.toTimeOfDay(),
    );
    if (!mounted || picked == null) {
      return;
    }
    setState(() => _updatingReminder = true);
    try {
      final chosen = ReminderTime.fromTimeOfDay(picked);
      await widget.settingsController.setReminderTime(
        chosen,
        remainingActiveDays: widget.progressController.remainingActiveDays,
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Daily reminder updated to around ${chosen.format24Hour()}.',
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _updatingReminder = false);
      }
    }
  }

  Future<void> _handleDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete my account and data'),
        content: const Text(
          'This sends a request to permanently delete your account, consent record, and study progress within 30 days. Your access will be disabled right away, reminders will be cancelled, and you will be signed out.',
        ),
        actions: [
          TextButton(
            key: const Key('cancel_delete_account_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_delete_account_button'),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: AppTheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete my account'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) {
      return;
    }

    final ok = await widget.authConsentController.requestAccountDeletion();
    if (!mounted || ok) {
      return;
    }

    final message =
        widget.authConsentController.errorMessage ??
        'Could not submit your deletion request. Please try again.';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.settingsController,
        widget.progressController,
        widget.authConsentController,
      ]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final settings = widget.settingsController;
        final auth = widget.authConsentController;
        final user = auth.currentUser;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TextSizeSection(
                selectedSize: settings.textSize,
                onSelect: settings.setTextSize,
              ),
              if (settings.remindersSupported) ...[
                const SizedBox(height: 16),
                _DailyReminderSection(
                  enabled: settings.reminderEnabled,
                  reminderTime: settings.reminderTime,
                  permissionDenied: settings.permissionDenied,
                  busy: _updatingReminder,
                  onToggle: _handleReminderToggle,
                  onChangeTime: _handleChangeTime,
                  onOpenNotificationSettings: settings.openNotificationSettings,
                  onOpenAppSettings: settings.openAppSettings,
                ),
              ],
              const SizedBox(height: 16),
              Card(
                key: const Key('account_section'),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Account',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (user?.displayName != null &&
                          user!.displayName!.trim().isNotEmpty)
                        Text(
                          user.displayName!,
                          style: theme.textTheme.labelLarge,
                        ),
                      if (user?.email != null &&
                          user!.email!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          user.email!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppTheme.secondaryInk,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        key: const Key('settings_sign_out_button'),
                        onPressed: auth.isBusy ? null : auth.signOut,
                        icon: const Icon(Icons.logout),
                        label: Text(auth.isBusy ? 'Signing out…' : 'Sign out'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('settings_delete_account_button'),
                        onPressed: auth.isBusy ? null : _handleDeleteAccount,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.error,
                          side: const BorderSide(
                            color: AppTheme.error,
                            width: 2,
                          ),
                        ),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Delete my account and data'),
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
                          'Privacy and Terms',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('settings_privacy_button'),
                        onPressed: () => PolicyDocumentScreen.open(
                          context,
                          type: PolicyDocumentType.privacy,
                          policyVersion: auth.currentPolicyVersion,
                          launcher: widget.legalLinkLauncher,
                        ),
                        icon: const Icon(Icons.privacy_tip_outlined),
                        label: const Text('Privacy Policy'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('settings_terms_button'),
                        onPressed: () => PolicyDocumentScreen.open(
                          context,
                          type: PolicyDocumentType.terms,
                          policyVersion: auth.currentPolicyVersion,
                          launcher: widget.legalLinkLauncher,
                        ),
                        icon: const Icon(Icons.description_outlined),
                        label: const Text('Terms of Use'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('settings_delete_account_web_button'),
                        onPressed: () => PolicyDocumentScreen.open(
                          context,
                          type: PolicyDocumentType.deleteAccount,
                          policyVersion: auth.currentPolicyVersion,
                          launcher: widget.legalLinkLauncher,
                        ),
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Account deletion guide'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                key: const Key('feedback_section'),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Feedback',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Spotted a bug or have an idea? Send anonymous feedback without personal details.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('settings_send_feedback_button'),
                        onPressed: () => FeedbackScreen.open(
                          context,
                          repository: widget.feedbackRepository,
                        ),
                        icon: const Icon(Icons.feedback_outlined),
                        label: const Text('Send feedback'),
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'About and credit',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text('John: 25 Days', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 8),
                      Text(
                        SettingsScreen.sourceCredit,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Bible passages open externally on ESV.org in your device browser.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TextSizeSection extends StatelessWidget {
  const _TextSizeSection({required this.selectedSize, required this.onSelect});

  final AppTextSize selectedSize;
  final ValueChanged<AppTextSize> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final readingStyle = AppTheme.readingStyle(context);

    return Card(
      key: const Key('text_size_section'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Text size',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppTheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Choose a comfortable reading size. Your phone system text size is also respected.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.secondaryInk,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              key: const Key('text_size_preview_box'),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.subtleBorder, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Preview (${selectedSize.label})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    SettingsScreen.previewSentence,
                    key: const Key('text_size_preview_sentence'),
                    style: readingStyle,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < AppTextSize.values.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _TextSizeOptionTile(
                option: AppTextSize.values[i],
                selected: AppTextSize.values[i] == selectedSize,
                onTap: () => onSelect(AppTextSize.values[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TextSizeOptionTile extends StatelessWidget {
  const _TextSizeOptionTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final AppTextSize option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Text size ${option.label}${selected ? ', selected' : ''}',
      child: Material(
        color: selected ? AppTheme.primaryContainer : AppTheme.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? AppTheme.primary : AppTheme.subtleBorder,
            width: selected ? 2.5 : 1.5,
          ),
        ),
        child: InkWell(
          key: Key('text_size_option_${option.storageKey}'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: selected ? AppTheme.primary : AppTheme.secondaryInk,
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          option.label,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: selected
                                ? AppTheme.onPrimaryContainer
                                : AppTheme.onSurface,
                          ),
                        ),
                        if (selected) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Active',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ],
                      ],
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

class _DailyReminderSection extends StatelessWidget {
  const _DailyReminderSection({
    required this.enabled,
    required this.reminderTime,
    required this.permissionDenied,
    required this.busy,
    required this.onToggle,
    required this.onChangeTime,
    required this.onOpenNotificationSettings,
    required this.onOpenAppSettings,
  });

  final bool enabled;
  final ReminderTime reminderTime;
  final bool permissionDenied;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onChangeTime;
  final VoidCallback onOpenNotificationSettings;
  final VoidCallback onOpenAppSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final formattedTime = reminderTime.format24Hour();

    return Card(
      key: const Key('daily_reminder_section'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Daily reminder',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppTheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('daily_reminder_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Remind me each day',
                style: theme.textTheme.labelLarge,
              ),
              subtitle: Text(
                enabled ? 'On — daily on this phone around $formattedTime.' : 'Off — choose a time to get a gentle daily reminder on this phone.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.secondaryInk,
                ),
              ),
              value: enabled,
              onChanged: busy ? null : onToggle,
            ),
            if (enabled) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.primary, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Reminder time: $formattedTime',
                      key: const Key('reminder_time_label'),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppTheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Delivered around this time using battery-friendly local scheduling and restored after restart.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('change_reminder_time_button'),
                      onPressed: busy ? null : onChangeTime,
                      icon: const Icon(Icons.schedule),
                      label: const Text('Change time'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                key: const Key('xiaomi_battery_guidance_notice'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.subtleBorder, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'On Xiaomi phones, turn on Autostart and set Battery saver to "No restrictions" so reminders can arrive.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('open_app_settings_button'),
                      onPressed: onOpenAppSettings,
                      icon: const Icon(Icons.tune),
                      label: const Text('Open app settings'),
                    ),
                  ],
                ),
              ),
            ],
            if (permissionDenied) ...[
              const SizedBox(height: 12),
              Container(
                key: const Key('reminder_permission_denied_notice'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.error, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Notifications are turned off for this app. You can still read every study normally, or allow notifications in Android settings to enable reminders.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('open_notification_settings_button'),
                      onPressed: onOpenNotificationSettings,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.error,
                        side: const BorderSide(color: AppTheme.error, width: 2),
                      ),
                      icon: const Icon(Icons.settings_outlined),
                      label: const Text('Open notification settings'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
