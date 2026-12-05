import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A thin determinate bar, [value] from 0 to 1 (clamped). Hidden from
/// semantics: the text next to it must say the same in words.
class SlimProgressBar extends StatelessWidget {
  /// Creates a bar filled to [value] in [color] (primary when null).
  const SlimProgressBar({required this.value, this.color, super.key});

  /// Filled fraction; values above 1 read as full.
  final double value;

  /// Bar colour; the theme's primary when null.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Spacing.xs),
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0),
          minHeight: Sizes.slimBar,
          color: color,
        ),
      ),
    );
  }
}
