import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/local_settings_controller.dart';
import '../theme/app_theme.dart';

/// Heart icon button that toggles a study's device-local favourite state.
///
/// Uses the `"Save as favourite"` accessibility label with `toggled` state so
/// screen readers announce both the action and whether the day is currently
/// saved. Touch target is always at least 48 x 48 dp.
class FavouriteStudyButton extends StatelessWidget {
  const FavouriteStudyButton({
    super.key,
    required this.studyNumber,
    required this.settingsController,
  });

  final int studyNumber;
  final LocalSettingsController? settingsController;

  @override
  Widget build(BuildContext context) {
    final controller = settingsController;
    if (controller == null) {
      return const SizedBox.shrink();
    }
    final palette = AppTheme.paletteOf(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final isFav = controller.isFavourite(studyNumber);
        return Semantics(
          button: true,
          toggled: isFav,
          label: 'Save as favourite',
          excludeSemantics: true,
          child: IconButton(
            tooltip: isFav ? 'Saved as favourite' : 'Save as favourite',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => unawaited(controller.toggleFavourite(studyNumber)),
            icon: Icon(
              isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: isFav ? palette.primary : palette.secondaryInk,
            ),
          ),
        );
      },
    );
  }
}
