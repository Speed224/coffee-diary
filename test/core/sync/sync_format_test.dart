import 'dart:convert';
import 'dart:typed_data';

import 'package:coffee_diary/core/sync/sync_content.dart';
import 'package:coffee_diary/core/sync/sync_format.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:coffee_diary/core/sync/sync_targets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';

Uint8List _bytes(Object json) => utf8.encode(jsonEncode(json));

Map<String, Object?> _manifest(List<Map<String, Object?>> datasets) => {
  'format': 'coffee-diary-sync',
  'formatVersion': 1,
  'datasets': datasets,
};

Map<String, Object?> _entry({String path = 'w.json', String id = 'w'}) => {
  'id': id,
  'target': 'waters',
  'schemaVersion': 1,
  'version': 1,
  'path': path,
};

const _waters = SyncDatasetEntry(
  id: 'w',
  target: 'waters',
  path: 'w.json',
  schemaVersion: 1,
  version: 1,
);

Uint8List _dataset(List<Map<String, Object?>> records) => _bytes({
  'format': 'coffee-diary-dataset',
  'target': 'waters',
  'schemaVersion': 1,
  'records': records,
});

void main() {
  final waters = syncTargetOf('waters');

  test('manifest: wrong format, newer format, bad paths and ids', () {
    expect(
      () => parseManifest(_bytes({..._manifest([]), 'format': 'x'})),
      throwsA(isA<SyncFormatException>()),
    );
    expect(
      () => parseManifest(_bytes({..._manifest([]), 'formatVersion': 2})),
      throwsA(isA<NewerFormatException>()),
    );
    for (final path in ['../x.json', '/abs.json', 'a/../../b.json', 'X.json']) {
      expect(
        () => parseManifest(_bytes(_manifest([_entry(path: path)]))),
        throwsA(isA<SyncFormatException>()),
        reason: path,
      );
    }
    expect(
      () => parseManifest(_bytes(_manifest([_entry(), _entry()]))),
      throwsA(isA<SyncFormatException>()),
    );
    final ok = parseManifest(
      _bytes({
        ..._manifest([
          _entry(),
          {..._entry(id: 'future'), 'target': 'roasters'},
        ]),
        'license': 'CC0',
      }),
    );
    expect([for (final d in ok.datasets) d.target], ['waters', 'roasters']);
  });

  test('dataset: duplicate and malformed ids, unknown or missing fields', () {
    for (final records in [
      [
        {'id': 'a', 'name': 'A'},
        {'id': 'a', 'name': 'B'},
      ],
      [
        {'id': 'Bad Id', 'name': 'A'},
      ],
      [
        {'id': 'a', 'name': 'A', 'tdsMgl': 3},
      ],
      [
        {'id': 'a', 'brand': 'A'},
      ],
    ]) {
      expect(
        () => parseDataset(_dataset(records), _waters, waters),
        throwsA(isA<SyncFormatException>()),
        reason: '$records',
      );
    }
  });

  test('a value outside the water limits invalidates the dataset', () {
    final db = createTestDb();
    final dataset = parseDataset(
      _dataset([
        {'id': 'ok', 'name': 'Ok', 'tdsMgL': 50},
        {'id': 'bad', 'name': 'Bad', 'tdsMgL': 99999},
      ]),
      _waters,
      waters,
    );
    expect(
      () => upstreamRecords(
        db,
        dataset,
        waters,
        sourceId: 's',
        now: DateTime.utc(2026),
      ),
      throwsA(
        isA<SyncFormatException>().having((e) => e.where, 'where', 'w#bad'),
      ),
    );
  });

  test('normalizeSourceUrl and datasetUri', () {
    expect(
      normalizeSourceUrl(' https://Example.COM/data '),
      'https://example.com/data/',
    );
    for (final bad in [
      'http://example.com/',
      'https://user:pw@example.com/',
      'https://example.com/?q=1',
      'https://example.com/#x',
      'example.com',
    ]) {
      expect(() => normalizeSourceUrl(bad), throwsFormatException, reason: bad);
    }
    const base = 'https://example.com/data/';
    expect(
      datasetUri(base, 'w/waters.json', 3).toString(),
      'https://example.com/data/w/waters.json?v=3',
    );
    expect(() => datasetUri(base, '../other.json', 1), throwsFormatException);
    expect(
      () => datasetUri(base, '//evil.com/x.json', 1),
      throwsFormatException,
    );
  });

  group('recipes (ADR-0049)', () {
    final recipes = syncTargetOf('recipes');
    Uint8List recipeFile(int schema, List<Map<String, Object?>> records) =>
        _bytes({
          'format': 'coffee-diary-dataset',
          'target': 'recipes',
          'schemaVersion': schema,
          'records': records,
        });
    SyncDatasetEntry entry(int schema) => SyncDatasetEntry(
      id: 'r',
      target: 'recipes',
      path: 'r.json',
      schemaVersion: schema,
      version: 1,
    );
    const base = {
      'id': 'a',
      'methodId': 'method:v60',
      'name': 'A',
      'doseGrams': 15,
    };

    test('schema 2 legacy keys give the same row as the schema 3 steps', () {
      final db = createTestDb();
      List<Object> rows(int schema, Map<String, Object?> extra) {
        final dataset = parseDataset(
          recipeFile(schema, [
            {...base, ...extra},
          ]),
          entry(schema),
          recipes,
        );
        return upstreamRecords(
          db,
          dataset,
          recipes,
          sourceId: 's',
          now: DateTime.utc(2026),
        ).map((r) => r.content).toList();
      }

      final legacy = rows(2, {
        'bloomPourGrams': 40,
        'pourGrams': [100, 110],
      });
      final steps = rows(3, {
        'steps': [
          {'kind': 'bloom', 'grams': 40},
          {'kind': 'pour', 'grams': 100},
          {'kind': 'pour', 'grams': 110},
        ],
      });
      expect(legacy, steps);
    });

    test('schema 3 refuses the legacy keys, a pour step on espresso and a '
        'broken plan', () {
      expect(
        () => parseDataset(
          recipeFile(3, [
            {
              ...base,
              'pourGrams': [1],
            },
          ]),
          entry(3),
          recipes,
        ),
        throwsA(isA<SyncFormatException>()),
      );
      final db = createTestDb();
      for (final (method, steps) in [
        (
          'method:espresso',
          [
            {'kind': 'pour', 'startMs': 0, 'endMs': 5000, 'grams': 10},
          ],
        ),
        (
          'method:v60',
          [
            {'kind': 'dance'},
          ],
        ),
      ]) {
        final dataset = parseDataset(
          recipeFile(3, [
            {...base, 'methodId': method, 'steps': steps},
          ]),
          entry(3),
          recipes,
        );
        expect(
          () => upstreamRecords(
            db,
            dataset,
            recipes,
            sourceId: 's',
            now: DateTime.utc(2026),
          ),
          throwsA(isA<SyncFormatException>()),
          reason: method,
        );
      }
    });
  });
}
