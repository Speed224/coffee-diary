import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/generated/app_localizations.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/features/brew/data/brew_compare.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

// R19: compare two brews.
void main() {
  group('compareBrews', () {
    late AppDatabase db;
    late Fixtures fx;
    final l10n = lookupAppLocalizations(const Locale('en'));

    setUp(() {
      db = createTestDb();
      fx = Fixtures(db);
    });

    Future<BrewEntry> entry(String id) async => (await BrewsRepository(
      db,
      DepletionService(LotsRepository(db), db, autoArchive: () => false),
    ).watch(id).first)!;

    test('marks the rows that differ and drops the empty ones', () async {
      final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
      final a = await entry(
        await fx.brew(lot, 18, water: 300, tempC: 94, grindSetting: '15'),
      );
      final b = await entry(
        await fx.brew(lot, 20, water: 300, tempC: 94, tds: 1.3, beverage: 250),
      );
      final rows = {for (final r in compareBrews(l10n, 'en', a, b)) r.label: r};
      expect(rows['Dose']!.differs, isTrue);
      expect((rows['Dose']!.a, rows['Dose']!.b), ('18 g', '20 g'));
      expect(rows['Water grams']!.differs, isFalse);
      expect(rows['Water temperature']!.differs, isFalse);
      expect(rows['Grind setting']!.b, isNull);
      expect(rows['Grind setting']!.differs, isTrue);
      expect(rows['TDS']!.a, isNull);
      // Neither side has a bloom, a rating or flavours: no such rows.
      expect(rows.containsKey('Blooming'), isFalse);
      expect(rows.containsKey('Overall'), isFalse);
    });
  });

  testWidgets('the menu opens a screen that tints the differing rows', (
    tester,
  ) async {
    await BrewRig.pump(
      tester,
      seed: (fx) async {
        final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
        await fx.brew(lot, 18, water: 300, brewedAt: DateTime.utc(2026, 3, 1));
        await fx.brew(lot, 20, water: 300, brewedAt: DateTime.utc(2026, 3, 2));
      },
    );
    final handle = tester.ensureSemantics();
    await tapAndSettle(tester, find.byIcon(Icons.more_vert).first);
    await tapText(tester, 'Compare with…');
    await tapAndSettle(tester, find.textContaining('Kenya ·').first);
    expect(find.text('Compare brews'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'^Dose: \d+ g, \d+ g, different$')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Water grams: 300 g, 300 g'), findsOneWidget);
    final tinted = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).color != null,
    );
    // Dose, the ratio it changes and the coffee row with its grams (BL24).
    expect(tinted, findsNWidgets(3));
    await tapAndSettle(tester, find.text('Show only differences'));
    expect(find.text('Water grams'), findsNothing);
    expect(find.text('Dose'), findsOneWidget);
    handle.dispose();
  });
}
