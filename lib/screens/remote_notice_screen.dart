import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_config_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/soft_card.dart';

typedef StoreUrlLauncher = Future<bool> Function(Uri uri);

/// Full-screen calm prompt shown when the installed build number is below
/// `config/app.minVersionCode`.
class UpdateRequiredScreen extends StatefulWidget {
  const UpdateRequiredScreen({
    super.key,
    this.storeUrlLauncher,
    this.showStoreButton,
  });

  final StoreUrlLauncher? storeUrlLauncher;

  /// Defaults to showing the Play Store button on non-web platforms only.
  final bool? showStoreButton;

  @override
  State<UpdateRequiredScreen> createState() => _UpdateRequiredScreenState();
}

class _UpdateRequiredScreenState extends State<UpdateRequiredScreen> {
  bool _opening = false;
  bool _launchFailed = false;

  Future<void> _openPlayStore() async {
    if (_opening) {
      return;
    }
    setState(() {
      _opening = true;
      _launchFailed = false;
    });
    var opened = false;
    try {
      final launcher = widget.storeUrlLauncher;
      if (launcher != null) {
        opened = await launcher(playStoreListingUri);
      } else {
        opened = await launchUrl(
          playStoreListingUri,
          mode: LaunchMode.externalApplication,
        );
      }
    } catch (_) {
      opened = false;
    }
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
    final showButton = widget.showStoreButton ?? !kIsWeb;

    return Scaffold(
      key: const Key('update_required_screen'),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 64).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ExcludeSemantics(
                        child: Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.primaryContainer,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.system_update_outlined,
                            size: 40,
                            color: palette.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Semantics(
                      header: true,
                      child: Text(
                        'Please update',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      showButton
                          ? 'A newer version of Bible Study: John is ready. Please update the app on Google Play to continue.'
                          : 'A newer version of Bible Study: John is ready. Please refresh or reload this page to continue.',
                      textAlign: TextAlign.center,
                      style: readingStyle.copyWith(color: palette.secondaryInk),
                    ),
                    if (showButton) ...[
                      const SizedBox(height: 32),
                      FilledButton.icon(
                        key: const Key('update_play_store_button'),
                        onPressed: _opening ? null : _openPlayStore,
                        icon: const Icon(Icons.open_in_new),
                        label: Text(
                          _opening
                              ? 'Opening Google Play…'
                              : 'Update on Google Play',
                        ),
                      ),
                      if (_launchFailed) ...[
                        const SizedBox(height: 14),
                        Text(
                          'Could not open Google Play. Open the Play Store app and search for Bible Study: John to update.',
                          key: const Key('update_launch_error'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: palette.error,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Full-screen calm notice shown when `config/app` has `noticeActive: true`
/// and `noticeBlocking: true`. Provides no way past it while active.
class BlockingNoticeScreen extends StatelessWidget {
  const BlockingNoticeScreen({super.key, this.title, this.message});

  final String? title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final readingStyle = AppTheme.readingStyle(context);
    final displayTitle = (title?.trim().isNotEmpty ?? false)
        ? title!.trim()
        : 'Notice';
    final displayMessage = message?.trim();

    return Scaffold(
      key: const Key('blocking_notice_screen'),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 64).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: ExcludeSemantics(
                        child: Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.primaryContainer,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.info_outline_rounded,
                            size: 40,
                            color: palette.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Semantics(
                      header: true,
                      child: Text(
                        displayTitle,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                    if (displayMessage != null &&
                        displayMessage.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        displayMessage,
                        textAlign: TextAlign.center,
                        style: readingStyle.copyWith(
                          color: palette.secondaryInk,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Dismissible banner shown on the Today screen when `config/app` has
/// `noticeActive: true` and `noticeBlocking: false`.
class RemoteNoticeBanner extends StatelessWidget {
  const RemoteNoticeBanner({
    super.key,
    this.title,
    this.message,
    required this.onDismiss,
  });

  final String? title;
  final String? message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppTheme.paletteOf(context);
    final hasTitle = title?.trim().isNotEmpty ?? false;
    final hasMessage = message?.trim().isNotEmpty ?? false;

    return SoftCard(
      key: const Key('today_remote_notice_banner'),
      color: palette.primaryContainer,
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: ExcludeSemantics(
              child: Icon(
                Icons.campaign_outlined,
                size: 22,
                color: palette.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasTitle)
                  Text(
                    title!.trim(),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: palette.onPrimaryContainer,
                    ),
                  ),
                if (hasTitle && hasMessage) const SizedBox(height: 4),
                if (hasMessage)
                  Text(
                    message!.trim(),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.onPrimaryContainer,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            key: const Key('dismiss_remote_notice_button'),
            tooltip: 'Dismiss notice',
            onPressed: onDismiss,
            icon: Icon(Icons.close, color: palette.onPrimaryContainer),
          ),
        ],
      ),
    );
  }
}
