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

  /// The zoom over the covering fit (1 = no zoom).
  double get zoom => value.getMaxScaleOnAxis();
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
  /// [focus] (grid units × fit) there, clamped to the map.
  ///
  /// The covering fit makes the scaled map as large as the frame on one side,
  /// but `map.height * (frame / map.height)` may round to a hair under the
  /// frame (5.7e-14 dp at 934.48 dp): the lower bound is capped at 0, or
  /// `clamp` throws and the frame shows an error box (rc.10 grey map).
  void _show(double scale, Offset focus, Size viewport, Size child) {
    final c = viewport.center(Offset.zero);
    final tx = (c.dx - focus.dx * scale).clamp(
      math.min<double>(viewport.width - child.width * scale, 0.0),
      0.0,
    );
    final ty = (c.dy - focus.dy * scale).clamp(
      math.min<double>(viewport.height - child.height * scale, 0.0),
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

  /// Places the view for a frame of [viewport]: the first time on the data
  /// ([_place]), after a resize on the scene point that was at the centre,
  /// at the same zoom.
  void _layout(Size viewport, Size child, double fit) {
    final c = _controller;
    final oldViewport = c._viewport, oldFit = c._fit;
    c
      .._viewport = viewport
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
      _show(s, focus / oldFit * fit, viewport, child);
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
                  _layout(viewport, child, fit);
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
