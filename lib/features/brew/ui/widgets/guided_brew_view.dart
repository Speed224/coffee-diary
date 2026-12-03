import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_timing.dart';
import '../../../../core/brew/guided_plan.dart';
import '../../../../core/brew/recipe_plan.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/guide_cards.dart';
import '../../../../core/ui/recipe_step_icon.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/durations.dart';
import '../../../../core/utils/numbers.dart';
import '../timer/brew_timer.dart';
import 'brew_timeline.dart';

/// The body of the brew form while a guided run is going (ADR-0049, spec r12
/// §4.4): the big elapsed time, the proportional strip of the plan with a
/// now cursor and the steps as one stack: the highlighted now card in the
/// middle, the step just done above it (small, faded) and the steps to come
/// below it, each smaller than the one before.
///
/// It only reads the [timer] (the bar's ticker fires the steps). It redraws
/// when the timer changes and, with its own ticker, only when a shown value
/// changes: the second, or the whole grams of the estimate.
class GuidedBrewView extends StatefulWidget {
  /// Creates the view over [timer] (guided and running).
  const GuidedBrewView({required this.timer, super.key});

  /// The guided timer.
  final BrewTimer timer;

  @override
  State<GuidedBrewView> createState() => _GuidedBrewViewState();
}

class _GuidedBrewViewState extends State<GuidedBrewView>
    with SingleTickerProviderStateMixin {
  late final _ticker = createTicker(_onTick);
  Object? _shown;

  @override
  void initState() {
    super.initState();
    widget.timer.addListener(_sync);
    if (widget.timer.status == TimerStatus.running) _ticker.start();
  }

  @override
  void didUpdateWidget(GuidedBrewView old) {
    super.didUpdateWidget(old);
    if (old.timer != widget.timer) {
      old.timer.removeListener(_sync);
      widget.timer.addListener(_sync);
    }
  }

  @override
  void dispose() {
    widget.timer.removeListener(_sync);
    _ticker.dispose();
    super.dispose();
  }

  void _sync() {
    final running = widget.timer.status == TimerStatus.running;
    if (running && !_ticker.isActive) {
      _ticker.start();
    } else if (!running && _ticker.isActive) {
      _ticker.stop();
    }
    if (mounted) setState(() {});
  }

  (int, GuideProgress)? _read() {
    final t = widget.timer;
    final g = t.guide;
    if (g == null) return null;
    final ms = t.elapsed().inMilliseconds;
    return (
      ms,
      guideProgress(
        g,
        elapsedMs: ms,
        shiftMs: t.guideShiftMs,
        fired: t.guideFired,
      ),
    );
  }

  // The values the view shows: the second and the rounded grams.
  Object _key(int ms, GuideProgress p) => (
    ms ~/ 1000,
    p.pouredEstimate?.round(),
    p.runningTotal?.round(),
    p.action,
  );

  void _onTick(Duration _) {
    final read = _read();
    if (read == null) return;
    if (_key(read.$1, read.$2) != _shown) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final read = _read();
    if (read == null) return const SizedBox.shrink();
    final (ms, p) = read;
    _shown = _key(ms, p);
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final t = widget.timer;
    final g = t.guide!;
    String grams(double v) => l10n.unitGramsDecimal(v);

    final phaseName = _phaseName(context, p);
    final main = _mainLine(context, p);
    final over = p.phase == GuidePhase.over;
    final until = over ? null : l10n.guideUntil(_time(p.untilMs));
    final estimate = p.pouredEstimate;
    final running = p.runningTotal;
    final planTotal = p.planTotal;

    final strip = guidedStripTiming(
      g,
      t.marks,
      shiftMs: t.guideShiftMs,
      elapsedMs: ms,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Spacing.m,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatBrewDuration(Duration(milliseconds: ms)),
            maxLines: 1,
            style: theme.textTheme.displayLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        if (over && p.overMs >= 1000)
          Text(
            l10n.guideOver(_time(p.overMs)),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.tertiary,
            ),
          ),
        BrewTimeline(
          segments: timingSegments(strip),
          bloomOpen: false,
          captionVisible: false,
          nowMs: ms,
          semanticsLabel: l10n.guideTimelineSummary(
            g.plan.steps.length,
            _time(g.endMs + t.guideShiftMs),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Spacing.s,
          children: [
            _Slot(
              minHeight: _pastHeight,
              child: p.previous == null
                  ? null
                  : GuideStepCard(
                      key: ValueKey(p.previous),
                      level: GuideLevel.past,
                      main: _stepLine(
                        context,
                        p.previous!.step,
                        p.previous!.pour,
                      ),
                    ),
            ),
            GuideStepCard(
              title: l10n.guideNow(phaseName),
              main: main,
              until: until,
              progress: over ? null : p.progress,
              estimate: estimate == null
                  ? null
                  : l10n.guidePoured(grams(estimate.roundToDouble())),
              total: running == null || planTotal == null
                  ? null
                  : l10n.guideTotal(
                      formatFieldDecimal(
                        Localizations.localeOf(context).toString(),
                        running.round(),
                      ),
                      grams(planTotal),
                    ),
              semanticsLabel: l10n.guideSummary(
                phaseName,
                until == null ? main : '$main $until',
              ),
            ),
            for (final (i, level) in _futureLevels(context).indexed)
              _Slot(
                minHeight: level == GuideLevel.near ? _nearHeight : _farHeight,
                child: i >= p.upcoming.length
                    ? null
                    : _future(context, p.upcoming[i], level),
              ),
          ],
        ),
      ],
    );
  }
}

String _time(int v) =>
    formatBrewDuration(Duration(milliseconds: v < 0 ? 0 : v));

/// The label of a fixed action, or the text of a note.
String _stepName(BuildContext context, RecipeStep s) =>
    s.kind == RecipeStepKind.note ? s.text ?? '' : s.kind.label(context);

/// The heading of the phase, e.g. "pour 1 of 2".
String _phaseName(BuildContext context, GuideProgress p) {
  final l10n = context.l10n;
  return switch (p.phase) {
    GuidePhase.bloomWater ||
    GuidePhase.bloomRest => RecipeStepKind.bloom.label(context),
    GuidePhase.pour => l10n.guidePourOf(p.pourNumber ?? 1, p.pourCount),
    GuidePhase.wait => l10n.guideWait,
    GuidePhase.drawdown || GuidePhase.over => l10n.guideDrawdown,
  };
}

/// The instruction of the now card: a fresh action or note, else by phase.
String _mainLine(BuildContext context, GuideProgress p) {
  final l10n = context.l10n;
  final action = p.action;
  if (action != null) return _stepName(context, action);
  return switch (p.phase) {
    GuidePhase.bloomWater || GuidePhase.pour =>
      p.stepGrams == null
          ? l10n.guidePourNoGrams
          : l10n.guidePour(l10n.unitGramsDecimal(p.stepGrams!)),
    GuidePhase.bloomRest || GuidePhase.wait => l10n.guideWait,
    GuidePhase.drawdown => l10n.guideDrawdown,
    GuidePhase.over => l10n.guideDone,
  };
}

/// Reserved heights of the compact slots: the stack does not jump when a
/// step is missing (start, end) and the now card keeps its place.
/// Fade between two steps in a slot.
const Duration _fade = Duration(milliseconds: 220);

const double _pastHeight = 36;
const double _nearHeight = 56;
const double _farHeight = 44;

/// The levels of the steps to come: the more room, the more of them (one on a
/// 640 dp phone, where the stack must fit).
List<GuideLevel> _futureLevels(BuildContext context) {
  final height = MediaQuery.sizeOf(context).height;
  return [
    GuideLevel.near,
    if (height >= 700) GuideLevel.far,
    if (height >= 780) GuideLevel.far,
  ];
}

/// A step done or to come on one line: "Pour 2 · 100 g", "Swirl", a note.
String _stepLine(BuildContext context, RecipeStep step, int? pour) {
  final l10n = context.l10n;
  final grams = step.grams == null ? null : l10n.unitGramsDecimal(step.grams!);
  final name = switch (step.kind) {
    RecipeStepKind.pour => l10n.pourGramsNumbered(pour ?? 1),
    _ => _stepName(context, step),
  };
  return grams == null ? name : '$name · $grams';
}

/// A step to come at [level]; "Wait until 1:15" goes on its second line.
Widget _future(BuildContext context, GuideNext next, GuideLevel level) {
  final l10n = context.l10n;
  final ends = next.step.kind == RecipeStepKind.drawdownEnd;
  return GuideStepCard(
    key: ValueKey(next),
    level: level,
    main: ends
        ? l10n.guideNextEnds(_time(next.atMs))
        : _stepLine(context, next.step, next.pour),
    detail: next.waitsBefore && !ends
        ? l10n.guideWaitUntil(_time(next.atMs))
        : null,
  );
}

/// A place of the stack with a reserved [minHeight]; a new [child] fades in.
class _Slot extends StatelessWidget {
  const _Slot({required this.minHeight, this.child});

  final double minHeight;
  final Widget? child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: minHeight),
    child: AnimatedSwitcher(
      duration: _fade,
      child: child ?? const SizedBox.shrink(),
    ),
  );
}
