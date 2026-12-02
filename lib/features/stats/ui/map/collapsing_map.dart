import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/tokens.dart';

/// Share of the page body the map takes while expanded (owner, rc.7).
const double mapExpandedShare = 0.55;

/// Share of the page body the map keeps once the list has collapsed it.
const double mapCollapsedShare = 0.30;

/// Smallest map height in dp: the zoom buttons and the hint always fit.
const double mapMinHeight = 4 * Sizes.minTouch;

/// Height the list under the map keeps at least, in dp.
const double mapListMinHeight = 3 * Sizes.minTouch;

/// The origins map page layout: [header] (caption, legend), 16 dp, the [map]
/// and, 8 dp under it, the scrolling [list].
///
/// The map is [mapExpandedShare] of the body; scrolling the list down shrinks
/// it to [mapCollapsedShare] (never under [mapMinHeight]) and scrolling back
/// over the list's first rows grows it, like a pinned header; any touch on
/// the map animates it back to expanded (owner, rc.7). Only the map's height
/// changes: its state (zoom, pan, selection) is kept by the caller.
class CollapsingMap extends StatefulWidget {
  /// Lays out [header], [map] and [list].
  const CollapsingMap({
    required this.header,
    required this.map,
    required this.list,
    super.key,
  });

  /// Text above the map.
  final Widget header;

  /// The interactive map; fills the height it is given.
  final Widget map;

  /// The scrolling list under the map; its scrolling collapses the map.
  final Widget list;

  @override
  State<CollapsingMap> createState() => _CollapsingMapState();
}

class _CollapsingMapState extends State<CollapsingMap>
    with SingleTickerProviderStateMixin {
  // 0 = map expanded, 1 = collapsed.
  late final _collapse = AnimationController(
    vsync: this,
    duration: Durations.medium1,
  );
  // Expanded minus collapsed map height, from the last layout.
  double _range = 0;

  @override
  void dispose() {
    _collapse.dispose();
    super.dispose();
  }

  /// Follows the list: scrolling down collapses the map, scrolling back up
  /// expands it over the list's first [_range] dp.
  bool _onListScroll(ScrollUpdateNotification n) {
    final delta = n.scrollDelta ?? 0;
    if (n.depth != 0 || _range <= 0 || delta == 0) return false;
    if (delta > 0 || n.metrics.pixels - n.metrics.minScrollExtent < _range) {
      _collapse
        ..stop()
        ..value = (_collapse.value + delta / _range).clamp(0.0, 1.0);
    }
    return false;
  }

  /// Any touch on the map expands it again.
  void _expand() {
    if (_collapse.value > 0) _collapse.animateTo(0, curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, page) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.header,
        // Margin between the text and the map (owner, rc.7).
        const SizedBox(height: Spacing.m),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final expanded = math.max(
                math.min(
                  page.maxHeight * mapExpandedShare,
                  box.maxHeight - mapListMinHeight,
                ),
                mapMinHeight,
              );
              final collapsed = math.min(
                math.max(page.maxHeight * mapCollapsedShare, mapMinHeight),
                expanded,
              );
              _range = expanded - collapsed;
              return Column(
                children: [
                  AnimatedBuilder(
                    animation: _collapse,
                    builder: (context, child) => SizedBox(
                      height: lerpDouble(expanded, collapsed, _collapse.value),
                      child: child,
                    ),
                    child: Padding(
                      // The same margin between the map and the list.
                      padding: const EdgeInsets.fromLTRB(
                        Spacing.m,
                        0,
                        Spacing.m,
                        Spacing.s,
                      ),
                      child: Listener(
                        onPointerDown: (_) => _expand(),
                        child: widget.map,
                      ),
                    ),
                  ),
                  Expanded(
                    child: NotificationListener<ScrollUpdateNotification>(
                      onNotification: _onListScroll,
                      child: widget.list,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}
