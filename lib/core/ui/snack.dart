import 'package:material_ui/material_ui.dart';

/// Shows [message] in a SnackBar on the nearest messenger.
void snack(BuildContext context, String message, {SnackBarAction? action}) =>
    snackOn(ScaffoldMessenger.of(context), message, action: action);

/// Shows [message] on [messenger], replacing any current SnackBar.
void snackOn(
  ScaffoldMessengerState messenger,
  String message, {
  SnackBarAction? action,
}) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message), action: action));
