import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/app_settings.dart';
import '../settings/settings_providers.dart';
import 'safe_bottom.dart';
import 'tokens.dart';

/// How far a centered handedness shifts its actions off the middle, as an
/// [Alignment.x]: the free space beside an action splits 40 / 60 (a FAB on a
/// 360 dp screen centres at ~42 % / ~58 % of the width).
const double handedCenterShift = 0.2;

/// Physical placement of primary actions for each [Handedness].
///
/// One rule: every handedness is a side (left or right: button order, column
/// edge, nav order) plus an anchor. Left and right anchor at the screen
/// edge (x = -1 / 1); center-left and center-right keep their side's layout
/// and anchor at x = -[handedCenterShift] / +[handedCenterShift].
extension HandedLayout on Handedness {
  /// Whether this is a left-hand layout (left or center-left).
  bool get leftSide => this == Handedness.left || this == Handedness.centerLeft;

  /// Whether the actions sit near the middle (center-left, center-right).
  bool get centered =>
      this == Handedness.centerLeft || this == Handedness.centerRight;

  /// Physical alignment (a hand does not mirror in RTL).
  Alignment get alignment =>
      Alignment((centered ? handedCenterShift : 1) * (leftSide ? -1 : 1), 0);

  /// The side's edge (physical left or right), centered or not: where an
  /// inline secondary button sits in its row ([HandedAlign]).
  Alignment get sideAlignment =>
      leftSide ? Alignment.centerLeft : Alignment.centerRight;

  /// Cross-axis alignment of a column of actions (start is physical left):
  /// the side's edge, centered or not.
  CrossAxisAlignment get crossAxis =>
      leftSide ? CrossAxisAlignment.start : CrossAxisAlignment.end;

  /// Direction of a group of floating buttons: a column at the screen edge,
  /// one row in the centered modes (owner, round 3), where a column would
  /// cover the middle of the list.
  Axis get fabAxis => centered ? Axis.horizontal : Axis.vertical;

  /// Branch indexes in physical left-to-right order: a right-hand layout puts
  /// the first branch at the right edge; a left-hand one keeps the order.
  List<int> navOrder(int count) => [
    for (var i = 0; i < count; i++) leftSide ? i : count - 1 - i,
  ];

  /// Empty space at each outer edge of a bottom navigation [width] wide.
  ///
  /// Centered modes pack [count] destinations of [item] dp in the middle
  /// (never below the full width); left and right use the whole bar.
  double navSideInset({
    required double width,
    required int count,
    required double item,
  }) => centered ? ((width - count * item) / 2).clamp(0, width / 2) : 0;

  /// FAB location matching this handedness.
  FloatingActionButtonLocation get fabLocation =>
      HandedFabLocation(alignment.x);
}

/// An inline secondary button (Clear times, Read the label, Show all, Open
/// map) on the hand's side of its row: the left or right edge
/// ([HandedLayout.sideAlignment]); the centered modes keep their side.
/// Only as tall as [child].
class HandedAlign extends ConsumerWidget {
  /// Aligns [child].
  const HandedAlign({required this.child, super.key});

  /// The button.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
    alignment: ref.watch(handednessProvider).sideAlignment,
    heightFactor: 1,
    child: child,
  );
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
    final left = Spacing.edgeSafe + geometry.minInsets.left;
    final right =
        geometry.scaffoldSize.width -
        fab -
        Spacing.edgeSafe -
        geometry.minInsets.right;
    return left + (right - left) * (x + 1) / 2;
  }

  @override
  bool operator ==(Object other) => other is HandedFabLocation && other.x == x;

  @override
  int get hashCode => x.hashCode;
}

/// A main FAB with a smaller [secondary] FAB, placed as one group at
/// `handedness.fabLocation`.
///
/// Along [HandedLayout.fabAxis]: at the edges a column (secondary above,
/// both on the side's edge); centered, one row with the secondary on the
/// primary's inner side (right of it for center-left, left of it for
/// center-right), like [HandedActionPair]. Physical order, no RTL mirroring.
class HandedFabGroup extends ConsumerWidget {
  /// Creates the group; without [secondary] only the primary shows.
  const HandedFabGroup({required this.primary, this.secondary, super.key});

  /// The main FAB.
  final Widget primary;

  /// The smaller companion FAB; null for none.
  final Widget? secondary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final secondary = this.secondary;
    if (secondary == null) return primary;
    final hand = ref.watch(handednessProvider);
    final axis = hand.fabAxis;
    final row = axis == Axis.horizontal;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Flex(
        direction: axis,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: row ? CrossAxisAlignment.center : hand.crossAxis,
        spacing: Spacing.m,
        children: row && hand.leftSide
            ? [primary, secondary]
            : [secondary, primary],
      ),
    );
  }
}

/// The look of a bottom action bar: a `surfaceContainer` surface with a 1 dp
/// `outlineVariant` top border, so the bar reads as separate from the page in
/// both themes. Adds no height (the border paints over the child's padding).
///
/// [HandedActionArea] frames itself; wrap a taller bar (the brew timer) in
/// one frame and its inner [HandedActionArea] stays bare.
class ActionBarFrame extends StatelessWidget {
  /// Frames [child].
  const ActionBarFrame({required this.child, super.key});

  /// The bar content.
  final Widget child;

  /// Whether [context] already sits in a frame.
  static bool framed(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Framed>() != null;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      shape: Border(top: BorderSide(color: scheme.outlineVariant)),
      child: _Framed(child: child),
    );
  }
}

class _Framed extends InheritedWidget {
  const _Framed({required super.child});

  @override
  bool updateShouldNotify(_Framed oldWidget) => false;
}

/// Places in-page actions (the timer, Fill, Merge) in the thumb zone.
///
/// At the bottom of a page it is an [ActionBarFrame] bar, which is only for
/// several actions: Save alone is a floating button (`IconFab.save`, as in
/// `FormPage`), never a bar (owner, round 7). Inside another
/// frame or a sheet (whose [SafeBottom] already cleared the bottom) it adds
/// no surface of its own.
class HandedActionArea extends ConsumerWidget {
  /// Wraps [child] aligned to the user's handedness.
  const HandedActionArea({required this.child, this.dense = false, super.key});

  /// Halves the vertical padding (compact bars above the keyboard).
  final bool dense;

  /// The primary action.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final area = SafeArea(
      bottom: false,
      // Clear of the system inset and of rounded corners (none inside a
      // sheet, whose SafeBottom already cleared them).
      child: SafeBottom(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: Spacing.edgeSafe,
            vertical: dense ? Spacing.s : Spacing.m,
          ),
          child: Align(
            // Full width (so alignment works) but only the child's height: an
            // Align without a heightFactor expands to all available height,
            // which fills a bottomNavigationBar slot and leaves the body 0
            // high.
            heightFactor: 1,
            alignment: ref.watch(handednessProvider).alignment,
            child: child,
          ),
        ),
      ),
    );
    final bare = ActionBarFrame.framed(context) || SafeBottom.cleared(context);
    return bare ? area : ActionBarFrame(child: area);
  }
}

/// A primary action with an optional smaller [secondary] beside it.
///
/// Meant inside a [HandedActionArea]: a row with the secondary on the inner
/// side of the primary (left of it for a right-hand layout, right of it for a
/// left-hand one), `Spacing.m` apart. [more] small actions follow the
/// secondary inwards (a multi-action bar, e.g. the timer's Undo and Reset).
/// An optional [inner] widget goes beyond them on the same side, at its
/// natural size. The physical order does
/// not mirror in RTL. The primary gets twice the share of the secondary when
/// space is short, so its label scales instead of overflowing.
class HandedActionPair extends ConsumerWidget {
  /// Creates the pair; without [secondary] only the primary shows.
  const HandedActionPair({
    required this.primary,
    this.secondary,
    this.more = const [],
    this.inner,
    super.key,
  });

  /// The big action, on the outer side.
  final Widget primary;

  /// The smaller companion, on the inner side; null for none.
  final Widget? secondary;

  /// Further small actions inwards of [secondary], outer to inner.
  final List<Widget> more;

  /// A non-action widget (e.g. the elapsed time) on the innermost side.
  final Widget? inner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (secondary == null && more.isEmpty && inner == null) return primary;
    final left = ref.watch(handednessProvider).leftSide;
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
      for (final w in more) Directionality(textDirection: text, child: w),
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

/// A primary button with a [secondary] beside it, for cards and sheets.
///
/// The pair sits at the hand's anchor (`handedness.alignment`) with the
/// secondary on the primary's inner side; when the row does not fit (narrow
/// cards, long labels, large text) the two stack with the primary at the
/// bottom, on the side's edge (centered for center-left / center-right).
/// The physical order does not mirror in RTL. Unlike [HandedActionPair] it
/// never squeezes a label: it wraps.
class HandedButtonBar extends ConsumerWidget {
  /// Creates the bar.
  const HandedButtonBar({
    required this.primary,
    required this.secondary,
    super.key,
  });

  /// The main action, on the hand's side.
  final Widget primary;

  /// The companion action, on the inner side.
  final Widget secondary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hand = ref.watch(handednessProvider);
    // A row that fits is only as wide as its buttons, so the Align places it
    // at the anchor. A left-hand layout runs right-to-left, so the primary
    // (last) lands on the left; stacked, it is at the bottom.
    return Align(
      alignment: hand.alignment,
      heightFactor: 1,
      child: OverflowBar(
        spacing: Spacing.s,
        overflowSpacing: Spacing.s,
        textDirection: hand.leftSide ? TextDirection.rtl : TextDirection.ltr,
        overflowAlignment: hand.centered
            ? OverflowBarAlignment.center
            : OverflowBarAlignment.end,
        children: [secondary, primary],
      ),
    );
  }
}
