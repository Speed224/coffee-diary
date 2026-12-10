import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/icon_action_button.dart';
import '../../../../core/ui/tokens.dart';
import 'origins_map.dart';

/// The + and − buttons over the origins map (48 dp each, stacked); each is
/// disabled at its zoom limit.
class MapZoomButtons extends StatelessWidget {
  /// Creates the buttons for [controller].
  const MapZoomButtons({
    required this.controller,
    required this.minZoom,
    required this.maxZoom,
    required this.onZoom,
    super.key,
  });

  /// The map's transformation; the buttons follow its zoom.
  final TransformationController controller;

  /// Zoom at which − is disabled.
  final double minZoom;

  /// Zoom at which + is disabled.
  final double maxZoom;

  /// Called with true for zoom in, false for zoom out.
  final ValueChanged<bool> onZoom;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final zoom = controller.value.storage[0];
        return Column(
          mainAxisSize: MainAxisSize.min,
          spacing: Spacing.xs,
          children: [
            IconActionButton(
              tonal: true,
              icon: Icons.add,
              label: l10n.mapZoomIn,
              onPressed: zoom < maxZoom - mapZoomEpsilon
                  ? () => onZoom(true)
                  : null,
            ),
            IconActionButton(
              tonal: true,
              icon: Icons.remove,
              label: l10n.mapZoomOut,
              onPressed: zoom > minZoom + mapZoomEpsilon
                  ? () => onZoom(false)
                  : null,
            ),
          ],
        );
      },
    );
  }
}

/// The short "Tap a coloured country" line under the interactive map.
class MapHint extends StatelessWidget {
  /// Creates the line with [text].
  const MapHint(this.text, {super.key});

  /// The hint.
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.m,
        vertical: Spacing.s,
      ),
      child: Row(
        spacing: Spacing.s,
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.touch_app_outlined,
              size: theme.textTheme.bodyLarge?.fontSize,
              color: color,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
