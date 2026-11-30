import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A small square picture (Stock card, review sides). With [onTap] it is a
/// button of at least 48 dp; a missing or unreadable file shows a neutral box.
class PhotoThumb extends StatelessWidget {
  /// Creates the thumbnail.
  const PhotoThumb({
    required this.file,
    this.size = 56,
    this.onTap,
    this.semanticLabel,
    super.key,
  });

  /// The picture.
  final File file;

  /// Side in dp.
  final double size;

  /// Called on tap; null = not interactive.
  final VoidCallback? onTap;

  /// Screen reader label.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final box = ClipRRect(
      borderRadius: BorderRadius.circular(Radii.field),
      child: SizedBox.square(
        dimension: size,
        child: Image.file(
          file,
          fit: BoxFit.cover,
          cacheWidth: (size * dpr).round(),
          errorBuilder: (_, _, _) => ColoredBox(
            color: scheme.surfaceContainerHigh,
            child: Icon(
              Icons.image_not_supported_outlined,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
    final tap = size < Sizes.minTouch ? Sizes.minTouch : size;
    return Semantics(
      image: true,
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: onTap == null
          ? box
          : SizedBox.square(
              dimension: tap,
              child: InkWell(
                borderRadius: BorderRadius.circular(Radii.field),
                onTap: onTap,
                child: Center(child: box),
              ),
            ),
    );
  }
}
