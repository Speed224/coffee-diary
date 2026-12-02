import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Runs [task] behind a modal dialog (spinner and [message]) that cannot be
/// dismissed and ignores the back gesture; closes it when the task ends and
/// rethrows whatever the task threw.
///
/// While [status] holds a text it replaces [message] (live progress). With
/// [onCancel] the dialog has a Cancel button that calls it once; the task is
/// expected to end soon after.
Future<T> runWithProgress<T>(
  BuildContext context, {
  required String message,
  required Future<T> Function() task,
  ValueListenable<String?>? status,
  VoidCallback? onCancel,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: _ProgressDialog(
        message: message,
        status: status,
        onCancel: onCancel,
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

class _ProgressDialog extends StatefulWidget {
  const _ProgressDialog({
    required this.message,
    required this.status,
    required this.onCancel,
  });

  final String message;
  final ValueListenable<String?>? status;
  final VoidCallback? onCancel;

  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  bool _cancelled = false;

  Widget _content(String message) => Semantics(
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
  );

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    final onCancel = widget.onCancel;
    return AlertDialog(
      content: status == null
          ? _content(widget.message)
          : ValueListenableBuilder<String?>(
              valueListenable: status,
              builder: (context, text, _) => _content(text ?? widget.message),
            ),
      actions: onCancel == null
          ? null
          : [
              TextButton(
                onPressed: _cancelled
                    ? null
                    : () {
                        setState(() => _cancelled = true);
                        onCancel();
                      },
                child: Text(
                  MaterialLocalizations.of(context).cancelButtonLabel,
                ),
              ),
            ],
    );
  }
}
