import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/brew_values_format.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

    test('EN full line with ratio and grinder', () {
      expect(
        brewValuesSummary(
          en,
          espresso,
          basis: RatioBasis.beverage,
          grinderLabel: 'Niche',
        ),
        '18 g · 36 g · 1:2 · 93 °C · Niche 15',
      );
    });

    test('EN without grinder or basis', () {
      expect(brewValuesSummary(en, espresso), '18 g · 36 g · 93 °C · 15');
    });

    test('ratio is rounded to one decimal (250/15 -> 1:16.7)', () {
      expect(
        brewValuesSummary(
          en,
          const BrewValues(doseGrams: 15, waterGrams: 250),
          basis: RatioBasis.water,
        ),
        '15 g · 250 g · 1:16.7',
      );
    });

    test('IT uses decimal commas', () {
      expect(
        brewValuesSummary(
          it,
          const BrewValues(doseGrams: 15.5, waterGrams: 250),
          basis: RatioBasis.water,
        ),
        '15,5 g · 250 g · 1:16,1',
      );
      expect(
        brewValuesSummary(
          it,
          const BrewValues(doseGrams: 15, waterGrams: 250),
          basis: RatioBasis.water,
        ),
        contains('1:16,7'),
      );
    });

    test('missing parts are skipped; empty values give an empty string', () {
      expect(brewValuesSummary(en, const BrewValues()), '');
      expect(brewValuesSummary(en, const BrewValues(doseGrams: 18)), '18 g');
    });

    test('no ratio when the basis amount is missing', () {
      expect(
        brewValuesSummary(
          en,
          const BrewValues(doseGrams: 18),
          basis: RatioBasis.water,
        ),
        '18 g',
      );
    });

    test('grinder alone, and blank grind setting is ignored', () {
      expect(
        brewValuesSummary(
          en,
          const BrewValues(doseGrams: 18, grindSetting: '  '),
          grinderLabel: 'Niche',
        ),
        '18 g · Niche',
      );
      expect(
        brewValuesSummary(
          en,
          const BrewValues(doseGrams: 18, grindSetting: '12'),
        ),
        '18 g · 12',
      );
    });
  });

  group('brewRatioText', () {
    test('rounds to one decimal, 1:x in English', () {
      expect(brewRatioText(en, 2), '1:2');
      expect(brewRatioText(en, 16.666), '1:16.7');
      expect(brewRatioText(en, 2.04), '1:2');
      expect(brewRatioText(en, 15.5), '1:15.5');
    });

    test('Italian uses a decimal comma', () {
      expect(brewRatioText(it, 2), '1:2');
      expect(brewRatioText(it, 16.666), '1:16,7');
      expect(brewRatioText(it, 15.5), '1:15,5');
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
      expect(grindValueText(en, v, 'en'), '24 clicks · 1200 rpm · fine');
      expect(
        grindValueText(en, const BrewValues(grindClicks: 1), 'en'),
        '1 click',
      );
      expect(
        grindValueText(en, const BrewValues(grindClicks: 24.5), 'en'),
        '24.5 clicks',
      );
      expect(
        grindValueText(it, const BrewValues(grindClicks: 24.5), 'it'),
        '24,5 scatti',
      );
      expect(
        grindValueText(it, const BrewValues(grindRpm: 900), 'it'),
        '900 giri/min',
      );
      expect(grindValueText(en, const BrewValues(doseGrams: 15), 'en'), isNull);
    });

    test('feeds the field text and the summary', () {
      const v = BrewValues(doseGrams: 15, grindClicks: 24);
      expect(brewFieldValueText(en, v, BrewField.grindSetting), '24 clicks');
      expect(
        brewValuesSummary(en, v, grinderLabel: 'Comandante'),
        '15 g · Comandante 24 clicks',
      );
    });
  });
}
