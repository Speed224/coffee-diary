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
}
