import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

typedef ExternalUrlLauncher = Future<bool> Function(Uri uri);
typedef ModeAwareUrlLauncher = Future<bool> Function(Uri uri, LaunchMode mode);

/// Replaceable adapter for opening a Bible passage reference.
///
/// In this build, passages open on https://www.esv.org with no API keys,
/// embedded text, prefetching, or Bible text caching.
abstract interface class PassageReaderAdapter {
  String buttonLabelFor(String passage);

  Uri buildPassageUri(String passage);

  Future<bool> openPassage(String passage);
}

/// Default ESV.org adapter.
///
/// Prefers [LaunchMode.inAppBrowserView] so the user gets a native close (`✕`)
/// button that returns to the app, and falls back to
/// [LaunchMode.externalApplication] if the in-app browser view fails.
class EsvPassageReaderAdapter implements PassageReaderAdapter {
  EsvPassageReaderAdapter({
    ExternalUrlLauncher? launcher,
    ModeAwareUrlLauncher? modeLauncher,
  }) : _legacyLauncher = launcher,
       _modeLauncher = modeLauncher ?? _defaultLaunchWithMode;

  final ExternalUrlLauncher? _legacyLauncher;
  final ModeAwareUrlLauncher _modeLauncher;

  @override
  String buttonLabelFor(String passage) => 'Read $passage';

  /// Normalises range dashes (en-dash, em-dash, minus) to ASCII `-` for the
  /// URL only, leaving the displayed passage reference untouched.
  @override
  Uri buildPassageUri(String passage) {
    final normalised = passage
        .trim()
        .replaceAll(RegExp(r'[\u2013\u2014\u2212]'), '-')
        .replaceAll(RegExp(r'\s+'), '+');
    return Uri.https('www.esv.org', '/$normalised/');
  }

  @override
  Future<bool> openPassage(String passage) async {
    final uri = buildPassageUri(passage);
    final legacy = _legacyLauncher;
    if (legacy != null) {
      try {
        return await legacy(uri);
      } catch (_) {
        return false;
      }
    }

    try {
      final openedInApp = await _modeLauncher(uri, LaunchMode.inAppBrowserView);
      if (openedInApp) {
        return true;
      }
    } catch (_) {
      // Fall back to external browser below.
    }

    try {
      return await _modeLauncher(uri, LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _defaultLaunchWithMode(Uri uri, LaunchMode mode) {
    if (kIsWeb) {
      return launchUrl(uri, webOnlyWindowName: '_blank');
    }
    return launchUrl(uri, mode: mode);
  }
}

/// Computes the plain-language stopping instruction for a Bible [passage].
///
/// - Same-chapter range (for example `"John 1:1–18"`):
///   `"Stop at the end of verse 18, then tap ✕ to come back."`
/// - Cross-chapter range (for example `"John 7:53–8:11"`):
///   `"Stop at the end of John 8:11, then tap ✕ to come back."`
/// - Single verse (for example `"John 3:16"`):
///   `"Read just this verse."`
/// - Whole chapter or chapter range (for example `"John 20"`):
///   `"Stop at the end of chapter 20, then tap ✕ to come back."`
///
/// Returns `null` if [passage] cannot be parsed.
String? readingStopInstruction(String passage) {
  final trimmed = passage.trim();
  if (trimmed.isEmpty) {
    return null;
  }

  final match = RegExp(
    r'^(.+?)\s+(\d+)(?::(\d+))?(?:\s*[-\u2013\u2014\u2212]\s*(?:(\d+):)?(\d+))?$',
  ).firstMatch(trimmed);
  if (match == null) {
    return null;
  }

  final book = match.group(1)!.trim();
  final startChapter = match.group(2)!;
  final startVerse = match.group(3);
  final endChapter = match.group(4);
  final endNumber = match.group(5);

  if (startVerse != null) {
    if (endNumber == null) {
      return 'Read just this verse.';
    }
    if (endChapter != null && endChapter != startChapter) {
      return 'Stop at the end of $book $endChapter:$endNumber, then tap ✕ to come back.';
    }
    if (endNumber == startVerse) {
      return 'Read just this verse.';
    }
    return 'Stop at the end of verse $endNumber, then tap ✕ to come back.';
  }

  final finalChapter = endNumber ?? startChapter;
  return 'Stop at the end of chapter $finalChapter, then tap ✕ to come back.';
}

/// Displays the "Read" section with a "Today's reading" card showing the
/// passage and stopping instruction, a "Read [passage]" button opening ESV.org,
/// a brief inline helper under the button for the first three opens, and an
/// inline retry prompt if opening fails.
class PassageReaderSection extends StatefulWidget {
  const PassageReaderSection({
    super.key,
    required this.passage,
    required this.adapter,
    this.onPassageOpened,
    this.preferencesLoader,
  });

  /// Legacy boolean preference key from earlier builds (migrated to
  /// [esvOpenCountKey] starting at [esvHelperMaxOpens] when true).
  static const String esvTipSeenKey = 'esv_reading_window_tip_seen';

  /// Local device-only count of successful ESV.org opens.
  static const String esvOpenCountKey = 'esv_reading_window_open_count';

  /// Show the return-to-app helper text until the reader has opened ESV.org
  /// this many times (shown on counts 0, 1, 2; hidden from 3 onward).
  static const int esvHelperMaxOpens = 3;

  static const String esvTipMessage =
      "The passage opens in a reading window. When you're done, tap ✕ at the top left to come back and continue.";

  final String passage;
  final PassageReaderAdapter adapter;
  final VoidCallback? onPassageOpened;
  final Future<SharedPreferences> Function()? preferencesLoader;

  /// Loads the local ESV open count, safely migrating any legacy
  /// [esvTipSeenKey] flag to [esvHelperMaxOpens].
  static Future<int> loadOpenCount(SharedPreferences prefs) async {
    final existing = prefs.getInt(esvOpenCountKey);
    if (existing != null) {
      return existing;
    }
    final legacySeen = prefs.getBool(esvTipSeenKey) ?? false;
    if (legacySeen) {
      await prefs.setInt(esvOpenCountKey, esvHelperMaxOpens);
      await prefs.remove(esvTipSeenKey);
      return esvHelperMaxOpens;
    }
    return 0;
  }

  @override
  State<PassageReaderSection> createState() => _PassageReaderSectionState();
}

class _PassageReaderSectionState extends State<PassageReaderSection> {
  static const Duration _settledTransitionDuration = Duration(
    milliseconds: 250,
  );

  bool _opening = false;
  bool _launchFailed = false;
  bool _openedThisVisit = false;
  int? _openCount;

  @override
  void initState() {
    super.initState();
    _loadOpenCount();
  }

  Future<SharedPreferences> _prefs() {
    final loader = widget.preferencesLoader ?? SharedPreferences.getInstance;
    return loader();
  }

  Future<void> _loadOpenCount() async {
    final prefs = await _prefs();
    final count = await PassageReaderSection.loadOpenCount(prefs);
    if (!mounted) {
      return;
    }
    setState(() {
      _openCount = count;
    });
  }

  Future<void> _handleOpen() async {
    if (_opening) {
      return;
    }
    setState(() {
      _opening = true;
      _launchFailed = false;
    });

    final opened = await widget.adapter.openPassage(widget.passage);
    if (!mounted) {
      return;
    }

    int? updatedCount = _openCount;
    if (opened) {
      final prefs = await _prefs();
      final current = await PassageReaderSection.loadOpenCount(prefs);
      updatedCount = current + 1;
      await prefs.setInt(PassageReaderSection.esvOpenCountKey, updatedCount);
      if (prefs.containsKey(PassageReaderSection.esvTipSeenKey)) {
        await prefs.remove(PassageReaderSection.esvTipSeenKey);
      }
      if (!mounted) {
        return;
      }
      widget.onPassageOpened?.call();
    }

    setState(() {
      _opening = false;
      _launchFailed = !opened;
      if (opened) {
        _openedThisVisit = true;
      }
      _openCount = updatedCount;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final showReturnHelper =
        (_openCount ?? 0) < PassageReaderSection.esvHelperMaxOpens;
    final stopInstruction = readingStopInstruction(widget.passage);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.auto_stories_outlined,
                    size: 22,
                    color: palette.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Read',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: palette.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              key: const Key('todays_reading_card'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant,
                  width: 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Today's reading",
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: palette.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.passage,
                    key: const Key('todays_reading_passage'),
                    style: AppTheme.passageReferenceStyle(context),
                  ),
                  if (stopInstruction != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      stopInstruction,
                      key: const Key('todays_reading_stop_text'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.onSurface,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: _openedThisVisit ? 1.0 : 0.0),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : _settledTransitionDuration,
              curve: Curves.easeOut,
              builder: (context, t, _) {
                final settledBg = theme.colorScheme.surfaceContainerHighest;
                final settledFg = AppTheme.settledActionForegroundFor(palette);
                final bg = Color.lerp(palette.primary, settledBg, t)!;
                final fg = Color.lerp(palette.onPrimary, settledFg, t)!;
                final borderColor = Color.lerp(
                  Colors.transparent,
                  theme.colorScheme.outlineVariant,
                  t,
                )!;
                final button = Semantics(
                  button: true,
                  hint:
                      'Opens ${widget.passage} on ESV.org in a reading window.',
                  child: FilledButton.icon(
                    key: const Key('read_passage_button'),
                    onPressed: _opening ? null : _handleOpen,
                    style: t > 0
                        ? FilledButton.styleFrom(
                            backgroundColor: bg,
                            foregroundColor: fg,
                            iconColor: fg,
                            side: BorderSide(color: borderColor, width: 1),
                          )
                        : null,
                    icon: Icon(
                      _openedThisVisit
                          ? Icons.check_rounded
                          : Icons.open_in_new,
                    ),
                    label: Text(
                      _opening
                          ? 'Opening ESV.org…'
                          : widget.adapter.buttonLabelFor(widget.passage),
                    ),
                  ),
                );
                if (_openedThisVisit) {
                  return KeyedSubtree(
                    key: const Key('esv_button_read_state'),
                    child: button,
                  );
                }
                return button;
              },
            ),
            if (showReturnHelper) ...[
              const SizedBox(height: 10),
              Text(
                PassageReaderSection.esvTipMessage,
                key: const Key('esv_return_helper_text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.secondaryInk,
                ),
              ),
            ],
            if (_launchFailed) ...[
              const SizedBox(height: 14),
              Container(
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
                      'Could not open ESV.org. Check your browser or internet connection and try again.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _handleOpen,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.error,
                        side: BorderSide(color: palette.error, width: 2),
                      ),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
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

/// Optional short bridge-reading card (for example, John 20 on Day 25 and on
/// the Journey Complete screen). Opens [passage] via [adapter] without
/// incrementing the main study's ESV helper counter.
class BeforeReadingCard extends StatefulWidget {
  const BeforeReadingCard({
    super.key,
    required this.title,
    required this.text,
    required this.passage,
    required this.adapter,
    this.buttonKey,
  });

  final String title;
  final String text;
  final String passage;
  final PassageReaderAdapter adapter;
  final Key? buttonKey;

  @override
  State<BeforeReadingCard> createState() => _BeforeReadingCardState();
}

class _BeforeReadingCardState extends State<BeforeReadingCard> {
  bool _opening = false;
  bool _launchFailed = false;

  Future<void> _handleOpen() async {
    if (_opening) {
      return;
    }
    setState(() {
      _opening = true;
      _launchFailed = false;
    });
    final opened = await widget.adapter.openPassage(widget.passage);
    if (!mounted) {
      return;
    }
    setState(() {
      _opening = false;
      _launchFailed = !opened;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);

    return Card(
      color: palette.isDark
          ? theme.colorScheme.surfaceContainerHigh
          : palette.secondaryContainer.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.auto_stories_outlined,
                    size: 20,
                    color: palette.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      widget.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: palette.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(widget.text, style: readingStyle),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: widget.buttonKey,
              onPressed: _opening ? null : _handleOpen,
              icon: const Icon(Icons.open_in_new),
              label: Text(
                _opening
                    ? 'Opening ESV.org…'
                    : 'Read ${widget.passage} on ESV.org',
              ),
            ),
            if (_launchFailed) ...[
              const SizedBox(height: 12),
              Text(
                'Could not open ESV.org. Check your browser or internet connection and try again.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
