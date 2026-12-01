import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_timing.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';
import '../timer/brew_timer.dart';

/// Text shown instead of the timeline while [t] has no mark to draw.
String? timerCaption(AppLocalizations l10n, BrewTimer t) {
  if (t.bloomEnd != null || t.pours.isNotEmpty) return null;
  if (t.status == TimerStatus.running) {
    return t.nextAction == TimerAction.endBloom
        ? l10n.timerPhaseBloom
        : l10n.timerPhaseBrewing;
  }
  return l10n.timerTapToEdit;
}

/// The segments of the marks of [t] so far; recompute with the shown second.
List<TimingSegment> timerSegments(BrewTimer t) {
  if (t.status != TimerStatus.running) return timingSegments(t.toTiming());
  return timingSegments(
    BrewTiming(
      bloomEndMs: t.bloomEnd?.inMilliseconds,
      pourMs: [for (final p in t.pours) p.inMilliseconds],
    ),
    nowMs: t.elapsed().inMilliseconds,
  );
}

/// Whether the timer runs and waits for the end of the bloom.
bool timerBloomOpen(BrewTimer t) =>
    t.status == TimerStatus.running && t.nextAction == TimerAction.endBloom;

/// Tappable elapsed time that calls [onTap] (opens the edit-times page).
Widget timerEditTarget(
  AppLocalizations l10n,
  VoidCallback onTap,
  Widget child, {
  double? minWidth,
}) => Semantics(
  button: true,
  label: l10n.timerEditTimes,
  excludeSemantics: true,
  child: InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: Sizes.minTouch,
        minWidth: minWidth ?? 0,
      ),
      child: child,
    ),
  ),
);

/// The surface with a top border that holds the bar.
Widget timerBarFrame(BuildContext context, Widget child) {
  final scheme = Theme.of(context).colorScheme;
  return Material(
    color: scheme.surfaceContainer,
    shape: Border(top: BorderSide(color: scheme.outlineVariant)),
    child: child,
  );
}
