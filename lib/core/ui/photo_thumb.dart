import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A small square picture (Stock card, review sides). With [onTap] it is a
/// button of at least 48 dp; a missing or unreadable file shows [fallback] or a neutral box.
class PhotoThumb extends StatelessWidget {
  /// Creates the thumbnail.
  const PhotoThumb({
    required this.file,
    this.fallback,
    this.size = 56,
    this.onTap,
    this.semanticLabel,
    super.key,
  });

  /// The picture, or null for none.
  final File? file;

  /// Shown when there is no picture or it cannot be read (the generated
  /// label of a coffee); null shows a neutral box.
  final Widget? fallback;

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
    Widget neutral() =>
        fallback ??
        ColoredBox(
          color: scheme.surfaceContainerHigh,
          child: Icon(
            Icons.image_not_supported_outlined,
            color: scheme.onSurfaceVariant,
          ),
        );
    final box = ClipRRect(
      borderRadius: BorderRadius.circular(Radii.field),
      child: SizedBox.square(
        dimension: size,
        child: file == null
            ? neutral()
            : Image.file(
                file!,
                fit: BoxFit.cover,
                cacheWidth: (size * dpr).round(),
                errorBuilder: (_, _, _) => neutral(),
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
