import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fake_file_transfer.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

const _folder = BackupLocation(ref: 'content://tree/docs', label: 'Docs');
const _title = 'There’s already a backup in this folder';

Future<void> _fill(AppDatabase db, String name) async {
  final fx = Fixtures(db);
  await fx.lot(await fx.coffee(name: name));
}

Future<List<String>> _coffees(WidgetTester t, AppDatabase db) async =>
    (await t.runAsync(() => db.select(db.coffees).get()))!
        .map((c) => c.name)
        .toList();

Future<void> _tapBusy(WidgetTester t, Finder f) async {
  await t.tap(f);
  await untilIdle(t);
}

// The R16 guard for a device folder (ADR-0053): the same sheet as Drive.
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  /// The data page; picking a folder finds a backup holding "Theirs".
  Future<DataRig> pump(WidgetTester t, {AppDatabase? db}) async {
    final files = FakeFileTransfer()
      ..chosen = _folder
      ..found = FolderBackup(
        modifiedTime: DateTime.utc(2026, 11, 20, 9, 30),
        size: 48200,
      );
    final rig = await pumpData(t, db: db, files: files);
    files.backupBytes = (await backupOf(
      t,
      (o) => _fill(o, 'Theirs'),
    )).readAsBytesSync();
    await seeText(t, 'Backup to a folder');
    await _tapBusy(t, find.text('Backup to a folder'));
    return rig;
  }

  testWidgets('a backup in the picked folder: held, the guard shows what it '
      'holds; Restore imports it and resumes with nothing written', (t) async {
    final db = createTestDb();
    await _fill(db, 'Mine');
    final rig = await pump(t, db: db);

    expect(rig.files.writes, isEmpty);
    expect(rig.files.reads, [_folder]);
    expect(rig.store.state.paused, isTrue);
    expect(find.text(_title), findsOneWidget);
    expect(find.textContaining('48 KB'), findsOneWidget);
    expect(find.textContaining('1 coffee'), findsOneWidget);
    expect(find.text('Backup saved'), findsNothing);

    await _tapBusy(t, find.text('Restore this backup'));
    await t.tap(find.text('Replace all data'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Replace'));
    await untilIdle(t);

    expect(await _coffees(t, db), ['Theirs']);
    expect(rig.store.state.paused, isFalse);
    expect(rig.files.writes, isEmpty);
  });

  testWidgets('Replace asks with the folder texts, then writes this phone', (
    t,
  ) async {
    final rig = await pump(t);
    expect(
      find.text(
        'The backup in this folder is overwritten; no copy is '
        'kept.',
      ),
      findsOneWidget,
    );
    await t.tap(find.text("Replace it with this phone's data"));
    await t.pumpAndSettle();
    expect(find.text('Replace the backup in this folder?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Replace'));
    await untilIdle(t);

    expect(rig.files.writes, [_folder]);
    expect(rig.store.state.paused, isFalse);
  });

  testWidgets('Cancel: the folder stays chosen and held, nothing written', (
    t,
  ) async {
    final rig = await pump(t);
    await t.tapAt(const Offset(180, 20)); // the barrier: dismiss
    await t.pumpAndSettle();
    expect(find.text(_title), findsNothing);
    expect(rig.store.state.location, _folder);
    expect(rig.store.state.paused, isTrue);
    expect(rig.files.writes, isEmpty);
    expect(find.text('Resume automatic backup'), findsOneWidget);
  });
}
