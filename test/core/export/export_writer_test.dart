import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/app_version.dart';
import 'package:coffee_diary/core/export/export_tables.dart';
import 'package:coffee_diary/core/export/export_writer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../../helpers/everything.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';

final DateTime _clock = DateTime.utc(2026, 3, 1, 12, 30, 45, 678);

Future<String> export(AppDatabase db, [AppSettings? settings]) async {
  final file = File('${createTestDir().path}/data.json');
  await ExportWriter(
    db,
    now: () => _clock,
  ).writeDataJson(file, settings ?? const AppSettings());
  return file.readAsString();
}

void main() {
  group('layout', () {
    test('header, settings, tables in registry order, one row per line', () async {
      final db = createTestDb();
      final f = Fixtures(db);
      await f.coffee(name: 'B');
      final a = await f.coffee(name: 'A');
      final text = await export(
        db,
        const AppSettings(themeMode: ThemeMode.dark, locale: Locale('it')),
      );
      final lines = text.split('\n');
      expect(
        lines[0],
        '{"format":"coffee-diary","schemaVersion":5,'
        '"exportedAt":"2026-03-01T12:30:45.678Z","appVersion":"$appVersion",',
      );
      expect(
        lines[1],
        '"settings":'
        '${jsonEncode(const AppSettings(themeMode: ThemeMode.dark, locale: Locale('it')).toJson())},',
      );
      expect(text, endsWith(']\n}\n'));
      final starts = [
        for (final l in lines)
          if (RegExp(r'^"\w+":\[').hasMatch(l)) l.split('"')[1],
      ];
      expect(starts, [for (final t in exportTables) t.key]);
      // An empty table is written inline.
      expect(lines, contains('"lots":[],'));
      // Rows: one compact JSON object per line, comma at the end but the last.
      final at = lines.indexOf('"coffees":[');
      final first = lines[at + 1];
      final second = lines[at + 2];
      expect(first.endsWith(','), isTrue);
      expect(second.endsWith(','), isFalse);
      expect(lines[at + 3], '],');
      final rows = [
        first,
        second,
      ].map((l) => jsonDecode(l.replaceFirst(RegExp(r',$'), '')) as Map);
      // Ordered by id, ascending.
      final ids = rows.map((r) => r['id']).toList();
      expect(ids, [...ids]..sort());
      expect(ids, contains(a));
    });

    test('the whole text is valid JSON with the schema version', () async {
      final db = createTestDb();
      await Fixtures(db).everything();
      final json = jsonDecode(await export(db)) as Map<String, dynamic>;
      expect(json['schemaVersion'], db.schemaVersion);
      expect(json['format'], 'coffee-diary');
      for (final t in exportTables) {
        expect(json[t.key], isA<List<Object?>>(), reason: t.key);
      }
    });

    test('built-in rows are exported and rows are sorted by key', () async {
      final db = createTestDb();
      await Fixtures(db).everything();
      final json = jsonDecode(await export(db)) as Map<String, dynamic>;
      final items = (json['catalogItems'] as List).cast<Map<String, dynamic>>();
      expect(items.any((i) => i['builtInKey'] == 'ET'), isTrue);
      expect(
        (json['brewMethods'] as List<dynamic>).map(
          (m) => (m as Map<String, dynamic>)['id'],
        ),
        containsAll(['method:v60', 'method-custom']),
      );
      for (final t in exportTables) {
        final keys = [
          for (final r in (json[t.key] as List).cast<Map<String, dynamic>>())
            t.keyOfJson(db, r),
        ];
        // Compare as the database does: byte-wise on the key columns.
        final sorted = [...keys]..sort();
        expect(keys, sorted, reason: t.key);
      }
    });

    test('pages: more rows than one page keep their order', () async {
      final db = createTestDb();
      final f = Fixtures(db);
      for (var i = 0; i < exportPageSize + 20; i++) {
        await f.grinder(name: 'G$i');
      }
      final json = jsonDecode(await export(db)) as Map<String, dynamic>;
      final ids = [
        for (final g
            in (json['grinders'] as List<dynamic>).cast<Map<String, dynamic>>())
          g['id'] as String,
      ];
      expect(ids.length, exportPageSize + 20);
      expect(ids.toSet().length, ids.length);
      expect(ids, [...ids]..sort());
    });

    test('returns the row count of every table', () async {
      final db = createTestDb();
      await Fixtures(db).everything();
      final file = File('${createTestDir().path}/data.json');
      final counts = await ExportWriter(db)
          .writeDataJson(file, const AppSettings());
      expect(counts.keys, [for (final t in exportTables) t.key]);
      expect(counts['coffees'], 2);
      expect(counts['ratings'], 2);
      expect(counts['ratingFlavorTags'], 2);
    });
  });

  group('registry', () {
    test('covers every drift table except settings, parents first', () {
      final db = createTestDb();
      final registered = {
        for (final t in exportTables) t.table(db).actualTableName,
      };
      final all = {for (final t in db.allTables) t.actualTableName};
      expect(registered, all.difference({'settings'}));
      expect(exportTables.length, registered.length, reason: 'no duplicates');
      final index = {
        for (var i = 0; i < exportTables.length; i++) exportTables[i].key: i,
      };
      for (final t in exportTables) {
        for (final parent in exportReferences[t.key]?.values ?? <String>[]) {
          expect(
            index[parent]!,
            lessThan(index[t.key]!),
            reason: '$parent must come before ${t.key}',
          );
        }
        final link = t.link;
        if (link != null) {
          expect(index[link.parentKey]!, lessThan(index[t.key]!));
        }
      }
    });

    test('dateOnlyColumns name real columns', () {
      final db = createTestDb();
      for (final MapEntry(:key, :value) in dateOnlyColumns.entries) {
        final names = {
          for (final c in exportTableOf(key).table(db).$columns)
            jsonName(c.name),
        };
        expect(names.containsAll(value), isTrue, reason: key);
      }
    });

    test('JSON keys are the generated toJson keys', () async {
      final db = createTestDb();
      await Fixtures(db).everything();
      for (final t in exportTables) {
        final row = (await t.page(db, 0, 1)).first;
        expect(t.rowJson(row).keys.toSet(), {
          for (final c in t.table(db).$columns) jsonName(c.name),
        }, reason: t.key);
      }
    });

    test('exportReferences equals SQLite foreign_key_list', () async {
      final db = createTestDb();
      final actual = <String, Map<String, String>>{};
      for (final t in exportTables) {
        final rows = await db
            .customSelect(
              'PRAGMA foreign_key_list(${t.table(db).actualTableName})',
            )
            .get();
        if (rows.isEmpty) continue;
        actual[t.key] = {
          for (final r in rows)
            jsonName(r.read<String>('from')): jsonName(r.read<String>('table')),
        };
      }
      expect(actual, exportReferences);
    });

    test('link tables name an existing parent column', () {
      final db = createTestDb();
      for (final t in exportTables.where((t) => t.link != null)) {
        expect(t.keyNames(db).length, 2, reason: t.key);
        expect(t.keyNames(db), contains(t.link!.parentColumn));
        expect(
          exportReferences[t.key]![t.link!.parentColumn],
          t.link!.parentKey,
        );
      }
    });
  });

  test('appVersion equals the pubspec version before the +', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([^\s+]+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(appVersion, version);
  });
}
