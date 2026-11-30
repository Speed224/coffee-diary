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
  });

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

      testWidgets('overdrawn shows how many grams too many', (tester) async {
        final (db, id) = await bag(used: 90);
        await pumpField(tester, id, db, dose: 18);
        expect(find.text('Uses 8 g more than what is left'), findsOneWidget);
      });
    });
  });
}
