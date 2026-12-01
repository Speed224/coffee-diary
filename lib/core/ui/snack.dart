import 'package:material_ui/material_ui.dart';

/// How long a SnackBar with an action (Undo, Rate, ...) stays before it hides.
const Duration snackActionDuration = Duration(seconds: 6);

/// Shows [message] in a SnackBar on the nearest messenger.
void snack(
  BuildContext context,
  String message, {
  SnackBarAction? action,
  Duration? duration,
}) => snackOn(
  ScaffoldMessenger.of(context),
  message,
  action: action,
  duration: duration,
);

/// Shows [message] on [messenger], replacing any current SnackBar.
///
/// Every SnackBar auto-dismisses (newer Flutter keeps ones with an action
/// until dismissed): [duration] defaults to [snackActionDuration] with an
/// [action], to the Material default without.
void snackOn(
  ScaffoldMessengerState messenger,
  String message, {
  SnackBarAction? action,
  Duration? duration,
}) {
  final shown = duration ?? (action != null ? snackActionDuration : null);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      shown == null
          ? SnackBar(content: Text(message), action: action, persist: false)
          : SnackBar(
              content: Text(message),
              action: action,
              duration: shown,
              persist: false,
            ),
    );
}
