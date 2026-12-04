import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// The photo area at the top of a form or detail: a 4:3 picture, full width,
/// at most [maxHeight] tall; empty (or unreadable) it shows a camera icon and
/// [addLabel]. The whole area is one tap target; with a null [onTap] it is
/// an inert, neutral placeholder (e.g. "Photo unavailable").
class PhotoField extends StatelessWidget {
  /// Creates the area; a null [file] shows the empty state.
  const PhotoField({
    required this.file,
    required this.addLabel,
    required this.semanticLabel,
    required this.onTap,
    this.fallback,
    super.key,
  });

  /// Tallest the area gets, in dp.
  static const double maxHeight = 220;

  /// The decoded-at-display-size image of [file] in an area [width] dp wide;
  /// [precache] uses the same key, so a precached photo shows at once.
  static ImageProvider imageOf(File file, double width, double dpr) =>
      ResizeImage.resizeIfNeeded((width * dpr).round(), null, FileImage(file));

  /// Starts decoding [file] for an area [width] dp wide (e.g. the detail
  /// photo of a list row), so opening the detail does not wait for it.
  static Future<void> precache(BuildContext context, File file, double width) =>
      precacheImage(
        imageOf(file, width, MediaQuery.devicePixelRatioOf(context)),
        context,
        onError: (_, _) {},
      );

  /// The picture, or null for none.
  final File? file;

  /// Text of the empty state ("Add a photo").
  final String addLabel;

  /// Screen reader label of the picture.
  final String semanticLabel;

  /// Called when the area is tapped; null makes it non-interactive.
  final VoidCallback? onTap;

  /// Shown instead of the empty state when there is no picture or it cannot
  /// be read (e.g. the generated label of a coffee); null keeps the empty
  /// state.
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = (width * 3 / 4).clamp(Sizes.minTouch, maxHeight);
        Widget empty() => ColoredBox(
          color: theme.colorScheme.surfaceContainerHigh,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  onTap == null
                      ? Icons.image_not_supported_outlined
                      : Icons.photo_camera_outlined,
                  size: Sizes.emptyStateIcon,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: Spacing.s),
                Text(
                  addLabel,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
        final image = file == null
            ? fallback ?? empty()
            : Image(
                image: imageOf(file!, width, dpr),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback ?? empty(),
              );
        return Semantics(
          button: onTap != null,
          label: file == null && fallback == null ? addLabel : semanticLabel,
          excludeSemantics: true,
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.card),
            child: SizedBox(
              height: height,
              width: width,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  image,
                  if (onTap != null)
                    Positioned.fill(
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(onTap: onTap),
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
