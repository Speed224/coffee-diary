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
/// §4.4, R14): the big elapsed time and the proportional strip of the plan
/// with a now cursor, fixed at the top, then the highlighted now card at a
/// fixed place with the steps done above it and the steps to come below it
/// (small cards, as many as fit whole).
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
    // Past the plan the estimate line says how far over (the estimate is
    // empty then), so the card keeps its height.
    final estimate = over
        ? (p.overMs >= 1000 ? l10n.guideOver(_time(p.overMs)) : null)
        : p.pouredEstimate == null
        ? null
        : l10n.guidePoured(grams(p.pouredEstimate!.roundToDouble()));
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
        BrewTimeline(
          segments: timingSegments(strip),
          bloomOpen: false,
          captionVisible: false,
          stripHeight: 10,
          labelOf: (s) => _segmentGrams(g.plan, s, grams),
          nowMs: ms,
          semanticsLabel: l10n.guideTimelineSummary(
            g.plan.steps.length,
            _time(g.endMs + t.guideShiftMs),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Spacing.s,
            children: [
              Expanded(
                flex: 2,
                child: _Edge(
                  up: true,
                  children: [
                    for (final d in p.done)
                      GuideStepCard(
                        level: GuideLevel.past,
                        main: _stepLine(context, d.step, d.pour),
                      ),
                  ],
                ),
              ),
              GuideStepCard(
                title: l10n.guideNow(phaseName),
                main: main,
                until: until,
                progress: over ? null : p.progress,
                estimate: estimate,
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
                  until == null || over ? main : '$main $until',
                ),
              ),
              Expanded(
                flex: 3,
                child: _Edge(
                  up: false,
                  children: [
                    for (final (i, n) in p.upcoming.indexed)
                      _future(
                        context,
                        n,
                        i == 0 ? GuideLevel.near : GuideLevel.far,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The grams written above a strip segment: the plan's bloom or pour n.
String? _segmentGrams(
  RecipePlan plan,
  TimingSegment s,
  String Function(double) grams,
) {
  final steps = switch (s.kind) {
    SegmentKind.bloomPour => plan.steps.where(
      (x) => x.kind == RecipeStepKind.bloom,
    ),
    SegmentKind.pour =>
      plan.steps.where((x) => x.kind == RecipeStepKind.pour).skip(s.pour - 1),
    _ => const <RecipeStep>[],
  };
  final v = steps.firstOrNull?.grams;
  return v == null ? null : grams(v);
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
    level: level,
    main: ends
        ? l10n.guideNextEnds(_time(next.atMs))
        : _stepLine(context, next.step, next.pour),
    detail: next.waitsBefore && !ends
        ? l10n.guideWaitUntil(_time(next.atMs))
        : null,
  );
}

/// The cards on one side of the now card, nearest first. Only the cards that
/// fit whole in the free space show, one after the other from the now card;
/// the others are moved out of the clipped box. [up] stacks them upwards (the
/// steps done, newest nearest).
class _Edge extends StatelessWidget {
  const _Edge({required this.up, required this.children});

  final bool up;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: CustomMultiChildLayout(
      delegate: _EdgeLayout(up: up, count: children.length),
      children: [
        for (final (i, c) in children.indexed) LayoutId(id: i, child: c),
      ],
    ),
  );
}

class _EdgeLayout extends MultiChildLayoutDelegate {
  _EdgeLayout({required this.up, required this.count});

  final bool up;
  final int count;

  @override
  void performLayout(Size size) {
    var used = 0.0;
    var fits = true;
    for (var i = 0; i < count; i++) {
      final box = layoutChild(i, BoxConstraints.tightFor(width: size.width));
      final gap = used == 0 ? 0.0 : Spacing.s;
      fits = fits && used + gap + box.height <= size.height + 0.01;
      if (fits) {
        used += gap + box.height;
        positionChild(
          i,
          Offset(0, up ? size.height - used : used - box.height),
        );
      } else {
        // Out of the clipped box.
        positionChild(i, Offset(0, up ? -box.height - 1 : size.height + 1));
      }
    }
  }

  @override
  bool shouldRelayout(_EdgeLayout old) => true;
}
