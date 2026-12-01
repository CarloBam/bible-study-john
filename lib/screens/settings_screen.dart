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
      'Study questions provided for your church group, used with permission.';

  static const String previewSentence =
      'The Word became flesh and made his dwelling among us — choose Small, Medium, or Large for comfortable reading.';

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
    final palette = AppTheme.paletteOf(context);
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
              backgroundColor: palette.error,
              foregroundColor: palette.onError,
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
        final palette = AppTheme.paletteOf(context);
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
              const SizedBox(height: 16),
              _AppearanceSection(
                selectedMode: settings.themeMode,
                selectedTheme: settings.colorTheme,
                warmCream: settings.warmCreamBackground,
                onSelectMode: settings.setThemeMode,
                onSelectTheme: settings.setColorTheme,
                onToggleWarmCream: settings.setWarmCreamBackground,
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
                            color: palette.primary,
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
                            color: palette.secondaryInk,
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
                          foregroundColor: palette.error,
                          side: BorderSide(color: palette.error, width: 2),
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
                            color: palette.primary,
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
                            color: palette.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Spotted a bug or have an idea? Send anonymous feedback without personal details.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: palette.secondaryInk,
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
                          color: palette.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Bible Study: John',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        SettingsScreen.sourceCredit,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Bible passages open externally on ESV.org in your device browser.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: palette.secondaryInk,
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

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection({
    required this.selectedMode,
    required this.selectedTheme,
    required this.warmCream,
    required this.onSelectMode,
    required this.onSelectTheme,
    required this.onToggleWarmCream,
  });

  final AppThemeMode selectedMode;
  final AppColorTheme selectedTheme;
  final bool warmCream;
  final ValueChanged<AppThemeMode> onSelectMode;
  final ValueChanged<AppColorTheme> onSelectTheme;
  final ValueChanged<bool> onToggleWarmCream;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);

    return Card(
      key: const Key('appearance_section'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Appearance',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: palette.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Choose night mode and a gentle colour theme saved on this device.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: palette.secondaryInk,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Night mode',
              style: theme.textTheme.labelLarge?.copyWith(
                color: palette.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final mode in AppThemeMode.values)
                  _ThemeModeChip(
                    mode: mode,
                    selected: mode == selectedMode,
                    onTap: () => onSelectMode(mode),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'Colour theme',
              style: theme.textTheme.labelLarge?.copyWith(
                color: palette.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < AppColorTheme.values.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _ColorThemeOptionTile(
                option: AppColorTheme.values[i],
                selected: AppColorTheme.values[i] == selectedTheme,
                brightness: palette.brightness,
                onTap: () => onSelectTheme(AppColorTheme.values[i]),
              ),
            ],
            const SizedBox(height: 14),
            SwitchListTile(
              key: const Key('warm_cream_switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Warm cream background',
                style: theme.textTheme.labelLarge,
              ),
              subtitle: Text(
                'Use a soft journaling-paper tint behind your chosen theme.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
              value: warmCream,
              onChanged: onToggleWarmCream,
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeModeChip extends StatelessWidget {
  const _ThemeModeChip({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final AppThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  IconData get _icon => switch (mode) {
    AppThemeMode.system => Icons.brightness_auto_outlined,
    AppThemeMode.light => Icons.light_mode_outlined,
    AppThemeMode.dark => Icons.dark_mode_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);

    return Semantics(
      button: true,
      selected: selected,
      label: 'Night mode ${mode.label}${selected ? ', selected' : ''}',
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
          key: Key('theme_mode_${mode.storageKey}'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 92),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      _icon,
                      size: 20,
                      color: selected
                          ? palette.onPrimaryContainer
                          : palette.secondaryInk,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      mode.label,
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

class _ColorThemeOptionTile extends StatelessWidget {
  const _ColorThemeOptionTile({
    required this.option,
    required this.selected,
    required this.brightness,
    required this.onTap,
  });

  final AppColorTheme option;
  final bool selected;
  final Brightness brightness;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activePalette = AppTheme.paletteOf(context);
    final previewPalette = AppTheme.paletteFor(
      colorTheme: option,
      brightness: brightness,
    );

    return Semantics(
      button: true,
      selected: selected,
      label:
          'Colour theme ${option.label}, ${option.description}${selected ? ', selected' : ''}',
      child: Material(
        color: selected
            ? activePalette.primaryContainer
            : activePalette.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected
                ? activePalette.primary
                : activePalette.subtleBorder,
            width: selected ? 2.5 : 1.5,
          ),
        ),
        child: InkWell(
          key: Key('color_theme_${option.storageKey}'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: previewPalette.swatchPastel,
                        border: Border.all(
                          color: previewPalette.swatchPrimary,
                          width: 4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          option.label,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: selected
                                ? activePalette.onPrimaryContainer
                                : activePalette.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          option.description,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: selected
                                ? activePalette.onPrimaryContainer
                                : activePalette.secondaryInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: selected
                        ? activePalette.primary
                        : activePalette.secondaryInk,
                    size: 24,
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

class _TextSizeSection extends StatelessWidget {
  const _TextSizeSection({required this.selectedSize, required this.onSelect});

  final AppTextSize selectedSize;
  final ValueChanged<AppTextSize> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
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
                  color: palette.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Choose a comfortable reading size. Your phone system text size is also respected.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: palette.secondaryInk,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              key: const Key('text_size_preview_box'),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.subtleBorder, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Preview (${selectedSize.label})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: palette.primary,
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
    final palette = AppTheme.paletteOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Text size ${option.label}${selected ? ', selected' : ''}',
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
          key: Key('text_size_option_${option.storageKey}'),
          borderRadius: BorderRadius.circular(14),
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
                    color: selected ? palette.primary : palette.secondaryInk,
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
                                ? palette.onPrimaryContainer
                                : palette.onSurface,
                          ),
                        ),
                        if (selected) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Active',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: palette.primary,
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
    final palette = AppTheme.paletteOf(context);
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
                  color: palette.primary,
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
                  color: palette.secondaryInk,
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
                  color: palette.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.primary, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Reminder time: $formattedTime',
                      key: const Key('reminder_time_label'),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: palette.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Delivered around this time using battery-friendly local scheduling and restored after restart.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.onPrimaryContainer,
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
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.subtleBorder, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'On Xiaomi phones, turn on Autostart and set Battery saver to "No restrictions" so reminders can arrive.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.onSurface,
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
                  color: palette.errorContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.error, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Notifications are turned off for this app. You can still read every study normally, or allow notifications in Android settings to enable reminders.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('open_notification_settings_button'),
                      onPressed: onOpenNotificationSettings,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.error,
                        side: BorderSide(color: palette.error, width: 2),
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
