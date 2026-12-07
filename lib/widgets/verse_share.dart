import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/study.dart';
import '../theme/app_theme.dart';
import 'lesson_header.dart';

/// Sends a verse to other apps. Swappable in tests.
abstract class VerseSharer {
  const VerseSharer();

  Future<void> shareImage(Uint8List png, String text);

  Future<void> shareText(String text);
}

/// Uses the Android share sheet via share_plus.
class SystemVerseSharer extends VerseSharer {
  const SystemVerseSharer();

  @override
  Future<void> shareImage(Uint8List png, String text) async {
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        files: [XFile.fromData(png, mimeType: 'image/png', name: 'verse.png')],
        fileNameOverrides: const ['verse.png'],
      ),
    );
  }

  @override
  Future<void> shareText(String text) async {
    await SharePlus.instance.share(ShareParams(text: text));
  }
}

/// Plain text that travels with the image, or alone when copying.
String verseShareText(Study study) {
  return '${study.verseText}\n${study.verseRef} (ESV)\n\n'
      'From Bible Study: John, Day ${study.study}';
}

class _CardColours {
  const _CardColours(this.background, this.accent, this.motif);

  final Color background;
  final Color accent;
  final Color motif;
}

_CardColours _cardColours(Study study) {
  switch (study.light) {
    case StudyLight.night:
      return const _CardColours(
        Color(0xFFE6E4F7),
        Color(0xFF3E3A80),
        Color(0xFF4F4596),
      );
    case StudyLight.noon:
      return const _CardColours(
        Color(0xFFFFF1CF),
        Color(0xFF6A4E0E),
        Color(0xFF9A6A0C),
      );
    case StudyLight.dawn:
      return const _CardColours(
        Color(0xFFFBE3D5),
        Color(0xFF7A3A1E),
        Color(0xFFB4532A),
      );
    case null:
      break;
  }
  switch (study.part) {
    case StudyPart.prologue:
      return const _CardColours(
        Color(0xFFF7EBD3),
        Color(0xFF7A520E),
        Color(0xFF8A5E10),
      );
    case StudyPart.signs:
      return const _CardColours(
        Color(0xFFF9E4EA),
        Color(0xFF7A2E47),
        Color(0xFF83354E),
      );
    case StudyPart.glory:
      return const _CardColours(
        Color(0xFFE9E4F5),
        Color(0xFF45367A),
        Color(0xFF4E3D80),
      );
    case StudyPart.epilogue:
      return const _CardColours(
        Color(0xFFDCEDEE),
        Color(0xFF1F5156),
        Color(0xFF22595E),
      );
  }
}

/// The square image people share. Fixed sizes so it looks the same whatever
/// text size the reader uses in the app.
class VerseShareCard extends StatelessWidget {
  const VerseShareCard({super.key, required this.study});

  final Study study;

  @override
  Widget build(BuildContext context) {
    final colours = _cardColours(study);
    const ink = Color(0xFF1F2328);
    return MediaQuery.withNoTextScaling(
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          decoration: BoxDecoration(
            color: colours.background,
            borderRadius: BorderRadius.circular(28),
          ),
          padding: const EdgeInsets.fromLTRB(28, 26, 28, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0x99FFFFFF),
                ),
                alignment: Alignment.center,
                child: Icon(
                  studyMotifIcon(study.motif),
                  size: 28,
                  color: colours.motif,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 290,
                      child: Text(
                        study.verseText ?? '',
                        style: const TextStyle(
                          fontSize: 21,
                          height: 1.45,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w500,
                          color: ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '${study.verseRef} · ESV',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: colours.accent,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Bible Study: John · Day ${study.study}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF4A505A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Preview of the share card with Share image and Copy text.
class VerseShareScreen extends StatefulWidget {
  const VerseShareScreen({
    super.key,
    required this.study,
    this.sharer = const SystemVerseSharer(),
    @visibleForTesting this.webFallbackCopyOnly = kIsWeb,
  });

  final Study study;
  final VerseSharer sharer;

  /// On web, browsers without Web Share API file support should silently fall
  /// back to copying the verse text rather than launching `mailto:` or showing
  /// an error message. Android keeps its native share-sheet text fallback.
  final bool webFallbackCopyOnly;

  static Future<void> open(
    BuildContext context, {
    required Study study,
    VerseSharer sharer = const SystemVerseSharer(),
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => VerseShareScreen(study: study, sharer: sharer),
      ),
    );
  }

  @override
  State<VerseShareScreen> createState() => _VerseShareScreenState();
}

class _VerseShareScreenState extends State<VerseShareScreen> {
  final GlobalKey _boundaryKey = GlobalKey();
  bool _busy = false;

  Future<Uint8List?> _capture() async {
    final boundary =
        _boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) {
      return null;
    }
    final image = await boundary.toImage(
      pixelRatio: widget.webFallbackCopyOnly ? 2 : 3,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  void _say(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _shareImage() async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    final text = verseShareText(widget.study);
    try {
      final png = await _capture();
      if (png == null) {
        if (widget.webFallbackCopyOnly) {
          await Clipboard.setData(ClipboardData(text: text));
          _say('Verse copied.');
        } else {
          await widget.sharer.shareText(text);
        }
      } else {
        await widget.sharer.shareImage(png, text);
      }
    } catch (error) {
      debugPrint('Verse share failed: ${error.runtimeType}');
      if (widget.webFallbackCopyOnly) {
        await Clipboard.setData(ClipboardData(text: text));
        _say('Verse copied.');
      } else {
        try {
          await widget.sharer.shareText(text);
        } catch (_) {
          await Clipboard.setData(ClipboardData(text: text));
          _say("Couldn't open sharing. The verse is copied instead.");
        }
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _copyText() async {
    await Clipboard.setData(ClipboardData(text: verseShareText(widget.study)));
    _say('Verse copied.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Share verse')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: RepaintBoundary(
                    key: _boundaryKey,
                    child: VerseShareCard(
                      key: const Key('verse_share_card'),
                      study: widget.study,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Verse from the ESV®. Shared with credit to Crossway.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.paletteOf(context).secondaryInk,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                key: const Key('verse_share_image_button'),
                onPressed: _busy ? null : _shareImage,
                icon: const Icon(Icons.ios_share_rounded),
                label: Text(_busy ? 'Opening…' : 'Share image'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('verse_copy_text_button'),
                onPressed: _copyText,
                icon: const Icon(Icons.content_copy_rounded),
                label: const Text('Copy text'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
