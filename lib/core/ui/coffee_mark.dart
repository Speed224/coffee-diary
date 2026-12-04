import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Colors of the brand mark.
@immutable
class CoffeeMarkColors {
  /// Creates a color set; a non-null [paper] is painted as the background.
  const CoffeeMarkColors({required this.ink, required this.accent, this.paper});

  /// Ink (cup, saucer) and accent (ribbon) taken from [scheme]; no paper.
  CoffeeMarkColors.of(ColorScheme scheme)
    : ink = scheme.onSurface,
      accent = scheme.primary,
      paper = null;

  /// Carta light, on paper.
  static const brandLight = CoffeeMarkColors(
    ink: BrandColors.ink,
    accent: BrandColors.red,
    paper: BrandColors.paper,
  );

  /// Carta dark, on night paper.
  static const brandDark = CoffeeMarkColors(
    ink: BrandColors.nightInk,
    accent: BrandColors.nightRed,
    paper: BrandColors.nightPaper,
  );

  /// One color for every part (themed Android icon); only alpha matters.
  static const mono = CoffeeMarkColors(ink: Colors.black, accent: Colors.black);

  /// Cup and saucer color.
  final Color ink;

  /// Ribbon color: the only decorative red in the app.
  final Color accent;

  /// Background, or null for a transparent one.
  final Color? paper;

  /// The same colors without the background.
  CoffeeMarkColors withoutPaper() => CoffeeMarkColors(ink: ink, accent: accent);
}

// The mark is drawn in a 72 x 72 design box, scaled to the canvas.
const double _box = 72;

// The parts, in design units; the painter and the silhouette share them.
const Offset _saucerFrom = Offset(4, 66);
const Offset _saucerTo = Offset(60, 66);
const double _saucerWidth = 5;
const Offset _handleCentre = Offset(52, 40);
const double _handleRadius = 8;
const double _handleWidth = 5.5;
final RRect _cup = RRect.fromLTRBAndCorners(
  6,
  24,
  52,
  59,
  topLeft: const Radius.circular(4),
  topRight: const Radius.circular(4),
  bottomLeft: const Radius.circular(20),
  bottomRight: const Radius.circular(20),
);

Path _ribbonPath() => Path()
  ..moveTo(20, 14)
  ..lineTo(32, 14)
  ..lineTo(32, 46)
  ..lineTo(26, 40)
  ..lineTo(20, 46)
  ..close();

/// Maps the design box onto [size]: the mark centred, occupying [fill] of the
/// shortest side. Content spans x 1.5..62.75 and y 14..68.5 of the box.
void alignCoffeeMark(Canvas canvas, Size size, double fill) {
  canvas.translate(size.width / 2, size.height / 2);
  canvas.scale(coffeeMarkScale(size, fill));
  canvas.translate(-32.1, -41.25);
}

/// Canvas units per design unit used by [alignCoffeeMark].
double coffeeMarkScale(Size size, double fill) =>
    size.shortestSide * fill / _box;

/// The mark's outline as one solid shape in design units (saucer, cup, the
/// handle as a filled disc and the ribbon), for backgrounds that follow it.
/// Draw it after [alignCoffeeMark].
Path coffeeMarkSilhouette() {
  const saucerHalf = _saucerWidth / 2;
  final parts = <Path>[
    Path()..addRRect(
      RRect.fromLTRBR(
        _saucerFrom.dx - saucerHalf,
        _saucerFrom.dy - saucerHalf,
        _saucerTo.dx + saucerHalf,
        _saucerTo.dy + saucerHalf,
        const Radius.circular(_saucerWidth / 2),
      ),
    ),
    Path()..addRRect(_cup),
    Path()..addOval(
      Rect.fromCircle(
        center: _handleCentre,
        radius: _handleRadius + _handleWidth / 2,
      ),
    ),
    _ribbonPath(),
  ];
  return parts.reduce(
    (all, part) => Path.combine(PathOperation.union, all, part),
  );
}

/// Paints the brand mark (an ink cup with a red bookmark ribbon) into [size].
///
/// The mark is centred and occupies [fill] of the shortest side (0.61 keeps it
/// inside the Android adaptive-icon safe zone). A non-null `colors.paper` fills
/// the whole canvas first. The cup, handle and saucer are tinted as one shape,
/// so a translucent `colors.ink` keeps one even alpha where they overlap. Pure:
/// usable from tools.
void paintCoffeeMark(
  Canvas canvas,
  Size size,
  CoffeeMarkColors colors, {
  double fill = 1,
}) {
  final paper = colors.paper;
  if (paper != null) {
    canvas.drawRect(Offset.zero & size, Paint()..color = paper);
  }
  canvas.save();
  alignCoffeeMark(canvas, size, fill);

  // Parts are drawn opaque into an inner layer that carries the ink's alpha.
  final solid = colors.ink.withValues(alpha: 1);
  final ink = Paint()..color = solid;
  final stroke = Paint()
    ..color = solid
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  const bounds = Rect.fromLTWH(-10, 0, 90, 80);
  canvas.saveLayer(bounds, Paint());
  canvas.saveLayer(
    bounds,
    Paint()..color = solid.withValues(alpha: colors.ink.a),
  );
  canvas.drawLine(_saucerFrom, _saucerTo, stroke..strokeWidth = _saucerWidth);
  canvas.drawCircle(
    _handleCentre,
    _handleRadius,
    stroke..strokeWidth = _handleWidth,
  );
  canvas.drawRRect(_cup, ink);
  canvas.restore();
  final ribbon = _ribbonPath();
  // A gap around the ribbon keeps it readable on the cup, even in one color.
  canvas.drawPath(
    ribbon,
    Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeJoin = StrokeJoin.round,
  );
  canvas.drawPath(
    ribbon,
    Paint()
      ..color = colors.accent
      ..style = PaintingStyle.fill,
  );
  canvas.restore();
  canvas.restore();
}

/// The brand mark as a widget.
class CoffeeMark extends StatelessWidget {
  /// Creates the mark; [colors] default to the current theme.
  const CoffeeMark({
    super.key,
    this.size = 24,
    this.colors,
    this.semanticLabel,
  });

  /// Side length in dp.
  final double size;

  /// Colors, or null to follow the theme.
  final CoffeeMarkColors? colors;

  /// Spoken label; null makes the mark decorative.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final k = colors ?? CoffeeMarkColors.of(Theme.of(context).colorScheme);
    final mark = ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: _MarkPainter(k)),
    );
    if (semanticLabel == null) return mark;
    return Semantics(label: semanticLabel, image: true, child: mark);
  }
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.colors);

  final CoffeeMarkColors colors;

  @override
  void paint(Canvas canvas, Size size) => paintCoffeeMark(canvas, size, colors);

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.colors.ink != colors.ink ||
      old.colors.accent != colors.accent ||
      old.colors.paper != colors.paper;
}
