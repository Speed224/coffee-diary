import 'package:material_ui/material_ui.dart';

/// Asks a yes/no question; returns true only when confirmed (false on dismiss).
///
/// [message] is optional (no body when null); [cancelLabel] defaults to the
/// platform's Cancel. With [acknowledge] a checkbox with that label must be
/// ticked before the confirm button works, and Cancel takes the focus (for
/// what cannot be undone).
Future<bool> showConfirmDialog({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  String? message,
  String? cancelLabel,
  bool destructive = false,
  String? acknowledge,
}) async {
  var ticked = false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final scheme = Theme.of(context).colorScheme;
        final text = message == null ? null : Text(message);
        return AlertDialog(
          title: Text(title),
          scrollable: acknowledge != null,
          content: acknowledge == null
              ? text
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ?text,
                    CheckboxListTile(
                      value: ticked,
                      onChanged: (v) => setState(() => ticked = v ?? false),
                      title: Text(acknowledge),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                ),
          actions: [
            TextButton(
              autofocus: acknowledge != null,
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                cancelLabel ??
                    MaterialLocalizations.of(context).cancelButtonLabel,
              ),
            ),
            FilledButton(
              style: destructive
                  ? FilledButton.styleFrom(
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                    )
                  : null,
              onPressed: acknowledge == null || ticked
                  ? () => Navigator.of(context).pop(true)
                  : null,
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    ),
  );
  return confirmed ?? false;
}
