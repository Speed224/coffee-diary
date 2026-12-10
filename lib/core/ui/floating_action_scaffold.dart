import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/settings_providers.dart';
import 'handed.dart';
import 'tokens.dart';

/// A page whose one bottom action floats at `handedness.pageFabLocation` (at
/// the shell FAB's height, lifted by `Sizes.navBar`), with no bar under it
/// (owner, round 7): a form's Save (`FormPage`), the label
/// review's Fill / Continue (`LabelFab`), the brew detail's Rate, the add
/// button of a list or detail page.
///
/// The [action] hides while the soft keyboard is open (a button floating on
/// the keyboard reads as "confirm this field") and, like the shell's FABs,
/// appears and goes with no animation: the slot is never null, so no exiting
/// copy lingers. Being outside the body, it acts on the first tap even while
/// a field is being edited (owner, round 6). Scrolling bodies end with
/// [clearance] so the action never covers their last row.
class FloatingActionScaffold extends ConsumerWidget {
  /// Creates the page.
  const FloatingActionScaffold({
    required this.body,
    this.appBar,
    this.action,
    this.bottomNavigationBar,
    super.key,
  });

  /// The app bar.
  final PreferredSizeWidget? appBar;

  /// The page content.
  final Widget body;

  /// The floating action; null for none.
  final Widget? action;

  /// A bar of several actions (the brew timer) instead of a floating one.
  final Widget? bottomNavigationBar;

  /// Bottom padding of a scrolling body under the floating action, read from
  /// the page's [context] (above the Scaffold, so it holds the system inset).
  static double clearance(BuildContext context) =>
      Sizes.fabClearance + Sizes.navBar + MediaQuery.paddingOf(context).bottom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final action = this.action;
    final hand = ref.watch(handednessProvider);
    return Scaffold(
      appBar: appBar,
      body: body,
      floatingActionButton: action == null || keyboard
          ? const SizedBox.shrink()
          : action,
      floatingActionButtonAnimator: FloatingActionButtonAnimator.noAnimation,
      floatingActionButtonLocation: bottomNavigationBar == null
          ? hand.pageFabLocation
          : hand.fabLocation,
      bottomNavigationBar: bottomNavigationBar,
    );
  }
}
