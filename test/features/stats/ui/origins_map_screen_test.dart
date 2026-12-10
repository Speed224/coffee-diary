@Timeout(Duration(seconds: 30))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/features/stats/data/world_map.dart';
import 'package:coffee_diary/features/stats/ui/map/map_legend.dart';
import 'package:coffee_diary/features/stats/ui/map/map_zoom_buttons.dart';
import 'package:coffee_diary/features/stats/ui/map/origin_list.dart';
import 'package:coffee_diary/features/stats/ui/map/origins_map.dart';
import 'package:coffee_diary/features/stats/ui/map/world_map_painter.dart';
import 'package:coffee_diary/features/stats/ui/origins_map_screen.dart';
import 'package:coffee_diary/features/stats/ui/stats_providers.dart';
import 'package:coffee_diary/features/stats/ui/widgets/stats_filters.dart';
import 'package:coffee_diary/features/stock/ui/coffee_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/stats_ui.dart';

final world = WorldMap.decode(
  ByteData.sublistView(File(worldMapAsset).readAsBytesSync()),
);

/// Opens the Stats tab, then the map page.
Future<void> openMap(WidgetTester t, {double textScale = 1, Size? view}) async {
  await openStats(
    t,
    textScale: textScale,
    overrides: [worldMapProvider.overrideWith((ref) async => world)],
  );
  if (view != null) t.view.physicalSize = view;
  await t.scrollUntilVisible(find.text('Open map'), 200);
  await t.pumpAndSettle();
  await t.tap(find.text('Open map'));
  await t.pumpAndSettle();
}

final _paint = find.descendant(
  of: find.byType(InteractiveViewer),
  matching: find.byType(CustomPaint),
);

/// Global position of [iso]'s anchor on the painted (panned) map.
Offset anchorOf(WidgetTester t, String iso) {
  final box = t.renderObject<RenderBox>(_paint);
  final c = world.byIso(iso)!;
  final fit = box.size.width / world.width;
  return box.localToGlobal(Offset(c.anchorX * fit, c.anchorY * fit));
}

String? selectedOf(WidgetTester t) =>
    (t.widget<CustomPaint>(_paint).painter! as WorldMapPainter).selected;

void main() {
  testWidgets('the filters button sits in the app bar, with no FAB, on Stats '
      'and on the map', (t) async {
    Finder inBar() => find.descendant(
      of: find.byType(AppBar),
      matching: find.byIcon(Icons.tune),
    );
    await openMap(t);
    expect(find.byType(OriginsMapScreen), findsOneWidget);
    expect(inBar(), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byType(OriginsMapScreen), findsNothing);
    expect(inBar(), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('caption, legend, map, list in this order; the map takes half '
      'the screen; a tap outlines on the next frame and opens the sheet; a '
      'country without data is outlined and says so', (t) async {
    await openMap(t);
    expect(find.byType(OriginsMapScreen), findsOneWidget);
    final caption = t.getTopLeft(find.textContaining('Natural Earth')).dy;
    final legend = t.getTopLeft(find.text('Brews').first).dy;
    final map = t.getRect(find.byType(OriginsMap));
    expect(caption, lessThan(legend));
    final legendBottom = t.getBottomLeft(find.byType(MapLegend)).dy;
    // The 16 dp margin between the text and the map (owner, rc.7), and 8 dp
    // between the map and the list.
    expect(map.top - legendBottom, moreOrLessEquals(16));
    expect(
      t.getTopLeft(find.text('Countries')).dy - map.bottom,
      greaterThanOrEqualTo(8),
    );
    // rc.7 design: expanded, the map is 55 % of the 584 dp body (640 minus
    // the app bar) less the 8 dp margin under it: 313 dp, 0.49 of 640 (was
    // 0.43 with the filters bar).
    expect(map.height, greaterThanOrEqualTo(640 * 0.48));
    expect(find.byType(StatsFiltersButton), findsOneWidget);
    expect(find.text('Tap a country'), findsOneWidget);

    await t.tapAt(anchorOf(t, 'KE'));
    await t.pump(); // first frame after tap-up: no double-tap wait
    expect(selectedOf(t), 'KE');
    await t.pumpAndSettle();
    expect(find.textContaining('Kenya · '), findsOneWidget);
    expect(find.textContaining('Kenya AA · Rossi'), findsOneWidget);

    await t.tapAt(const Offset(180, 10)); // barrier
    await t.pumpAndSettle();
    expect(find.textContaining('Kenya · '), findsNothing);
    await t.tapAt(anchorOf(t, 'ET'));
    await t.pump(); // instant, like a country with data
    expect(selectedOf(t), 'ET');
    await t.pumpAndSettle();
    expect(find.text('Ethiopia: no brews'), findsOneWidget);
    // A country that grows no coffee is named too.
    await t.tapAt(anchorOf(t, 'FR'));
    await t.pumpAndSettle();
    expect(selectedOf(t), 'FR');
    expect(find.text('France: no brews'), findsOneWidget);
  });

  testWidgets('a period switch in the filters keeps the map mounted; a coffee '
      'in the sheet opens its detail', (t) async {
    await openMap(t);
    final map = t.element(find.byType(OriginsMap));

    await t.tap(find.byTooltip('12m · Filters'));
    await t.pumpAndSettle();
    await pickFilter(t, 'Period', '3m');
    await closeFilters(t);
    expect(find.byTooltip('3m · 1 filter'), findsOneWidget);
    expect(t.element(find.byType(OriginsMap)), same(map));

    await t.tap(find.byTooltip('3m · 1 filter'));
    await t.pumpAndSettle();
    await pickFilter(t, 'Period', '12m');
    await closeFilters(t);
    expect(t.element(find.byType(OriginsMap)), same(map));

    await t.tapAt(anchorOf(t, 'KE'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Kenya AA · Rossi'));
    await t.pumpAndSettle();
    expect(find.byType(OriginsMapScreen), findsNothing);
    expect(find.byType(CoffeeDetailScreen), findsOneWidget);
  });

  testWidgets('a method filter and another metric change the list '
      '(large text, 360 dp)', (t) async {
    await openMap(t, textScale: 1.3);
    expect(find.text('11 brews · 1 coffee'), findsWidgets);

    await t.tap(find.byTooltip('12m · Filters'));
    await t.pumpAndSettle();
    await pickFilter(t, 'Method', 'V60');
    await pickFilter(t, 'Colour by', 'Coffee used (g)');
    await closeFilters(t);
    expect(find.byTooltip('12m · 1 filter'), findsOneWidget);
    expect(find.text('11 brews · 1 coffee'), findsNothing);
    expect(find.text('Coffee used (g)'), findsOneWidget); // legend
    expect(find.textContaining('4 brews'), findsWidgets);
  });

  testWidgets('scrolling the list collapses the map; touching the map '
      'expands it again, keeping zoom, selection and the map itself', (
    t,
  ) async {
    await openMap(t, textScale: 1.3); // more rows than fit under the map
    final mapState = t.element(find.byType(OriginsMap));
    double height() => t.getSize(find.byType(OriginsMap)).height;
    double zoom() => t
        .widget<MapZoomButtons>(find.byType(MapZoomButtons))
        .controller
        .value
        .getMaxScaleOnAxis();
    final expanded = height();
    await t.tapAt(anchorOf(t, 'FR'));
    await t.pumpAndSettle();
    expect(selectedOf(t), 'FR');
    await t.tap(find.byTooltip('Zoom in'));
    await t.pumpAndSettle();
    expect(zoom(), 2);

    final list = find
        .descendant(
          of: find.byType(OriginList),
          matching: find.byType(Scrollable),
        )
        .first;
    await t.drag(list, const Offset(0, -400));
    await t.pumpAndSettle();
    final collapsed = height();
    // 30 % of the body, never under 4 x 48 dp; less the 8 dp margin.
    expect(collapsed, moreOrLessEquals(4 * 48 - 8));
    expect(collapsed, lessThan(expanded - 100));
    expect((zoom(), selectedOf(t)), (2.0, 'FR'));

    // A pan on the map (no tap) brings it back.
    final pan = await t.startGesture(t.getCenter(find.byType(OriginsMap)));
    await pan.moveBy(const Offset(30, 0));
    await pan.up();
    await t.pumpAndSettle();
    expect(height(), moreOrLessEquals(expanded));
    expect((zoom(), selectedOf(t)), (2.0, 'FR'));
    expect(t.element(find.byType(OriginsMap)), same(mapState));
  });

  testWidgets('rc.10 grey map: on a frame where the covering fit rounds a '
      'hair under it, the map still paints its countries in the ramp', (
    t,
  ) async {
    // 934.48 dp tall: the map frame is 1e-13 dp taller than the scaled map,
    // and clamping the first view threw (an error box, grey in release).
    await openMap(t, view: const Size(360, 934.48));
    expect(t.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
    final painter = t.widget<CustomPaint>(_paint).painter! as WorldMapPainter;
    final ramp = painter.style.mapScale;
    expect(
      t.renderObject(_paint),
      paints..something(
        (method, args) =>
            method == #drawPath &&
            (args[1] as Paint).color.toARGB32() ==
                ramp[painter.classes['CO']! - 1].toARGB32(),
      ),
    );
  });
}
