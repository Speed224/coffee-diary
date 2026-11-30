import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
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

    testWidgets('save-as cancelled shows no SnackBar', (t) async {
      final rig = await pumpData(t);
      rig.files.saveResult = false;
      await _tapText(t, 'Export backup');
      await _tapBusy(t, 'Save to…');
      expect(rig.files.saved, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('dismissing the share/save sheet exports nothing', (t) async {
      final rig = await pumpData(t);
      await _tapText(t, 'Export backup');
      await t.tapAt(const Offset(180, 20));
      await t.pumpAndSettle();
      expect(rig.files.shared, isEmpty);
      expect(rig.files.saved, isEmpty);
    });

    testWidgets('CSV goes to save-as with a .csv name', (t) async {
      final rig = await pumpData(t);
      await _tapText(t, 'Export brews (CSV)');
      await _tapBusy(t, 'Save to…');
      expect(
        rig.files.saved.single,
        matches(r'^coffee-diary-brews-\d{8}-\d{4}\.csv$'),
      );
      expect(find.text('File saved'), findsOneWidget);
    });

    testWidgets('a failing delivery shows the export error', (t) async {
      final rig = await pumpData(t);
      rig.files.deliverError = Exception('disk full');
      await _tapText(t, 'Export backup');
      await _tapBusy(t, 'Share…');
      expect(
        find.text(
          'Couldn’t create the file. Check the free space and try again.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Italian labels', (t) async {
      final rig = await pumpData(t, settings: _it);
      await _tapText(t, 'Esporta le estrazioni (CSV)');
      expect(find.text('Condividi…'), findsOneWidget);
      await _tapBusy(t, 'Salva in…');
      expect(rig.files.saved.single, endsWith('.csv'));
      expect(find.text('File salvato'), findsOneWidget);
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

    testWidgets('Undo from the SnackBar still works after leaving the page', (
      t,
    ) async {
      final db = createTestDb();
      await _fillCoffee(db, 'Mine');
      final rig = await pumpData(t, db: db);
      final file = await backupOf(t, (o) => _fillCoffee(o, 'Ethiopia Guji'));
      await _import(t, rig, file);
      await _tapBusy(t, 'Merge');
      expect(await t.runAsync(() => _coffeeNames(db)), hasLength(2));
      // The SnackBar belongs to the root messenger: it outlives the page.
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(find.text('Backup merged'), findsOneWidget);
      // No page is left to show progress: wait for the result message.
      await t.tap(find.text('Undo'));
      await untilTrue(
        t,
        () => find.text('Import undone').evaluate().isNotEmpty,
      );
      expect(t.takeException(), isNull);
      expect(await t.runAsync(() => _coffeeNames(db)), ['Mine']);
      // No page watches the snapshot date any more: read it afresh.
      expect(
        await t.runAsync(
          () => rig.container.read(importSnapshotDateProvider.future),
        ),
        isNotNull,
      );
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
    });

    testWidgets('a merged coffee shows in Stock', (t) async {
      final rig = await pumpData(t);
      final file = await backupOf(t, (o) => _fillCoffee(o, 'Ethiopia Guji'));
      await _import(t, rig, file);
      await _tapBusy(t, 'Merge');
      await t.pump(const Duration(seconds: 6));
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await tapNavDestination(t, 'Stock');
      expect(find.text('Ethiopia Guji'), findsOneWidget);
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

    testWidgets('the undo row asks first; undo swaps and can be undone', (
      t,
    ) async {
      final db = createTestDb();
      await _fillCoffee(db, 'Mine');
      final rig = await pumpData(t, db: db);
      final file = await backupOf(t, (o) => _fillCoffee(o, 'Theirs'));
      await _import(t, rig, file);
      await _tapBusy(t, 'Merge');
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      expect(await t.runAsync(() => _coffeeNames(db)), hasLength(2));
      await seeText(t, 'Undo the last import');

      // Cancel: nothing changes.
      await _tapText(t, 'Undo the last import');
      expect(find.textContaining('Go back to your data of'), findsOneWidget);
      expect(
        find.text('Changes made since then will be lost.'),
        findsOneWidget,
      );
      await _tapText(t, 'Cancel');
      expect(find.textContaining('Go back to your data of'), findsNothing);
      expect(await t.runAsync(() => _coffeeNames(db)), hasLength(2));

      // Confirm: back to "Mine"; the merged state is now the safety copy.
      await _tapText(t, 'Undo the last import');
      await t.tap(find.widgetWithText(FilledButton, 'Undo'));
      await untilIdle(t);
      expect(await t.runAsync(() => _coffeeNames(db)), ['Mine']);
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      await seeText(t, 'Undo the last import');

      // The undo itself can be undone.
      await _tapText(t, 'Undo the last import');
      await t.tap(find.widgetWithText(FilledButton, 'Undo'));
      await untilIdle(t);
      expect(await t.runAsync(() => _coffeeNames(db)), hasLength(2));
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
    });

    testWidgets('a failing SnackBar Undo after leaving the page is shown', (
      t,
    ) async {
      final db = createTestDb();
      await _fillCoffee(db, 'Mine');
      final rig = await pumpData(t, db: db);
      final file = await backupOf(t, (o) => _fillCoffee(o, 'Theirs'));
      await _import(t, rig, file);
      await _tapBusy(t, 'Merge');
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      // The safety copy vanishes: there is nothing to undo.
      await t.runAsync(
        () async => File('${rig.root.path}/safety/before-import.zip').delete(),
      );
      await t.tap(find.text('Undo'));
      await untilTrue(
        t,
        () => find
            .text('The import failed. Nothing was changed.')
            .evaluate()
            .isNotEmpty,
      );
      expect(t.takeException(), isNull);
      expect(await t.runAsync(() => _coffeeNames(db)), hasLength(2));
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
    });

    testWidgets('dismissing the sheet changes nothing', (t) async {
      final db = createTestDb();
      final rig = await pumpData(t, db: db);
      final file = await backupOf(t, (o) => _fillCoffee(o, 'Theirs'));
      await _import(t, rig, file);
      await t.tapAt(const Offset(180, 20));
      await t.pumpAndSettle();
      expect(find.text('Import this backup?'), findsNothing);
      expect(await t.runAsync(() => _coffeeNames(db)), isEmpty);
      expect(find.text('Undo the last import'), findsNothing);
    });

    testWidgets('picker cancelled does nothing', (t) async {
      final rig = await pumpData(t);
      rig.files.pick = null;
      await t.tap(find.text('Import a backup'));
      await untilIdle(t);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Import this backup?'), findsNothing);
    });

    testWidgets('Italian import sheet, merge and message', (t) async {
      final rig = await pumpData(t, settings: _it);
      final file = await backupOf(t, (o) => _fillCoffee(o, 'Guji'));
      await _import(t, rig, file, it: true);
      expect(find.text('Importare questo backup?'), findsOneWidget);
      expect(
        find.text(
          '1 caffè · 1 sacchetto · Nessuna estrazione · '
          'Nessuna valutazione',
        ),
        findsOneWidget,
      );
      await _tapBusy(t, 'Unisci');
      expect(find.text('Backup unito'), findsOneWidget);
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

    testWidgets('a failure of the picker shows the "failed" dialog', (t) async {
      final rig = await pumpData(t);
      rig.files.deliverError = Exception('channel down');
      await t.tap(find.text('Import a backup'));
      await untilIdle(t);
      expect(
        find.text('The import failed. Nothing was changed.'),
        findsOneWidget,
      );
      expect(find.textContaining('Where:'), findsNothing);
    });

    testWidgets('Italian dialog with details', (t) async {
      final rig = await pumpData(t, settings: _it);
      final j = base();
      rowsOf(j, 'lots').first['coffeeId'] = 'nope';
      await _import(t, rig, fileWith(j), it: true);
      expect(find.text('Impossibile importare questo file'), findsOneWidget);
      expect(find.text('Dove: lots, lot-1'), findsOneWidget);
    });

    test('every ImportProblem has a case (failed has its own)', () {
      expect({
        ...cases.keys,
        'failed',
      }, ImportProblem.values.map((p) => p.name).toSet());
    });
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

    testWidgets('cancelling the choice changes nothing', (t) async {
      final rig = await pumpData(t);
      rig.files.chosen = null;
      await seeText(t, 'Backup location');
      await t.tap(find.text('Backup location'));
      await untilIdle(t);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Back up now'), findsNothing);
      expect(rig.files.writes, isEmpty);
    });

    testWidgets('a scripted unavailable write turns the page and the Settings '
        'row red', (t) async {
      final rig = await pumpData(
        t,
        state: const BackupState(location: _place, auto: true),
      );
      rig.files.writeResults.add((
        status: BackupWriteStatus.unavailable,
        refreshed: null,
      ));
      await seeText(t, 'Back up now');
      await t.tap(find.text('Back up now'));
      await untilIdle(t);
      expect(find.text('Backup saved'), findsNothing);
      const message = 'Can’t reach the backup location. Choose it again.';
      final scheme = Theme.of(t.element(find.text('Back up now'))).colorScheme;
      expect(t.widget<Text>(find.text(message)).style?.color, scheme.error);
      // Back on Settings the row is red too.
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text(message), 200);
      expect(t.widget<Text>(find.text(message)).style?.color, scheme.error);
      expect(rig.store.state.lastError, BackupError.unavailable);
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

    testWidgets('Back up now with a clean write says Backup saved', (t) async {
      final rig = await pumpData(
        t,
        state: const BackupState(location: _place, auto: true),
      );
      await seeText(t, 'Back up now');
      await t.tap(find.text('Back up now'));
      await untilIdle(t);
      expect(find.text('Backup saved'), findsOneWidget);
      expect(rig.files.writes, hasLength(1));
    });

    testWidgets('the switch turns automatic backup off and on', (t) async {
      final rig = await pumpData(
        t,
        state: const BackupState(location: _place, auto: true),
      );
      await seeText(t, 'Back up automatically');
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      expect(rig.store.state.auto, isFalse);
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      expect(rig.store.state.auto, isTrue);
    });

    testWidgets('forget releases the location and clears the red status', (
      t,
    ) async {
      final rig = await pumpData(
        t,
        state: const BackupState(
          location: _place,
          auto: true,
          lastError: BackupError.unavailable,
        ),
      );
      await seeText(t, 'Stop using this location');
      await t.tap(find.text('Stop using this location'));
      await t.pumpAndSettle();
      await t.tap(
        find.widgetWithText(FilledButton, 'Stop using this location'),
      );
      await t.pumpAndSettle();
      expect(rig.files.released.single.ref, 'r');
      expect(rig.store.state.location, isNull);
      expect(rig.store.state.lastError, isNull);
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('Automatic backup off'), 200);
    });

    testWidgets('Italian page: red status and labels', (t) async {
      await pumpData(
        t,
        settings: _it,
        state: const BackupState(
          location: _place,
          auto: true,
          lastError: BackupError.failed,
        ),
      );
      await seeText(t, 'Esegui il backup ora');
      expect(
        find.text('L’ultimo backup non è riuscito. Verrà ritentato.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('the Settings row shows the last backup time', (t) async {
    await pumpData(
      t,
      openPage: false,
      state: BackupState(
        location: _place,
        auto: true,
        lastSuccessAt: DateTime.now(),
      ),
    );
    await t.scrollUntilVisible(find.textContaining('Last backup: Today'), 200);
  });
}
