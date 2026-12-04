import 'package:material_ui/material_ui.dart';

import '../stock/label_color.dart';
import 'theme.dart';

/// A small round sample of a label colour (the colour picker's rows and
/// field); a hairline keeps the light swatches visible on the surface.
class LabelSwatchDot extends StatelessWidget {
  /// Shows [color].
  const LabelSwatchDot({required this.color, this.size = 24, super.key});

  /// The swatch drawn.
  final LabelColor color;

  /// Diameter in dp.
  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: labelSwatchOf(color).background,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: SizedBox.square(dimension: size),
  );
}
