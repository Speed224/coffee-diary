import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/charts/chart_style.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/world_map.dart';
import 'map_zoom_buttons.dart';
import 'world_map_painter.dart';
import 'world_map_paths.dart';

/// Largest zoom.
const double mapMaxZoom = 8;

/// Margin in dp around the whole world at the minimum zoom.
const double mapFitMargin = Spacing.m;

/// Zoom tolerance when comparing with the step levels.
const double mapZoomEpsilon = 0.01;

/// Smallest zoom: the whole world inside [viewport] with [mapFitMargin] on
/// its tighter axis; [child] is the covering-fit size. In (0, 1].
double mapMinZoom(Size viewport, Size child) => math.max(
  // A floor: a frame under twice the margin must not ask for a zero scale.
  0.05,
  math.min(
    1,
    math.min(
      (viewport.width - 2 * mapFitMargin) / child.width,
      (viewport.height - 2 * mapFitMargin) / child.height,
    ),
  ),
);

/// The zoom one + / − press goes to: levels are [min], 1, 2, 4, 8, and a
/// press never crosses 1.
double mapNextZoom(double zoom, {required bool zoomIn, required double min}) {
  if (zoomIn) {
    return zoom < 1 - mapZoomEpsilon ? 1 : math.min(zoom * 2, mapMaxZoom);
  }
  return zoom > 1 + mapZoomEpsilon ? math.max(zoom / 2, 1) : min;
}

/// [t] limited per axis: a scaled map smaller than [viewport] is centred,
/// else its edges never come inside the frame.
Offset mapClampTranslation(Offset t, double scale, Size viewport, Size child) {
  double axis(double v, double frame, double size) {
    final scaled = size * scale;
    return scaled <= frame
        ? (frame - scaled) / 2
        : v.clamp(frame - scaled, 0.0);
  }

  return Offset(
    axis(t.dx, viewport.width, child.width),
    axis(t.dy, viewport.height, child.height),
  );
}

/// Extra tap slop in dp around a dot (on top of its radius).
const double mapDotSlop = 12;

/// Margin in dp around a drawn dot that always picks the dot.
const double mapDotTouch = 2;

/// The country tapped at grid point (x, y) when one grid unit is [pxPerUnit]
/// dp, with [classes] the shaded countries (ADR-0028 order in
/// [WorldMap.hitTest]); every country answers, those with data first; null
/// on the sea.
String? originsMapHit(
  WorldMap map,
  Map<String, int> classes,
  double x,
  double y,
  double pxPerUnit,
) {
  return map.hitTest(
    x,
    y,
    dots: WorldMapPainter.dotsAt(map, classes, pxPerUnit),
    shaded: classes.keys.toSet(),
    dotRadius: (mapDotRadius + mapDotTouch) / pxPerUnit,
    dotSlop: (mapDotRadius + mapDotSlop) / pxPerUnit,
  );
}

/// The zoom and pan of an interactive [OriginsMap], and whether its first
/// view was placed on the data.
///
/// Owned by the page, above the map, so a resize (the collapsing map) or a
/// remount keeps what the user zoomed into: on a new frame size the map keeps
/// the scene point at the centre and the zoom, and never places itself again.
class MapViewController extends TransformationController {
  bool _placed = false;
  Size? _viewport;
  double? _fit;
  Size? _child;

  @override
  set value(Matrix4 newValue) {
    final viewport = _viewport, child = _child;
    if (viewport == null || child == null) {
      super.value = newValue;
      return;
    }
    final scale = newValue.storage[0];
    final t = mapClampTranslation(
      Offset(newValue.storage[12], newValue.storage[13]),
      scale,
      viewport,
      child,
    );
    super.value = Matrix4.identity()
      ..translateByDouble(t.dx, t.dy, 0, 1)
      ..scaleByDouble(scale, scale, scale, 1);
  }

  /// The zoom over the covering fit (1 = no zoom).
  double get zoom => value.storage[0];
}

/// The origins map: countries with data in their shade (1..5 in [shades])
/// and a solid border, the rest flat land with a hairline border.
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
    this.controller,
    super.key,
  });

  /// The view of the interactive map; null for one owned by the map.
  final MapViewController? controller;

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

  /// Called with the ISO code of a tapped country (with data or not).
  final ValueChanged<String>? onCountryTap;

  /// Screen reader label of a country with data.
  final String Function(String iso) semanticLabel;

  @override
  ConsumerState<OriginsMap> createState() => _OriginsMapState();
}

class _OriginsMapState extends ConsumerState<OriginsMap> {
  MapViewController? _own;

  MapViewController get _controller =>
      widget.controller ?? (_own ??= MapViewController());

  double get _zoom => _controller.zoom;

  @override
  void dispose() {
    _own?.dispose();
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
  /// [focus] (grid units × fit) there; the controller clamps the pan.
  void _show(double scale, Offset focus, Size viewport) {
    final c = viewport.center(Offset.zero);
    _controller.value = Matrix4.identity()
      ..translateByDouble(
        c.dx - focus.dx * scale,
        c.dy - focus.dy * scale,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, scale, 1);
  }

  void _zoomBy({
    required bool zoomIn,
    required Size viewport,
    required double minZoom,
  }) {
    final s = _zoom;
    final t = _controller.value.getTranslation();
    final c = viewport.center(Offset.zero);
    final focus = Offset((c.dx - t.x) / s, (c.dy - t.y) / s);
    _show(mapNextZoom(s, zoomIn: zoomIn, min: minZoom), focus, viewport);
  }

  /// Places the view for a frame of [viewport]: the first time on the data
  /// ([_place]), after a resize on the scene point that was at the centre,
  /// at the same zoom.
  void _layout(Size viewport, Size child, double fit) {
    final c = _controller;
    final oldViewport = c._viewport, oldFit = c._fit;
    c
      .._viewport = viewport
      .._child = child
      .._fit = fit;
    if (!c._placed) {
      _place(viewport, child, fit);
    } else if (oldViewport != null &&
        oldFit != null &&
        oldViewport != viewport) {
      final s = _zoom;
      final t = c.value.getTranslation();
      final centre = oldViewport.center(Offset.zero);
      final focus = Offset((centre.dx - t.x) / s, (centre.dy - t.y) / s);
      _show(
        math.max(s, mapMinZoom(viewport, child)),
        focus / oldFit * fit,
        viewport,
      );
    }
  }

  /// Centres the first view on the countries with data (the map is wider or
  /// taller than its frame).
  void _place(Size viewport, Size child, double fit) {
    _controller._placed = true;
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
    _show(1, focus, viewport);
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
                  final minZoom = mapMinZoom(viewport, child);
                  _layout(viewport, child, fit);
                  return Stack(
                    children: [
                      RepaintBoundary(
                        child: InteractiveViewer(
                          transformationController: _controller,
                          constrained: false,
                          minScale: minZoom,
                          boundaryMargin: const EdgeInsets.all(double.infinity),
                          maxScale: mapMaxZoom,
                          clipBehavior: Clip.hardEdge,
                          child: GestureDetector(
                            onTapUp: (d) => _tap(d.localPosition, fit),
                            child: _paint(child),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: HandedAlign(
                          child: Padding(
                            padding: const EdgeInsets.all(Spacing.s),
                            child: MapZoomButtons(
                              controller: _controller,
                              minZoom: minZoom,
                              maxZoom: mapMaxZoom,
                              onZoom: (zoomIn) => _zoomBy(
                                zoomIn: zoomIn,
                                viewport: viewport,
                                minZoom: minZoom,
                              ),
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
