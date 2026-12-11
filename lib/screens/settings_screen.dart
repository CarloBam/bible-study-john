import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/app_settings.dart';
import '../models/auth_consent_controller.dart';
import '../models/local_settings_controller.dart';
import '../models/study.dart';
import '../models/study_notes.dart';
import '../models/study_progress.dart';
import '../services/app_config_repository.dart';
import '../services/feedback_repository.dart';
import '../widgets/soft_card.dart';
import '../theme/app_theme.dart';
import 'feedback_screen.dart';
import 'policy_document_screen.dart';

/// Settings tab as a calm grouped list: Reading (text size, colour theme,
/// warm cream, night mode), Android-only daily reminder (hidden on web),
/// Account, About (feedback, policies, deletion guide) and a credit footer.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.progressController,
    required this.settingsController,
    required this.authConsentController,
    required this.feedbackRepository,
    this.legalLinkLauncher,
    this.timePickerBuilder,
    this.focusThemesSignal,
    this.shareUrl,
    this.appSharer,
    this.studies = const [],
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

  /// Incremented when the user taps "See themes" on Today so Settings scrolls
  /// directly to the colour theme picker.
  final ValueListenable<int>? focusThemesSignal;

  /// Optional share URL read from `config/app.shareUrl`; defaults to
  /// [defaultAppShareUrl].
  final String? shareUrl;

  /// Optional share hook for tests; defaults to the platform share sheet.
  final Future<void> Function(String text)? appSharer;

  /// All 25 studies in order, used when exporting private notes via "Copy my notes".
  final List<Study> studies;

  static const String noNotesMessage = "You haven't written any notes yet.";
  static const String notesBackupNotice =
      'Your notes are saved on this phone. Uninstalling the app or clearing its storage removes them, so use Copy my notes to keep a copy.';

  static String shareAppMessage(String? shareUrl) {
    final link = (shareUrl != null && shareUrl.trim().isNotEmpty)
        ? shareUrl.trim()
        : defaultAppShareUrl;
    return "I've been doing a 25-day Bible study on the Gospel of John. You can join here: $link";
  }

  static const String sourceCredit =
      'Study questions provided for your church group, used with permission.';

  static const String previewSentence =
      'The Word became flesh and made his dwelling among us. Choose Small, Medium, or Large for comfortable reading.';

  static const String passagesNote =
      'Passages open on ESV.org in an in-app reading window.';

  static const String versesNote =
      'Scripture quotations are from the ESV® Bible (The Holy Bible, English Standard Version®), © 2001 by Crossway, a publishing ministry of Good News Publishers. Used by permission. All rights reserved.';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final GlobalKey _themePickerKey = GlobalKey();
  bool _updatingReminder = false;

  @override
  void initState() {
    super.initState();
    widget.focusThemesSignal?.addListener(_scrollToThemePicker);
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusThemesSignal != widget.focusThemesSignal) {
      oldWidget.focusThemesSignal?.removeListener(_scrollToThemePicker);
      widget.focusThemesSignal?.addListener(_scrollToThemePicker);
    }
  }

  @override
  void dispose() {
    widget.focusThemesSignal?.removeListener(_scrollToThemePicker);
    super.dispose();
  }

  void _scrollToThemePicker() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final target = _themePickerKey.currentContext;
      if (target == null) {
        return;
      }
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      Scrollable.ensureVisible(
        target,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        alignment: 0.05,
      );
    });
  }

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

  Future<void> _handleChangeGroup() async {
    final progress = widget.progressController;
    final rawGroupName = progress.group?.name?.trim() ?? '';
    final groupDisplay = rawGroupName.isNotEmpty
        ? rawGroupName
        : 'your current group';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Change group?'),
        content: Text(
          "You'll leave $groupDisplay and your progress will start again at Day 1 in your new group. You'll need a code from the new group's leader.",
        ),
        actions: [
          TextButton(
            key: const Key('cancel_change_group_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_change_group_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Leave and enter code'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) {
      return;
    }

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final ok = await progress.leaveGroup();
    if (!mounted || ok) {
      return;
    }
    final message =
        progress.errorMessage ??
        'Could not leave your group right now. Check your connection and try again.';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleCopyMyNotes() async {
    final exported = formatStudyNotesExport(
      studies: widget.studies,
      noteLookup: widget.settingsController.noteFor,
    );
    if (exported.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text(SettingsScreen.noNotesMessage)),
        );
      return;
    }
    try {
      final sharer = widget.appSharer;
      if (sharer != null) {
        await sharer(exported);
      } else {
        await SharePlus.instance.share(ShareParams(text: exported));
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: exported));
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Notes copied.')));
    }
  }

  Future<void> _handleShareApp() async {
    final message = SettingsScreen.shareAppMessage(widget.shareUrl);
    try {
      final sharer = widget.appSharer;
      if (sharer != null) {
        await sharer(message);
      } else {
        await SharePlus.instance.share(ShareParams(text: message));
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: message));
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Share link copied.')));
    }
  }

  Future<void> _handleDeleteAccount() async {
    final palette = AppTheme.paletteOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete my account and data'),
        content: const Text(
          'This permanently deletes your progress and your sign-in. You can rejoin later with an invite code.',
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

    await _runAccountDeletion();
  }

  Future<void> _runAccountDeletion() async {
    final ok = await widget.authConsentController.deleteAccount();
    if (!mounted || ok) {
      return;
    }

    final message =
        widget.authConsentController.errorMessage ??
        'Could not delete your account right now. Please try again.';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: _runAccountDeletion,
          ),
        ),
      );
  }

  Future<void> _showReminderHelp() async {
    final settings = widget.settingsController;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final palette = AppTheme.paletteOf(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              key: const Key('battery_guidance_notice'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Reminders not arriving?',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                Text(
                  'Some phones stop apps running in the background to save battery, which can block reminders. Open app settings and allow this app to run in the background (sometimes called Autostart), then set its battery use to "Unrestricted" or "No restrictions".',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: palette.secondaryInk,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  key: const Key('open_app_settings_button'),
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    settings.openAppSettings();
                  },
                  icon: const Icon(Icons.tune),
                  label: const Text('Open app settings'),
                ),
              ],
            ),
          ),
        );
      },
    );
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
        final name = user?.displayName?.trim() ?? '';
        final email = user?.email?.trim() ?? '';
        final version = currentAppVersion.split('+').first;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionLabel('Reading'),
              SoftCard(
                key: const Key('text_size_section'),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _FieldLabel('Text size'),
                    const SizedBox(height: 8),
                    _Segmented(
                      semanticsPrefix: 'Text size',
                      options: [
                        for (final size in AppTextSize.values)
                          _SegmentOption(
                            key: Key('text_size_option_${size.storageKey}'),
                            label: size.label,
                            selected: size == settings.textSize,
                            onTap: () => settings.setTextSize(size),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      SettingsScreen.previewSentence,
                      key: const Key('text_size_preview_sentence'),
                      style: AppTheme.readingStyle(context)
                          .copyWith(color: palette.secondaryInk),
                    ),
                    const SizedBox(height: 18),
                    KeyedSubtree(
                      key: _themePickerKey,
                      child: KeyedSubtree(
                        key: const Key('appearance_section'),
                        child: _ColourThemePicker(
                          selected: settings.colorTheme,
                          onSelect: settings.setColorTheme,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _FieldLabel('Night mode'),
                    const SizedBox(height: 8),
                    _Segmented(
                      semanticsPrefix: 'Night mode',
                      options: [
                        for (final mode in AppThemeMode.values)
                          _SegmentOption(
                            key: Key('theme_mode_${mode.storageKey}'),
                            label: mode.label,
                            selected: mode == settings.themeMode,
                            onTap: () => settings.setThemeMode(mode),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      key: const Key('warm_cream_switch'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Warm cream background',
                        style: theme.textTheme.bodyLarge,
                      ),
                      subtitle: Text(
                        'A soft paper tint behind your theme.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.secondaryInk,
                        ),
                      ),
                      value: settings.warmCreamBackground,
                      onChanged: settings.setWarmCreamBackground,
                    ),
                  ],
                ),
              ),
              if (settings.remindersSupported) ...[
                const _SectionLabel('Reminders'),
                SoftCard(
                  key: const Key('daily_reminder_section'),
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        key: const Key('daily_reminder_switch'),
                        contentPadding: const EdgeInsets.fromLTRB(20, 4, 14, 4),
                        title: Text(
                          'Daily reminder',
                          style: theme.textTheme.bodyLarge,
                        ),
                        subtitle: settings.reminderEnabled
                            ? null
                            : Text(
                                'A gentle nudge on this phone each day.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: palette.secondaryInk,
                                ),
                              ),
                        value: settings.reminderEnabled,
                        onChanged: _updatingReminder
                            ? null
                            : _handleReminderToggle,
                      ),
                      if (settings.reminderEnabled) ...[
                        const _RowDivider(),
                        _RowTile(
                          key: const Key('change_reminder_time_button'),
                          title: 'Time',
                          onTap: _updatingReminder ? null : _handleChangeTime,
                          trailing: Text(
                            settings.reminderTime.format24Hour(),
                            key: const Key('reminder_time_label'),
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: palette.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const _RowDivider(),
                        _RowTile(
                          key: const Key('reminders_help_row'),
                          title: 'Reminders not arriving?',
                          titleColor: palette.primary,
                          onTap: _showReminderHelp,
                        ),
                      ],
                      if (settings.permissionDenied)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          child: Container(
                            key: const Key('reminder_permission_denied_notice'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: palette.errorContainer,
                              borderRadius: BorderRadius.circular(14),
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
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    key: const Key(
                                      'open_notification_settings_button',
                                    ),
                                    onPressed:
                                        settings.openNotificationSettings,
                                    style: TextButton.styleFrom(
                                      foregroundColor: palette.onErrorContainer,
                                      minimumSize: const Size(48, 48),
                                    ),
                                    child: const Text(
                                      'Open notification settings',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const _SectionLabel('Group'),
              SoftCard(
                key: const Key('group_settings_section'),
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile(
                      key: const Key('show_group_activity_switch'),
                      contentPadding: const EdgeInsets.fromLTRB(20, 4, 14, 4),
                      title: Text(
                        'Show group activity',
                        style: theme.textTheme.bodyLarge,
                      ),
                      subtitle: Text(
                        'Shows how many people in your group studied today.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.secondaryInk,
                        ),
                      ),
                      value: settings.showGroupActivity,
                      onChanged: settings.setShowGroupActivity,
                    ),
                    const _RowDivider(),
                    SwitchListTile(
                      key: const Key('include_in_group_count_switch'),
                      contentPadding: const EdgeInsets.fromLTRB(20, 4, 14, 4),
                      title: Text(
                        'Count my studies in the group total',
                        style: theme.textTheme.bodyLarge,
                      ),
                      subtitle: Text(
                        "Turn off to study privately. You'll still see the group total if Show group activity is on.",
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.secondaryInk,
                        ),
                      ),
                      value: settings.includeInGroupCount,
                      onChanged: settings.setIncludeInGroupCount,
                    ),
                    const _RowDivider(),
                    _RowTile(
                      key: const Key('settings_change_group_button'),
                      title: 'Change group',
                      badgeText: widget.progressController.group?.name?.trim(),
                      badgeKey: const Key('settings_current_group_name'),
                      subtitle: 'Join a different study group with a new code.',
                      onTap: (auth.isBusy || widget.progressController.isBusy)
                          ? null
                          : _handleChangeGroup,
                    ),
                  ],
                ),
              ),
              const _SectionLabel('Account'),
              SoftCard(
                key: const Key('account_section'),
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (name.isNotEmpty || email.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                        child: Row(
                          children: [
                            ExcludeSemantics(
                              child: CircleAvatar(
                                radius: 20,
                                backgroundColor: palette.primaryContainer,
                                foregroundColor: palette.onPrimaryContainer,
                                child: Text(
                                  _initials(name.isNotEmpty ? name : email),
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: palette.onPrimaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (name.isNotEmpty)
                                    Text(
                                      name,
                                      style: theme.textTheme.bodyLarge,
                                    ),
                                  if (email.isNotEmpty)
                                    Text(
                                      email,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: palette.secondaryInk,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const _RowDivider(),
                    ],
                    _RowTile(
                      key: const Key('settings_sign_out_button'),
                      title: auth.isBusy ? 'Signing out…' : 'Sign out',
                      onTap: auth.isBusy ? null : auth.signOut,
                    ),
                    const _RowDivider(),
                    _RowTile(
                      key: const Key('settings_delete_account_button'),
                      title: 'Delete my account and data',
                      titleColor: palette.error,
                      onTap: auth.isBusy ? null : _handleDeleteAccount,
                    ),
                  ],
                ),
              ),
              const _SectionLabel('About'),
              SoftCard(
                key: const Key('feedback_section'),
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _RowTile(
                      key: const Key('settings_send_feedback_button'),
                      title: 'Send feedback',
                      subtitle: 'Anonymous. No personal details.',
                      onTap: () => FeedbackScreen.open(
                        context,
                        repository: widget.feedbackRepository,
                      ),
                    ),
                    const _RowDivider(),
                    _RowTile(
                      key: const Key('settings_privacy_button'),
                      title: 'Privacy Policy',
                      onTap: () => PolicyDocumentScreen.open(
                        context,
                        type: PolicyDocumentType.privacy,
                        policyVersion: auth.currentPolicyVersion,
                        launcher: widget.legalLinkLauncher,
                      ),
                    ),
                    const _RowDivider(),
                    _RowTile(
                      key: const Key('settings_terms_button'),
                      title: 'Terms of Use',
                      onTap: () => PolicyDocumentScreen.open(
                        context,
                        type: PolicyDocumentType.terms,
                        policyVersion: auth.currentPolicyVersion,
                        launcher: widget.legalLinkLauncher,
                      ),
                    ),
                    const _RowDivider(),
                    _RowTile(
                      key: const Key('settings_delete_account_web_button'),
                      title: 'Account deletion guide',
                      trailingIcon: Icons.open_in_new,
                      onTap: () => PolicyDocumentScreen.open(
                        context,
                        type: PolicyDocumentType.deleteAccount,
                        policyVersion: auth.currentPolicyVersion,
                        launcher: widget.legalLinkLauncher,
                      ),
                    ),
                  ],
                ),
              ),
              const _SectionLabel('More'),
              SoftCard(
                key: const Key('more_section'),
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _RowTile(
                      key: const Key('settings_copy_notes_button'),
                      title: 'Copy my notes',
                      subtitle: SettingsScreen.notesBackupNotice,
                      trailingIcon: Icons.ios_share_rounded,
                      onTap: _handleCopyMyNotes,
                    ),
                    const _RowDivider(),
                    _RowTile(
                      key: const Key('settings_share_app_button'),
                      title: 'Share the app',
                      trailingIcon: Icons.ios_share_rounded,
                      onTap: _handleShareApp,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              Text(
                'Bible Study: John · Version $version',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.secondaryInk,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                SettingsScreen.sourceCredit,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
              Text(
                SettingsScreen.passagesNote,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
              Text(
                SettingsScreen.versesNote,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _initials(String value) {
    final parts = value
        .split(RegExp(r'[\s@._]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return '?';
    }
    final first = parts.first[0];
    final second = parts.length > 1 ? parts[1][0] : '';
    return (first + second).toUpperCase();
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
      child: Semantics(header: true, child: EyebrowLabel(text)),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(fontWeight: FontWeight.w600),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 20,
      color: Theme.of(context).colorScheme.outlineVariant,
    );
  }
}

class _RowTile extends StatelessWidget {
  const _RowTile({
    super.key,
    required this.title,
    this.badgeText,
    this.badgeKey,
    this.subtitle,
    this.titleColor,
    this.trailing,
    this.trailingIcon = Icons.chevron_right,
    this.onTap,
  });

  final String title;
  final String? badgeText;
  final Key? badgeKey;
  final String? subtitle;
  final Color? titleColor;
  final Widget? trailing;
  final IconData trailingIcon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final hasBadge = badgeText != null && badgeText!.isNotEmpty;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: titleColor,
                        ),
                      ),
                      if (hasBadge)
                        Text(
                          badgeText!,
                          key: badgeKey,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: palette.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.secondaryInk,
                          ),
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                const SizedBox(width: 4),
                ExcludeSemantics(
                  child: Icon(
                    trailingIcon,
                    size: trailingIcon == Icons.chevron_right ? 22 : 18,
                    color: palette.secondaryInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SegmentOption {
  const _SegmentOption({
    required this.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Key key;
  final String label;
  final bool selected;
  final VoidCallback onTap;
}

/// Compact segmented control with one 48dp+ button per option.
class _Segmented extends StatelessWidget {
  const _Segmented({required this.semanticsPrefix, required this.options});

  final String semanticsPrefix;
  final List<_SegmentOption> options;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final track = palette.isDark
        ? theme.colorScheme.surfaceContainerLowest
        : Color.alphaBlend(
            palette.onSurface.withValues(alpha: 0.07),
            palette.cardSurface,
          );
    final selectedFill = palette.isDark
        ? theme.colorScheme.surfaceContainerHighest
        : palette.cardSurface;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(14),
        border: palette.isDark || highContrast
            ? Border.all(
                color: highContrast ? palette.outline : palette.subtleBorder,
                width: highContrast ? 1.5 : 1,
              )
            : null,
      ),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Semantics(
                button: true,
                selected: options[i].selected,
                label:
                    '$semanticsPrefix ${options[i].label}${options[i].selected ? ', selected' : ''}',
                excludeSemantics: true,
                child: Material(
                  color: options[i].selected
                      ? selectedFill
                      : Colors.transparent,
                  elevation: !palette.isDark && options[i].selected ? 1 : 0,
                  shadowColor: theme.colorScheme.shadow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side:
                        options[i].selected && (palette.isDark || highContrast)
                        ? BorderSide(
                            color: highContrast
                                ? palette.primary
                                : palette.subtleBorder,
                            width: highContrast ? 1.5 : 1,
                          )
                        : BorderSide.none,
                  ),
                  child: InkWell(
                    key: options[i].key,
                    borderRadius: BorderRadius.circular(10),
                    onTap: options[i].onTap,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              options[i].label,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: options[i].selected
                                    ? palette.primary
                                    : palette.secondaryInk,
                                fontWeight: options[i].selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ColourThemePicker extends StatelessWidget {
  const _ColourThemePicker({required this.selected, required this.onSelect});

  final AppColorTheme selected;
  final ValueChanged<AppColorTheme> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: 'Colour theme',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            children: [
              TextSpan(
                text: ' · ${selected.label}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: palette.secondaryInk,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
        for (final group in AppThemeGroup.values) ...[
          const SizedBox(height: 14),
          Semantics(
            header: true,
            child: Text(
              group.label,
              key: Key('theme_group_${group.name}'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.secondaryInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final option in AppColorTheme.valuesInGroup(group)) ...[
            _ThemeOptionTile(
              option: option,
              selected: option == selected,
              isDefault: option == AppColorTheme.defaultTheme,
              brightness: palette.brightness,
              onTap: () => onSelect(option),
            ),
            const SizedBox(height: 6),
          ],
        ],
      ],
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.option,
    required this.selected,
    required this.isDefault,
    required this.brightness,
    required this.onTap,
  });

  final AppColorTheme option;
  final bool selected;
  final bool isDefault;
  final Brightness brightness;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = AppTheme.paletteOf(context);
    final preview = AppTheme.paletteFor(
      colorTheme: option,
      brightness: brightness,
    );
    final semanticLabel = StringBuffer('Colour theme ${option.label}');
    if (isDefault) {
      semanticLabel.write(', Default');
    }
    if (selected) {
      semanticLabel.write(', selected');
    }

    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel.toString(),
      excludeSemantics: true,
      child: Material(
        color: selected
            ? active.primaryContainer.withValues(
                alpha: active.isDark ? 0.55 : 0.7,
              )
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? active.primary : active.subtleBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          key: Key('color_theme_${option.storageKey}'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: preview.swatchPastel,
                      border: Border.all(
                        color: preview.swatchPrimary,
                        width: 4.5,
                      ),
                    ),
                    child: Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: preview.artAccent,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          option.label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: selected
                                ? active.onPrimaryContainer
                                : active.onSurface,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                        if (isDefault)
                          Container(
                            key: const Key('default_theme_badge'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: active.isDark
                                  ? theme.colorScheme.surfaceContainerHighest
                                  : active.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Default',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: active.secondaryInk,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: selected ? active.primary : active.outline,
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
