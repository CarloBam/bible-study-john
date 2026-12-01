import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';

typedef ExternalUrlLauncher = Future<bool> Function(Uri uri);

/// Replaceable adapter for opening a Bible passage reference.
///
/// In this build, passages open externally on https://www.esv.org with no
/// API keys, embedded text, prefetching, or Bible text caching.
abstract interface class PassageReaderAdapter {
  String get buttonLabel;

  Uri buildPassageUri(String passage);

  Future<bool> openPassage(String passage);
}

/// Default ESV.org external browser adapter.
class EsvPassageReaderAdapter implements PassageReaderAdapter {
  EsvPassageReaderAdapter({ExternalUrlLauncher? launcher})
    : _launcher = launcher ?? _defaultLaunch;

  final ExternalUrlLauncher _launcher;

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
    try {
      return await _launcher(uri);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _defaultLaunch(Uri uri) {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// Displays the "Read" section with the verbatim passage reference, external
/// "Read on ESV.org" button, and an inline retry prompt if opening fails.
class PassageReaderSection extends StatefulWidget {
  const PassageReaderSection({
    super.key,
    required this.passage,
    required this.adapter,
  });

  final String passage;
  final PassageReaderAdapter adapter;

  @override
  State<PassageReaderSection> createState() => _PassageReaderSectionState();
}

class _PassageReaderSectionState extends State<PassageReaderSection> {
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
              hint: 'Opens ${widget.passage} in your external browser.',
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
