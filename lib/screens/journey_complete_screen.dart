import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../content/purpose_verse.dart';
import '../models/local_settings_controller.dart';
import '../models/study.dart';
import '../models/study_notes.dart';
import '../models/study_progress.dart';
import '../services/feedback_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/lesson_header.dart';
import '../widgets/passage_reader.dart';
import '../widgets/soft_card.dart';
import '../widgets/verse_share.dart';
import 'study_finish_screen.dart';

/// Celebratory finale shown after completing Day 25 (and reopenable from
/// Progress once all 25 studies are done).
class JourneyCompleteScreen extends StatefulWidget {
  const JourneyCompleteScreen({
    super.key,
    required this.studies,
    required this.passageReaderAdapter,
    this.savedOffline = false,
    this.isPreview = false,
    this.sharer = const SystemVerseSharer(),
    this.settingsController,
    this.feedbackRepository,
    this.onOpenStudy,
    this.mailtoLauncher,
    this.notesSharer,
  });

  static const String defaultJohn20Text =
      'Between yesterday and today, Jesus rose from the dead. John 20 tells of the empty tomb, and of Thomas coming to believe.';

  static const String closingVerseText =
      'Now there are also many other things that Jesus did. Were every one of them to be written, I suppose that the world itself could not contain the books that would be written.';

  static const String closingVerseRefLabel = 'John 21:25 · ESV';

  static const String thankYouMessage =
      'Thank you for walking through the Gospel of John these 25 days. Showing up to pray and read, day after day, is no small thing. May these words stay with you, and may you keep believing and find life in his name.';

  static const String supportEmail = 'kovalabs.apps@gmail.com';
  static const String startGroupSubject = 'Start a group with friends';
  static const String startGroupBody =
      "Hi, I'd like to start a Bible Study: John group with some friends.";
  static const String startGroupHelperText =
      "Email the app administrator and you'll get a group code for you and your friends.";

  static const List<String> nextStudyChoices = [
    'Hebrews',
    '1 John',
    'Mark',
    'Psalms',
    'Acts',
    'Something else',
  ];

  static Uri buildStartGroupMailtoUri() {
    final subject = Uri.encodeComponent(startGroupSubject);
    final body = Uri.encodeComponent(startGroupBody);
    return Uri(
      scheme: 'mailto',
      path: supportEmail,
      query: 'subject=$subject&body=$body',
    );
  }

  final List<Study> studies;
  final PassageReaderAdapter passageReaderAdapter;
  final bool savedOffline;
  final bool isPreview;
  final VerseSharer sharer;
  final LocalSettingsController? settingsController;
  final FeedbackRepository? feedbackRepository;
  final ValueChanged<Study>? onOpenStudy;
  final Future<bool> Function(Uri uri)? mailtoLauncher;
  final Future<void> Function(String text)? notesSharer;

  @override
  State<JourneyCompleteScreen> createState() => _JourneyCompleteScreenState();
}

class _JourneyCompleteScreenState extends State<JourneyCompleteScreen> {
  final TextEditingController _customChoiceController = TextEditingController();
  String? _selectedChoice;
  bool _sendingVote = false;
  bool _voteSent = false;
  String? _voteError;
  bool _showEmailFallback = false;

  @override
  void dispose() {
    _customChoiceController.dispose();
    super.dispose();
  }

  BeforeReading get _john20Info {
    for (final study in widget.studies.reversed) {
      final info = study.beforeReading;
      if (info != null) {
        return info;
      }
    }
    return const BeforeReading(
      title: 'Read first: John 20',
      text: JourneyCompleteScreen.defaultJohn20Text,
      passage: 'John 20',
    );
  }

  bool get _canSendVote {
    if (_sendingVote || _voteSent || widget.feedbackRepository == null) {
      return false;
    }
    if (_selectedChoice == null) {
      return false;
    }
    if (_selectedChoice == 'Something else') {
      return _customChoiceController.text.trim().isNotEmpty;
    }
    return true;
  }

  Future<void> _handleSendVote() async {
    if (!_canSendVote) {
      return;
    }
    if (widget.isPreview) {
      setState(() {
        _voteError = "Preview mode doesn't send votes.";
      });
      return;
    }
    final choice = _selectedChoice!;
    final detail = choice == 'Something else'
        ? _customChoiceController.text.trim()
        : choice;
    final message = 'Next study vote: $detail';
    final capped = message.length > maxFeedbackMessageLength
        ? message.substring(0, maxFeedbackMessageLength)
        : message;

    setState(() {
      _sendingVote = true;
      _voteError = null;
    });
    try {
      await widget.feedbackRepository!.submitFeedback(
        type: FeedbackType.idea,
        message: capped,
        appVersion: currentAppVersion,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _sendingVote = false;
        _voteSent = true;
        _voteError = null;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _sendingVote = false;
        _voteError =
            'Could not send right now. Check your connection and try again.';
      });
    }
  }

  Future<void> _handleStartGroupEmail() async {
    final uri = JourneyCompleteScreen.buildStartGroupMailtoUri();
    var launched = false;
    try {
      final launcher = widget.mailtoLauncher;
      if (launcher != null) {
        launched = await launcher(uri);
      } else {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      launched = false;
    }
    if (!mounted) {
      return;
    }
    if (!launched) {
      setState(() {
        _showEmailFallback = true;
      });
    }
  }

  Future<void> _handleCopyMyNotes() async {
    final settings = widget.settingsController;
    final exported = settings == null
        ? ''
        : formatStudyNotesExport(
            studies: widget.studies,
            noteLookup: settings.noteFor,
          );
    if (exported.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("You haven't written any notes yet.")),
        );
      return;
    }
    try {
      final sharer = widget.notesSharer;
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

  Future<void> _copySupportEmail() async {
    await Clipboard.setData(
      const ClipboardData(text: JourneyCompleteScreen.supportEmail),
    );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Email address copied.')));
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settingsController;
    if (settings != null) {
      return ListenableBuilder(
        listenable: settings,
        builder: (context, _) => _buildBody(context),
      );
    }
    return _buildBody(context);
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);
    final doneStyle = TileStatusStyle.forStatus(context, StudyTileStatus.done);
    final john20 = _john20Info;
    final settings = widget.settingsController;
    final favouriteStudies = [
      for (final study in widget.studies)
        if (settings?.isFavourite(study.study) ?? false) study,
    ];

    return Scaffold(
      key: const Key('journey_complete_screen'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 36, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ExcludeSemantics(
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: doneStyle.background,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.check_rounded,
                      size: 48,
                      color: doneStyle.foreground,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Semantics(
                header: true,
                child: Text(
                  "You've read through John.",
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                ),
              ),
              if (widget.savedOffline) ...[
                const SizedBox(height: 8),
                Text(
                  StudyFinishScreen.offlineMessage,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: palette.secondaryInk,
                  ),
                ),
              ],
              if (widget.isPreview) ...[
                const SizedBox(height: 12),
                const PreviewEndingNote(key: Key('journey_preview_note')),
              ],
              const SizedBox(height: 20),
              SoftCard(
                color: palette.isDark
                    ? theme.colorScheme.surfaceContainerHigh
                    : palette.primaryContainer.withValues(alpha: 0.45),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      JOHN_20_31.text,
                      style: readingStyle.copyWith(
                        fontStyle: FontStyle.italic,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      JOHN_20_31.referenceLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.secondaryInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      "This is why John wrote it, and now you've seen it for yourself.",
                      style: theme.textTheme.bodyLarge,
                    ),
                  ],
                ),
              ),
              if (favouriteStudies.isNotEmpty) ...[
                const SizedBox(height: 28),
                Semantics(
                  header: true,
                  child: Text(
                    'Your favourite days',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 12),
                SoftCard(
                  key: const Key('journey_favourites_section'),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < favouriteStudies.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            indent: 20,
                            endIndent: 20,
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ListTile(
                          key: Key(
                            'journey_favourite_row_${favouriteStudies[i].study}',
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 4,
                          ),
                          leading: ExcludeSemantics(
                            child: Icon(
                              Icons.favorite_rounded,
                              color: palette.primary,
                            ),
                          ),
                          title: Text(
                            'Day ${favouriteStudies[i].study} · ${favouriteStudies[i].title}',
                            style: theme.textTheme.titleMedium,
                          ),
                          subtitle: Text(
                            favouriteStudies[i].passage,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: palette.secondaryInk,
                            ),
                          ),
                          trailing: widget.onOpenStudy != null
                              ? const Icon(Icons.chevron_right_rounded)
                              : null,
                          onTap: widget.onOpenStudy != null
                              ? () => widget.onOpenStudy!(favouriteStudies[i])
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 28),
              Semantics(
                header: true,
                child: Text(
                  'Your 25 verses',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 12),
              SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < widget.studies.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 20,
                          endIndent: 20,
                          color: theme.colorScheme.outlineVariant,
                        ),
                      _JourneyVerseRow(
                        study: widget.studies[i],
                        onShare: () => VerseShareScreen.open(
                          context,
                          study: widget.studies[i],
                          sharer: widget.sharer,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              BeforeReadingCard(
                title: "If you haven't yet, read John 20",
                text: john20.text,
                passage: john20.passage,
                adapter: widget.passageReaderAdapter,
                buttonKey: const Key('journey_john20_button'),
              ),
              const SizedBox(height: 20),
              SoftCard(
                key: const Key('journey_closing_verse_card'),
                color: palette.isDark
                    ? theme.colorScheme.surfaceContainerHigh
                    : palette.primaryContainer.withValues(alpha: 0.45),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      JourneyCompleteScreen.closingVerseText,
                      style: readingStyle.copyWith(
                        fontStyle: FontStyle.italic,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      JourneyCompleteScreen.closingVerseRefLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.secondaryInk,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SoftCard(
                key: const Key('journey_thank_you_card'),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Thank you',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: palette.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      JourneyCompleteScreen.thankYouMessage,
                      style: readingStyle,
                    ),
                  ],
                ),
              ),
              if (widget.feedbackRepository != null) ...[
                const SizedBox(height: 16),
                SoftCard(
                  key: const Key('journey_next_study_card'),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'What should we study next?',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: palette.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_voteSent)
                        Text(
                          'Thank you! Your vote was sent anonymously.',
                          key: const Key('next_study_vote_confirmed'),
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: palette.secondaryInk,
                          ),
                        )
                      else ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final choice
                                in JourneyCompleteScreen.nextStudyChoices)
                              ChoiceChip(
                                key: Key(
                                  'next_study_choice_${choice.toLowerCase().replaceAll(' ', '_')}',
                                ),
                                label: Text(choice),
                                selected: _selectedChoice == choice,
                                showCheckmark: false,
                                selectedColor: palette.primaryContainer,
                                labelStyle: theme.textTheme.labelLarge
                                    ?.copyWith(
                                      color: _selectedChoice == choice
                                          ? palette.onPrimaryContainer
                                          : palette.onSurface,
                                    ),
                                onSelected: _sendingVote
                                    ? null
                                    : (selected) {
                                        setState(() {
                                          _selectedChoice = selected
                                              ? choice
                                              : null;
                                          _voteError = null;
                                        });
                                      },
                              ),
                          ],
                        ),
                        if (_selectedChoice == 'Something else') ...[
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('next_study_custom_field'),
                            controller: _customChoiceController,
                            enabled: !_sendingVote,
                            maxLength: 200,
                            decoration: const InputDecoration(
                              hintText: 'Type a book or topic',
                              counterText: '',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ],
                        if (_voteError != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _voteError!,
                            key: const Key('next_study_vote_error'),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: palette.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        OutlinedButton(
                          key: const Key('next_study_send_button'),
                          onPressed: _canSendVote ? _handleSendVote : null,
                          child: Text(_sendingVote ? 'Sending…' : 'Send vote'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SoftCard(
                key: const Key('journey_start_group_card'),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Start a group with friends',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: palette.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      JourneyCompleteScreen.startGroupHelperText,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.secondaryInk,
                      ),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      key: const Key('journey_start_group_button'),
                      onPressed: _handleStartGroupEmail,
                      icon: const Icon(Icons.email_outlined),
                      label: const Text('Start a group with friends'),
                    ),
                    if (_showEmailFallback) ...[
                      const SizedBox(height: 12),
                      Container(
                        key: const Key('journey_email_fallback'),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'No email app found. You can email:',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: palette.secondaryInk,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              JourneyCompleteScreen.supportEmail,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: palette.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                key: const Key('journey_copy_email_button'),
                                onPressed: _copySupportEmail,
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                label: const Text('Copy email address'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.settingsController != null) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const Key('journey_copy_notes_button'),
                  onPressed: _handleCopyMyNotes,
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('Copy my notes'),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('journey_done_button'),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JourneyVerseRow extends StatelessWidget {
  const _JourneyVerseRow({required this.study, required this.onShare});

  final Study study;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);
    final accent = studyPartColor(context, study.part);
    final hasVerse = study.verseText != null && study.verseRef != null;

    return Padding(
      key: Key('journey_verse_row_${study.study}'),
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  'Day ${study.study} · ${study.title}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (hasVerse)
                IconButton(
                  key: Key('journey_verse_share_${study.study}'),
                  tooltip: 'Share Day ${study.study} verse',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: onShare,
                  icon: Icon(Icons.ios_share_rounded, size: 20, color: accent),
                ),
            ],
          ),
          if (hasVerse) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                study.verseText!,
                style: readingStyle.copyWith(
                  fontStyle: FontStyle.italic,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${study.verseRef} · ESV',
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.secondaryInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
