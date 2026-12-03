import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// How much a guided step weighs on screen: the step in progress is the big
/// [now] card, the steps done are small [past] lines and the steps to come
/// are [near] (the next one), then [far].
enum GuideLevel {
  /// The step in progress (full card).
  now,

  /// A step already done.
  past,

  /// The step right after the current one.
  near,

  /// A step further away.
  far,
}

/// One step of a guided brew (ADR-0049) at a [level]. At [GuideLevel.now] it
/// is the highlighted card: a small [title] ("Now · pour 1 of 2") with the end
/// of the phase ([until], "until 1:05") beside it, the big [main] instruction
/// ("Pour 105 g"), an optional progress bar and one line with the moving
/// [estimate] and the small [total]. Every line is one line and keeps its
/// place when empty (long text is cut with an ellipsis or scaled down), so the
/// card has one height in every phase. The other levels are one compact card
/// ([main], optional [detail] such as "Wait until 1:15") that gets narrower
/// and smaller away from the current step.
///
/// Only the now card is a live region (title and main, [semanticsLabel]),
/// changing only when the step changes; the other levels are plain readable
/// text. [estimate], [total] and the bar move every second and stay separate.
class GuideStepCard extends StatelessWidget {
  /// Creates the card; every part but [main] is optional.
  const GuideStepCard({
    required this.main,
    this.level = GuideLevel.now,
    this.title,
    this.detail,
    this.icon,
    this.until,
    this.progress,
    this.estimate,
    this.total,
    this.semanticsLabel,
    super.key,
  });

  /// The weight of the step.
  final GuideLevel level;

  /// Small heading of the now card, e.g. "Now · pour 1 of 2".
  final String? title;

  /// Second line of the compact levels, e.g. "Wait until 1:15".
  final String? detail;

  /// Leading glyph of the compact levels.
  final IconData? icon;

  /// The instruction, e.g. "Pour 105 g", "Wait".
  final String main;

  /// End of the phase, e.g. "until 1:05".
  final String? until;

  /// 0-1 along the phase; no bar when null.
  final double? progress;

  /// Live estimate, e.g. "≈ 37 g poured".
  final String? estimate;

  /// Small secondary line, e.g. "total ≈ 82 / 250 g".
  final String? total;

  /// The live-region text; [title] and [main] when null.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    if (level != GuideLevel.now) return _compact(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    const figures = [FontFeature.tabularFigures()];
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: BorderSide(color: scheme.primary, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Spacing.m - Spacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Spacing.xs,
          children: [
            // Every line keeps its place when empty, so the card has one height
            // in every phase and nothing around it jumps.
            Semantics(
              container: true,
              liveRegion: true,
              label: semanticsLabel ?? (title == null ? main : '$title. $main'),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Spacing.xs,
                children: [
                  Row(
                    spacing: Spacing.s,
                    children: [
                      Expanded(
                        child: Text(
                          title ?? ' ',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelLarge?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      Text(
                        until ?? ' ',
                        maxLines: 1,
                        style: text.titleMedium?.copyWith(
                          fontFeatures: figures,
                        ),
                      ),
                    ],
                  ),
                  _TwoLines(
                    main,
                    style: text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            ExcludeSemantics(
              child: _Reserved(
                show: progress != null,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Spacing.xs),
                  child: LinearProgressIndicator(
                    value: (progress ?? 0).clamp(0.0, 1.0),
                    minHeight: Spacing.s,
                    backgroundColor: scheme.surface,
                  ),
                ),
              ),
            ),
            _Reserved(
              show: estimate != null || total != null,
              // A fixed line height: scaling a long text down never shrinks it.
              child: SizedBox(
                height: _linesHeight(context, text.titleMedium, 1),
                child: Row(
                  spacing: Spacing.m,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          estimate ?? ' ',
                          maxLines: 1,
                          style: text.titleMedium?.copyWith(
                            fontFeatures: figures,
                          ),
                        ),
                      ),
                    ),
                    if (total != null)
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text(
                            total!,
                            maxLines: 1,
                            softWrap: false,
                            style: text.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontFeatures: figures,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Past, near and far: one line, narrower and paler the further it is.
  Widget _compact(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    // Size and the frame fade away from the current step; the text keeps its
    // full colour (contrast of 4.5:1 and more).
    final (width, frame, style) = switch (level) {
      GuideLevel.near => (0.92, 1.0, text.titleMedium),
      GuideLevel.far => (0.82, 0.55, text.bodyLarge),
      _ => (0.88, 0.0, text.bodyMedium),
    };
    final past = level == GuideLevel.past;
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(main, style: style?.copyWith(color: scheme.onSurface)),
        if (detail != null)
          Text(
            detail!,
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
    return Semantics(
      container: true,
      label: detail == null ? main : '$main. $detail',
      excludeSemantics: true,
      child: Align(
        child: FractionallySizedBox(
          widthFactor: width,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: past
                  ? null
                  : scheme.surfaceContainerHighest.withValues(alpha: frame),
              border: past
                  ? null
                  : Border.all(
                      color: scheme.outlineVariant.withValues(alpha: frame),
                    ),
              borderRadius: BorderRadius.circular(Radii.card),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.m,
                vertical: Spacing.xs,
              ),
              child: Row(
                spacing: Spacing.s,
                children: [
                  Icon(
                    icon ?? (past ? Icons.check : Icons.schedule),
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  Expanded(child: label),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A line of the now card that keeps its size while hidden.
class _Reserved extends StatelessWidget {
  const _Reserved({required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) => Visibility(
    visible: show,
    maintainSize: true,
    maintainAnimation: true,
    maintainState: true,
    child: child,
  );
}

/// The height of [lines] lines of [style] at the current text scale.
double _linesHeight(BuildContext context, TextStyle? style, int lines) {
  final painter = TextPainter(
    text: TextSpan(text: List.filled(lines, 'A').join('\n'), style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final height = painter.height;
  painter.dispose();
  return height;
}

/// Text of at most two lines (cut with an ellipsis) that always takes the
/// height of two, so a long note never grows its card.
class _TwoLines extends StatelessWidget {
  const _TwoLines(this.text, {this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _linesHeight(context, style, 2),
    child: Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: style,
    ),
  );
}
