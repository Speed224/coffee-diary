import 'dart:typed_data';

import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/features/stats/data/origin_stats.dart';
import 'package:coffee_diary/features/stats/data/world_map.dart';
import 'package:coffee_diary/features/stats/ui/map/map_legend.dart';
import 'package:coffee_diary/features/stats/ui/map/origins_map.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

/// Pumps the interactive map in a 328 dp wide frame (right-handed); at 200
/// dp the whole grid fits, taller frames cover it and pan.
Future<void> pumpMap(
  WidgetTester tester,
  Map<String, int> shades, {
  ValueChanged<String>? onTap,
  double height = 200,
}) => pumpKit(
  tester,
  ProviderScope(
    overrides: [handednessProvider.overrideWithValue(Handedness.right)],
    child: SizedBox(
      height: height,
      child: OriginsMap(
        map: fixture,
        shades: shades,
        interactive: true,
        hint: 'hint',
        onCountryTap: onTap,
        semanticLabel: (iso) => 'label $iso',
      ),
    ),
  ),
);

/// Global position of grid point (x, y) on the painted (panned, zoomed) map.
Offset onMap(WidgetTester tester, double x, double y) {
  final box = tester.renderObject<RenderBox>(
    find.descendant(
      of: find.byType(InteractiveViewer),
      matching: find.byType(CustomPaint),
    ),
  );
  final fit = box.size.width / fixture.width;
  return box.localToGlobal(Offset(x * fit, y * fit));
}

void main() {
  testWidgets('interactive map: one semantics node per country with data, '
      'an instant tap hits the country and the dot, land does nothing', (
    tester,
  ) async {
    final taps = <String>[];
    await pumpMap(tester, const {'ET': 3, 'RW': 1}, onTap: taps.add);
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

    // No double-tap recognizer: each tap answers on tap-up, without a wait.
    await tester.tapAt(onMap(tester, 100, 100));
    expect(taps, ['ET']);
    await tester.tapAt(onMap(tester, 300, 100) + const Offset(10, 0));
    expect(taps, ['ET', 'RW']);
    handle.dispose();
  });

  testWidgets('a country without data is not tappable; the frame covers '
      'half a phone and zoom buttons step x2 within 1-8', (tester) async {
    final taps = <String>[];
    await pumpMap(tester, const {'RW': 1}, onTap: taps.add);
    await tester.tapAt(onMap(tester, 100, 100)); // ET, no data
    await tester.pump();
    expect(taps, isEmpty);
    expect(find.text('hint'), findsOneWidget);

    await pumpMap(tester, const {'RW': 1}, onTap: taps.add, height: 320);
    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer),
    );
    double zoom() => viewer.transformationController!.value.getMaxScaleOnAxis();
    // Cover: the 400x200 grid fills the frame's height, not only its width.
    final paint = tester.getSize(
      find.descendant(
        of: find.byType(InteractiveViewer),
        matching: find.byType(CustomPaint),
      ),
    );
    expect(
      paint.height,
      greaterThanOrEqualTo(
        tester.getSize(find.byType(InteractiveViewer)).height,
      ),
    );
    final zoomIn = find.byTooltip('Zoom in');
    final zoomOut = find.byTooltip('Zoom out');
    expect(tester.getSize(zoomIn).width, greaterThanOrEqualTo(48));
    for (final expected in [2.0, 4.0, 8.0]) {
      await tester.tap(zoomIn);
      await tester.pump();
      expect(zoom(), closeTo(expected, 1e-9));
    }
    await tester.tap(zoomIn); // disabled at 8x
    await tester.pump();
    expect(zoom(), closeTo(8, 1e-9));
    for (var i = 0; i < 3; i++) {
      await tester.tap(zoomOut);
      await tester.pump();
    }
    expect(zoom(), closeTo(1, 1e-9));
  });

  testWidgets('legend shows the five ranges in the locale', (tester) async {
    await pumpKit(tester, const MapLegend(), locale: const Locale('it'));
    expect(find.text('Estrazioni'), findsOneWidget);
    for (final r in ['1–2', '3–9', '10–29', '30–99', '100+']) {
      expect(find.text(r), findsOneWidget);
    }
    expect(find.byType(MapScaleSwatch), findsNWidgets(5));
    await pumpKit(
      tester,
      const MapLegend(metric: MapMetric.rating),
      locale: const Locale('it'),
    );
    expect(find.text('Voto medio'), findsOneWidget);
    for (final r in ['1,0–4,9', '5,0–6,4', '6,5–7,4', '7,5–8,4', '8,5+']) {
      expect(find.text(r), findsOneWidget);
    }
  });
}
