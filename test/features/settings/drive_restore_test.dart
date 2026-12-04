import 'package:coffee_diary/core/backup/backup_providers.dart';
import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/backup/drive_backup.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/generated/app_localizations_en.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/features/settings/ui/drive_restore.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fake_drive_backup.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

const _location = BackupLocation(
  ref: 'gdrive:me@example.com?folder=F&file=X',
  label: 'Google Drive · me@example.com › Coffee Diary',
);

DriveBackupVersion _version(
  DriveVersionKind kind,
  DateTime at, {
  String? revisionId,
  int size = 48200,
}) => DriveBackupVersion(
  fileId: 'X',
  kind: kind,
  modifiedTime: at,
  revisionId: revisionId,
  size: size,
);

Future<void> _fill(AppDatabase db, String name) async {
  final fx = Fixtures(db);
  await fx.lot(await fx.coffee(name: name));
}

Future<List<String>> _coffees(WidgetTester t, AppDatabase db) async =>
    (await t.runAsync(() => db.select(db.coffees).get()))!
        .map((c) => c.name)
        .toList();

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _tapBusy(WidgetTester t, Finder f) async {
  await t.tap(f);
  await untilIdle(t);
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late FakeDriveBackup drive;

  setUp(() => drive = FakeDriveBackup());

  /// The data page with the fake Drive; [found] is what connecting finds.
  Future<DataRig> pump(
    WidgetTester t, {
    DriveBackupVersion? found,
    BackupState state = const BackupState(),
    AppDatabase? db,
  }) {
    drive.choice = (location: _location, existing: found);
    return pumpData(
      t,
      state: state,
      db: db,
      overrides: [driveBackupProvider.overrideWithValue(drive)],
    );
  }

  Future<void> connect(WidgetTester t) async {
    await seeText(t, 'Google Drive · Connect your account');
    await _tapBusy(t, find.text('Cloud backup'));
  }

  final latest = _version(DriveVersionKind.current, DateTime.utc(2026, 11, 20));

  test('driveFailureText names a full Drive', () {
    final l10n = AppLocalizationsEn();
    expect(
      driveFailureText(
        l10n,
        const DriveFailure(BackupWriteStatus.storageFull),
        'fallback',
      ),
      l10n.backupErrorStorageFull,
    );
    expect(
      driveFailureText(
        l10n,
        const DriveFailure(BackupWriteStatus.failed),
        'fallback',
      ),
      'fallback',
    );
  });

  group('Google Drive restore (R16)', () {
    testWidgets('connect finds a backup: guard shows what it holds, Restore '
        'imports it and resumes without a copy', (t) async {
      final db = createTestDb();
      await _fill(db, 'Mine');
      final file = await backupOf(t, (o) => _fill(o, 'Theirs'));
      drive.downloadBytes = file.readAsBytesSync();
      final rig = await pump(t, found: latest, db: db);

      await connect(t);
      expect(drive.calls, ['choose', 'download:current']);
      expect(rig.store.state.paused, isTrue);
      expect(find.text("There's already a backup on Google Drive"), findsOne);
      expect(find.textContaining('1 coffee'), findsOneWidget);
      expect(find.textContaining('48 KB'), findsOneWidget);

      await _tapBusy(t, find.text('Restore this backup'));
      await _tap(t, find.text('Replace all data'));
      await t.tap(find.widgetWithText(FilledButton, 'Replace'));
      await untilIdle(t);

      expect(await _coffees(t, db), ['Theirs']);
      expect(rig.store.state.paused, isFalse);
      expect(drive.calls, isNot(contains('keepPrevious')));
    });

    testWidgets('guard Replace: confirm, the Drive backup is copied, then '
        'this phone is written', (t) async {
      final rig = await pump(t, found: latest);
      drive.downloadBytes = (await backupOf(
        t,
        (o) => _fill(o, 'Theirs'),
      )).readAsBytesSync();

      await connect(t);
      await _tap(t, find.text("Replace it with this phone's data"));
      expect(find.text('Replace the backup on Google Drive?'), findsOne);
      await t.tap(find.widgetWithText(FilledButton, 'Replace'));
      await untilIdle(t);

      expect(drive.calls.where((c) => c == 'keepPrevious' || c == 'write'), [
        'keepPrevious',
        'write',
      ]);
      expect(rig.store.state.paused, isFalse);
    });

    testWidgets('guard Cancel: still held, nothing written, restore rows '
        'offered', (t) async {
      final rig = await pump(t, found: latest);
      drive.downloadBytes = (await backupOf(
        t,
        (o) => _fill(o, 'Theirs'),
      )).readAsBytesSync();

      await connect(t);
      await t.tapAt(const Offset(180, 20)); // the barrier: dismiss
      await t.pumpAndSettle();
      expect(
        find.text("There's already a backup on Google Drive"),
        findsNothing,
      );

      expect(rig.store.state.paused, isTrue);
      expect(rig.store.state.location, _location);
      expect(drive.calls, isNot(contains('write')));
      expect(drive.calls, isNot(contains('keepPrevious')));
      expect(find.text('Resume automatic backup'), findsOneWidget);
      expect(find.text('Restore from Google Drive'), findsOneWidget);
      expect(find.text('Import a backup'), findsOneWidget);
    });

    testWidgets('Restore, then Undo: the backup is held again and nothing is '
        'uploaded', (t) async {
      final db = createTestDb();
      await _fill(db, 'Mine');
      final file = await backupOf(t, (o) => _fill(o, 'Theirs'));
      drive.downloadBytes = file.readAsBytesSync();
      final rig = await pump(t, found: latest, db: db);

      await connect(t);
      await _tapBusy(t, find.text('Restore this backup'));
      await _tap(t, find.text('Replace all data'));
      await t.tap(find.widgetWithText(FilledButton, 'Replace'));
      await untilIdle(t);
      expect(await _coffees(t, db), ['Theirs']);
      expect(rig.store.state.paused, isFalse);

      await _tapBusy(t, find.text('Undo'));
      expect(await _coffees(t, db), ['Mine']);
      expect(rig.store.state.paused, isTrue);
      expect(drive.calls, isNot(contains('write')));
    });

    testWidgets('Back up now ending in exists: no "Backup saved", the paused '
        'message instead', (t) async {
      drive.writeResults.add((
        status: BackupWriteStatus.exists,
        refreshed: null,
      ));
      final rig = await pump(
        t,
        state: const BackupState(location: _location, auto: true),
      );
      await seeText(t, 'Back up now');
      await t.tap(find.text('Back up now'));
      await untilIdle(t);
      // untilIdle's final settle may have dismissed the SnackBar: look at the
      // state and that no success was ever shown.
      expect(rig.store.state.paused, isTrue);
      expect(find.text('Backup saved'), findsNothing);
      expect(drive.calls.where((c) => c == 'write'), hasLength(1));
    });

    testWidgets('picking Cloud backup again while held shows the guard again', (
      t,
    ) async {
      final rig = await pump(
        t,
        found: latest,
        state: const BackupState(location: _location, auto: true, paused: true),
      );
      drive.downloadBytes = (await backupOf(
        t,
        (o) => _fill(o, 'Theirs'),
      )).readAsBytesSync();

      await seeText(t, 'Cloud backup');
      await _tapBusy(t, find.text('Cloud backup'));
      expect(find.text("There's already a backup on Google Drive"), findsOne);
      expect(rig.store.state.paused, isTrue);
      expect(drive.calls, isNot(contains('write')));
    });

    testWidgets('Restore from Google Drive lists versions newest first and '
        'opens the import preview of the pick', (t) async {
      final file = await backupOf(t, (o) => _fill(o, 'Theirs'));
      drive
        ..downloadBytes = file.readAsBytesSync()
        ..versionList = [
          latest,
          _version(DriveVersionKind.previous, DateTime.utc(2026, 11, 10)),
          _version(
            DriveVersionKind.revision,
            DateTime.utc(2026, 11, 1),
            revisionId: 'r1',
            size: 2540000,
          ),
        ];
      await pump(t, state: const BackupState(location: _location, auto: true));

      await seeText(t, 'Restore from Google Drive');
      await _tapBusy(t, find.text('Restore from Google Drive'));
      expect(find.text('Backup versions'), findsOneWidget);
      final y = [
        for (final s in ['Latest', 'Copy saved before replacing', '2.5 MB'])
          t.getTopLeft(find.textContaining(s)).dy,
      ];
      expect(y, orderedEquals([...y]..sort()));
      expect(find.textContaining('48 KB · Latest'), findsOneWidget);

      await _tapBusy(t, find.textContaining('48 KB · Copy saved'));
      expect(drive.downloaded.single.kind, DriveVersionKind.previous);
      expect(find.text('Replace all data'), findsOneWidget);
      expect(find.textContaining('1 coffee'), findsOneWidget);
    });

    testWidgets('offline: Drive failures show the offline message and change '
        'nothing', (t) async {
      drive.versionsError = const DriveFailure(BackupWriteStatus.offline);
      await pump(t, state: const BackupState(location: _location, auto: true));
      await seeText(t, 'Restore from Google Drive');
      await t.tap(find.text('Restore from Google Drive'));
      // No untilIdle: its final pumpAndSettle would also dismiss the SnackBar.
      await t.pump();
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump(const Duration(milliseconds: 400));
      expect(
        find.text('No internet connection. Connect and try again.'),
        findsOneWidget,
      );
      expect(find.text('Backup versions'), findsNothing);

      expect(drive.calls, ['versions']);
    });
  });
}
