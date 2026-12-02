import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/waters_repository.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:coffee_diary/core/sync/sync_plan.dart';
import 'package:coffee_diary/core/sync/sync_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_https_fetcher.dart';
import '../../helpers/test_db.dart';

String _id(String recordId) => syncLocalId(defaultSourceId, 'waters', recordId);

/// Removing a source keeps what the user deleted deleted (ADR-0043).
void main() {
  late AppDatabase db;
  late SyncRepository repo;

  setUp(() async {
    db = createTestDb();
    repo = SyncRepository(db);
    await syncInto(db);
    // Deleted, and no sync ran since: its record is still linked.
    await WatersRepository(db).delete(_id('boario'));
  });
  tearDown(() => db.close());

  Future<Set<String>> waterIds() async =>
      (await db.select(db.waters).get()).map((w) => w.id).toSet();

  test('remove the default source, add it back, sync: a deleted record is '
      'not re-added', () async {
    await repo.removeSource(defaultSourceId);
    expect(await repo.watchSources().first, isEmpty);
    // Hidden, never synced, and the remaining rows are the user's.
    expect((await syncInto(db)).sources, isEmpty);
    expect(await repo.watchTags('waters').first, isEmpty);

    await repo.addDefaultSource();
    expect((await repo.watchSources().first).map((s) => s.id), [
      defaultSourceId,
    ]);
    final report = await syncInto(db);
    expect(report.sources.single.counts, {SyncOutcome.skippedTaken: 11});
    expect(await waterIds(), isNot(contains(_id('boario'))));
    expect(await waterIds(), hasLength(11));
  });

  test(
    'adding the removed address as a new source keeps the deletion too',
    () async {
      await repo.removeSource(defaultSourceId);
      await repo.addSource(name: 'Again', url: defaultSourceUrl);
      await syncInto(db);
      expect(await waterIds(), isNot(contains(_id('boario'))));
      expect((await repo.watchSources().first).single.name, 'Again');
    },
  );

  test('a record released by a sync before the removal stays out', () async {
    await syncInto(db);
    await repo.removeSource(defaultSourceId);
    await repo.addDefaultSource();
    await syncInto(db);
    expect(await waterIds(), isNot(contains(_id('boario'))));
  });

  test('a source with nothing released is deleted outright', () async {
    final other = await repo.addSource(
      name: 'Club',
      url: 'https://example.com/club/',
    );
    await repo.removeSource(other.id);
    expect((await db.select(db.syncSources).get()).map((s) => s.id), [
      defaultSourceId,
    ]);
  });

  test(
    'another source moved to a removed address takes its deletions',
    () async {
      await repo.removeSource(defaultSourceId);
      final other = await repo.addSource(
        name: 'Club',
        url: 'https://example.com/club/',
      );
      await repo.updateSource(
        other.id,
        name: 'Club',
        url: defaultSourceUrl,
        enabled: true,
      );
      final records = await db.select(db.syncRecords).get();
      expect(records.map((r) => (r.sourceId, r.recordId, r.state)), [
        (other.id, 'boario', SyncState.released),
      ]);
      expect((await db.select(db.syncSources).get()).map((s) => s.id), [
        other.id,
      ]);
    },
  );
}
