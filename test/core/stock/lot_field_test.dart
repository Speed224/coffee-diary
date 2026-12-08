import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/stock/lot_field.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

/// Hosts the field and records what it reports.
class _Host extends StatefulWidget {
  const _Host({required this.initial, required this.log});

  final String? initial;
  final List<String?> log;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late String? _id = widget.initial;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LotField(
      selectedId: _id,
      grams: 1,
      onChanged: (v) {
        widget.log.add(v);
        setState(() => _id = v);
      },
    ),
  );
}

Finder _sheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byType(PickerField));
  await tester.pumpAndSettle();
}

void main() {
  group('LotField', () {
    testWidgets('picking reports the bag id, No bag reports null', (
      tester,
    ) async {
      usePhoneView(tester);
      final db = createTestDb();
      final fx = Fixtures(db);
      final id = await fx.lot(await fx.coffee(name: 'Kenya'));
      final log = <String?>[];
      await pumpApp(tester, _Host(initial: null, log: log), db: db);
      await _open(tester);
      await tester.tap(_sheet(find.textContaining('Kenya')));
      await tester.pumpAndSettle();
      expect(log, [id]);
      expect(find.textContaining('left after this brew'), findsOneWidget);
      await _open(tester);
      await tester.tap(_sheet(find.text('No bag')));
      await tester.pumpAndSettle();
      expect(log, [id, null]);
    });

    testWidgets('the sheet lists No bag, then favourites, then the rest', (
      tester,
    ) async {
      usePhoneView(tester);
      final db = createTestDb();
      final fx = Fixtures(db);
      await fx.lot(await fx.coffee(name: 'Aaa'));
      await fx.lot(await fx.coffee(name: 'Zzz', favorite: true));
      await pumpApp(tester, const _Host(initial: null, log: []), db: db);
      await _open(tester);
      double top(String t) =>
          tester.getTopLeft(_sheet(find.textContaining(t)).first).dy;
      expect(top('No bag'), lessThan(top('Zzz')));
      expect(top('Zzz'), lessThan(top('Aaa')));
    });

    group('helper text', () {
      Future<void> pumpField(
        WidgetTester tester,
        String? id,
        AppDatabase db, {
        double? dose,
        double counted = 0,
        Locale? locale,
      }) => pumpApp(
        tester,
        Scaffold(
          body: LotField(
            selectedId: id,
            grams: dose,
            counted: counted,
            onChanged: (_) {},
          ),
        ),
        db: db,
        locale: locale,
      );

      Future<(AppDatabase, String)> bag({
        int weight = 100,
        double used = 0,
      }) async {
        final db = createTestDb();
        final fx = Fixtures(db);
        final id = await fx.lot(await fx.coffee(name: 'Kenya'), weight: weight);
        if (used > 0) await fx.brew(id, used);
        return (db, id);
      }

      testWidgets('grams left after the brew', (tester) async {
        final (db, id) = await bag(used: 20);
        await pumpField(tester, id, db, dose: 18);
        expect(find.text('62 g left after this brew'), findsOneWidget);
      });
    });
  });
}
