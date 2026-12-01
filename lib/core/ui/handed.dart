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

  /// Cross-axis alignment of a column of actions (start is physical left).
  CrossAxisAlignment get crossAxis => switch (this) {
    Handedness.left => CrossAxisAlignment.start,
    Handedness.center => CrossAxisAlignment.center,
    Handedness.right => CrossAxisAlignment.end,
  };

  /// Branch indexes in physical left-to-right order: right-handed puts the
  /// first branch at the right edge; left and center keep the branch order.
  List<int> navOrder(int count) => [
    for (var i = 0; i < count; i++)
      this == Handedness.right ? count - 1 - i : i,
  ];

  /// Empty space at each outer edge of a bottom navigation [width] wide.
  ///
  /// Center packs [count] destinations of [item] dp in the middle (never
  /// below the full width); left and right use the whole bar.
  double navSideInset({
    required double width,
    required int count,
    required double item,
  }) => this == Handedness.center
      ? ((width - count * item) / 2).clamp(0, width / 2)
      : 0;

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
/// it for left), `Spacing.m` apart. An optional [inner] widget goes beyond the
/// secondary on the same side, at its natural size. The physical order does
/// not mirror in RTL. The primary gets twice the share of the secondary when
/// space is short, so its label scales instead of overflowing.
class HandedActionPair extends ConsumerWidget {
  /// Creates the pair; without [secondary] only the primary shows.
  const HandedActionPair({
    required this.primary,
    this.secondary,
    this.inner,
    super.key,
  });

  /// The big action, on the outer side.
  final Widget primary;

  /// The smaller companion, on the inner side; null for none.
  final Widget? secondary;

  /// A non-action widget (e.g. the elapsed time) on the innermost side.
  final Widget? inner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (secondary == null && inner == null) return primary;
    final left = ref.watch(handednessProvider) == Handedness.left;
    final text = Directionality.of(context);
    Widget cell(Widget w, int flex) => Flexible(
      flex: flex,
      child: Directionality(textDirection: text, child: w),
    );
    // Outer to inner.
    final children = [
      cell(primary, 2),
      ?(secondary == null
          ? null
          : Directionality(textDirection: text, child: secondary!)),
      ?(inner == null
          ? null
          : Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Directionality(textDirection: text, child: inner!),
              ),
            )),
    ];
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: Spacing.m,
        children: left ? children : children.reversed.toList(),
      ),
    );
  }
}
