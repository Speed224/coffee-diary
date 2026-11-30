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
  // Not awaited: the dialog lives until the task is done.
  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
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
  try {
    return await task();
  } finally {
    if (navigator.mounted) navigator.pop();
    await dialog;
  }
}
