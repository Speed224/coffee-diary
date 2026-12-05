import 'package:material_ui/material_ui.dart';

/// One line of [text] that scrolls sideways when it does not fit (owner R18).
///
/// When it fits: a plain `Text`. When it does not fit and [animate] is false or
/// the platform asks for no animations (`MediaQuery.disableAnimationsOf`): one
/// line ending with "…". Otherwise it goes back and forth, with no blank gap:
/// [pause] at the start, [speed] dp/s until the end of the text meets the
/// trailing edge, [endPause] there, then back at the same speed. A soft fade
/// ([fade] dp) marks only the side(s) where text is hidden at that moment.
///
/// A parent rebuild with the same inputs keeps the phase; a change of text,
/// style, width, text scale or direction restarts it. The moving copy is read
/// by screen readers once, in full. The ticker follows `TickerMode`, so it
/// stops under a covered route.
class MarqueeText extends StatelessWidget {
  /// Creates the line; [style] is merged over the inherited text style.
  const MarqueeText(this.text, {this.style, this.animate = true, super.key});

  /// The text, shown on one line.
  final String text;

  /// Merged over `DefaultTextStyle`.
  final TextStyle? style;

  /// Whether it may scroll; false ends a long text with "…".
  final bool animate;

  /// Scroll speed in dp per second.
  static const double speed = 32;

  /// Rest at the start, before every pass.
  static const Duration pause = Duration(seconds: 2);

  /// Rest at the end of the text, before going back.
  static const Duration endPause = Duration(milliseconds: 1500);

  /// Width of the soft edge, in dp.
  static const double fade = 16;

  @override
  Widget build(BuildContext context) {
    final merged = DefaultTextStyle.of(context).style.merge(style);
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final defaults = DefaultTextStyle.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final plain = Text(
      text,
      style: style,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
    if (!animate || MediaQuery.disableAnimationsOf(context)) return plain;
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: merged),
          textDirection: direction,
          textScaler: scaler,
          locale: locale,
          textHeightBehavior: defaults.textHeightBehavior,
          maxLines: 1,
        )..layout();
        final textWidth = painter.width;
        final height = painter.height;
        painter.dispose();
        final maxWidth = constraints.maxWidth;
        if (!maxWidth.isFinite || textWidth <= maxWidth) return plain;
        return _Scroller(
          // A new key restarts the loop; equal inputs keep its phase.
          // Only what changes the geometry, not the colour (theme fades).
          key: ValueKey((
            text,
            merged.fontSize,
            merged.fontFamily,
            merged.fontWeight,
            merged.letterSpacing,
            textWidth,
            maxWidth,
            scaler.scale(1),
            direction,
          )),
          text: text,
          style: merged,
          textWidth: textWidth,
          width: maxWidth,
          height: height,
        );
      },
    );
  }
}

class _Scroller extends StatefulWidget {
  const _Scroller({
    required this.text,
    required this.style,
    required this.textWidth,
    required this.width,
    required this.height,
    super.key,
  });

  final String text;
  final TextStyle style;
  final double textWidth;
  final double width;
  final double height;

  @override
  State<_Scroller> createState() => _ScrollerState();
}

class _ScrollerState extends State<_Scroller>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final double _travel = widget.textWidth - widget.width;
  late final double _moveFraction;
  late final double _startRest;
  late final double _endRest;

  @override
  void initState() {
    super.initState();
    final move = (_travel / MarqueeText.speed * 1e6).round();
    final total =
        MarqueeText.pause.inMicroseconds +
        MarqueeText.endPause.inMicroseconds +
        2 * move;
    _startRest = MarqueeText.pause.inMicroseconds / total;
    _moveFraction = move / total;
    _endRest =
        _startRest +
        _moveFraction +
        MarqueeText.endPause.inMicroseconds / total;
    _controller = AnimationController(
      vsync: this,
      duration: Duration(microseconds: total),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Distance from the start of the text, 0..travel, for a loop value.
  double _offset(double t) {
    if (t <= _startRest) return 0;
    final out = _startRest + _moveFraction;
    if (t <= out) return (t - _startRest) / _moveFraction * _travel;
    if (t <= _endRest) return _travel;
    return (1 - (t - _endRest) / _moveFraction).clamp(0.0, 1.0) * _travel;
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final rtl = direction == TextDirection.rtl;
    final edge = (MarqueeText.fade / widget.width).clamp(0.0, 0.5);
    final text = Text(
      widget.text,
      style: widget.style,
      maxLines: 1,
      softWrap: false,
      textScaler: MediaQuery.textScalerOf(context),
    );
    return Semantics(
      label: widget.text,
      excludeSemantics: true,
      child: RepaintBoundary(
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: AnimatedBuilder(
            animation: _controller,
            child: OverflowBox(
              minWidth: 0,
              maxWidth: double.infinity,
              alignment: AlignmentDirectional.centerStart,
              child: text,
            ),
            builder: (context, child) {
              final offset = _offset(_controller.value);
              // Strength of each fade: grows as more text hides on that side.
              final lead = (offset / MarqueeText.fade).clamp(0.0, 1.0);
              final trail = ((_travel - offset) / MarqueeText.fade).clamp(
                0.0,
                1.0,
              );
              return ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 1 - lead),
                    Colors.white,
                    Colors.white,
                    Colors.white.withValues(alpha: 1 - trail),
                  ],
                  stops: [0, edge, 1 - edge, 1],
                ).createShader(rect, textDirection: direction),
                child: ClipRect(
                  child: Transform.translate(
                    offset: Offset(rtl ? offset : -offset, 0),
                    child: child,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
