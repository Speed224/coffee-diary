import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Two form fields side by side, equal widths, top-aligned (so an error
/// under one does not shift the other).
class FieldPair extends StatelessWidget {
  /// Creates the row of [a] (start) and [b] (end).
  const FieldPair(this.a, this.b, {super.key});

  /// The field at the start.
  final Widget a;

  /// The field at the end.
  final Widget b;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Spacing.m,
    children: [
      Expanded(child: a),
      Expanded(child: b),
    ],
  );
}
