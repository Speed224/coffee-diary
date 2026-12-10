import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Keeps [child] clear of the screen's bottom edge: the system inset (home
/// indicator, gesture or button navigation) plus [Spacing.s] for rounded
/// screen corners, which cut content even where the inset is 0.
///
/// The one helper for everything anchored at the bottom: sheets (through
/// [showSafeSheet]), bottom action bars (`HandedActionArea`) and the like.
/// While the keyboard is up there is no corner to clear: [avoidKeyboard]
/// pads by the keyboard instead (sheets, which nothing else lifts), otherwise
/// nothing is added. A [SafeBottom] inside another adds nothing: the bottom
/// is already cleared.
class SafeBottom extends StatelessWidget {
  /// Pads [child] at the bottom.
  const SafeBottom({
    required this.child,
    this.avoidKeyboard = false,
    super.key,
  });

  /// Pads by the keyboard height while it is up.
  final bool avoidKeyboard;

  /// The bottom-anchored content.
  final Widget child;

  /// Whether [context] sits inside a [SafeBottom] (a sheet, a bottom bar).
  static bool cleared(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Cleared>() != null;

  /// The bottom padding a [SafeBottom] adds in [context].
  static double of(BuildContext context, {bool avoidKeyboard = false}) {
    if (cleared(context)) return 0;
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    if (keyboard > 0) return avoidKeyboard ? keyboard : 0;
    return media.padding.bottom + Spacing.s;
  }

  @override
  Widget build(BuildContext context) {
    if (cleared(context)) return child;
    return Padding(
      padding: EdgeInsets.only(
        bottom: of(context, avoidKeyboard: avoidKeyboard),
      ),
      child: MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: avoidKeyboard,
          child: _Cleared(child: child),
        ),
      ),
    );
  }
}

class _Cleared extends InheritedWidget {
  const _Cleared({required super.child});

  @override
  bool updateShouldNotify(_Cleared oldWidget) => false;
}

/// [showModalBottomSheet] with the app's defaults: scroll controlled, below
/// the status bar, and its content in a [SafeBottom] that also avoids the
/// keyboard. Every sheet of the app opens through this, on the root navigator
/// so it covers the shell's buttons, search bar and navigation too.
Future<T?> showSafeSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool showDragHandle = false,
  BoxConstraints? constraints,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: showDragHandle,
  constraints: constraints,
  builder: (context) =>
      SafeBottom(avoidKeyboard: true, child: builder(context)),
);
