import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/built_ins.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/equipment/grinders_repository.dart';
import 'package:coffee_diary/core/equipment/method_icon.dart';
import 'package:coffee_diary/core/equipment/methods_repository.dart';
import 'package:coffee_diary/core/equipment/recipes_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';

void main() {
  final t = DateTime.utc(2026, 5, 1);
  late AppDatabase db;
  late MethodsRepository methods;
  late GrindersRepository grinders;
  late RecipesRepository recipes;

  setUp(() {
    db = createTestDb();
    methods = MethodsRepository(db, now: () => t);
    grinders = GrindersRepository(db, now: () => t);
    recipes = RecipesRepository(db, now: () => t);
  });

  Future<BrewMethod> method(String id) =>
      methods.watch(id).first.then((m) => m!);

  group('methods', () {
    test('seeding is idempotent and uses fixed ids and timestamps', () async {
      await methods.seedBuiltIns();
      final rows = await db.select(db.brewMethods).get();
      expect(rows, hasLength(BuiltInMethod.values.length));
      final v60 = rows.singleWhere((r) => r.id == 'method:v60');
      expect(v60.name, isNull);
      expect(v60.updatedAt, builtInTimestamp);
    });

    test('create forces dose, normalizes basis, requires a name', () async {
      final id = await methods.create(
        const MethodDraft(
          name: '  Kalita ',
          icon: MethodIcon.pourOver,
          fields: {BrewField.beverage, BrewField.bloom},
          ratioBasis: RatioBasis.water,
        ),
      );
      final m = await method(id);
      expect(m.name, 'Kalita');
      expect(m.fields, {BrewField.dose, BrewField.beverage, BrewField.bloom});
      expect(m.ratioBasis, RatioBasis.beverage);
      await expectLater(
        methods.create(MethodDraft.initial),
        throwsArgumentError,
      );
    });

    test('built-in update keeps name null; reset keeps archived', () async {
      const id = 'method:v60';
      await methods.setArchived(id, true);
      await methods.update(
        id,
        const MethodDraft(
          name: 'Hacked',
          icon: MethodIcon.cold,
          fields: {BrewField.water},
          ratioBasis: RatioBasis.water,
        ),
      );
      var m = await method(id);
      expect(m.name, isNull);
      expect(m.fields, {BrewField.dose, BrewField.water});
      await methods.resetBuiltIn(id);
      m = await method(id);
      expect(m.fields, BuiltInMethod.v60.fields);
      expect(m.archived, isTrue);
      expect(m.updatedAt, t);
    });

    test('delete: built-in rejected, custom cascades recipes', () async {
      await expectLater(methods.delete('method:v60'), throwsArgumentError);
      final id = await methods.create(
        MethodDraft(
          name: 'Mine',
          icon: MethodIcon.cup,
          fields: MethodDraft.initial.fields,
          ratioBasis: RatioBasis.water,
        ),
      );
      await recipes.create(
        RecipeDraft(
          methodId: id,
          name: 'r',
          values: const BrewValues(doseGrams: 15),
        ),
      );
      await methods.delete(id);
      expect(await db.select(db.recipes).get(), isEmpty);
    });
  });

  group('recipes and grinders', () {
    test('values are reduced to the method fields and checked', () async {
      final g = await grinders.create(const GrinderDraft(name: ' Niche '));
      expect(g.name, 'Niche');
      final id = await recipes.create(
        RecipeDraft(
          methodId: 'method:espresso',
          name: 'Morning',
          values: BrewValues(
            doseGrams: 18,
            waterGrams: 50,
            beverageGrams: 36,
            grinderId: g.id,
          ),
        ),
      );
      final r = (await recipes.watch(id).first)!;
      expect(r.waterGrams, isNull);
      expect(r.beverageGrams, 36);
      expect(r.grinderId, g.id);
      await expectLater(
        recipes.create(
          const RecipeDraft(
            methodId: 'method:espresso',
            name: 'x',
            values: BrewValues(),
          ),
        ),
        throwsArgumentError,
      );
      await expectLater(
        recipes.create(
          const RecipeDraft(
            methodId: 'method:v60',
            name: 'x',
            values: BrewValues(doseGrams: 18, waterTempC: 150),
          ),
        ),
        throwsRangeError,
      );
      // The grinder is in use by the recipe: delete is blocked.
      await expectLater(grinders.delete(g.id), throwsA(isA<InUseException>()));
      await recipes.delete(id);
      await grinders.delete(g.id);
      expect(await db.select(db.grinders).get(), isEmpty);
    });

    test('blank grinder name and blank notes', () async {
      await expectLater(
        grinders.create(const GrinderDraft(name: ' ')),
        throwsArgumentError,
      );
      final g = await grinders.create(
        const GrinderDraft(name: 'A', notes: '  '),
      );
      expect(g.notes, isNull);
    });
  });
}
