import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/recipes_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  final t = DateTime.utc(2026, 5, 1);
  late AppDatabase db;
  late RecipesRepository repo;
  late Fixtures fx;

  setUp(() {
    db = createTestDb();
    repo = RecipesRepository(db, now: () => t);
    fx = Fixtures(db);
  });

  Future<Recipe> get(String id) => repo.watch(id).first.then((r) => r!);

  RecipeDraft draft(
    String methodId,
    BrewValues values, {
    String name = 'R',
    String? notes,
  }) =>
      RecipeDraft(methodId: methodId, name: name, values: values, notes: notes);

  group('unknown method', () {
    test(
      'create and update throw NotFoundException and write nothing',
      () async {
        const values = BrewValues(doseGrams: 18);
        await expectLater(
          repo.create(draft('missing', values)),
          throwsA(isA<NotFoundException>()),
        );
        expect(await db.select(db.recipes).get(), isEmpty);

        final id = await repo.create(draft('method:espresso', values));
        await expectLater(
          repo.update(id, draft('missing', values, name: 'Changed')),
          throwsA(isA<NotFoundException>()),
        );
        final r = await get(id);
        expect(r.methodId, 'method:espresso');
        expect(r.name, 'R');
      },
    );
  });

  group('create', () {
    test('espresso drops water; shown values are stored', () async {
      final g = await fx.grinder();
      final id = await repo.create(
        draft(
          'method:espresso',
          BrewValues(
            doseGrams: 18,
            waterGrams: 50,
            beverageGrams: 36,
            waterTempC: 93,
            grinderId: g,
            grindSetting: ' 15 ',
          ),
          name: ' Morning ',
          notes: ' ',
        ),
      );
      final r = await get(id);
      expect(r.name, 'Morning');
      expect(r.notes, isNull);
      expect(r.waterGrams, isNull);
      expect(r.beverageGrams, 36);
      expect(r.doseGrams, 18);
      expect(r.waterTempC, 93);
      expect(r.grinderId, g);
      expect(r.grindSetting, '15');
      expect(r.createdAt, t);
      expect(r.updatedAt, t);
    });

    test('dose is required', () async {
      await expectLater(
        repo.create(draft('method:espresso', const BrewValues())),
        throwsArgumentError,
      );
      expect(await db.select(db.recipes).get(), isEmpty);
    });
  });

  group('plan (ADR-0049)', () {
    test('is stored on V60, dropped where the method lacks it, checked', () async {
      final plan = legacyRecipePlan(40, [100, 110.5]);
      const values = BrewValues(doseGrams: 15);
      final id = await repo.create(
        RecipeDraft(
          methodId: 'method:v60',
          name: 'Three',
          values: values,
          plan: plan,
        ),
      );
      final r = await get(id);
      expect(r.plan, plan);
      expect(r.plan.total, 250.5);

      // Espresso has neither bloom nor pours; an empty list is stored as null.
      await repo.update(
        id,
        RecipeDraft(
          methodId: 'method:espresso',
          name: 'Three',
          values: values,
          plan: plan,
        ),
      );
      expect((await get(id)).steps, isNull);

      await expectLater(
        repo.update(
          id,
          RecipeDraft(
            methodId: 'method:v60',
            name: 'Three',
            values: values,
            plan: legacyRecipePlan(null, [100.25]),
          ),
        ),
        throwsArgumentError,
      );
    });
  });

  test('a guided plan is stored sorted with trimmed notes; espresso keeps '
      'its actions and drops the water steps', () async {
    const values = BrewValues(doseGrams: 15);
    const plan = RecipePlan([
      RecipeStep(RecipeStepKind.note, startMs: 30000, text: '  Enjoy '),
      RecipeStep(RecipeStepKind.pour, startMs: 5000, endMs: 15000, grams: 50),
    ]);
    final id = await repo.create(
      const RecipeDraft(
        methodId: 'method:v60',
        name: 'Guided',
        values: values,
        plan: plan,
      ),
    );
    expect((await get(id)).steps, const [
      RecipeStep(RecipeStepKind.pour, startMs: 5000, endMs: 15000, grams: 50),
      RecipeStep(RecipeStepKind.note, startMs: 30000, text: 'Enjoy'),
    ]);
    await repo.update(
      id,
      const RecipeDraft(
        methodId: 'method:espresso',
        name: 'Guided',
        values: values,
        plan: plan,
      ),
    );
    expect((await get(id)).steps, const [
      RecipeStep(RecipeStepKind.note, startMs: 30000, text: 'Enjoy'),
    ]);
  });

  group('grind clicks and RPM', () {
    test('are stored, updated and dropped with the grind setting', () async {
      final id = await repo.create(
        draft(
          'method:v60',
          const BrewValues(doseGrams: 15, grindClicks: 24.5, grindRpm: 1200),
        ),
      );
      var r = await get(id);
      expect((r.grindClicks, r.grindRpm), (24.5, 1200));
      await repo.update(
        id,
        draft('method:v60', const BrewValues(doseGrams: 15, grindClicks: 20)),
      );
      r = await get(id);
      expect((r.grindClicks, r.grindRpm), (20, null));
      final hidden = await fx.method(fields: {BrewField.dose});
      final other = await repo.create(
        draft(
          hidden,
          const BrewValues(doseGrams: 15, grindClicks: 5, grindRpm: 100),
        ),
      );
      expect(
        ((await get(other)).grindClicks, (await get(other)).grindRpm),
        (null, null),
      );
    });
  });
}
