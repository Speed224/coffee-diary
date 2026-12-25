import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/brew_values_format.dart';
import 'package:coffee_diary/core/equipment/grind_scale.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final it = lookupAppLocalizations(const Locale('it'));

  group('brewValuesSummary', () {
    const espresso = BrewValues(
      doseGrams: 18,
      beverageGrams: 36,
      waterTempC: 93,
      grindSetting: '15',
    );

    late Grinder niche;
    setUpAll(() async => niche = await _grinder(name: 'Niche'));

    test('EN full line with ratio and grinder', () {
      expect(
        brewValuesSummary(
          en,
          espresso,
          basis: RatioBasis.beverage,
          grinder: niche,
        ),
        '18 g · 36 g · 1:2 · 93 °C · Niche 15',
      );
    });

    test('missing parts are skipped; empty values give an empty string', () {
      expect(brewValuesSummary(en, const BrewValues()), '');
      expect(brewValuesSummary(en, const BrewValues(doseGrams: 18)), '18 g');
    });
  });

  group('brewValuesParts', () {
    test('lists the parts the summary joins', () {
      const v = BrewValues(doseGrams: 18, beverageGrams: 36, waterTempC: 93);
      expect(brewValuesParts(en, v, basis: RatioBasis.beverage), [
        '18 g',
        '36 g',
        '1:2',
        '93 °C',
      ]);
      expect(brewValuesParts(en, const BrewValues()), isEmpty);
    });
  });

  group('brewRatioText', () {
    test('rounds to one decimal, 1:x in English', () {
      expect(brewRatioText(en, 2), '1:2');
      expect(brewRatioText(en, 16.666), '1:16.7');
      expect(brewRatioText(en, 2.04), '1:2');
      expect(brewRatioText(en, 15.5), '1:15.5');
    });
  });

  group('grindValueText', () {
    test('joins clicks, rpm and the setting; null when empty', () {
      const v = BrewValues(
        doseGrams: 15,
        grindClicks: 24,
        grindRpm: 1200,
        grindSetting: 'fine',
      );
      expect(grindValueText(en, v), '24 clicks · 1200 rpm · fine');
      expect(grindValueText(en, const BrewValues(grindClicks: 1)), '1 click');
      expect(
        grindValueText(en, const BrewValues(grindClicks: 24.5)),
        '24.5 clicks',
      );
      expect(
        grindValueText(it, const BrewValues(grindClicks: 24.5)),
        '24,5 scatti',
      );
      expect(
        grindValueText(it, const BrewValues(grindRpm: 900)),
        '900 giri/min',
      );
      expect(grindValueText(en, const BrewValues(doseGrams: 15)), isNull);
    });
  });

  // R24 (ADR-0063, spec r24 section 4).
  test('the dial number follows the clicks, only with a notation', () async {
    final c5 = await _grinder(
      name: 'C5',
      clicksPerNumber: 5,
      clicksPerTurn: 50,
    );
    final plain = await _grinder(name: 'K6');
    const v = BrewValues(doseGrams: 15, grindClicks: 30);
    expect(grindValueText(it, v, grinder: c5), '30 scatti (0.6.0)');
    expect(grindValueText(en, v, grinder: plain), '30 clicks');
    expect(grindValueText(en, v), '30 clicks');
    expect(
      brewValuesSummary(it, v, grinder: c5),
      '15 g · C5 30 scatti (0.6.0)',
    );
    expect(withDialText('da 27', 27, c5.dialNotation), 'da 27 (0.5.2)');
    expect(withDialText('24,5', 24.5, c5.dialNotation), '24,5');
  });
}

/// A stored grinder with a 0-150 click scale.
Future<Grinder> _grinder({
  required String name,
  int? clicksPerNumber,
  int? clicksPerTurn,
}) async {
  final db = createTestDb();
  final id = await Fixtures(db).grinder(
    name: name,
    clickMin: 0,
    clickMax: 150,
    clickStep: 1,
    clicksPerNumber: clicksPerNumber,
    clicksPerTurn: clicksPerTurn,
  );
  return (db.select(db.grinders)..where((g) => g.id.equals(id))).getSingle();
}
