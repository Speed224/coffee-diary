import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/method_field.dart';
import 'package:coffee_diary/core/equipment/method_labels.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

BrewMethod _m(String id, {String? key, String? name}) => BrewMethod(
  id: id,
  builtInKey: key,
  name: name,
  icon: 'cup',
  fields: const {BrewField.dose},
  ratioBasis: RatioBasis.water,
  archived: false,
  createdAt: fixtureTime,
  updatedAt: fixtureTime,
);

Finder _sheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  group('sortMethods(lastUsed:)', () {
    test('used methods first, latest first, then the default order', () {
      final input = [
        _m('v60', key: 'v60'),
        _m('esp', key: 'espresso'),
        _m('chem', key: 'chemex'),
        _m('zeta', name: 'Zeta'),
        _m('alpha', name: 'Alpha'),
      ];
      final sorted = sortMethods(
        input,
        en,
        lastUsed: {
          'alpha': DateTime.utc(2026, 5, 1),
          'esp': DateTime.utc(2026, 6, 1),
        },
      ).map((m) => m.id).toList();
      expect(sorted, ['esp', 'alpha', 'v60', 'chem', 'zeta']);
    });

    test('an empty map keeps the plain order; unknown ids are ignored', () {
      final input = [_m('b', name: 'b'), _m('v60', key: 'v60')];
      final plain = sortMethods(input, en).map((m) => m.id).toList();
      expect(
        sortMethods(
          input,
          en,
          lastUsed: {'ghost': DateTime.utc(2026)},
        ).map((m) => m.id).toList(),
        plain,
      );
    });

    test('equal times fall back to the default order', () {
      final t = DateTime.utc(2026, 1, 1);
      final input = [_m('b', name: 'b'), _m('v60', key: 'v60')];
      expect(
        sortMethods(
          input,
          en,
          lastUsed: {'b': t, 'v60': t},
        ).map((m) => m.id).toList(),
        ['v60', 'b'],
      );
    });
  });

  group('MethodField', () {
    testWidgets('lastUsed orders the sheet', (tester) async {
      usePhoneView(tester);
      final db = createTestDb();
      await pumpApp(
        tester,
        Scaffold(
          body: MethodField(
            selectedId: null,
            onChanged: (_) {},
            lastUsed: {
              'method:moka': DateTime.utc(2026, 6, 1),
              'method:espresso': DateTime.utc(2026, 5, 1),
            },
          ),
        ),
        db: db,
      );
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      double y(String t) => tester.getTopLeft(_sheet(find.text(t))).dy;
      expect(y('Moka pot'), lessThan(y('Espresso')));
      expect(y('Espresso'), lessThan(y('V60')));
    });

    testWidgets('enabled false opens nothing', (tester) async {
      final db = createTestDb();
      final log = <String>[];
      await pumpApp(
        tester,
        Scaffold(
          body: MethodField(
            selectedId: 'method:v60',
            onChanged: log.add,
            enabled: false,
          ),
        ),
        db: db,
      );
      expect(find.text('V60'), findsOneWidget);
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(log, isEmpty);
    });
  });
}
