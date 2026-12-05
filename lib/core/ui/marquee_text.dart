import 'package:material_ui/material_ui.dart';

/// One line of [text] that scrolls sideways when it does not fit (owner R18).
///
/// When it fits: a plain `Text`. When it does not fit and [animate] is false or
/// the platform asks for no animations (`MediaQuery.disableAnimationsOf`): one
/// line ending with "…". Otherwise it loops: [pause] at rest, then [speed] dp/s
/// until the copy after [gap] is at the start (seamless, no jump back).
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

  /// Rest before every pass.
  static const Duration pause = Duration(seconds: 2);

  /// Distance between the two copies, in dp.
  static const double gap = 48;

  @override
  Widget build(BuildContext context) {
    final merged = DefaultTextStyle.of(context).style.merge(style);
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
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
          maxLines: 1,
        )..layout();
        final textWidth = painter.width;
        final height = painter.height;
        painter.dispose();
        final maxWidth = constraints.maxWidth;
        if (!maxWidth.isFinite || textWidth <= maxWidth) return plain;
        return _Scroller(
          // A new key restarts the loop; equal inputs keep its phase.
          key: ValueKey((text, merged, maxWidth, scaler.scale(1), direction)),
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
  late final double _travel = widget.textWidth + MarqueeText.gap;
  late final double _restFraction;

  @override
  void initState() {
    super.initState();
    final move = Duration(
      microseconds: (_travel / MarqueeText.speed * 1e6).round(),
    );
    final total = MarqueeText.pause + move;
    _restFraction = MarqueeText.pause.inMicroseconds / total.inMicroseconds;
    _controller = AnimationController(vsync: this, duration: total)..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    Widget copy() => Text(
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
        child: ClipRect(
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: OverflowBox(
              minWidth: 0,
              maxWidth: double.infinity,
              alignment: AlignmentDirectional.centerStart,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  final t = _controller.value;
                  final progress = t <= _restFraction
                      ? 0.0
                      : (t - _restFraction) / (1 - _restFraction);
                  final offset = progress * _travel;
                  return Transform.translate(
                    offset: Offset(rtl ? offset : -offset, 0),
                    child: child,
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    copy(),
                    const SizedBox(width: MarqueeText.gap),
                    copy(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
