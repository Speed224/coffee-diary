import 'package:material_ui/material_ui.dart';

import '../ui/tokens.dart';
import 'method_icon.dart';

/// Share of the icon box an emoji's font size takes, so an emoji looks as
/// large as a Material glyph (which leaves a margin inside its box).
const double _emojiScale = 0.85;

/// Draws a method icon (ADR-0048): a library icon as an [Icon], an emoji as
/// text of the same visual size, centred and never tinted. The one widget for
/// every place a method icon shows.
class MethodIconView extends StatelessWidget {
  /// Draws [value] in a [size] box (the ambient icon size when null).
  const MethodIconView(
    this.value, {
    this.size,
    this.color,
    this.semanticLabel,
    super.key,
  });

  /// The icon to draw.
  final MethodIconValue value;

  /// Box side; defaults to the ambient [IconTheme] size.
  final double? size;

  /// Tint of a library icon; emoji keep their own colours.
  final Color? color;

  /// Accessible name; null leaves the icon decorative.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final side = size ?? IconTheme.of(context).size ?? Sizes.icon;
    return switch (value) {
      final MethodIcon icon => Icon(
        icon.glyph,
        size: side,
        color: color,
        semanticLabel: semanticLabel,
      ),
      final MethodEmoji emoji => Semantics(
        label: semanticLabel,
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: side,
          child: Center(
            child: FittedBox(
              child: Text(
                emoji.emoji,
                maxLines: 1,
                // The box sets the size; text scaling would only overflow it.
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: side * _emojiScale, height: 1),
              ),
            ),
          ),
        ),
      ),
    };
  }
}
