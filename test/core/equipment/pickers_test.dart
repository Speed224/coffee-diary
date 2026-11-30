import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/grinder_field.dart';
import 'package:coffee_diary/core/equipment/method_field.dart';
import 'package:coffee_diary/core/equipment/methods_repository.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

/// Hosts a picker and records the values it reports.
class _Host<T> extends StatefulWidget {
  const _Host({required this.build, required this.initial, required this.log});

  final Widget Function(T value, ValueChanged<T> onChanged) build;
  final T initial;
  final List<T> log;

  @override
  State<_Host<T>> createState() => _HostState<T>();
}

class _HostState<T> extends State<_Host<T>> {
  late T _value = widget.initial;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: widget.build(_value, (v) {
      widget.log.add(v);
      setState(() => _value = v);
    }),
  );
}

Future<void> _pumpGrinder(
  WidgetTester tester,
  AppDatabase db,
  String? selected,
  List<String?> log,
) => pumpApp(
  tester,
  _Host<String?>(
    initial: selected,
    log: log,
    build: (v, set) => GrinderField(selectedId: v, onChanged: set),
  ),
  db: db,
);

Future<void> _pumpMethod(
  WidgetTester tester,
  AppDatabase db,
  String? selected,
  List<String?> log, {
  String? locale,
}) => pumpApp(
  tester,
  _Host<String?>(
    initial: selected,
    log: log,
    build: (v, set) => MethodField(selectedId: v, onChanged: set),
  ),
  db: db,
  locale: locale == null ? null : Locale(locale),
);

Finder _sheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);

void main() {
  group('GrinderField', () {
    testWidgets('lists active grinders sorted, with Not set first', (
      tester,
    ) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      await fx.grinder(name: 'zeta');
      await fx.grinder(name: 'Alpha');
      await fx.grinder(name: 'Old', archived: true);
      await _pumpGrinder(tester, db, null, []);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      expect(_sheet(find.text('Old')), findsNothing);
      final notSet = tester.getTopLeft(_sheet(find.text('Not set'))).dy;
      final alpha = tester.getTopLeft(_sheet(find.text('Alpha'))).dy;
      final zeta = tester.getTopLeft(_sheet(find.text('zeta'))).dy;
      expect(notSet, lessThan(alpha));
      expect(alpha, lessThan(zeta));
    });

    testWidgets('an archived current grinder is shown and listed', (
      tester,
    ) async {
      final db = createTestDb();
      final id = await Fixtures(db).grinder(name: 'Old', archived: true);
      await _pumpGrinder(tester, db, id, []);
      expect(find.text('Old'), findsOneWidget);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      expect(_sheet(find.text('Old')), findsOneWidget);
    });

    testWidgets('Not set in the sheet clears the choice', (tester) async {
      final db = createTestDb();
      final id = await Fixtures(db).grinder(name: 'Niche');
      final log = <String?>[];
      await _pumpGrinder(tester, db, id, log);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(RadioListTile<Grinder?>, 'Not set'));
      await tester.pumpAndSettle();
      expect(log, [null]);
      expect(find.text('Niche'), findsNothing);
    });

    testWidgets('the clear button clears the choice', (tester) async {
      final db = createTestDb();
      final id = await Fixtures(db).grinder(name: 'Niche');
      final log = <String?>[];
      await _pumpGrinder(tester, db, id, log);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(log, [null]);
    });

    testWidgets('no clear button when nothing is set', (tester) async {
      final db = createTestDb();
      await _pumpGrinder(tester, db, null, []);
      expect(find.byIcon(Icons.close), findsNothing);
    });

    testWidgets('dismissing the sheet changes nothing', (tester) async {
      final db = createTestDb();
      final id = await Fixtures(db).grinder(name: 'Niche');
      final log = <String?>[];
      await _pumpGrinder(tester, db, id, log);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(log, isEmpty);
    });

    testWidgets('creating a grinder on the spot reports its id', (
      tester,
    ) async {
      final db = createTestDb();
      final log = <String?>[];
      await _pumpGrinder(tester, db, null, log);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Niche');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add “Niche”'));
      await tester.pumpAndSettle();
      final rows = await db.select(db.grinders).get();
      expect(rows.single.name, 'Niche');
      expect(log, [rows.single.id]);
      expect(find.text('Niche'), findsOneWidget);
    });
  });

  group('MethodField', () {
    testWidgets('with no value: pick sheet, nine methods in order, no radios', (
      tester,
    ) async {
      final db = createTestDb();
      final log = <String?>[];
      await _pumpMethod(tester, db, null, log);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      expect(find.byType(RadioListTile<BrewMethod>), findsNothing);
      expect(_sheet(find.text('Not set')), findsNothing);
      final v60 = tester.getTopLeft(_sheet(find.text('V60'))).dy;
      final espresso = tester.getTopLeft(_sheet(find.text('Espresso'))).dy;
      expect(v60, lessThan(espresso));
      await tester.tap(_sheet(find.text('Espresso')));
      await tester.pumpAndSettle();
      expect(log, ['method:espresso']);
      expect(find.text('Espresso'), findsOneWidget);
    });

    testWidgets('hidden methods are not offered, except the current one', (
      tester,
    ) async {
      final db = createTestDb();
      final repo = MethodsRepository(db);
      await repo.setArchived('method:siphon', true);
      await repo.setArchived('method:moka', true);
      await _pumpMethod(tester, db, 'method:moka', []);
      expect(find.text('Moka pot'), findsOneWidget);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      expect(_sheet(find.text('Moka pot')), findsOneWidget);
      expect(_sheet(find.text('Siphon')), findsNothing);
      expect(_sheet(find.text('V60')), findsOneWidget);
    });

    testWidgets('custom methods are listed with their name', (tester) async {
      final db = createTestDb();
      await Fixtures(db).method(name: 'Kalita');
      await _pumpMethod(tester, db, null, []);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      expect(_sheet(find.text('Kalita')), findsOneWidget);
    });

    testWidgets('with a value: radio sheet, changing reports the new id', (
      tester,
    ) async {
      final db = createTestDb();
      final log = <String?>[];
      await _pumpMethod(tester, db, 'method:v60', log);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(RadioListTile<BrewMethod>, 'Chemex'),
      );
      await tester.pumpAndSettle();
      expect(log, ['method:chemex']);
    });

    testWidgets('shows Italian built-in names', (tester) async {
      final db = createTestDb();
      await _pumpMethod(tester, db, 'method:siphon', [], locale: 'it');
      expect(find.text('Sifone'), findsOneWidget);
      expect(find.text('Siphon'), findsNothing);
      expect(find.text('Metodo'), findsOneWidget);
    });
  });
}
