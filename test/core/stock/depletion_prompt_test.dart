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
  const _Trigger(this.result, {this.undo});

  final DepletionResult result;
  final Future<void> Function()? undo;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => resolveDepletion(
          context,
          ref,
          result,
          message: undo == null
              ? null
              : (n) => n == 0 ? 'removed' : 'removed and archived $n',
          undo: undo,
        ),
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

  testWidgets('with undo: one SnackBar even when nothing archived; Undo '
      'runs the change undo', (tester) async {
    usePhoneView(tester);
    final (db, _, _) = await _bags(0);
    final log = <String>[];
    await pumpApp(
      tester,
      _Trigger(const DepletionResult(), undo: () async => log.add('undo')),
      db: db,
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('removed'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(log, ['undo']);
  });

  testWidgets('with undo and an archived bag: one SnackBar, Undo also '
      'unarchives', (tester) async {
    usePhoneView(tester);
    final (db, _, ids) = await _bags(1);
    final log = <String>[];
    await pumpApp(
      tester,
      _Trigger(
        DepletionResult(archived: ids),
        undo: () async => log.add('undo'),
      ),
      db: db,
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('removed and archived 1'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(log, ['undo']);
    expect((await db.select(db.lots).getSingle()).archived, isFalse);
  });

  testWidgets('without undo an empty result shows nothing', (tester) async {
    usePhoneView(tester);
    final (db, _, _) = await _bags(0);
    await pumpApp(tester, const _Trigger(DepletionResult()), db: db);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
}
