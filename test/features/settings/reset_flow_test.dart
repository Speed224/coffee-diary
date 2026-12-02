import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

const _place = BackupLocation(ref: 'content://tree/x', label: 'Coffee Diary');

Future<AppDatabase> _withCoffee() async {
  final db = createTestDb();
  final fx = Fixtures(db);
  await fx.lot(await fx.coffee(name: 'Guji'));
  return db;
}

Future<int> _coffees(WidgetTester t, AppDatabase db) async {
  late int n;
  await t.runAsync(() async => n = (await db.select(db.coffees).get()).length);
  return n;
}

/// Opens step 1 from the data page.
Future<void> _openReset(WidgetTester t) async {
  await seeText(t, 'Reset local data');
  await t.tap(find.text('Reset local data'));
  await t.pumpAndSettle();
}

FilledButton _deleteButton(WidgetTester t) => t.widget<FilledButton>(
  find.widgetWithText(FilledButton, 'Delete everything'),
);

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  testWidgets('step 1, then a confirm that needs the tick; Cancel keeps all', (
    t,
  ) async {
    final db = await _withCoffee();
    final rig = await pumpData(t, db: db);
    await _openReset(t);
    expect(
      find.text(
        'This deletes everything stored on this phone. Your backups (folder '
        'or Google Drive) are not touched.',
      ),
      findsOneWidget,
    );
    // No backup location: the sheet offers a copy, not "Back up now".
    expect(find.widgetWithText(FilledButton, 'Save a copy'), findsOneWidget);
    expect(find.text('Back up now'), findsNothing);

    await t.tap(find.text('Continue without backup'));
    await t.pumpAndSettle();
    expect(find.text('Delete all local data?'), findsOneWidget);
    expect(_deleteButton(t).onPressed, isNull);
    await t.tap(find.text('I understand this can’t be undone'));
    await t.pump();
    expect(_deleteButton(t).onPressed, isNotNull);

    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('Delete all local data?'), findsNothing);
    expect(await _coffees(t, db), 1);
    expect(rig.store.state.paused, isFalse);
  });

  testWidgets('back up first, delete, Diary; then Settings offers Resume', (
    t,
  ) async {
    final db = await _withCoffee();
    final rig = await pumpData(
      t,
      db: db,
      state: const BackupState(
        location: _place,
        auto: true,
        lastError: BackupError.failed,
      ),
      settings: const AppSettings(handedness: Handedness.left),
    );
    await _openReset(t);
    expect(
      find.text('The last backup failed: it may not hold your latest data.'),
      findsOneWidget,
    );
    await t.tap(find.widgetWithText(FilledButton, 'Back up now'));
    await untilIdle(t);
    expect(rig.files.writes, [_place]);
    // The backup worked: straight on to the confirmation.
    await t.tap(find.text('I understand this can’t be undone'));
    await t.pump();
    await t.tap(find.text('Delete everything'));
    await untilIdle(t);

    expect(await _coffees(t, db), 0);
    expect(rig.store.state.paused, isTrue);
    expect(rig.store.state.location!.ref, _place.ref);
    expect(find.text('No brews yet'), findsOneWidget);
    expect(
      find.text(
        'Local data deleted. Automatic backup is paused so your last backup '
        'is kept.',
      ),
      findsOneWidget,
    );

    await t.tap(find.text('Settings'));
    await t.pumpAndSettle();
    // The Backup & export row says it, with the two ways out under it.
    await seeText(t, 'Automatic backup paused');
    await seeText(t, 'Restore from backup');
    expect(find.text('Restore from backup'), findsOneWidget);
    await seeText(t, 'Resume automatic backup');
    await t.tap(find.text('Resume automatic backup'));
    await t.pumpAndSettle();
    expect(
      find.text(
        'The next backup replaces the backup file with what is on this '
        'phone now.',
      ),
      findsOneWidget,
    );
    await t.tap(find.text('Resume'));
    await t.pumpAndSettle();
    expect(rig.store.state.paused, isFalse);
    expect(find.text('Resume automatic backup'), findsNothing);
    expect(rig.files.writes, hasLength(1));
  });
}
