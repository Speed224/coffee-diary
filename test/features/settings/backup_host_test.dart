import 'package:coffee_diary/core/backup/backup_service.dart';
import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

const _place = BackupLocation(ref: 'r', label: 'Drive/Coffee');

Future<void> _edit(WidgetTester t, AppDatabase db) async {
  await t.runAsync(() => Fixtures(db).coffee(name: 'Changed'));
  await t.pump();
}

Future<void> _lifecycle(WidgetTester t, AppLifecycleState state) async {
  t.binding.handleAppLifecycleStateChanged(state);
  await t.pump();
}

/// Sends the app to the background and back.
Future<void> _hide(WidgetTester t) async {
  await _lifecycle(t, AppLifecycleState.inactive);
  await _lifecycle(t, AppLifecycleState.hidden);
}

Future<void> _resume(WidgetTester t) async {
  await _lifecycle(t, AppLifecycleState.inactive);
  await _lifecycle(t, AppLifecycleState.resumed);
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  Future<DataRig> pumpAuto(
    WidgetTester t,
    AppDatabase db, {
    BackupState state = const BackupState(location: _place, auto: true),
  }) => pumpData(t, db: db, state: state, openPage: false);

  testWidgets('a start without edits writes nothing, even after 2 minutes', (
    t,
  ) async {
    final rig = await pumpAuto(t, createTestDb());
    await t.pump(BackupService.debounce * 2);
    expect(rig.files.writes, isEmpty);
    expect(rig.store.state.pending, isFalse);
  });

  testWidgets('an edit is written 2 minutes later, not before', (t) async {
    final db = createTestDb();
    final rig = await pumpAuto(t, db);
    await _edit(t, db);
    expect(rig.store.state.pending, isTrue);
    await t.pump(const Duration(minutes: 1, seconds: 59));
    expect(rig.files.writes, isEmpty);
    await t.pump(const Duration(seconds: 2));
    await untilTrue(t, () => rig.files.writes.isNotEmpty);
    await untilTrue(t, () => !rig.store.state.pending);
    expect(rig.store.state.lastSuccessAt, isNotNull);
    expect(rig.store.state.lastError, isNull);
  });

  testWidgets('another edit at 1:59 pushes the write back', (t) async {
    final db = createTestDb();
    final rig = await pumpAuto(t, db);
    await _edit(t, db);
    await t.pump(const Duration(minutes: 1, seconds: 59));
    await _edit(t, db);
    await t.pump(const Duration(minutes: 1, seconds: 59));
    expect(rig.files.writes, isEmpty);
    await t.pump(const Duration(seconds: 2));
    await untilTrue(t, () => rig.files.writes.isNotEmpty);
  });

  testWidgets('leaving the app writes at once inside background work', (
    t,
  ) async {
    final db = createTestDb();
    final rig = await pumpAuto(t, db);
    await _edit(t, db);
    await _hide(t);
    await untilTrue(t, () => rig.files.background.length == 2);
    expect(rig.files.background.first, 'begin');
    expect(rig.files.background.last, startsWith('end:'));
    expect(rig.files.writes, hasLength(1));
    // The debounce timer was cancelled: nothing more after 2 minutes.
    await _resume(t);
    await t.pump(BackupService.debounce * 2);
    expect(rig.files.writes, hasLength(1));
  });

  testWidgets('leaving with nothing pending writes nothing', (t) async {
    final rig = await pumpAuto(t, createTestDb());
    await _hide(t);
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await _resume(t);
    expect(rig.files.writes, isEmpty);
    expect(rig.files.background, isEmpty);
  });

  testWidgets('automatic backup off: edits and leaving write nothing', (
    t,
  ) async {
    final db = createTestDb();
    final rig = await pumpAuto(
      t,
      db,
      state: const BackupState(location: _place),
    );
    await _edit(t, db);
    await _hide(t);
    await _resume(t);
    await t.pump(BackupService.debounce * 2);
    expect(rig.files.writes, isEmpty);
    expect(rig.store.state.pending, isTrue);
  });

  testWidgets('killed with a pending edit: the next start writes it', (
    t,
  ) async {
    final rig = await pumpAuto(
      t,
      createTestDb(),
      state: const BackupState(location: _place, auto: true, pending: true),
    );
    await t.pump(BackupService.debounce + const Duration(seconds: 1));
    await untilTrue(t, () => rig.files.writes.isNotEmpty);
    await untilTrue(t, () => !rig.store.state.pending);
  });

  testWidgets('the location is gone: error shown, paused until Back up now', (
    t,
  ) async {
    final db = createTestDb();
    final rig = await pumpAuto(t, db);
    rig.files.writeResults.add((
      status: BackupWriteStatus.unavailable,
      refreshed: null,
    ));
    await _edit(t, db);
    await t.pump(BackupService.debounce + const Duration(seconds: 1));
    await untilTrue(t, () => rig.store.state.lastError != null);
    expect(rig.store.state.lastError, BackupError.unavailable);
    expect(rig.store.state.pending, isTrue);
    // Edits and leaving the app do not retry by themselves.
    await _edit(t, db);
    await _hide(t);
    await _resume(t);
    await t.pump(BackupService.debounce * 2);
    expect(rig.files.writes, hasLength(1));
    // The Settings row says so, in red.
    await t.scrollUntilVisible(
      find.text('Can’t reach the backup location. Choose it again.'),
      200,
    );
  });
}
