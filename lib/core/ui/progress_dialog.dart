import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Runs [task] behind a modal dialog (spinner and [message]) that cannot be
/// dismissed and ignores the back gesture; closes it when the task ends and
/// rethrows whatever the task threw.
Future<T> runWithProgress<T>(
  BuildContext context, {
  required String message,
  required Future<T> Function() task,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Semantics(
          liveRegion: true,
          label: message,
          child: Row(
            children: [
              const SizedBox.square(
                dimension: Sizes.minTouch,
                child: Padding(
                  padding: EdgeInsets.all(Spacing.s),
                  child: CircularProgressIndicator(),
                ),
              ),
              const SizedBox(width: Spacing.m),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    ),
  );
  // Not awaited: the dialog lives until the task is done.
  final dialog = navigator.push(route);
  try {
    return await task();
  } finally {
    // Remove our own route: whatever is on top may be another page.
    if (route.isActive) navigator.removeRoute(route);
    await dialog;
  }
}
