import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

Future<void> _removeFromSheet(WidgetTester tester, String grams) async {
  await tester.enterText(find.byType(TextFormField).first, grams);
  await tester.tap(find.text('Remove'));
  await tester.pumpAndSettle();
}

Future<AppDatabase> _open(
  WidgetTester tester,
  AppDatabase db, {
  AppSettings settings = const AppSettings(),
}) async {
  useTallView(tester);
  await pumpCoffeeDiary(tester, db: db, settings: settings);
  await tapNavDestination(tester, 'Stock');
  return db;
}

Finder get _menuButton => find.byIcon(Icons.more_vert);

void main() {
  testWidgets('bag menu on the coffee detail: remove, undo', (tester) async {
    final db = await _open(tester, await _seeded(bags: 1));
    await _tap(tester, find.byType(Card));
    await _tap(tester, _menuButton.last); // the bag's own menu
    await _tap(tester, find.text('Remove grams'));
    await _removeFromSheet(tester, '18');
    expect(find.text('232 of 250 g left'), findsOneWidget);
    expect(find.text('18 g removed'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(await db.select(db.lotWithdrawals).get(), hasLength(1));
    await _tap(tester, find.text('Undo'));
    expect(find.text('250 of 250 g left'), findsOneWidget);
    expect(await db.select(db.lotWithdrawals).get(), isEmpty);
  });

  testWidgets('an archived bag offers the action too', (tester) async {
    final db = await _seeded(bags: 1);
    await Fixtures(db)
        .lot((await db.select(db.coffees).getSingle()).id, archived: true);
    await _open(tester, db);
    await _tap(tester, find.byType(Card));
    await _tap(tester, _menuButton.last); // the archived bag, listed last
    expect(find.text('Remove grams'), findsOneWidget);
  });

  testWidgets('Stock coffee menu with 2 bags asks which one', (tester) async {
    final db = await _open(tester, await _seeded(bags: 2));
    await _tap(tester, _menuButton);
    await _tap(tester, find.text('Remove grams'));
    expect(find.byType(ChoiceChip), findsNWidgets(2));
    await _tap(tester, find.byType(ChoiceChip).last);
    await _removeFromSheet(tester, '5,5');
    final row = (await db.select(db.lotWithdrawals).getSingle());
    // The last chip is the newer roast (2 February).
    final newer = await (db.select(
      db.lots,
    )..where((l) => l.roastDate.equals(DateTime.utc(2026, 2, 2)))).getSingle();
    expect(row.grams, 5.5);
    expect(row.lotId, newer.id);
    expect(await LotsRepository(db).remainingGrams(row.lotId), 244.5);
  });

  testWidgets('removing the last grams auto-archives: one SnackBar, Undo '
      'restores both', (tester) async {
    final db = await _open(
      tester,
      await _seeded(bags: 1),
      settings: const AppSettings(autoArchiveFinishedLots: true),
    );
    await _tap(tester, find.byType(Card));
    await _tap(tester, _menuButton.last);
    await _tap(tester, find.text('Remove grams'));
    await _removeFromSheet(tester, '250');
    expect(
      find.text('250 g removed · bag finished and archived'),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsOneWidget);
    expect((await db.select(db.lots).getSingle()).archived, isTrue);
    await _tap(tester, find.text('Undo'));
    expect((await db.select(db.lots).getSingle()).archived, isFalse);
    expect(await db.select(db.lotWithdrawals).get(), isEmpty);
  });

  testWidgets('bag history: brews and removals newest first; delete + undo '
      'restores the same row', (tester) async {
    final db = await _seeded(bags: 1);
    final fx = Fixtures(db);
    final lot = (await db.select(db.lots).getSingle()).id;
    await fx.brew(lot, 18, brewedAt: DateTime.utc(2026, 3, 1, 9));
    final repo = LotsRepository(db, now: () => DateTime.utc(2026, 3, 2, 9));
    final removed = await repo.removeGrams(lot, 10, reason: 'Gave it away');
    await _open(tester, db);
    await _tap(tester, find.byType(Card));
    await _tap(tester, find.byType(ListTile).first); // edit bag
    final removal = find.text('Removed 10 g · Gave it away');
    final brew = find.text('V60 · 18 g');
    expect(removal, findsOneWidget);
    expect(brew, findsOneWidget);
    expect(tester.getTopLeft(removal).dy, lessThan(tester.getTopLeft(brew).dy));
    await _tap(tester, find.byIcon(Icons.more_vert).last);
    await _tap(tester, find.text('Delete'));
    expect(removal, findsNothing);
    expect(find.text('10 g back in the bag'), findsOneWidget);
    await _tap(tester, find.text('Undo'));
    expect(removal, findsOneWidget);
    expect(await db.select(db.lotWithdrawals).get(), [removed]);
  });
}

Future<AppDatabase> _seeded({required int bags, bool archived = false}) async {
  final db = createTestDb();
  final fx = Fixtures(db);
  final coffee = await fx.coffee(name: 'Kenya AA');
  for (var i = 0; i < bags; i++) {
    await fx.lot(
      coffee,
      weight: 250,
      archived: archived,
      roastDate: DateTime.utc(2026, 2, 1 + i),
    );
  }
  return db;
}
