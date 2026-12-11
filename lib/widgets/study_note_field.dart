import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/local_settings_controller.dart';
import '../models/study_notes.dart';
import '../theme/app_theme.dart';

/// Optional private journal note tucked under a study question.
///
/// Renders as a single soft ruled line ("Write a thought (optional)") until
/// tapped. Tapping opens a growing multiline text box (up to 5,000 characters)
/// with debounced device-only autosave and a quiet "Saved only on this phone."
/// reminder. Empty or untouched notes never block any study action and are
/// never persisted.
class StudyNoteField extends StatefulWidget {
  const StudyNoteField({
    super.key,
    required this.studyNumber,
    required this.question,
    required this.settingsController,
    this.debounceDuration = const Duration(milliseconds: 400),
  });

  static const String placeholderText = 'Write a thought (optional)';
  static const String privacyCaption = 'Saved only on this phone.';

  final int studyNumber;
  final StudyQuestionKey question;
  final LocalSettingsController? settingsController;
  final Duration debounceDuration;

  @override
  State<StudyNoteField> createState() => _StudyNoteFieldState();
}

class _StudyNoteFieldState extends State<StudyNoteField> {
  final Object _tapRegionGroupId = Object();
  TextEditingController? _textController;
  FocusNode? _focusNode;
  Timer? _debounceTimer;
  bool _isEditing = false;

  String get _savedNote {
    return widget.settingsController?.noteFor(
          widget.studyNumber,
          widget.question,
        ) ??
        '';
  }

  void _openEditor() {
    if (_isEditing || widget.settingsController == null) {
      return;
    }
    final initial = _savedNote;
    final controller = TextEditingController(text: initial);
    controller.selection = TextSelection.collapsed(offset: initial.length);
    final focusNode = FocusNode();
    focusNode.addListener(_handleFocusChange);
    setState(() {
      _textController = controller;
      _focusNode = focusNode;
      _isEditing = true;
    });
  }

  void _finishEditing() {
    if (!_isEditing) {
      return;
    }
    _flushPendingSave();
    _focusNode?.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isEditing = false;
    });
  }

  void _handleFocusChange() {
    if (_focusNode?.hasFocus == false) {
      _flushPendingSave();
    }
  }

  void _handleTextChanged(String value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(widget.debounceDuration, () {
      _persistValue(value);
    });
  }

  void _flushPendingSave() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    final controller = _textController;
    if (controller != null) {
      _persistValue(controller.text);
    }
  }

  void _persistValue(String raw) {
    final settings = widget.settingsController;
    if (settings == null) {
      return;
    }
    unawaited(settings.saveNote(widget.studyNumber, widget.question, raw));
  }

  @override
  void dispose() {
    _flushPendingSave();
    _focusNode?.removeListener(_handleFocusChange);
    _focusNode?.dispose();
    _textController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settingsController;
    if (settings == null) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final theme = Theme.of(context);
        final palette = AppTheme.paletteOf(context);
        final highContrast = MediaQuery.highContrastOf(context);
        final ruleColor = highContrast ? palette.outline : palette.subtleBorder;
        final saved = _savedNote;
        final keySuffix = '${widget.studyNumber}_${widget.question.storageKey}';

        if (_isEditing && _textController != null) {
          return TapRegion(
            groupId: _tapRegionGroupId,
            onTapOutside: (_) => _finishEditing(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: Key('note_input_$keySuffix'),
                  controller: _textController,
                  focusNode: _focusNode,
                  groupId: _tapRegionGroupId,
                  autofocus: true,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 2,
                  maxLines: null,
                  maxLength: maxStudyNoteLength,
                  maxLengthEnforcement: MaxLengthEnforcement.enforced,
                  style: AppTheme.readingStyle(context),
                  onChanged: _handleTextChanged,
                  buildCounter:
                      (
                        context, {
                        required currentLength,
                        required isFocused,
                        required maxLength,
                      }) {
                        if (maxLength == null || currentLength < 4500) {
                          return null;
                        }
                        return Text(
                          '$currentLength / $maxLength',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.secondaryInk,
                          ),
                        );
                      },
                  decoration: InputDecoration(
                    hintText: StudyNoteField.placeholderText,
                    hintStyle: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.secondaryInk,
                      fontStyle: FontStyle.italic,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    filled: true,
                    fillColor: palette.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: ruleColor, width: 1.2),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: ruleColor, width: 1.2),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: palette.primary,
                        width: 1.8,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        StudyNoteField.privacyCaption,
                        key: Key('note_privacy_caption_$keySuffix'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.secondaryInk,
                        ),
                      ),
                    ),
                    TextButton(
                      key: Key('note_done_$keySuffix'),
                      onPressed: _finishEditing,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ],
            ),
          );
        }

        if (saved.trim().isNotEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                label: 'Edit your private note',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    key: Key('note_saved_$keySuffix'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: _openEditor,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      decoration: BoxDecoration(
                        color: palette.isDark
                            ? palette.surfaceContainerLowest
                            : palette.surface.withValues(alpha: 0.75),
                        border: Border(
                          left: BorderSide(color: palette.primary, width: 2.5),
                          bottom: BorderSide(color: ruleColor, width: 1),
                        ),
                      ),
                      child: Text(saved, style: AppTheme.readingStyle(context)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                StudyNoteField.privacyCaption,
                key: Key('note_privacy_caption_$keySuffix'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
            ],
          );
        }

        return Semantics(
          button: true,
          label: StudyNoteField.placeholderText,
          excludeSemantics: true,
          child: InkWell(
            key: Key('note_prompt_$keySuffix'),
            borderRadius: BorderRadius.circular(8),
            onTap: _openEditor,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.bottomLeft,
              padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: ruleColor,
                    width: highContrast ? 1.5 : 1.0,
                  ),
                ),
              ),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.edit_outlined,
                      size: 16,
                      color: palette.secondaryInk,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      StudyNoteField.placeholderText,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.secondaryInk,
                        fontStyle: FontStyle.italic,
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
