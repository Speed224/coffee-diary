@Timeout(Duration(seconds: 30))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/features/stats/data/world_map.dart';
import 'package:coffee_diary/features/stats/ui/map/origins_map.dart';
import 'package:coffee_diary/features/stats/ui/origins_map_screen.dart';
import 'package:coffee_diary/features/stats/ui/stats_providers.dart';
import 'package:coffee_diary/features/stock/ui/coffee_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/stats_ui.dart';

void main() {
  testWidgets('card opens the map; a country with brews opens its sheet, '
      'one without shows the SnackBar', (t) async {
    final world = WorldMap.decode(
      ByteData.sublistView(File(worldMapAsset).readAsBytesSync()),
    );
    await openStats(
      t,
      overrides: [worldMapProvider.overrideWith((ref) async => world)],
    );
    await t.scrollUntilVisible(find.text('Open map'), 200);
    await t.pumpAndSettle();
    await t.tap(find.text('Open map'));
    await t.pumpAndSettle();
    expect(find.byType(OriginsMapScreen), findsOneWidget);
    expect(find.text('Countries'), findsOneWidget);
    expect(find.text('Other origins'), findsOneWidget);

    Future<void> tapCountry(String iso) async {
      final c = world.byIso(iso)!;
      final fit = t.getSize(find.byType(OriginsMap)).width / world.width;
      await t.tapAt(
        t.getTopLeft(find.byType(OriginsMap)) +
            Offset(c.anchorX * fit, c.anchorY * fit),
      );
      await t.pump(const Duration(milliseconds: 400)); // double-tap window
      await t.pumpAndSettle();
    }

    await tapCountry('KE');
    await t.pumpAndSettle();
    expect(find.textContaining('Kenya · '), findsOneWidget);
    expect(find.textContaining('Kenya AA · Rossi'), findsOneWidget);

    await t.tapAt(const Offset(180, 10)); // barrier
    await t.pumpAndSettle();
    expect(find.textContaining('Kenya · '), findsNothing);
    await tapCountry('ET');
    expect(find.text('No brews from Ethiopia in this period'), findsOneWidget);
  });

  testWidgets('a period switch keeps the map mounted; a coffee in the sheet '
      'opens its detail', (t) async {
    final world = WorldMap.decode(
      ByteData.sublistView(File(worldMapAsset).readAsBytesSync()),
    );
    await openStats(
      t,
      overrides: [worldMapProvider.overrideWith((ref) async => world)],
    );
    await t.scrollUntilVisible(find.text('Open map'), 200);
    await t.pumpAndSettle();
    await t.tap(find.text('Open map'));
    await t.pumpAndSettle();
    final map = t.element(find.byType(OriginsMap));

    await t.tap(find.text('12 weeks'));
    await t.pumpAndSettle();
    expect(t.element(find.byType(OriginsMap)), same(map));

    await t.tap(find.text('12 months'));
    await t.pumpAndSettle();
    expect(t.element(find.byType(OriginsMap)), same(map));

    final c = world.byIso('KE')!;
    final fit = t.getSize(find.byType(OriginsMap)).width / world.width;
    await t.tapAt(
      t.getTopLeft(find.byType(OriginsMap)) +
          Offset(c.anchorX * fit, c.anchorY * fit),
    );
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Kenya AA · Rossi'));
    await t.pumpAndSettle();
    expect(find.byType(OriginsMapScreen), findsNothing);
    expect(find.byType(CoffeeDetailScreen), findsOneWidget);
  });
}
