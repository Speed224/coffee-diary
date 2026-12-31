import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'handed.dart';
import 'icon_action_button.dart';
import 'tokens.dart';

/// The row riding on the open keyboard of a form: Save at the hand's side and
/// [CloseKeyboardButton] beside it (R25), so one tap saves and "close" is
/// never mistaken for it. The brew timer bar shows the same two buttons in
/// its own compact row.
class KeyboardSaveBar extends StatelessWidget {
  /// Creates the row; a null [onSave] disables Save.
  const KeyboardSaveBar({required this.onSave, super.key});

  /// Saves the form.
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) => HandedActionArea(
    dense: true,
    child: HandedActionPair(
      primary: IconActionButton.save(
        onPressed: onSave,
        style: IconButton.styleFrom(minimumSize: Sizes.compactPill),
      ),
      secondary: const CloseKeyboardButton(),
    ),
  );
}

/// Ends the editing and closes the keyboard, nothing else.
class CloseKeyboardButton extends StatelessWidget {
  /// Creates the button.
  const CloseKeyboardButton({super.key});

  @override
  Widget build(BuildContext context) => IconActionButton(
    icon: Icons.keyboard_hide_outlined,
    label: context.l10n.commonCloseKeyboard,
    tonal: true,
    onPressed: () => FocusManager.instance.primaryFocus?.unfocus(),
  );
}
