import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/app_settings.dart';
import '../settings/settings_providers.dart';
import 'tokens.dart';

/// Physical placement of primary actions for each [Handedness].
extension HandedLayout on Handedness {
  /// Physical alignment (a hand does not mirror in RTL).
  Alignment get alignment => switch (this) {
    Handedness.left => Alignment.centerLeft,
    Handedness.center => Alignment.center,
    Handedness.right => Alignment.centerRight,
  };

  /// FAB location matching this handedness.
  FloatingActionButtonLocation get fabLocation =>
      HandedFabLocation(alignment.x);
}

/// Float position along the bottom edge, between physical left and right.
class HandedFabLocation extends StandardFabLocation with FabFloatOffsetY {
  /// [x] is -1 (left) to 1 (right).
  const HandedFabLocation(this.x);

  /// Horizontal position in [-1, 1].
  final double x;

  @override
  double getOffsetX(ScaffoldPrelayoutGeometry geometry, double adjustment) {
    final fab = geometry.floatingActionButtonSize.width;
    final left = Spacing.m + geometry.minInsets.left;
    final right =
        geometry.scaffoldSize.width -
        fab -
        Spacing.m -
        geometry.minInsets.right;
    return left + (right - left) * (x + 1) / 2;
  }

  @override
  bool operator ==(Object other) => other is HandedFabLocation && other.x == x;

  @override
  int get hashCode => x.hashCode;
}

/// Places an in-page primary action (save, add, timer) in the thumb zone.
class HandedActionArea extends ConsumerWidget {
  /// Wraps [child] aligned to the user's handedness.
  const HandedActionArea({required this.child, this.dense = false, super.key});

  /// Halves the vertical padding (compact bars above the keyboard).
  final bool dense;

  /// The primary action.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SafeArea(
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: Spacing.m,
        vertical: dense ? Spacing.s : Spacing.m,
      ),
      child: Align(
        // Full width (so alignment works) but only the child's height: an
        // Align without a heightFactor expands to all available height, which
        // fills a bottomNavigationBar slot and leaves the body 0 height.
        heightFactor: 1,
        alignment: ref.watch(handednessProvider).alignment,
        child: child,
      ),
    ),
  );
}

/// A primary action with an optional smaller [secondary] beside it.
///
/// Meant inside a [HandedActionArea]: a row with the secondary on the inner
/// side of the primary (left of it for right and center handedness, right of
/// it for left), `Spacing.m` apart. The physical order does not mirror in RTL.
class HandedActionPair extends ConsumerWidget {
  /// Creates the pair; without [secondary] only the primary shows.
  const HandedActionPair({required this.primary, this.secondary, super.key});

  /// The big action, on the outer side.
  final Widget primary;

  /// The smaller companion, on the inner side; null for none.
  final Widget? secondary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final second = secondary;
    if (second == null) return primary;
    final left = ref.watch(handednessProvider) == Handedness.left;
    final text = Directionality.of(context);
    Widget cell(Widget w) => Flexible(
      child: Directionality(textDirection: text, child: w),
    );
    final children = [
      cell(left ? primary : second),
      cell(left ? second : primary),
    ];
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: Spacing.m,
        children: children,
      ),
    );
  }
}
