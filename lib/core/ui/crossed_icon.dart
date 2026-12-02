import 'package:material_ui/material_ui.dart';

/// [icon] with a diagonal slash, like Material's "off" icons, for glyphs that
/// have no slashed variant (the timer's "End bloom" flower, ADR-0044).
///
/// The slash runs from the top left to the bottom right with a clear gap on
/// both sides, so it reads on any background. Size and color follow the
/// ambient [IconTheme] like [Icon]; no image asset.
class CrossedIcon extends StatelessWidget {
  /// Crosses out [icon].
  const CrossedIcon(this.icon, {this.size, this.color, super.key});

  /// The glyph to cross out.
  final IconData icon;

  /// Defaults to the [IconTheme] size (24).
  final double? size;

  /// Defaults to the [IconTheme] color.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final side = size ?? theme.size ?? 24;
    var tint = color ?? theme.color ?? const IconThemeData.fallback().color!;
    final opacity = theme.opacity;
    if (opacity != null && opacity < 1) {
      tint = tint.withValues(alpha: tint.a * opacity);
    }
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: side,
        child: CustomPaint(painter: CrossedIconPainter(icon, tint)),
      ),
    );
  }
}

/// Paints a [CrossedIcon]: the glyph, a cleared band, then the slash. Public
/// so tests can read what it draws.
class CrossedIconPainter extends CustomPainter {
  /// Paints [icon] in [color].
  CrossedIconPainter(this.icon, this.color);

  /// The glyph.
  final IconData icon;

  /// Glyph and slash color.
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final bounds = Offset.zero & size;
    canvas.saveLayer(bounds, Paint());
    final glyph = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          inherit: false,
          color: color,
          fontSize: side,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    glyph.paint(
      canvas,
      Offset((size.width - glyph.width) / 2, (size.height - glyph.height) / 2),
    );
    glyph.dispose();
    // Material's slash: 2 dp at 24 dp, from (3, 3) to (21, 21), with a gap.
    final stroke = side / 12;
    final from = Offset(side / 8, side / 8);
    final to = Offset(side * 7 / 8, side * 7 / 8);
    canvas
      ..drawLine(
        from,
        to,
        Paint()
          ..blendMode = BlendMode.clear
          ..strokeWidth = stroke * 2.5
          ..strokeCap = StrokeCap.round,
      )
      ..drawLine(
        from,
        to,
        Paint()
          ..color = color
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(CrossedIconPainter old) =>
      old.icon != icon || old.color != color;
}
