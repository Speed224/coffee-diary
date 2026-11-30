import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/built_ins.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_method_config.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/equipment/method_icon.dart';
import 'package:coffee_diary/core/equipment/methods_repository.dart';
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
  });

  group('custom edits', () {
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
  });
}
