import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/maintenance/maintenance_math.dart';
import 'package:coffee_diary/core/maintenance/maintenance_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late Fixtures fx;
  late MaintenanceRepository repo;
  late String lot;
  late String comandante;
  late String niche;
  var clock = DateTime.utc(2026, 12, 10, 12);
  DateTime now() => clock;

  final t0 = DateTime.utc(2026, 12, 1, 6);

  MaintenanceDraft kg(
    String name,
    String grinderId, {
    int grams = 5000,
    DateTime? lastDone,
  }) => MaintenanceDraft(
    name: name,
    grinderId: grinderId,
    intervalGrams: grams,
    lastDoneAt: lastDone ?? t0,
  );

  Future<void> brew(String grinderId, double dose, DateTime at) =>
      fx.brew(lot, dose, grinderId: grinderId, brewedAt: at);

  Future<List<MaintenanceStatus>> statuses() => repo.watchAll(now).first;

  setUp(() async {
    clock = DateTime.utc(2026, 12, 10, 12);
    db = createTestDb();
    fx = Fixtures(db);
    repo = MaintenanceRepository(db, now: now);
    lot = await fx.lot(await fx.coffee());
    comandante = await fx.grinder(name: 'Comandante');
    niche = await fx.grinder(name: 'Niche');
  });

  group('ground grams (ADR-0057)', () {
    test('sums the doses of that grinder after lastDoneAt only', () async {
      final item = await repo.insert(kg('Clean', comandante));
      await brew(comandante, 18, DateTime.utc(2026, 12, 2, 8));
      await brew(comandante, 20, DateTime.utc(2026, 12, 3, 8));
      await brew(niche, 100, DateTime.utc(2026, 12, 3, 9)); // other grinder
      await brew(comandante, 500, DateTime.utc(2026, 11, 30, 8)); // before
      await brew(comandante, 700, t0); // exactly at lastDoneAt: not after
      final s = (await statuses()).single;
      expect(s.item.id, item.id);
      expect(s.groundGrams, 38);
      expect(s.due, isFalse);
    });

    test('each item counts its own grinder and its own lastDoneAt', () async {
      await repo.insert(kg('Comandante clean', comandante));
      await repo.insert(
        kg('Niche clean', niche, lastDone: DateTime.utc(2026, 12, 3)),
      );
      await brew(comandante, 10, DateTime.utc(2026, 12, 2, 8));
      await brew(niche, 7, DateTime.utc(2026, 12, 2, 8)); // before its item
      await brew(niche, 5, DateTime.utc(2026, 12, 4, 8));
      await brew(comandante, 12, DateTime.utc(2026, 12, 4, 8));
      final byName = {
        for (final s in await statuses()) s.item.name: s.groundGrams,
      };
      expect(byName, {'Comandante clean': 22.0, 'Niche clean': 5.0});
    });

    test(
      'reaching N makes it due at that brew; days items ignore brews',
      () async {
        await repo.insert(kg('Clean', comandante, grams: 100));
        await repo.insert(
          MaintenanceDraft(name: 'Descale', intervalDays: 30, lastDoneAt: t0),
        );
        await brew(comandante, 60, DateTime.utc(2026, 12, 2, 8));
        await brew(comandante, 45, DateTime.utc(2026, 12, 3, 8));
        final list = await statuses();
        final clean = list.firstWhere((s) => s.item.name == 'Clean');
        expect(clean.due, isTrue);
        expect(clean.dueAt!.toUtc(), DateTime.utc(2026, 12, 3, 8));
        expect(list.firstWhere((s) => s.item.name == 'Descale').groundGrams, 0);
      },
    );

    test('sorted: due first by due moment, then progress, then name', () async {
      await repo.insert(kg('B kg', comandante, grams: 1000));
      await repo.insert(kg('A kg', niche, grams: 1000));
      await repo.insert(
        MaintenanceDraft(
          name: 'Overdue days',
          intervalDays: 5,
          lastDoneAt: DateTime.utc(2026, 12, 1, 12),
        ),
      );
      await brew(comandante, 200, DateTime.utc(2026, 12, 5, 8));
      await brew(niche, 100, DateTime.utc(2026, 12, 5, 8));
      expect(
        [for (final s in await statuses()) s.item.name],
        ['Overdue days', 'B kg', 'A kg'],
      );
    });
  });

  test('the stream re-emits when a brew or an item changes', () async {
    final item = await repo.insert(kg('Clean', comandante));
    final emissions = <double>[];
    final sub = repo
        .watchAll(now)
        .listen(
          (list) => emissions.add(list.isEmpty ? -1 : list.single.groundGrams),
        );
    addTearDown(sub.cancel);
    await pumpEventQueue(times: 50);
    expect(emissions.last, 0);

    await brew(comandante, 18, DateTime.utc(2026, 12, 2, 8));
    await pumpEventQueue(times: 50);
    expect(emissions.last, 18);

    await brew(niche, 30, DateTime.utc(2026, 12, 2, 9));
    await brew(comandante, 20, DateTime.utc(2026, 12, 3, 8));
    await pumpEventQueue(times: 50);
    expect(emissions.last, 38);

    await repo.markDone(item.id);
    await pumpEventQueue(times: 50);
    expect(emissions.last, 0);

    await repo.delete(item.id);
    await pumpEventQueue(times: 50);
    expect(emissions.last, -1);
  });

  group('writes', () {
    test(
      'insert trims the name and stores UTC; update bumps updatedAt',
      () async {
        final item = await repo.insert(
          MaintenanceDraft(
            name: '  Pulizia macine ',
            grinderId: comandante,
            intervalGrams: 5000,
            lastDoneAt: t0,
          ),
        );
        expect(item.name, 'Pulizia macine');
        expect(item.lastDoneAt, t0);
        clock = DateTime.utc(2026, 12, 11);
        await repo.update(
          item.id,
          MaintenanceDraft(name: 'Descale', intervalDays: 7, lastDoneAt: t0),
        );
        final row = await db.select(db.maintenanceItems).getSingle();
        expect(
          (row.name, row.grinderId, row.intervalDays, row.intervalGrams),
          ('Descale', null, 7, null),
        );
        expect(row.updatedAt, clock);
        expect(row.createdAt, item.createdAt);
      },
    );

    test('invalid drafts and unknown grinders are refused', () async {
      for (final d in [
        MaintenanceDraft(name: ' ', intervalDays: 3, lastDoneAt: t0),
        MaintenanceDraft(name: 'x', lastDoneAt: t0),
        MaintenanceDraft(name: 'x', intervalDays: 0, lastDoneAt: t0),
        MaintenanceDraft(
          name: 'x',
          intervalDays: 3,
          intervalGrams: 100,
          grinderId: comandante,
          lastDoneAt: t0,
        ),
        MaintenanceDraft(name: 'x', intervalGrams: 5000, lastDoneAt: t0),
        MaintenanceDraft(
          name: 'x',
          grinderId: comandante,
          intervalGrams: 150,
          lastDoneAt: t0,
        ),
      ]) {
        expect(() => repo.insert(d), throwsArgumentError);
      }
      await expectLater(
        repo.insert(kg('x', 'nope')),
        throwsA(isA<NotFoundException>()),
      );
      expect(await db.select(db.maintenanceItems).get(), isEmpty);
    });

    test(
      'markDone returns the previous value; setLastDone undoes it',
      () async {
        final item = await repo.insert(kg('Clean', comandante));
        clock = DateTime.utc(2026, 12, 10, 12, 30);
        final previous = await repo.markDone(item.id);
        expect(previous, t0);
        var row = await db.select(db.maintenanceItems).getSingle();
        expect((row.lastDoneAt, row.updatedAt), (clock, clock));
        await repo.setLastDone(item.id, previous);
        row = await db.select(db.maintenanceItems).getSingle();
        expect(row.lastDoneAt, t0);
      },
    );

    test('a missing item is a NotFoundException everywhere', () async {
      final d = MaintenanceDraft(name: 'x', intervalDays: 3, lastDoneAt: t0);
      await expectLater(repo.update('x', d), throwsA(isA<NotFoundException>()));
      await expectLater(repo.delete('x'), throwsA(isA<NotFoundException>()));
      await expectLater(repo.markDone('x'), throwsA(isA<NotFoundException>()));
      await expectLater(
        repo.setLastDone('x', t0),
        throwsA(isA<NotFoundException>()),
      );
    });

    test('deleting a grinder deletes its items (BT27)', () async {
      await repo.insert(kg('Clean', comandante));
      await repo.insert(kg('Other', niche));
      await db.customStatement('PRAGMA foreign_keys = ON');
      await (db.delete(
        db.grinders,
      )..where((g) => g.id.equals(comandante))).go();
      expect((await db.select(db.maintenanceItems).getSingle()).name, 'Other');
    });
  });
}
