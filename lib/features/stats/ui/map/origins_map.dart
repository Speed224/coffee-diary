import 'package:material_ui/material_ui.dart';

import '../../data/origin_stats.dart';
import '../../data/world_map.dart';
import '../charts/chart_style.dart';
import 'world_map_painter.dart';
import 'world_map_paths.dart';

/// Zoom of one double-tap.
const double mapDoubleTapZoom = 2.5;

/// Largest pinch zoom.
const double mapMaxZoom = 8;

/// Extra tap slop in dp around a dot (on top of its radius).
const double mapDotSlop = 12;

/// Margin in dp around a drawn dot that always picks the dot.
const double mapDotTouch = 2;

/// The country tapped at grid point (x, y) when one grid unit is [pxPerUnit]
/// dp, with [classes] the shaded countries (ADR-0028 order in
/// [WorldMap.hitTest]).
String? originsMapHit(
  WorldMap map,
  Map<String, int> classes,
  double x,
  double y,
  double pxPerUnit,
) => map.hitTest(
  x,
  y,
  dots: WorldMapPainter.dotsAt(map, classes, pxPerUnit),
  shaded: classes.keys.toSet(),
  dotRadius: (mapDotRadius + mapDotTouch) / pxPerUnit,
  dotSlop: (mapDotRadius + mapDotSlop) / pxPerUnit,
);

/// The origins map: countries shaded by brews. Static in the stats card
/// (`interactive: false`, the card carries one label), pinch/drag/double-tap
/// zoom and tappable countries on the map page (`interactive: true`).
class OriginsMap extends StatefulWidget {
  /// Creates the map; [brewsByIso] feeds the shades through [mapScaleClass].
  const OriginsMap({
    required this.map,
    required this.brewsByIso,
    required this.semanticLabel,
    this.selected,
    this.interactive = false,
    this.onCountryTap,
    super.key,
  });

  /// The decoded world map.
  final WorldMap map;

  /// Brews in the period per ISO code.
  final Map<String, int> brewsByIso;

  /// The country outlined as selected.
  final String? selected;

  /// Zoom, pan, tap and per-country semantics.
  final bool interactive;

  /// Called with the ISO code of a tapped country.
  final ValueChanged<String>? onCountryTap;

  /// Screen reader label of a country with brews.
  final String Function(String iso) semanticLabel;

  @override
  State<OriginsMap> createState() => _OriginsMapState();
}

class _OriginsMapState extends State<OriginsMap> {
  final TransformationController _controller = TransformationController();
  Offset _doubleTapAt = Offset.zero;

  double get _zoom => _controller.value.getMaxScaleOnAxis();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Map<String, int> get _classes => {
    for (final e in widget.brewsByIso.entries)
      if (mapScaleClass(e.value) > 0) e.key: mapScaleClass(e.value),
  };

  void _tap(Offset p, double fit) {
    final iso = originsMapHit(
      widget.map,
      _classes,
      p.dx / fit,
      p.dy / fit,
      fit * _zoom,
    );
    if (iso != null) widget.onCountryTap?.call(iso);
  }

  void _toggleZoom(Size size) {
    if (_zoom > 1) {
      _controller.value = Matrix4.identity();
      return;
    }
    const s = mapDoubleTapZoom;
    final tx = (-_doubleTapAt.dx * (s - 1)).clamp(-size.width * (s - 1), 0.0);
    final ty = (-_doubleTapAt.dy * (s - 1)).clamp(-size.height * (s - 1), 0.0);
    _controller.value = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(s, s, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final map = widget.map;
    final style = ChartStyle.of(context);
    final paths = WorldMapPaths.of(map);
    return AspectRatio(
      aspectRatio: map.width / map.height,
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, box) {
            final size = Size(
              box.maxWidth,
              box.maxWidth * map.height / map.width,
            );
            final fit = size.width / map.width;
            final paint = CustomPaint(
              size: size,
              painter: WorldMapPainter(
                map: map,
                paths: paths,
                classes: _classes,
                selected: widget.selected,
                style: style,
                zoom: () => _zoom,
                repaint: _controller,
                semanticLabel: widget.semanticLabel,
                onTap: widget.onCountryTap,
                textDirection: Directionality.of(context),
              ),
            );
            if (!widget.interactive) return ExcludeSemantics(child: paint);
            return InteractiveViewer(
              transformationController: _controller,
              minScale: 1,
              maxScale: mapMaxZoom,
              clipBehavior: Clip.hardEdge,
              child: GestureDetector(
                onTapUp: (d) => _tap(d.localPosition, fit),
                onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
                onDoubleTap: () => _toggleZoom(size),
                child: paint,
              ),
            );
          },
        ),
      ),
    );
  }
}
