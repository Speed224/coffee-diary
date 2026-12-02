import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/icon_action_button.dart';
import '../../../../core/ui/tokens.dart';

/// What a timer-bar button shows and does. [iconOnly] (Save) shows just the
/// icon, named by the label as tooltip and for screen readers.
typedef TimerActionSpec = ({
  IconData icon,
  String label,
  VoidCallback? onTap,
  bool iconOnly,
});

/// A button of the timer bar: the big pill when [big], else the smaller
/// tonal secondary. [compact] (keyboard open) shrinks the pill and makes the
/// secondary icon-only; an icon-only spec keeps the pill's size. Labels scale down instead of overflowing; the bar
/// plays its own feedback, so the button's is off. [bloom] paints the pill
/// in the bloom green (tertiary) while the next mark ends the bloom.
Widget timerActionButton(
  BuildContext context,
  TimerActionSpec spec, {
  required bool big,
  bool compact = false,
  bool bloom = false,
}) {
  final theme = Theme.of(context);
  final text = theme.textTheme;
  final green = big && bloom;
  final pill = compact
      ? const Size(Sizes.timerMinWidth * 0.75, Sizes.timerHeight * 0.75)
      : const Size(Sizes.timerMinWidth, Sizes.timerHeight);
  final style = FilledButton.styleFrom(
    minimumSize: big ? pill : const Size(Sizes.minTouch, Sizes.minTouch),
    textStyle: big
        ? (compact ? text.titleMedium : text.titleLarge)
        : text.labelLarge,
    enableFeedback: false,
    backgroundColor: green ? theme.colorScheme.tertiary : null,
    foregroundColor: green ? theme.colorScheme.onTertiary : null,
  );
  final icon = Icon(spec.icon);
  if (spec.iconOnly && big) {
    return IconActionButton(
      icon: spec.icon,
      label: spec.label,
      onPressed: spec.onTap,
      style: style,
    );
  }
  if ((compact || spec.iconOnly) && !big) {
    return IconButton.filledTonal(
      onPressed: spec.onTap,
      style: style,
      icon: icon,
      tooltip: spec.label,
    );
  }
  final label = FittedBox(fit: BoxFit.scaleDown, child: Text(spec.label));
  return big
      ? FilledButton.icon(
          onPressed: spec.onTap,
          style: style,
          icon: icon,
          label: label,
        )
      : FilledButton.tonalIcon(
          onPressed: spec.onTap,
          style: style,
          icon: icon,
          label: label,
        );
}
