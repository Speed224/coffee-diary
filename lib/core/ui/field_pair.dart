import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Two form fields side by side, equal widths, top-aligned (so an error
/// under one does not shift the other).
///
/// The keyboard key of a number or time field closes the keyboard (R25), but
/// in [a] it moves on to [b]: see [inputAction].
class FieldPair extends StatelessWidget {
  /// Creates the row of [a] (start) and [b] (end).
  const FieldPair(this.a, this.b, {super.key});

  /// The field at the start.
  final Widget a;

  /// The field at the end.
  final Widget b;

  /// The keyboard action of a number or time field at [context]: Next at the
  /// start of a pair, Done (which closes the keyboard) anywhere else.
  static TextInputAction inputAction(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_PairStart>() == null
      ? TextInputAction.done
      : TextInputAction.next;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Spacing.m,
    children: [
      Expanded(child: _PairStart(child: a)),
      Expanded(child: b),
    ],
  );
}

class _PairStart extends InheritedWidget {
  const _PairStart({required super.child});

  @override
  bool updateShouldNotify(_PairStart oldWidget) => false;
}
