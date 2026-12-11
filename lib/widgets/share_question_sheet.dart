import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/local_settings_controller.dart';
import '../models/study_notes.dart';
import '../theme/app_theme.dart';

/// Small share icon button shown beside each study question.
///
/// Opens a bottom sheet with three plain-text sharing previews and remembers
/// the reader's last chosen format on the device.
class ShareQuestionButton extends StatelessWidget {
  const ShareQuestionButton({
    super.key,
    required this.question,
    required this.passage,
    this.settingsController,
    this.questionSharer,
  });

  final String question;
  final String passage;
  final LocalSettingsController? settingsController;
  final Future<void> Function(String text)? questionSharer;

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    return Semantics(
      button: true,
      label: 'Share this question',
      excludeSemantics: true,
      child: IconButton(
        tooltip: 'Share this question',
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        onPressed: () => showShareQuestionSheet(
          context,
          question: question,
          passage: passage,
          settingsController: settingsController,
          questionSharer: questionSharer,
        ),
        icon: Icon(
          Icons.ios_share_rounded,
          size: 18,
          color: palette.secondaryInk,
        ),
      ),
    );
  }
}

bool _shareQuestionSheetOpen = false;

/// Shows the "Share this question" bottom sheet with three formatted previews.
Future<void> showShareQuestionSheet(
  BuildContext context, {
  required String question,
  required String passage,
  LocalSettingsController? settingsController,
  Future<void> Function(String text)? questionSharer,
}) async {
  if (_shareQuestionSheetOpen) {
    return;
  }
  _shareQuestionSheetOpen = true;
  final lastChosen = settingsController?.lastShareQuestionStyle;
  QuestionShareStyle? chosen;
  try {
    chosen = await showModalBottomSheet<QuestionShareStyle>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final palette = AppTheme.paletteOf(sheetContext);
        final highContrast = MediaQuery.highContrastOf(sheetContext);
        final borderColor = highContrast
            ? palette.outline
            : palette.subtleBorder;

        return SafeArea(
          child: SingleChildScrollView(
            key: const Key('share_question_sheet'),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Share this question',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: palette.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                for (final style in QuestionShareStyle.values) ...[
                  _ShareQuestionOptionCard(
                    key: Key('share_question_option_${style.storageKey}'),
                    style: style,
                    preview: style.formatMessage(
                      question: question,
                      passage: passage,
                    ),
                    highlighted: lastChosen == style,
                    borderColor: borderColor,
                    onTap: () => Navigator.of(sheetContext).pop(style),
                  ),
                  if (style != QuestionShareStyle.values.last)
                    const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        );
      },
    );
  } finally {
    _shareQuestionSheetOpen = false;
  }

  if (chosen == null) {
    return;
  }

  unawaited(settingsController?.setLastShareQuestionStyle(chosen));
  final text = chosen.formatMessage(question: question, passage: passage);
  try {
    if (questionSharer != null) {
      await questionSharer(text);
    } else {
      await SharePlus.instance.share(ShareParams(text: text));
    }
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Question copied.')));
  }
}

class _ShareQuestionOptionCard extends StatelessWidget {
  const _ShareQuestionOptionCard({
    super.key,
    required this.style,
    required this.preview,
    required this.highlighted,
    required this.borderColor,
    required this.onTap,
  });

  final QuestionShareStyle style;
  final String preview;
  final bool highlighted;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final background = highlighted
        ? palette.primaryContainer
        : palette.cardSurface;
    final titleColor = highlighted
        ? palette.onPrimaryContainer
        : palette.primary;
    final previewColor = highlighted
        ? palette.onPrimaryContainer
        : palette.onSurface;
    final sideColor = highlighted ? palette.primary : borderColor;

    return Semantics(
      button: true,
      selected: highlighted,
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: sideColor, width: highlighted ? 2.0 : 1.0),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  style.label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: titleColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  preview,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: previewColor,
                    height: 1.45,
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
