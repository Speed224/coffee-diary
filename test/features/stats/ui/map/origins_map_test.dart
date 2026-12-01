import 'dart:typed_data';

import 'package:coffee_diary/features/stats/data/world_map.dart';
import 'package:coffee_diary/features/stats/ui/map/map_legend.dart';
import 'package:coffee_diary/features/stats/ui/map/origins_map.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump_kit.dart';

Int32List square(int x, int y, int side) =>
    Int32List.fromList([x, y, x + side, y, x + side, y + side, x, y + side]);

// A 400x200 grid: ET is a big square, RW a 6-unit one (a dot at 1x).
final fixture = WorldMap(
  width: 400,
  height: 200,
  countries: [
    MapCountry(
      iso: 'ET',
      anchorX: 100,
      anchorY: 100,
      rings: [square(40, 40, 120)],
    ),
    MapCountry(
      iso: 'RW',
      anchorX: 300,
      anchorY: 100,
      rings: [square(297, 97, 6)],
    ),
  ],
);

void collect(SemanticsNode node, List<SemanticsNode> out) {
  if (node.label.isNotEmpty) out.add(node);
  node.visitChildren((c) {
    collect(c, out);
    return true;
  });
}

void main() {
  testWidgets('interactive map: one semantics node per country with brews, '
      'tap hits the country and the dot', (tester) async {
    final taps = <String>[];
    await pumpKit(
      tester,
      OriginsMap(
        map: fixture,
        brewsByIso: const {'ET': 12, 'RW': 1},
        interactive: true,
        onCountryTap: taps.add,
        semanticLabel: (iso) => 'label $iso',
      ),
    );
    final handle = tester.ensureSemantics();
    final nodes = <SemanticsNode>[];
    collect(tester.getSemantics(find.byType(OriginsMap)), nodes);
    final labels = nodes
        .map((n) => n.label)
        .where((l) => l.startsWith('label'));
    expect(labels, unorderedEquals(['label ET', 'label RW']));
    expect(
      nodes.firstWhere((n) => n.label == 'label ET').flagsCollection.isButton,
      isTrue,
    );

    final box = tester.getRect(find.byType(OriginsMap));
    final fit = box.width / fixture.width;
    // inside ET, then a few dp away from the RW dot but inside its slop
    await tester.tapAt(box.topLeft + Offset(100 * fit, 100 * fit));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(box.topLeft + Offset(300 * fit + 10, 100 * fit));
    await tester.pump(const Duration(milliseconds: 400));
    expect(taps, ['ET', 'RW']);
    handle.dispose();
  });

  testWidgets('double-tap zooms to 2.5x, a second double-tap resets', (
    tester,
  ) async {
    await pumpKit(
      tester,
      OriginsMap(
        map: fixture,
        brewsByIso: const {'ET': 12},
        interactive: true,
        semanticLabel: (iso) => iso,
      ),
    );
    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer),
    );
    double zoom() => viewer.transformationController!.value.getMaxScaleOnAxis();
    Future<void> doubleTap() async {
      final at = tester.getCenter(find.byType(OriginsMap));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 400));
    }

    await doubleTap();
    expect(zoom(), mapDoubleTapZoom);
    await doubleTap();
    expect(zoom(), 1);
  });

  testWidgets('legend shows the five ranges in the locale', (tester) async {
    await pumpKit(tester, const MapLegend(), locale: const Locale('it'));
    expect(find.text('Estrazioni'), findsOneWidget);
    for (final r in ['1–2', '3–9', '10–29', '30–99', '100+']) {
      expect(find.text(r), findsOneWidget);
    }
    expect(find.byType(MapScaleSwatch), findsNWidgets(5));
  });
}
