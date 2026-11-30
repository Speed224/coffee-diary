import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/stock/lot_field.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

Future<List<LotChoice>> _choices(AppDatabase db) =>
    LotsRepository(db).watchChoices().first;

String _idOf(LotChoice c) => c.stock.lot.id;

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
      dose: 1,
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
  group('sortLotChoices', () {
    late Fixtures fx;
    setUp(() => fx = Fixtures(createTestDb()));

    test('recent first, never used last by name then newest roast', () async {
      final zeta = await fx.coffee(name: 'Zeta');
      final alpha = await fx.coffee(name: 'Alpha');
      final beta = await fx.coffee(name: 'beta');
      final apple = await fx.coffee(name: 'Apple');
      final lZeta = await fx.lot(zeta);
      final lAlpha = await fx.lot(alpha);
      final lBetaOld = await fx.lot(beta, roastDate: DateTime.utc(2026, 1, 5));
      final lBetaNew = await fx.lot(beta, roastDate: DateTime.utc(2026, 2, 5));
      final lBetaNone = await fx.lot(beta);
      final lApple = await fx.lot(apple);
      await fx.brew(lZeta, 10, brewedAt: DateTime.utc(2026, 5, 1));
      await fx.brew(lAlpha, 10, brewedAt: DateTime.utc(2026, 3, 1));
      await fx.brew(lAlpha, 10, brewedAt: DateTime.utc(2026, 2, 1));
      final sorted = sortLotChoices(await _choices(fx.db), null);
      expect(sorted.map(_idOf).toList(), [
        lZeta,
        lAlpha,
        lApple,
        lBetaNew,
        lBetaOld,
        lBetaNone,
      ]);
    });

    test('archived bags are dropped unless selected', () async {
      final c = await fx.coffee();
      final active = await fx.lot(c);
      final old = await fx.lot(c, archived: true);
      final all = await _choices(fx.db);
      expect(sortLotChoices(all, null).map(_idOf), [active]);
      expect(sortLotChoices(all, active).map(_idOf), [active]);
      expect(sortLotChoices(all, old).map(_idOf).toSet(), {active, old});
    });

    test('an archived selected bag is sorted like any other', () async {
      final a = await fx.coffee(name: 'A');
      final b = await fx.coffee(name: 'B');
      await fx.lot(a);
      final old = await fx.lot(b, archived: true);
      await fx.brew(old, 5, brewedAt: DateTime.utc(2026, 4, 1));
      final sorted = sortLotChoices(await _choices(fx.db), old);
      expect(_idOf(sorted.first), old);
    });

    test('empty, and the input is not mutated', () async {
      expect(sortLotChoices(const [], null), isEmpty);
      final c1 = await fx.coffee(name: 'B');
      final c2 = await fx.coffee(name: 'A');
      await fx.lot(c1);
      await fx.lot(c2);
      final all = await _choices(fx.db);
      final before = all.map(_idOf).toList();
      sortLotChoices(all, null);
      expect(all.map(_idOf).toList(), before);
    });
  });

  group('lotChoiceLabel', () {
    setUpAll(() => initializeDateFormatting('it'));

    Future<LotChoice> choice({
      String? roaster,
      DateTime? roast,
      int weight = 250,
      double used = 0,
    }) async {
      final fx = Fixtures(createTestDb());
      final c = await fx.coffee(name: 'Kenya', roaster: roaster);
      final l = await fx.lot(c, weight: weight, roastDate: roast);
      if (used > 0) await fx.brew(l, used);
      return (await _choices(fx.db)).single;
    }

    test('name, roaster, roast date and grams left', () async {
      final en = lookupAppLocalizations(const Locale('en'));
      final c = await choice(
        roaster: 'Tim',
        roast: DateTime.utc(2026, 3, 5),
        used: 18,
      );
      expect(lotChoiceLabel(en, 'en', c), 'Kenya · Tim · Mar 5 · 232 g');
    });

    test('missing roaster and roast date are skipped', () async {
      final en = lookupAppLocalizations(const Locale('en'));
      expect(lotChoiceLabel(en, 'en', await choice()), 'Kenya · 250 g');
      expect(
        lotChoiceLabel(en, 'en', await choice(roaster: '  ')),
        'Kenya · 250 g',
      );
    });

    test('negative stock is shown as is', () async {
      final en = lookupAppLocalizations(const Locale('en'));
      final c = await choice(weight: 10, used: 12);
      expect(lotChoiceLabel(en, 'en', c), endsWith('-2 g'));
    });

    test('Italian uses the Italian date format', () async {
      final it = lookupAppLocalizations(const Locale('it'));
      final c = await choice(roast: DateTime.utc(2026, 3, 5));
      expect(lotChoiceLabel(it, 'it', c), contains('5 mar'));
    });
  });

  group('LotField', () {
    testWidgets('sheet: No bag first, then last brewed, never used last', (
      tester,
    ) async {
      usePhoneView(tester);
      final db = createTestDb();
      final fx = Fixtures(db);
      final never = await fx.lot(await fx.coffee(name: 'Aaa never'));
      final recent = await fx.lot(await fx.coffee(name: 'Zzz recent'));
      final older = await fx.lot(await fx.coffee(name: 'Mmm older'));
      await fx.lot(await fx.coffee(name: 'Gone'), archived: true);
      await fx.brew(recent, 5, brewedAt: DateTime.utc(2026, 6, 1));
      await fx.brew(older, 5, brewedAt: DateTime.utc(2026, 4, 1));
      expect(never, isNotEmpty);
      await pumpApp(tester, const _Host(initial: null, log: []), db: db);
      await _open(tester);
      double y(String t) =>
          tester.getTopLeft(_sheet(find.textContaining(t))).dy;
      expect(_sheet(find.text('No bag')), findsOneWidget);
      expect(_sheet(find.textContaining('Gone')), findsNothing);
      final order = [
        y('No bag'),
        y('Zzz recent'),
        y('Mmm older'),
        y('Aaa never'),
      ];
      expect(order, [...order]..sort());
      expect(order.toSet(), hasLength(4));
    });

    testWidgets('an archived current bag is shown and listed', (tester) async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final id = await fx.lot(await fx.coffee(name: 'Old'), archived: true);
      await pumpApp(
        tester,
        _Host(initial: id, log: []),
        db: db,
      );
      expect(find.textContaining('Old'), findsOneWidget);
      await _open(tester);
      expect(_sheet(find.textContaining('Old')), findsOneWidget);
    });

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

    testWidgets('the clear button reports null', (tester) async {
      final db = createTestDb();
      final id = await Fixtures(db)
          .lot(await Fixtures(db).coffee(name: 'Kenya'));
      final log = <String?>[];
      await pumpApp(
        tester,
        _Host(initial: id, log: log),
        db: db,
      );
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(log, [null]);
    });

    testWidgets('the sheet is searchable', (tester) async {
      usePhoneView(tester);
      final db = createTestDb();
      final fx = Fixtures(db);
      await fx.lot(await fx.coffee(name: 'Kenya'));
      await fx.lot(await fx.coffee(name: 'Brazil'));
      await pumpApp(tester, const _Host(initial: null, log: []), db: db);
      await _open(tester);
      await tester.enterText(_sheet(find.byType(TextField)), 'braz');
      await tester.pumpAndSettle();
      expect(_sheet(find.textContaining('Brazil')), findsOneWidget);
      expect(_sheet(find.textContaining('Kenya')), findsNothing);
    });

    testWidgets('no bags at all: only No bag, Italian label', (tester) async {
      await pumpApp(
        tester,
        const _Host(initial: null, log: []),
        locale: const Locale('it'),
      );
      await _open(tester);
      expect(_sheet(find.text('Nessun sacchetto')), findsOneWidget);
      expect(tester.takeException(), isNull);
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
            dose: dose,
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

      testWidgets('exactly empty is "0 g left", not overdrawn', (tester) async {
        final (db, id) = await bag(used: 82);
        await pumpField(tester, id, db, dose: 18);
        expect(find.text('0 g left after this brew'), findsOneWidget);
      });

      testWidgets('overdrawn shows how many grams too many', (tester) async {
        final (db, id) = await bag(used: 90);
        await pumpField(tester, id, db, dose: 18);
        expect(find.text('Uses 8 g more than what is left'), findsOneWidget);
      });

      testWidgets('counted gives back the dose of the brew being edited', (
        tester,
      ) async {
        final (db, id) = await bag(used: 90);
        await pumpField(tester, id, db, dose: 18, counted: 18);
        expect(find.text('10 g left after this brew'), findsOneWidget);
        expect(find.textContaining('more than'), findsNothing);
      });

      testWidgets('an already negative bag stays overdrawn', (tester) async {
        final (db, id) = await bag(weight: 10, used: 15);
        await pumpField(tester, id, db, dose: 1);
        expect(find.text('Uses 6 g more than what is left'), findsOneWidget);
      });

      testWidgets('no helper without a dose or without a bag', (tester) async {
        final (db, id) = await bag();
        await pumpField(tester, id, db);
        expect(find.textContaining(' g '), findsNothing);
        await pumpField(tester, null, db, dose: 18);
        expect(find.textContaining('left after'), findsNothing);
      });

      testWidgets('Italian texts: left', (tester) async {
        final (db, id) = await bag(used: 20);
        await pumpField(tester, id, db, dose: 18, locale: const Locale('it'));
        expect(
          find.text('Dopo questa estrazione restano 62 g'),
          findsOneWidget,
        );
      });

      testWidgets('Italian texts: overdrawn', (tester) async {
        final (db, id) = await bag(used: 90);
        await pumpField(tester, id, db, dose: 18, locale: const Locale('it'));
        expect(find.text('Usa 8 g in più di quelli rimasti'), findsOneWidget);
      });
    });
  });
}
