import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

const _place = BackupLocation(ref: 'r', label: 'Drive/Coffee');
const _it = AppSettings(locale: Locale('it'));

Future<List<String>> _coffeeNames(AppDatabase db) async => [
  for (final c in await db.select(db.coffees).get()) c.name,
];

/// Fills [db] with one coffee and one bag.
Future<void> _fillCoffee(AppDatabase db, String name) async {
  final fx = Fixtures(db);
  await fx.lot(await fx.coffee(name: name));
}

/// Taps [text] when it starts work behind a progress dialog.
Future<void> _tapBusy(WidgetTester t, String text) async {
  await t.tap(find.text(text));
  await untilIdle(t);
}

Future<void> _tapText(WidgetTester t, String text) async {
  await t.tap(find.text(text));
  await t.pumpAndSettle();
}

/// Picks [file] and runs the import until the sheet or dialog shows.
Future<void> _import(
  WidgetTester t,
  DataRig rig,
  File file, {
  bool it = false,
}) async {
  rig.files.pick = file;
  await t.tap(find.text(it ? 'Importa un backup' : 'Import a backup'));
  await untilIdle(t);
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  group('export', () {
    testWidgets('backup: share gets a ZIP whose data.json matches the DB', (
      t,
    ) async {
      final db = createTestDb();
      await _fillCoffee(db, 'Guji');
      final rig = await pumpData(t, db: db);
      await _tapText(t, 'Export backup');
      await _tapBusy(t, 'Share…');
      final zip = rig.files.shared.single;
      expect(zip.path, endsWith('.zip'));
      final json = jsonDecode(await dataJsonOf(t, zip)) as Map<String, dynamic>;
      expect(json['format'], 'coffee-diary');
      expect(json['schemaVersion'], db.schemaVersion);
      expect(rowsOf(json, 'coffees').single['name'], 'Guji');
      expect(json['lots'], hasLength(1));
      // Share shows no "saved" message.
      expect(find.text('File saved'), findsNothing);
    });
  });

  group('import', () {
    testWidgets('merge adds the coffee to Stock; Undo after leaving the page', (
      t,
    ) async {
      final db = createTestDb();
      await _fillCoffee(db, 'Mine');
      final rig = await pumpData(t, db: db);
      final file = await backupOf(t, (o) => _fillCoffee(o, 'Ethiopia Guji'));
      await _import(t, rig, file);
      expect(find.text('Import this backup?'), findsOneWidget);
      expect(
        find.text('1 coffee · 1 bag · No brews · No ratings'),
        findsOneWidget,
      );
      await _tapBusy(t, 'Merge');
      expect(find.text('Backup merged'), findsOneWidget);
      expect(await t.runAsync(() => _coffeeNames(db)), hasLength(2));
      await _tapBusy(t, 'Undo');
      expect(find.text('Import undone'), findsOneWidget);
      expect(await t.runAsync(() => _coffeeNames(db)), ['Mine']);
      expect(rig.container.read(importSnapshotDateProvider).value, isNotNull);
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
    });

    testWidgets('replace: confirm, data and language replaced, then Undo', (
      t,
    ) async {
      final db = createTestDb();
      await _fillCoffee(db, 'Mine');
      final rig = await pumpData(t, db: db);
      final file = await backupOf(
        t,
        (o) => _fillCoffee(o, 'Theirs'),
        settings: _it,
      );
      await _import(t, rig, file);
      await _tapText(t, 'Replace all data');
      expect(find.text('Replace all data?'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Replace'));
      await untilIdle(t);
      expect(await t.runAsync(() => _coffeeNames(db)), ['Theirs']);
      // The file's language is applied at once.
      // The SnackBar and its Undo are in the new language too.
      expect(find.text('Dati sostituiti'), findsOneWidget);
      expect(find.text('Backup ed esportazione'), findsOneWidget);
      final stored = await t.runAsync(() => SettingsRepository(db).load());
      expect(stored!.locale, const Locale('it'));
      await _tapBusy(t, 'Annulla');
      expect(await t.runAsync(() => _coffeeNames(db)), ['Mine']);
      expect(find.text('Importazione annullata'), findsOneWidget);
      // The device language is back too.
      expect(find.text('Backup & export'), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
    });
  });

  group('error dialogs', () {
    Map<String, dynamic> base() => v5Json();

    final cases =
        <String, ({Object Function() content, String message, String? where})>{
          'unreadable': (
            content: () => 'hello world',
            message: 'The file can’t be read. It may be damaged or not a Coffee Diary backup.',
            where: null,
          ),
          'notBackup': (
            content: () => base()..['format'] = 'other',
            message: 'This file isn’t a Coffee Diary backup.',
            where: null,
          ),
          'newerVersion': (
            content: () =>
                base()..['schemaVersion'] = AppDatabase.latestSchemaVersion + 1,
            message:
                'This backup comes from a newer version of Coffee Diary (data version ${AppDatabase.latestSchemaVersion + 1}). Update the app, then try again.',
            where: null,
          ),
          'tooLarge': (
            content: () =>
                '{"format":"coffee-diary"${' ' * (maxDataJsonBytes + 10)}}',
            message: 'The file is too large to import.',
            where: null,
          ),
          'invalidData': (
            content: () {
              final j = base();
              rowsOf(j, 'coffees').first['name'] = '  ';
              return j;
            },
            message: 'The backup contains values the app can’t accept. Nothing was changed.',
            where: 'Where: coffees, coffee-1',
          ),
          'brokenReference': (
            content: () {
              final j = base();
              rowsOf(j, 'lots').first['coffeeId'] = 'nope';
              return j;
            },
            message: 'The backup is incomplete: some items point to data that isn’t in it. Nothing was changed.',
            where: 'Where: lots, lot-1',
          ),
        };

    for (final entry in cases.entries) {
      testWidgets('${entry.key}: dialog with reason, DB unchanged', (t) async {
        final db = createTestDb();
        await _fillCoffee(db, 'Mine');
        final rig = await pumpData(t, db: db);
        final content = entry.value.content();
        final file = content is String
            ? await t.runAsync(() async => fileWith(content))
            : fileWith(content);
        await _import(t, rig, file!);
        expect(find.text('Can’t import this file'), findsOneWidget);
        expect(find.text(entry.value.message), findsOneWidget);
        final where = entry.value.where;
        if (where == null) {
          expect(find.textContaining('Where:'), findsNothing);
        } else {
          expect(find.text(where), findsOneWidget);
        }
        expect(find.text('Import this backup?'), findsNothing);
        await t.tap(find.text('OK'));
        await t.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(await t.runAsync(() => _coffeeNames(db)), ['Mine']);
        expect(find.text('Undo the last import'), findsNothing);
      });
    }
  });

  group('automatic backup', () {
    testWidgets('choose a location: auto on, status Last backup', (t) async {
      final rig = await pumpData(t);
      rig.files.chosen = _place;
      await seeText(t, 'Backup location');
      await t.tap(find.text('Backup location'));
      await untilIdle(t);
      expect(find.text('Backup saved'), findsOneWidget);
      await seeText(t, 'Back up now');
      expect(find.textContaining('Last backup: '), findsOneWidget);
      expect(rig.store.state.auto, isTrue);
      expect(rig.files.writes.single.ref, 'r');
      expect(rig.files.writtenBytes.single, greaterThan(0));
    });

    testWidgets('a thrown write shows "failed" and Back up now retries', (
      t,
    ) async {
      final rig = await pumpData(
        t,
        state: const BackupState(location: _place, auto: true),
      );
      rig.files.writeError = Exception('boom');
      await seeText(t, 'Back up now');
      await t.tap(find.text('Back up now'));
      await untilIdle(t);
      expect(
        find.text('The last backup failed. It will be retried.'),
        findsOneWidget,
      );
      rig.files.writeError = null;
      await t.tap(find.text('Back up now'));
      await untilIdle(t);
      expect(find.text('Backup saved'), findsOneWidget);
      expect(
        find.text('The last backup failed. It will be retried.'),
        findsNothing,
      );
      expect(rig.files.writes, hasLength(2));
    });
  });
}
