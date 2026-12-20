import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/charts/chart_style.dart';
import '../../data/world_map.dart';
import 'world_map_paths.dart';

/// Size in dp under which a country with brews is drawn as a dot too.
const double mapDotThreshold = 6;

/// Radius in dp of a country dot.
const double mapDotRadius = 4;

/// Border width in dp of a country with data.
const double mapShadedBorder = 1;

/// Border width in dp of a country without data (thin and subtle).
const double mapLandBorder = 0.5;

/// Side in dp of a country's semantics node.
const double mapSemanticsSide = 24;

/// Paints the world map: flat land with a hairline border, countries with
/// data in their shade with a solid border, dots for tiny ones and the selection
/// outline (ADR-0026, ADR-0028). Hit testing lives in the widget.
class WorldMapPainter extends CustomPainter {
  /// Creates a painter; [classes] maps ISO to a shade 1..5 (absent = land).
  WorldMapPainter({
    required this.map,
    required this.paths,
    required this.classes,
    required this.style,
    required this.zoom,
    required this.semanticLabel,
    this.selected,
    this.onTap,
    this.textDirection = TextDirection.ltr,
    super.repaint,
  });

  /// The decoded map.
  final WorldMap map;

  /// Cached paths of [map].
  final WorldMapPaths paths;

  /// ISO to shade 1..5.
  final Map<String, int> classes;

  /// The selected country, outlined.
  final String? selected;

  /// Colours.
  final ChartStyle style;

  /// Current zoom (read at paint time; changes repaint through `repaint`).
  final double Function() zoom;

  /// Screen reader label of a country with brews.
  final String Function(String iso) semanticLabel;

  /// Direction of the semantics labels.
  final TextDirection textDirection;

  /// Called by the semantics tap action.
  final ValueChanged<String>? onTap;

  /// Countries with a shade whose bounding box is under [mapDotThreshold] dp at
  /// [pxPerUnit]: drawn as dots and hit tested by anchor.
  static Set<String> dotsAt(
    WorldMap map,
    Map<String, int> classes,
    double pxPerUnit,
  ) {
    final dots = <String>{};
    for (final iso in classes.keys) {
      final c = map.byIso(iso);
      if (c == null) continue;
      final side = (c.maxX - c.minX) > (c.maxY - c.minY)
          ? c.maxX - c.minX
          : c.maxY - c.minY;
      if (side * pxPerUnit < mapDotThreshold) dots.add(iso);
    }
    return dots;
  }

  Color _fill(String? iso) {
    final shade = iso == null ? null : classes[iso];
    return shade == null || shade < 1
        ? style.mapLand
        : style.mapScale[shade.clamp(1, style.mapScale.length) - 1];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fit = size.width / map.width;
    final unit = 1 / (fit * zoom());
    canvas.scale(fit);
    final fill = Paint()..style = PaintingStyle.fill;
    // Countries without data: flat land with a hairline border. Countries
    // with data: their shade and a solid border, drawn on top.
    fill.color = style.mapLand;
    final hairline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = mapLandBorder * unit
      ..strokeJoin = StrokeJoin.round
      ..color = style.mapBorder;
    final shaded = <int>[];
    for (var i = 0; i < map.countries.length; i++) {
      if (classes.containsKey(map.countries[i].iso)) {
        shaded.add(i);
      } else {
        canvas
          ..drawPath(paths.paths[i], fill)
          ..drawPath(paths.paths[i], hairline);
      }
    }
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = mapShadedBorder * unit
      ..strokeJoin = StrokeJoin.round
      ..color = style.mapScale.last;
    for (final i in shaded) {
      fill.color = _fill(map.countries[i].iso);
      canvas
        ..drawPath(paths.paths[i], fill)
        ..drawPath(paths.paths[i], border);
    }
    final dots = dotsAt(map, classes, 1 / unit);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = unit
      ..color = style.mapDotOutline;
    for (final iso in dots) {
      final c = map.byIso(iso)!;
      final center = Offset(c.anchorX.toDouble(), c.anchorY.toDouble());
      fill.color = _fill(iso);
      canvas
        ..drawCircle(center, mapDotRadius * unit, fill)
        ..drawCircle(center, mapDotRadius * unit, ring);
    }
    final sel = selected == null ? null : map.byIso(selected!);
    if (sel != null) {
      final outline = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * unit
        ..strokeJoin = StrokeJoin.round
        ..color = style.mapSelected;
      canvas.drawPath(paths.paths[map.countries.indexOf(sel)], outline);
      if (dots.contains(selected)) {
        canvas.drawCircle(
          Offset(sel.anchorX.toDouble(), sel.anchorY.toDouble()),
          (mapDotRadius + 1) * unit,
          outline,
        );
      }
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final fit = size.width / map.width;
    const half = mapSemanticsSide / 2;
    final isos = classes.keys.where((i) => map.byIso(i) != null).toList()
      ..sort();
    return [
      for (final iso in isos)
        CustomPainterSemantics(
          key: ValueKey(iso),
          rect: Rect.fromCenter(
            center: Offset(
              map.byIso(iso)!.anchorX * fit,
              map.byIso(iso)!.anchorY * fit,
            ),
            width: half * 2,
            height: half * 2,
          ),
          properties: SemanticsProperties(
            label: semanticLabel(iso),
            textDirection: textDirection,
            button: true,
            selected: iso == selected,
            onTap: onTap == null ? null : () => onTap!(iso),
          ),
        ),
    ];
  };

  @override
  bool shouldRepaint(WorldMapPainter oldDelegate) =>
      oldDelegate.map != map ||
      oldDelegate.selected != selected ||
      !mapEquals(oldDelegate.classes, classes) ||
      oldDelegate.style.mapLand != style.mapLand ||
      oldDelegate.style.mapBorder != style.mapBorder ||
      oldDelegate.style.mapSelected != style.mapSelected ||
      oldDelegate.style.mapDotOutline != style.mapDotOutline ||
      !listEquals(oldDelegate.style.mapScale, style.mapScale);

  @override
  bool shouldRebuildSemantics(WorldMapPainter oldDelegate) =>
      oldDelegate.map != map ||
      oldDelegate.selected != selected ||
      !mapEquals(oldDelegate.classes, classes);
}
