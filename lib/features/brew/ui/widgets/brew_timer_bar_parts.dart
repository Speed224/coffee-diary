import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_timing.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/durations.dart';
import '../timer/brew_timer.dart';

/// The segments of the marks of [t] so far; recompute with the shown second.
List<TimingSegment> timerSegments(BrewTimer t) {
  if (t.status != TimerStatus.running) return timingSegments(t.toTiming());
  return timingSegments(
    t.marks,
    nowMs: t.elapsed().inMilliseconds,
    bloomOpen: t.bloomOpen,
  );
}

/// Text shown instead of the timeline while [segments] (of [t]) hold no
/// mark: only the running time or the total.
String? timerCaption(
  AppLocalizations l10n,
  BrewTimer t,
  List<TimingSegment> segments,
) {
  final marked = segments.any(
    (s) => s.kind != SegmentKind.now && s.kind != SegmentKind.end,
  );
  if (marked) return null;
  if (t.status == TimerStatus.running) {
    return t.bloomOpen ? l10n.timerPhaseBloom : l10n.timerPhaseBrewing;
  }
  final guide = t.guide;
  if (guide != null && t.status == TimerStatus.idle) {
    return l10n.guideCaption(
      guide.plan.steps.length,
      formatBrewDuration(Duration(milliseconds: guide.endMs)),
    );
  }
  return l10n.timerTapToEdit;
}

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
