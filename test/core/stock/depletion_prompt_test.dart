import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/depletion_prompt.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

class _Trigger extends ConsumerWidget {
  const _Trigger(this.result);

  final DepletionResult result;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => resolveDepletion(context, ref, result),
        child: const Text('go'),
      ),
    ),
  );
}

Future<(AppDatabase, Fixtures, List<String>)> _bags(
  int n, {
  bool archived = true,
}) async {
  final db = createTestDb();
  final fx = Fixtures(db);
  final coffee = await fx.coffee();
  return (
    db,
    fx,
    [
      for (var i = 0; i < n; i++)
        await fx.lot(coffee, weight: 10, archived: archived),
    ],
  );
}

void main() {
  testWidgets('several bags give one SnackBar with the count', (tester) async {
    usePhoneView(tester);
    final (db, _, ids) = await _bags(3);
    await pumpApp(tester, _Trigger(DepletionResult(archived: ids)), db: db);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('3 bags finished and archived'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Undo').hitTestable(), findsOneWidget);
  });

  testWidgets('one bag gives the singular text', (tester) async {
    final (db, _, ids) = await _bags(1);
    await pumpApp(tester, _Trigger(DepletionResult(archived: ids)), db: db);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Bag finished and archived'), findsOneWidget);
  });

  testWidgets('Undo unarchives every bag at once', (tester) async {
    usePhoneView(tester);
    final (db, fx, ids) = await _bags(2);
    await pumpApp(tester, _Trigger(DepletionResult(archived: ids)), db: db);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    for (final id in ids) {
      expect((await fx.readLot(id)).archived, isFalse);
    }
  });

  testWidgets('Undo leaves other bags alone', (tester) async {
    final (db, fx, ids) = await _bags(1);
    final other = await fx.lot(await fx.coffee(), archived: true);
    await pumpApp(tester, _Trigger(DepletionResult(archived: ids)), db: db);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((await fx.readLot(ids.single)).archived, isFalse);
    expect((await fx.readLot(other)).archived, isTrue);
  });

  testWidgets('an empty result shows nothing', (tester) async {
    final (db, _, _) = await _bags(0);
    await pumpApp(tester, const _Trigger(DepletionResult()), db: db);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Italian count text', (tester) async {
    final (db, _, ids) = await _bags(2);
    await pumpApp(
      tester,
      _Trigger(DepletionResult(archived: ids)),
      db: db,
      locale: const Locale('it'),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('2 sacchetti finiti e archiviati'), findsOneWidget);
    expect(find.text('Annulla'), findsOneWidget);
  });
}
