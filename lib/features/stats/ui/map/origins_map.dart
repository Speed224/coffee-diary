import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/settings/settings_providers.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/world_map.dart';
import '../charts/chart_style.dart';
import 'map_zoom_buttons.dart';
import 'world_map_painter.dart';
import 'world_map_paths.dart';

/// Zoom factor of one press on a zoom button.
const double mapZoomStep = 2;

/// Largest zoom.
const double mapMaxZoom = 8;

/// Extra tap slop in dp around a dot (on top of its radius).
const double mapDotSlop = 12;

/// Margin in dp around a drawn dot that always picks the dot.
const double mapDotTouch = 2;

/// The country tapped at grid point (x, y) when one grid unit is [pxPerUnit]
/// dp, with [classes] the shaded countries (ADR-0028 order in
/// [WorldMap.hitTest]); only a country with data answers, the rest of the
/// map is not tappable.
String? originsMapHit(
  WorldMap map,
  Map<String, int> classes,
  double x,
  double y,
  double pxPerUnit,
) {
  final iso = map.hitTest(
    x,
    y,
    dots: WorldMapPainter.dotsAt(map, classes, pxPerUnit),
    shaded: classes.keys.toSet(),
    dotRadius: (mapDotRadius + mapDotTouch) / pxPerUnit,
    dotSlop: (mapDotRadius + mapDotSlop) / pxPerUnit,
  );
  return classes.containsKey(iso) ? iso : null;
}

/// The origins map: countries with data in their shade (1..5 in [shades]),
/// the rest flat land.
///
/// Static and width-fitted in the stats card (`interactive: false`, the card
/// carries one label). On the map page (`interactive: true`) it fills its
/// parent (which must bound its height) inside a rounded outlined frame, covering it (pan to see the rest),
/// with pinch zoom, + / − buttons on the handed side, an optional [hint]
/// under the map, and an instant single tap (no double-tap wait).
class OriginsMap extends ConsumerStatefulWidget {
  /// Creates the map.
  const OriginsMap({
    required this.map,
    required this.shades,
    required this.semanticLabel,
    this.selected,
    this.interactive = false,
    this.hint,
    this.onCountryTap,
    super.key,
  });

  /// The decoded world map.
  final WorldMap map;

  /// Shade 1..5 per ISO code; absent countries have no data.
  final Map<String, int> shades;

  /// The country outlined as selected.
  final String? selected;

  /// Frame, zoom, pan, tap and per-country semantics.
  final bool interactive;

  /// Short line under the interactive map; null for none.
  final String? hint;

  /// Called with the ISO code of a tapped country with data.
  final ValueChanged<String>? onCountryTap;

  /// Screen reader label of a country with data.
  final String Function(String iso) semanticLabel;

  @override
  ConsumerState<OriginsMap> createState() => _OriginsMapState();
}

class _OriginsMapState extends ConsumerState<OriginsMap> {
  final TransformationController _controller = TransformationController();
  bool _placed = false;

  double get _zoom => _controller.value.getMaxScaleOnAxis();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _tap(Offset p, double fit) {
    final iso = originsMapHit(
      widget.map,
      widget.shades,
      p.dx / fit,
      p.dy / fit,
      fit * _zoom,
    );
    if (iso != null) widget.onCountryTap?.call(iso);
  }

  /// Sets zoom [scale] keeping the scene point under the viewport centre
  /// [focus] (grid units × fit) there, clamped to the map.
  void _show(double scale, Offset focus, Size viewport, Size child) {
    final c = viewport.center(Offset.zero);
    final tx = (c.dx - focus.dx * scale).clamp(
      viewport.width - child.width * scale,
      0.0,
    );
    final ty = (c.dy - focus.dy * scale).clamp(
      viewport.height - child.height * scale,
      0.0,
    );
    _controller.value = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void _zoomBy(double factor, Size viewport, Size child) {
    final s = _zoom;
    final t = _controller.value.getTranslation();
    final c = viewport.center(Offset.zero);
    final focus = Offset((c.dx - t.x) / s, (c.dy - t.y) / s);
    _show((s * factor).clamp(1.0, mapMaxZoom), focus, viewport, child);
  }

  /// Centres the first view on the countries with data (the map is wider or
  /// taller than its frame). Runs before the viewer exists, so nothing
  /// listens to the controller yet.
  void _place(Size viewport, Size child, double fit) {
    _placed = true;
    final map = widget.map;
    final boxes = [for (final iso in widget.shades.keys) ?map.byIso(iso)];
    final focus = boxes.isEmpty
        ? child.center(Offset.zero)
        : Offset(
            (boxes.map((c) => c.minX).reduce(math.min) +
                    boxes.map((c) => c.maxX).reduce(math.max)) /
                2 *
                fit,
            (boxes.map((c) => c.minY).reduce(math.min) +
                    boxes.map((c) => c.maxY).reduce(math.max)) /
                2 *
                fit,
          );
    _show(1, focus, viewport, child);
  }

  CustomPaint _paint(Size size) => CustomPaint(
    size: size,
    painter: WorldMapPainter(
      map: widget.map,
      paths: WorldMapPaths.of(widget.map),
      classes: widget.shades,
      selected: widget.selected,
      style: ChartStyle.of(context),
      zoom: () => _zoom,
      repaint: _controller,
      semanticLabel: widget.semanticLabel,
      onTap: widget.onCountryTap,
      textDirection: Directionality.of(context),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final map = widget.map;
    if (!widget.interactive) {
      return AspectRatio(
        aspectRatio: map.width / map.height,
        child: RepaintBoundary(
          child: LayoutBuilder(
            builder: (context, box) => ExcludeSemantics(
              child: _paint(
                Size(box.maxWidth, box.maxWidth * map.height / map.width),
              ),
            ),
          ),
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final handed = ref.watch(handednessProvider);
    final radius = BorderRadius.circular(Radii.card);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: scheme.outline),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final viewport = box.biggest;
                  // Cover: one side fits the frame, the other pans.
                  final fit = math.max(
                    viewport.width / map.width,
                    viewport.height / map.height,
                  );
                  final child = Size(map.width * fit, map.height * fit);
                  if (!_placed) _place(viewport, child, fit);
                  return Stack(
                    children: [
                      RepaintBoundary(
                        child: InteractiveViewer(
                          transformationController: _controller,
                          constrained: false,
                          minScale: 1,
                          maxScale: mapMaxZoom,
                          clipBehavior: Clip.hardEdge,
                          child: GestureDetector(
                            onTapUp: (d) => _tap(d.localPosition, fit),
                            child: _paint(child),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment(handed.alignment.x, 1),
                        child: Padding(
                          padding: const EdgeInsets.all(Spacing.s),
                          child: MapZoomButtons(
                            controller: _controller,
                            maxZoom: mapMaxZoom,
                            onZoom: (zoomIn) => _zoomBy(
                              zoomIn ? mapZoomStep : 1 / mapZoomStep,
                              viewport,
                              child,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (widget.hint != null) MapHint(widget.hint!),
          ],
        ),
      ),
    );
  }
}
