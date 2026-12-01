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
  String get buttonLabel;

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
  String get buttonLabel => 'Read on ESV.org';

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
    return launchUrl(uri, mode: mode);
  }
}

/// Displays the "Read" section with the verbatim passage reference, "Read on
/// ESV.org" button (showing a one-time reading-window tip on the very first
/// open), and an inline retry prompt if opening fails.
class PassageReaderSection extends StatefulWidget {
  const PassageReaderSection({
    super.key,
    required this.passage,
    required this.adapter,
    this.onPassageOpened,
    this.preferencesLoader,
  });

  static const String esvTipSeenKey = 'esv_reading_window_tip_seen';
  static const String esvTipMessage =
      "The passage opens in a reading window. When you're done, tap ✕ at the top to come back and continue.";

  final String passage;
  final PassageReaderAdapter adapter;
  final VoidCallback? onPassageOpened;
  final Future<SharedPreferences> Function()? preferencesLoader;

  @override
  State<PassageReaderSection> createState() => _PassageReaderSectionState();
}

class _PassageReaderSectionState extends State<PassageReaderSection> {
  bool _opening = false;
  bool _launchFailed = false;

  Future<bool> _confirmFirstTimeTipIfNeeded() async {
    final loader = widget.preferencesLoader ?? SharedPreferences.getInstance;
    final prefs = await loader();
    final alreadySeen =
        prefs.getBool(PassageReaderSection.esvTipSeenKey) ?? false;
    if (alreadySeen || !mounted) {
      return mounted;
    }

    final acknowledged = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        key: const Key('esv_first_time_tip_dialog'),
        content: const Text(PassageReaderSection.esvTipMessage),
        actions: [
          FilledButton(
            key: const Key('esv_tip_got_it_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
    if (acknowledged != true || !mounted) {
      return false;
    }
    await prefs.setBool(PassageReaderSection.esvTipSeenKey, true);
    return mounted;
  }

  Future<void> _handleOpen() async {
    if (_opening) {
      return;
    }
    setState(() {
      _opening = true;
      _launchFailed = false;
    });

    final proceed = await _confirmFirstTimeTipIfNeeded();
    if (!mounted) {
      return;
    }
    if (!proceed) {
      setState(() => _opening = false);
      return;
    }

    final opened = await widget.adapter.openPassage(widget.passage);
    if (!mounted) {
      return;
    }
    if (opened) {
      widget.onPassageOpened?.call();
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
            const SizedBox(height: 10),
            Text(
              widget.passage,
              style: AppTheme.passageReferenceStyle(context),
            ),
            const SizedBox(height: 16),
            Semantics(
              button: true,
              hint: 'Opens ${widget.passage} in a reading window.',
              child: FilledButton.icon(
                onPressed: _opening ? null : _handleOpen,
                icon: const Icon(Icons.open_in_new),
                label: Text(
                  _opening ? 'Opening ESV.org…' : widget.adapter.buttonLabel,
                ),
              ),
            ),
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
