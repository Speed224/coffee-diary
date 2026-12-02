import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/icon_action_button.dart';
import '../../../../core/ui/tokens.dart';

/// What a timer-bar button shows and does. Every timer button is icon-only
/// (R8): [label] is its tooltip (long press) and its semantic name.
/// [crossed] slashes the icon (`CrossedIcon`).
typedef TimerActionSpec = ({
  IconData icon,
  String label,
  VoidCallback? onTap,
  bool crossed,
});

/// A button of the timer bar: the big pill when [big], else a 48 dp tonal
/// button (Pause, Resume, Undo, Reset, Save before start). [compact]
/// (keyboard open) shrinks the pill. The bar plays its own feedback, so the
/// button's is off. [bloom] paints the pill in the bloom green (tertiary)
/// while its action concerns the bloom.
Widget timerActionButton(
  BuildContext context,
  TimerActionSpec spec, {
  required bool big,
  bool compact = false,
  bool bloom = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  final green = big && bloom;
  final pill = compact
      ? const Size(Sizes.timerPillWidth * 0.75, Sizes.timerHeight * 0.75)
      : const Size(Sizes.timerPillWidth, Sizes.timerHeight);
  final style = IconButton.styleFrom(
    minimumSize: big ? pill : const Size.square(Sizes.minTouch),
    iconSize: big && !compact ? Sizes.pillIcon : null,
    enableFeedback: false,
    backgroundColor: green ? scheme.tertiary : null,
    foregroundColor: green ? scheme.onTertiary : null,
  );
  return IconActionButton(
    icon: spec.icon,
    label: spec.label,
    onPressed: spec.onTap,
    tonal: !big,
    crossed: spec.crossed,
    style: style,
  );
}
