@Timeout(Duration(seconds: 30))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/features/stats/data/world_map.dart';
import 'package:coffee_diary/features/stats/ui/map/origins_map.dart';
import 'package:coffee_diary/features/stats/ui/map/world_map_painter.dart';
import 'package:coffee_diary/features/stats/ui/origins_map_screen.dart';
import 'package:coffee_diary/features/stats/ui/stats_providers.dart';
import 'package:coffee_diary/features/stock/ui/coffee_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/stats_ui.dart';

final world = WorldMap.decode(
  ByteData.sublistView(File(worldMapAsset).readAsBytesSync()),
);

/// Opens the Stats tab, then the map page.
Future<void> openMap(WidgetTester t, {double textScale = 1}) async {
  await openStats(
    t,
    textScale: textScale,
    overrides: [worldMapProvider.overrideWith((ref) async => world)],
  );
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
  testWidgets('caption, legend, map, list in this order; the map takes half '
      'the screen; a tap outlines on the next frame and opens the sheet; a '
      'country without data is outlined and says so', (t) async {
    await openMap(t);
    expect(find.byType(OriginsMapScreen), findsOneWidget);
    final caption = t.getTopLeft(find.textContaining('Natural Earth')).dy;
    final legend = t.getTopLeft(find.text('Brews').first).dy;
    final map = t.getRect(find.byType(OriginsMap));
    expect(caption, lessThan(legend));
    expect(legend, lessThan(map.top));
    expect(map.bottom, lessThan(t.getTopLeft(find.text('Countries')).dy));
    // Half of 640 dp minus what the list floor (3 x 48 dp) takes back, and
    // minus the 8 dp rounded-corner margin under the filters bar (0.43).
    expect(map.height, greaterThanOrEqualTo(640 * 0.43));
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

    await t.tap(find.text('12 months · Filters'));
    await t.pumpAndSettle();
    await pickFilter(t, 'Period', '12 weeks');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.text('12 weeks · Filters'), findsOneWidget);
    expect(t.element(find.byType(OriginsMap)), same(map));

    await t.tap(find.text('12 weeks · Filters'));
    await t.pumpAndSettle();
    await pickFilter(t, 'Period', '12 months');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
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

    await t.tap(find.text('12 months · Filters'));
    await t.pumpAndSettle();
    await pickFilter(t, 'Method', 'V60');
    await pickFilter(t, 'Colour by', 'Coffee used (g)');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.text('12 months · 1 filter'), findsOneWidget);
    expect(find.text('11 brews · 1 coffee'), findsNothing);
    expect(find.text('Coffee used (g)'), findsOneWidget); // legend
    expect(find.textContaining('4 brews'), findsWidgets);
  });
}
