import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import 'coffee_mark.dart';

/// A QR code of [data] (ADR-0051), painted by us: error correction level H,
/// a quiet zone of four modules, the dark modules as one path without
/// anti-aliasing (no seams), and the brand mark in a rounded paper square in
/// the centre.
///
/// It paints into the shortest side of its box and holds no text. The colours
/// are the arguments only: [ink] on [paper] (keep them dark on light, not
/// inverted: some scanners do not read inverted codes).
class QrCodeView extends StatefulWidget {
  /// Creates the code.
  const QrCodeView({
    required this.data,
    required this.ink,
    required this.paper,
    this.markColors,
    this.snapRatio,
    this.semanticLabel,
    super.key,
  });

  /// Modules of quiet zone around the symbol.
  static const int quietZone = 4;

  /// Smallest share of the symbol side the logo knockout covers.
  static const double knockoutShare = 0.22;

  /// Corner radius of the logo knockout as a share of its side. 30% reads as
  /// clearly rounded (a plain 10% looks square at card size) while the
  /// knockout area stays about 92% of the square one, so the error
  /// correction (level H, 30%) keeps its margin.
  static const double knockoutRadiusShare = 0.3;

  /// The text to encode.
  final String data;

  /// Colour of the dark modules.
  final Color ink;

  /// Colour of the background, the quiet zone and the logo square.
  final Color paper;

  /// Colours of the mark (its paper is ignored); null = Carta light.
  final CoffeeMarkColors? markColors;

  /// Pixel ratio of the capture: the module size is floored to whole physical
  /// pixels at this ratio and the symbol centred. Null = no snapping.
  final double? snapRatio;

  /// Screen reader label; null leaves the code unlabelled.
  final String? semanticLabel;

  /// The odd number of modules of the logo knockout for a symbol of
  /// [moduleCount] modules per side.
  static int knockoutModules(int moduleCount) {
    var k = (moduleCount * knockoutShare).ceil();
    if (k.isEven) k++;
    return k;
  }

  /// Whether module ([r], [c]) lies fully inside the rounded logo knockout of
  /// a symbol of [moduleCount] modules per side. Modules that only cross the
  /// curve are not inside: they are painted and then cut by the paper.
  static bool insideKnockout(int moduleCount, int r, int c) {
    final k = knockoutModules(moduleCount);
    final first = (moduleCount - k) ~/ 2;
    final radius = k * knockoutRadiusShare;
    bool corner(double x, double y) {
      // Position in the knockout box, then the distance past the arc centres.
      final dx = math.max(radius - x, x - (k - radius));
      final dy = math.max(radius - y, y - (k - radius));
      if (x < 0 || y < 0 || x > k || y > k) return false;
      if (dx <= 0 || dy <= 0) return true;
      return dx * dx + dy * dy <= radius * radius + 1e-9;
    }

    final x = (c - first).toDouble();
    final y = (r - first).toDouble();
    return corner(x, y) &&
        corner(x + 1, y) &&
        corner(x, y + 1) &&
        corner(x + 1, y + 1);
  }

  @override
  State<QrCodeView> createState() => _QrCodeViewState();
}

class _QrCodeViewState extends State<QrCodeView> {
  late QrImage _image = _encode(widget.data);

  static QrImage _encode(String data) => QrImage(
    QrCode(
      payload: QrPayload.fromString(data),
      errorCorrectLevel: QrErrorCorrectLevel.high,
    ),
  );

  @override
  void didUpdateWidget(QrCodeView old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _image = _encode(widget.data);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Semantics(
      image: true,
      label: w.semanticLabel,
      excludeSemantics: w.semanticLabel != null,
      child: ExcludeSemantics(
        excluding: w.semanticLabel == null,
        child: CustomPaint(
          painter: QrCodePainter(
            image: _image,
            data: w.data,
            ink: w.ink,
            paper: w.paper,
            markColors: (w.markColors ?? CoffeeMarkColors.brandLight)
                .withoutPaper(),
            snapRatio: w.snapRatio,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Paints a [QrImage]; see [QrCodeView].
class QrCodePainter extends CustomPainter {
  /// Creates the painter; [data] only tells repaints apart.
  const QrCodePainter({
    required this.image,
    required this.data,
    required this.ink,
    required this.paper,
    required this.markColors,
    this.snapRatio,
  });

  /// The encoded symbol.
  final QrImage image;

  /// The encoded text.
  final String data;

  /// Dark module colour.
  final Color ink;

  /// Background colour.
  final Color paper;

  /// Mark colours (no paper).
  final CoffeeMarkColors markColors;

  /// See [QrCodeView.snapRatio].
  final double? snapRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final n = image.moduleCount;
    final grid = n + 2 * QrCodeView.quietZone;
    var module = side / grid;
    var origin = Offset((size.width - side) / 2, (size.height - side) / 2);
    final ratio = snapRatio;
    if (ratio != null) {
      final pixels = (side * ratio / grid).floor();
      if (pixels > 0) {
        module = pixels / ratio;
        final lead = ((side - module * grid) / 2 * ratio).floor() / ratio;
        origin += Offset(lead, lead);
      }
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = paper);

    final k = QrCodeView.knockoutModules(n);
    final first = (n - k) ~/ 2;
    assert(first >= 8, 'the logo must not touch a finder pattern');
    bool inLogo(int r, int c) => QrCodeView.insideKnockout(n, r, c);

    final dark = Path();
    final start =
        origin +
        Offset(QrCodeView.quietZone * module, QrCodeView.quietZone * module);
    for (var r = 0; r < n; r++) {
      var c = 0;
      while (c < n) {
        if (!image.isDark(r, c) || inLogo(r, c)) {
          c++;
          continue;
        }
        final from = c;
        while (c < n && image.isDark(r, c) && !inLogo(r, c)) {
          c++;
        }
        dark.addRect(
          Rect.fromLTWH(
            start.dx + from * module,
            start.dy + r * module,
            (c - from) * module,
            module,
          ),
        );
      }
    }
    canvas.drawPath(
      dark,
      Paint()
        ..color = ink
        ..isAntiAlias = false,
    );

    final logo = Rect.fromLTWH(
      start.dx + first * module,
      start.dy + first * module,
      k * module,
      k * module,
    );
    // Modules crossing the curve were painted whole; the paper cuts them clean.
    canvas.drawRRect(
      RRect.fromRectXY(
        logo,
        k * QrCodeView.knockoutRadiusShare * module,
        k * QrCodeView.knockoutRadiusShare * module,
      ),
      Paint()..color = paper,
    );
    canvas.save();
    canvas.translate(logo.left, logo.top);
    paintCoffeeMark(
      canvas,
      Size.square(math.min(logo.width, logo.height)),
      markColors,
      fill: 0.8,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(QrCodePainter old) =>
      old.data != data ||
      old.ink != ink ||
      old.paper != paper ||
      old.snapRatio != snapRatio ||
      old.markColors.ink != markColors.ink ||
      old.markColors.accent != markColors.accent;
}
