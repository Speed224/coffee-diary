import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fake_google_auth.dart';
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
    testWidgets('backup to a folder: auto on, status Last backup', (t) async {
      final rig = await pumpData(t);
      rig.files.chosen = _place;
      await seeText(t, 'Backup to a folder');
      await t.tap(find.text('Backup to a folder'));
      await untilIdle(t);
      expect(find.text('Backup saved'), findsOneWidget);
      await seeText(t, 'Back up now');
      expect(find.textContaining('Last backup: '), findsOneWidget);
      expect(find.text('Drive/Coffee'), findsOneWidget);
      expect(rig.store.state.auto, isTrue);
      expect(rig.files.writes.single.ref, 'r');
      expect(rig.files.writtenBytes.single, greaterThan(0));
    });

    testWidgets('cloud backup: starts the Drive authorization', (t) async {
      final auth = FakeGoogleAuth()..cancel = true;
      final rig = await pumpData(t, auth: auth);
      await seeText(t, 'Google Drive · Connect your account');
      await _tapBusy(t, 'Cloud backup');
      expect(auth.requests, ['true:null']);
      expect(rig.files.writes, isEmpty);
      expect(rig.store.state.location, isNull);
    });

    testWidgets('folder active: cloud backup asks before switching', (t) async {
      final auth = FakeGoogleAuth()..cancel = true;
      final rig = await pumpData(
        t,
        state: const BackupState(location: _place, auto: true),
        settings: _it,
        auth: auth,
      );
      const title = 'Usare Google Drive invece della cartella?';
      await seeText(t, 'Backup su cloud');
      await _tapText(t, 'Backup su cloud');
      expect(find.text(title), findsOneWidget);
      expect(
        find.text('Il vecchio file di backup resta dov’è.'),
        findsOneWidget,
      );
      await _tapText(t, 'Annulla');
      expect(auth.requests, isEmpty);
      await _tapText(t, 'Backup su cloud');
      await _tapBusy(t, 'Cambia');
      expect(auth.requests, ['true:null']);
      expect(rig.store.state.location, _place);
    });

    testWidgets('Drive active: Cloud rows, switching to a folder asks', (
      t,
    ) async {
      final auth = FakeGoogleAuth();
      final rig = await pumpData(
        t,
        state: const BackupState(
          location: BackupLocation(ref: 'gdrive:a@b.c', label: 'Google Drive'),
          auto: true,
        ),
        auth: auth,
      );
      await seeText(t, 'Cloud backup');
      await seeText(t, 'Back up now');
      await seeText(t, 'Disconnect Google Drive');
      expect(find.text('Back up automatically'), findsOneWidget);
      await _tapText(t, 'Backup to a folder');
      expect(
        find.text('Use a folder instead of Google Drive?'),
        findsOneWidget,
      );
      expect(
        find.text(
          'The backup file stays in Drive and the app’s access to your '
          'Drive is removed.',
        ),
        findsOneWidget,
      );
      await _tapText(t, 'Cancel');
      expect(auth.revoked, isEmpty);
      expect(rig.store.state.location?.ref, 'gdrive:a@b.c');
    });

    testWidgets('iOS: only the folder row, with the iCloud Drive hint', (
      t,
    ) async {
      await pumpData(t);
      await seeText(t, 'Backup to a folder');
      expect(find.textContaining('iCloud Drive'), findsOneWidget);
      expect(find.text('Cloud backup'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });
}
