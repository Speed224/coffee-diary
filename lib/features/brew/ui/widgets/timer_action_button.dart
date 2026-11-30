import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/tokens.dart';

/// What a timer-bar button shows and does.
typedef TimerActionSpec = ({IconData icon, String label, VoidCallback? onTap});

/// A button of the timer bar: the big pill when [big], else the smaller
/// tonal secondary. [compact] (keyboard open) shrinks the pill and makes the
/// secondary icon-only. Labels scale down instead of overflowing; the bar
/// plays its own feedback, so the button's is off.
Widget timerActionButton(
  BuildContext context,
  TimerActionSpec spec, {
  required bool big,
  bool compact = false,
}) {
  final text = Theme.of(context).textTheme;
  final pill = compact
      ? const Size(Sizes.timerMinWidth * 0.75, Sizes.timerHeight * 0.75)
      : const Size(Sizes.timerMinWidth, Sizes.timerHeight);
  final style = FilledButton.styleFrom(
    minimumSize: big ? pill : const Size(Sizes.minTouch, Sizes.minTouch),
    textStyle: big
        ? (compact ? text.titleMedium : text.titleLarge)
        : text.labelLarge,
    enableFeedback: false,
  );
  final icon = Icon(spec.icon);
  if (compact && !big) {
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
