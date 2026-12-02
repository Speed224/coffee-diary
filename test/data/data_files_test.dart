import 'dart:io';

import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/sync/sync_content.dart';
import 'package:coffee_diary/core/sync/sync_format.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:coffee_diary/core/sync/sync_targets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

/// CI gate for the default source (ADR-0043): every file in `data/` is
/// listed, and every record builds a valid row with the app's own parser.
void main() {
  test('data/ is a valid sync source', () {
    final root = Directory('data');
    final manifest = parseManifest(
      File('data/manifest.json').readAsBytesSync(),
    );
    final listed = {for (final d in manifest.datasets) d.path};
    final onDisk = {
      for (final f in root.listSync(recursive: true))
        if (f is File && f.path.endsWith('.json'))
          f.path.substring(root.path.length + 1),
    }..remove('manifest.json');
    expect(onDisk, listed, reason: 'every data file is in the manifest');

    final db = createTestDb();
    final methods = <String, Set<BrewField>>{};
    final idsPerTarget = <String, Set<String>>{};
    var records = 0;
    final order = [for (final t in syncTargets) t.key];
    final entries = [...manifest.datasets]
      ..sort((a, b) => order.indexOf(a.target) - order.indexOf(b.target));
    for (final entry in entries) {
      final target = syncTargetOf(entry.target);
      expect(entry.schemaVersion, lessThanOrEqualTo(target.schemaVersion));
      datasetUri(defaultSourceUrl, entry.path, entry.version);
      final dataset = parseDataset(
        File('data/${entry.path}').readAsBytesSync(),
        entry,
        target,
      );
      final rows = upstreamRecords(
        db,
        dataset,
        target,
        sourceId: defaultSourceId,
        now: DateTime.utc(2026),
        methods: methods,
      );
      final ids = idsPerTarget.putIfAbsent(target.key, () => {});
      for (final r in rows) {
        expect(ids.add(r.recordId), isTrue, reason: '${r.recordId} repeats');
      }
      records += rows.length;
    }
    expect(records, greaterThan(0));
  });
}
