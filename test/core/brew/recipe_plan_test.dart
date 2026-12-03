import 'dart:convert';

import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:flutter_test/flutter_test.dart';

const _bloom = RecipeStepKind.bloom;
const _pour = RecipeStepKind.pour;

RecipeStep _w(RecipeStepKind k, int start, int end, [double? grams = 10]) =>
    RecipeStep(k, startMs: start, endMs: end, grams: grams);

RecipeStep _a(RecipeStepKind k, int at) => RecipeStep(k, startMs: at);

/// The three plans of data/recipes.json (spec §7).
final _classic = RecipePlan([
  _w(_bloom, 0, 10000, 45),
  _a(RecipeStepKind.swirl, 10000),
  _w(_pour, 45000, 65000, 105),
  _w(_pour, 75000, 95000, 100),
  _a(RecipeStepKind.swirl, 100000),
  _a(RecipeStepKind.drawdownEnd, 180000),
]);

void main() {
  test('a guided plan passes, keeps its order and knows its totals', () {
    final p = checkRecipePlan(_classic);
    expect(p, _classic);
    expect(p.isGuided, isTrue);
    expect(p.bloomGrams, 45);
    expect(p.pourGrams, [105, 100]);
    expect(p.total, 250);
    expect(p.endMs, 180000);
  });

  test('a guided plan is returned sorted by time, stable', () {
    final shuffled = RecipePlan([
      _a(RecipeStepKind.drawdownEnd, 90000),
      _w(_pour, 20000, 30000, 100),
      _a(RecipeStepKind.stir, 5000),
      _a(RecipeStepKind.swirl, 5000),
    ]);
    final kinds = checkRecipePlan(shuffled).steps.map((s) => s.kind);
    expect(kinds, [
      RecipeStepKind.stir,
      RecipeStepKind.swirl,
      _pour,
      RecipeStepKind.drawdownEnd,
    ]);
  });

  test('a grams-only plan is the v16 plan', () {
    final p = checkRecipePlan(legacyRecipePlan(40.5, [100, 99.5]));
    expect(p.isGuided, isFalse);
    expect(p.bloomGrams, 40.5);
    expect(p.pourGrams, [100, 99.5]);
    expect(p.total, 240);
    expect(p.endMs, isNull);
    expect(legacyRecipePlan(null, []).isEmpty, isTrue);
    expect(const RecipePlan().total, isNull);
  });

  test('a note counts characters, not UTF-16 units', () {
    RecipePlan note(String t) =>
        RecipePlan([RecipeStep(RecipeStepKind.note, startMs: 0, text: t)]);
    expect(checkRecipePlan(note('☕' * maxStepTextLength)), isNotNull);
    expect(
      () => checkRecipePlan(note('☕' * (maxStepTextLength + 1))),
      throwsArgumentError,
    );
    expect(checkRecipePlan(note('👍🏽' * maxStepTextLength)), isNotNull);
  });

  test('checkRecipePlan refuses', () {
    final long = 'x' * (maxStepTextLength + 1);
    final cases = <String, RecipePlan>{
      'mixed times': RecipePlan([
        _w(_pour, 0, 10000),
        const RecipeStep(_pour, grams: 5),
      ]),
      'overlap': RecipePlan([_w(_pour, 0, 20000), _w(_pour, 10000, 30000)]),
      'bloom not at 0': RecipePlan([_w(_bloom, 1000, 10000)]),
      'bloom not first': RecipePlan([_w(_pour, 0, 5000), _w(_bloom, 0, 10000)]),
      'pour at 0 with a bloom': RecipePlan([
        _w(_bloom, 0, 10000),
        _w(_pour, 0, 5000),
      ]),
      'pour end before start': RecipePlan([_w(_pour, 5000, 5000)]),
      'action with grams': const RecipePlan([
        RecipeStep(RecipeStepKind.swirl, startMs: 0, grams: 5),
      ]),
      'blank note': const RecipePlan([
        RecipeStep(RecipeStepKind.note, startMs: 0, text: ' '),
      ]),
      'long note': RecipePlan([
        RecipeStep(RecipeStepKind.note, startMs: 0, text: long),
      ]),
      'multi-line note': const RecipePlan([
        RecipeStep(RecipeStepKind.note, startMs: 0, text: 'a\nb'),
      ]),
      'untrimmed note': const RecipePlan([
        RecipeStep(RecipeStepKind.note, startMs: 0, text: ' a'),
      ]),
      'drawdown not last': RecipePlan([
        _a(RecipeStepKind.drawdownEnd, 1000),
        _w(_pour, 5000, 9000),
      ]),
      'drawdown inside a pour': RecipePlan([
        _w(_pour, 0, 9000),
        _a(RecipeStepKind.drawdownEnd, 5000),
      ]),
      'two blooms': RecipePlan([_w(_bloom, 0, 5000), _w(_bloom, 0, 5000)]),
      'two drawdowns': RecipePlan([
        _a(RecipeStepKind.drawdownEnd, 5000),
        _a(RecipeStepKind.drawdownEnd, 6000),
      ]),
      '31 pours': legacyRecipePlan(null, List.filled(31, 10)),
      'untimed action': const RecipePlan([RecipeStep(RecipeStepKind.swirl)]),
      'untimed pour without grams': const RecipePlan([RecipeStep(_pour)]),
      'time past 48 h': RecipePlan([_a(RecipeStepKind.swirl, 172800001)]),
      'grams with 2 decimals': RecipePlan([_w(_pour, 0, 5000, 10.25)]),
      'water step with text': const RecipePlan([
        RecipeStep(_pour, grams: 5, text: 'x'),
      ]),
    };
    for (final MapEntry(key: name, value: plan) in cases.entries) {
      expect(
        () => checkRecipePlan(plan),
        throwsA(anyOf(isA<ArgumentError>(), isA<RangeError>())),
        reason: name,
      );
    }
  });

  test('only drops the water steps the method lacks', () {
    expect(_classic.only({BrewField.bloom, BrewField.pours}), _classic);
    final noBloom = _classic.only({BrewField.pours}).steps.map((s) => s.kind);
    expect(noBloom, isNot(contains(_bloom)));
    expect(noBloom, contains(_pour));
    final none = _classic.only({}).steps.map((s) => s.kind);
    expect(none.where((k) => k.isWater), isEmpty);
    expect(none, contains(RecipeStepKind.drawdownEnd));
  });

  test('JSON round trip, canonical form and strict fromJson', () {
    for (final s in _classic.steps) {
      expect(RecipeStep.fromJson(jsonDecode(jsonEncode(s.toJson()))), s);
    }
    expect(_a(RecipeStepKind.swirl, 5).toJson(), {
      'kind': 'swirl',
      'startMs': 5,
    });
    for (final bad in <Object?>[
      null,
      'pour',
      {'kind': 'dance'},
      {'kind': 'pour', 'grams': 'x'},
      {'kind': 'pour', 'startMs': 1.5},
      {'kind': 'pour', 'extra': 1},
      {'kind': 'note', 'text': 5},
    ]) {
      expect(() => RecipeStep.fromJson(bad), throwsFormatException);
    }
  });

  test('upgradeLegacyRecipeJson converts the v16 plan keys', () {
    final up = upgradeLegacyRecipeJson({
      'name': 'A',
      'bloomPourGrams': 45,
      'pourGrams': [105, 100],
    });
    expect(up.containsKey('pourGrams'), isFalse);
    expect(up.containsKey('bloomPourGrams'), isFalse);
    expect(up['name'], 'A');
    expect(up['steps'], [
      {'kind': 'bloom', 'grams': 45.0},
      {'kind': 'pour', 'grams': 105.0},
      {'kind': 'pour', 'grams': 100.0},
    ]);
    expect(
      upgradeLegacyRecipeJson({'bloomPourGrams': null, 'pourGrams': null}),
      {'steps': null},
    );
    expect(
      () => upgradeLegacyRecipeJson({
        'steps': [],
        'pourGrams': [1],
      }),
      throwsFormatException,
    );
  });
}
