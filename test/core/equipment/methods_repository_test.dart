import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/built_ins.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_method_config.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/equipment/method_icon.dart';
import 'package:coffee_diary/core/equipment/methods_repository.dart';
import 'package:coffee_diary/core/equipment/recipes_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  final t = DateTime.utc(2026, 5, 1);
  late AppDatabase db;
  late MethodsRepository repo;

  setUp(() {
    db = createTestDb();
    repo = MethodsRepository(db, now: () => t);
  });

  Future<BrewMethod> get(String id) => repo.watch(id).first.then((m) => m!);

  Future<String> custom({
    Set<BrewField> fields = const {BrewField.dose, BrewField.water},
    RatioBasis basis = RatioBasis.water,
  }) => repo.create(
    MethodDraft(
      name: 'Mine',
      icon: MethodIcon.cup,
      fields: fields,
      ratioBasis: basis,
    ),
  );

  group('seeding', () {
    test('is idempotent and uses fixed ids and timestamps', () async {
      await repo.seedBuiltIns();
      await repo.seedBuiltIns();
      final rows = await db.select(db.brewMethods).get();
      expect(rows, hasLength(BuiltInMethod.values.length));
      for (final m in BuiltInMethod.values) {
        final row = rows.singleWhere((r) => r.id == 'method:${m.name}');
        expect(row.id, MethodsRepository.builtInId(m));
        expect(row.builtInKey, m.name);
        expect(row.name, isNull);
        expect(row.icon, m.icon.name);
        expect(row.fields, m.fields);
        expect(row.ratioBasis, m.ratioBasis);
        expect(row.archived, isFalse);
        expect(row.createdAt, builtInTimestamp);
        expect(row.updatedAt, builtInTimestamp);
      }
    });

    test('does not overwrite an edited built-in', () async {
      await repo.setArchived('method:v60', true);
      await repo.update(
        'method:v60',
        const MethodDraft(
          icon: MethodIcon.cold,
          fields: {BrewField.dose},
          ratioBasis: RatioBasis.water,
        ),
      );
      await repo.seedBuiltIns();
      final m = await get('method:v60');
      expect(m.archived, isTrue);
      expect(m.fields, {BrewField.dose});
      expect(m.icon, 'cold');
    });
  });

  group('create', () {
    test('forces dose, normalizes basis, trims the name', () async {
      final id = await repo.create(
        const MethodDraft(
          name: '  Kalita ',
          icon: MethodIcon.pourOver,
          fields: {BrewField.beverage, BrewField.bloom},
          ratioBasis: RatioBasis.water,
        ),
      );
      final m = await get(id);
      expect(m.name, 'Kalita');
      expect(m.builtInKey, isNull);
      expect(m.isBuiltIn, isFalse);
      expect(m.fields, {BrewField.dose, BrewField.beverage, BrewField.bloom});
      expect(m.ratioBasis, RatioBasis.beverage);
      expect(m.archived, isFalse);
      expect(m.createdAt, t);
      expect(m.updatedAt, t);
    });

    test('keeps the preferred basis when its field is shown', () async {
      final id = await custom(
        fields: {BrewField.water, BrewField.beverage},
        basis: RatioBasis.beverage,
      );
      expect((await get(id)).ratioBasis, RatioBasis.beverage);
    });

    test('blank or missing name is an ArgumentError', () async {
      await expectLater(repo.create(MethodDraft.initial), throwsArgumentError);
      await expectLater(
        repo.create(
          const MethodDraft(
            name: '   ',
            icon: MethodIcon.cup,
            fields: {},
            ratioBasis: RatioBasis.water,
          ),
        ),
        throwsArgumentError,
      );
      expect(
        await db.select(db.brewMethods).get(),
        hasLength(BuiltInMethod.values.length),
      );
    });

    test('empty fields still gets dose', () async {
      final id = await custom(fields: {});
      expect((await get(id)).fields, {BrewField.dose});
    });
  });

  group('built-in edits', () {
    const draft = MethodDraft(
      name: 'Hacked',
      icon: MethodIcon.cold,
      fields: {BrewField.water},
      ratioBasis: RatioBasis.water,
    );

    test('update changes icon, fields, basis only; name stays null', () async {
      await repo.update('method:v60', draft);
      final m = await get('method:v60');
      expect(m.name, isNull);
      expect(m.builtInKey, 'v60');
      expect(m.id, 'method:v60');
      expect(m.icon, 'cold');
      expect(m.fields, {BrewField.dose, BrewField.water});
      expect(m.createdAt, builtInTimestamp);
      expect(m.updatedAt, t);
    });

    test('update normalizes the basis for the new fields', () async {
      await repo.update(
        'method:v60',
        const MethodDraft(
          icon: MethodIcon.pourOver,
          fields: {BrewField.beverage},
          ratioBasis: RatioBasis.water,
        ),
      );
      expect((await get('method:v60')).ratioBasis, RatioBasis.beverage);
    });

    test('hide and show bump updatedAt only', () async {
      final before = await get('method:moka');
      await repo.setArchived('method:moka', true);
      var m = await get('method:moka');
      expect(m.archived, isTrue);
      expect(m.updatedAt, t);
      expect(m.fields, before.fields);
      expect(m.name, isNull);
      await repo.setArchived('method:moka', false);
      m = await get('method:moka');
      expect(m.archived, isFalse);
    });

    test('reset restores defaults and keeps archived', () async {
      await repo.setArchived('method:espresso', true);
      await repo.update('method:espresso', draft);
      await repo.resetBuiltIn('method:espresso');
      final m = await get('method:espresso');
      expect(m.icon, BuiltInMethod.espresso.icon.name);
      expect(m.fields, BuiltInMethod.espresso.fields);
      expect(m.ratioBasis, RatioBasis.beverage);
      expect(m.archived, isTrue);
      expect(m.name, isNull);
      expect(m.updatedAt, t);
    });

    test('reset of a visible built-in keeps it visible', () async {
      await repo.resetBuiltIn('method:hoop');
      expect((await get('method:hoop')).archived, isFalse);
    });

    test('reset of a custom method is an ArgumentError', () async {
      final id = await custom();
      await expectLater(repo.resetBuiltIn(id), throwsArgumentError);
    });

    test('built-ins cannot be deleted', () async {
      for (final m in BuiltInMethod.values) {
        await expectLater(
          repo.delete(MethodsRepository.builtInId(m)),
          throwsArgumentError,
        );
      }
      expect(
        await db.select(db.brewMethods).get(),
        hasLength(BuiltInMethod.values.length),
      );
    });
  });

  group('missing row', () {
    test('update, reset and delete of a deleted method throw', () async {
      final id = await custom();
      await repo.delete(id);
      const draft = MethodDraft(
        name: 'X',
        icon: MethodIcon.cup,
        fields: {BrewField.dose},
        ratioBasis: RatioBasis.water,
      );
      await expectLater(
        repo.update(id, draft),
        throwsA(isA<NotFoundException>()),
      );
      await expectLater(
        repo.resetBuiltIn(id),
        throwsA(isA<NotFoundException>()),
      );
      await expectLater(repo.delete(id), throwsA(isA<NotFoundException>()));
      expect(
        await db.select(db.brewMethods).get(),
        isNot(anyElement(isA<BrewMethod>().having((m) => m.id, 'id', id))),
      );
    });

    test('update of an unknown id writes nothing', () async {
      final before = (await db.select(db.brewMethods).get()).length;
      await expectLater(
        repo.update(
          'nope',
          const MethodDraft(
            name: 'X',
            icon: MethodIcon.cup,
            fields: {BrewField.dose},
            ratioBasis: RatioBasis.water,
          ),
        ),
        throwsA(isA<NotFoundException>()),
      );
      expect((await db.select(db.brewMethods).get()).length, before);
    });
  });

  group('always-on fields', () {
    test('every always-on field is forced on create and update', () async {
      expect(BrewField.alwaysOnFields, isNotEmpty);
      final id = await repo.create(
        const MethodDraft(
          name: 'M',
          icon: MethodIcon.cup,
          fields: {},
          ratioBasis: RatioBasis.water,
        ),
      );
      expect((await get(id)).fields, containsAll(BrewField.alwaysOnFields));
      await repo.update(
        id,
        const MethodDraft(
          name: 'M',
          icon: MethodIcon.cup,
          fields: {BrewField.water},
          ratioBasis: RatioBasis.water,
        ),
      );
      expect((await get(id)).fields, {
        ...BrewField.alwaysOnFields,
        BrewField.water,
      });
      await repo.update(
        'method:espresso',
        const MethodDraft(
          icon: MethodIcon.cup,
          fields: {},
          ratioBasis: RatioBasis.water,
        ),
      );
      expect(
        (await get('method:espresso')).fields,
        containsAll(BrewField.alwaysOnFields),
      );
    });
  });

  group('custom edits', () {
    test('update renames, trims and rejects blank', () async {
      final id = await custom();
      await repo.update(
        id,
        const MethodDraft(
          name: ' Renamed ',
          icon: MethodIcon.drop,
          fields: {BrewField.water, BrewField.pours},
          ratioBasis: RatioBasis.water,
        ),
      );
      final m = await get(id);
      expect(m.name, 'Renamed');
      expect(m.icon, 'drop');
      expect(m.fields, {BrewField.dose, BrewField.water, BrewField.pours});
      expect(m.updatedAt, t);
      await expectLater(
        repo.update(
          id,
          const MethodDraft(
            name: ' ',
            icon: MethodIcon.cup,
            fields: {},
            ratioBasis: RatioBasis.water,
          ),
        ),
        throwsArgumentError,
      );
      expect((await get(id)).name, 'Renamed');
    });

    test('updatedAt bumps on each write', () async {
      var clock = t;
      final r = MethodsRepository(db, now: () => clock);
      final id = await r.create(
        const MethodDraft(
          name: 'A',
          icon: MethodIcon.cup,
          fields: {BrewField.water},
          ratioBasis: RatioBasis.water,
        ),
      );
      clock = t.add(const Duration(hours: 1));
      await r.setArchived(id, true);
      final m = await get(id);
      expect(m.createdAt, t);
      expect(m.updatedAt, clock);
    });

    test('delete cascades its recipes and spares other methods', () async {
      final fx = Fixtures(db);
      final id = await custom();
      final other = await custom();
      await fx.recipe(id, name: 'a');
      await fx.recipe(id, name: 'b');
      final kept = await fx.recipe(other, name: 'c');
      await fx.recipe('method:v60', name: 'd');
      await repo.delete(id);
      expect(await repo.watch(id).first, isNull);
      final left = await db.select(db.recipes).get();
      expect(left.map((r) => r.name).toSet(), {'c', 'd'});
      expect(left.map((r) => r.id), contains(kept));
    });

    test('delete cascades recipes created through the repository', () async {
      final id = await custom();
      await RecipesRepository(db).create(
        RecipeDraft(
          methodId: id,
          name: 'r',
          values: const BrewValues(doseGrams: 15),
        ),
      );
      await repo.delete(id);
      expect(await db.select(db.recipes).get(), isEmpty);
    });
  });

  test('watchAll emits hidden methods too and updates on change', () async {
    final seen = <int>[];
    final sub = repo.watchAll().listen((l) => seen.add(l.length));
    await pumpEventQueue();
    await repo.setArchived('method:v60', true);
    await custom();
    await pumpEventQueue();
    expect(seen.first, BuiltInMethod.values.length);
    expect(seen.last, BuiltInMethod.values.length + 1);
    await sub.cancel();
  });

  test('BrewMethodConfig helpers', () async {
    final v60 = await get('method:v60');
    expect(v60.isBuiltIn, isTrue);
    expect(v60.hasBloom, isTrue);
    expect(v60.hasPours, isTrue);
    expect(v60.valueFields, [
      BrewField.dose,
      BrewField.water,
      BrewField.temperature,
      BrewField.grinder,
      BrewField.grindSetting,
    ]);
    expect(v60.methodIcon, MethodIcon.pourOver);
    final moka = await get('method:moka');
    expect(moka.hasBloom, isFalse);
    expect(moka.hasPours, isFalse);
  });
}
