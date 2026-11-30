import 'dart:io';

import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_file_transfer.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

const _place = BackupLocation(ref: 'r', label: 'Drive/Coffee');

/// Pumps the app on the data page at phone size.
Future<({FakeFileTransfer files, MemoryBackupStateStore store})> _pumpData(
  WidgetTester tester, {
  BackupState state = const BackupState(),
  AppSettings settings = const AppSettings(),
}) async {
  usePhoneView(tester);
  final files = FakeFileTransfer();
  final store = MemoryBackupStateStore(state);
  final root = createTestDir();
  await pumpCoffeeDiary(
    tester,
    settings: settings,
    backupStore: store,
    overrides: [
      fileTransferProvider.overrideWithValue(files),
      tempDirProvider.overrideWithValue(() async => root),
      supportDirProvider.overrideWithValue(() async => root),
    ],
  );
  final it = settings.locale?.languageCode == 'it';
  await tester.tap(find.text(it ? 'Impostazioni' : 'Settings'));
  await tester.pumpAndSettle();
  final row = find.text(it ? 'Backup ed esportazione' : 'Backup & export');
  await tester.scrollUntilVisible(row, 200);
  await tester.drag(find.byType(ListView), const Offset(0, -150));
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  return (files: files, store: store);
}

/// Scrolls the data page until [text] is on screen.
Future<void> _see(WidgetTester t, String text) async {
  await t.scrollUntilVisible(
    find.text(text),
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await t.pumpAndSettle();
}

/// Lets real I/O and isolates finish while the progress dialog is up (its
/// spinner never settles), then settles the page.
Future<void> _untilIdle(WidgetTester t) async {
  // The database lives in the fake-async zone and the isolate in the real
  // one: alternate short real waits and pumps until the dialog is gone.
  var spun = false;
  for (var i = 0; i < 3000; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump(const Duration(milliseconds: 20));
    final up = find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
    if (up) spun = true;
    if (!up && (spun || i > 20)) break;
  }
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  testWidgets('settings row shows the status and opens the page', (t) async {
    await _pumpData(t);
    expect(find.text('Export backup'), findsOneWidget);
    expect(
      find.text(
        'Choose where to keep a copy, e.g. iCloud Drive or Google Drive',
      ),
      findsOneWidget,
    );
    // No location: no switch, no back-up-now row.
    expect(find.text('Back up automatically'), findsNothing);
    expect(find.text('Back up now'), findsNothing);
    expect(find.text('Undo the last import'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a failed backup is red on the row and the page', (t) async {
    await _pumpData(
      t,
      state: BackupState(
        location: _place,
        auto: true,
        lastError: BackupError.unavailable,
        lastAttemptAt: DateTime(2026, 3, 1),
      ),
    );
    await _see(t, 'Back up now');
    final scheme = Theme.of(t.element(find.text('Back up now'))).colorScheme;
    final status = t.widget<Text>(
      find.text('Can’t reach the backup location. Choose it again.'),
    );
    expect(status.style?.color, scheme.error);
    expect(find.text('Drive/Coffee'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('choosing a location turns the backup on and writes', (t) async {
    final h = await _pumpData(t);
    h.files.chosen = _place;
    await _see(t, 'Backup location');
    await t.tap(find.text('Backup location'));
    await _untilIdle(t);
    expect(h.files.writes.single.ref, 'r');
    expect(find.text('Backup saved'), findsOneWidget);
    await _see(t, 'Back up now');
    expect(find.text('Back up automatically'), findsOneWidget);
    expect(h.store.state.auto, isTrue);
  });

  testWidgets('a rejected location shows a message and keeps the state', (
    t,
  ) async {
    final h = await _pumpData(t);
    h.files.rejectChoice = true;
    await _see(t, 'Backup location');
    await t.tap(find.text('Backup location'));
    await t.pumpAndSettle();
    expect(
      find.text('That location can’t be used for backups. Try another one.'),
      findsOneWidget,
    );
    expect(find.text('Back up now'), findsNothing);
  });

  testWidgets('forgetting the location asks first', (t) async {
    final h = await _pumpData(
      t,
      state: const BackupState(location: _place, auto: true),
    );
    await _see(t, 'Stop using this location');
    await t.tap(find.text('Stop using this location'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('Back up now'), findsOneWidget);
    await t.tap(find.text('Stop using this location'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Stop using this location'));
    await t.pumpAndSettle();
    expect(find.text('Back up now'), findsNothing);
    expect(h.files.released.single.ref, 'r');
  });

  testWidgets('export asks share or save first, then delivers', (t) async {
    final h = await _pumpData(t);
    await t.tap(find.text('Export backup'));
    await t.pumpAndSettle();
    expect(find.text('Share…'), findsOneWidget);
    expect(find.text('Save to…'), findsOneWidget);
    await t.tap(find.text('Save to…'));
    await _untilIdle(t);
    expect(h.files.saved.single, matches(r'^coffee-diary-\d{8}-\d{4}\.zip$'));
    expect(find.text('File saved'), findsOneWidget);
  });

  testWidgets('a file that is not a backup shows an error dialog', (t) async {
    final h = await _pumpData(t);
    final bad = File('${createTestDir().path}/x.zip')
      ..writeAsStringSync('nope');
    h.files.pick = bad;
    await t.tap(find.text('Import a backup'));
    await _untilIdle(t);
    expect(find.text('Can’t import this file'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('import: sheet, replace asks, merge then Undo', (t) async {
    final h = await _pumpData(t);
    final container = ProviderScope.containerOf(
      t.element(find.text('Import a backup')),
    );
    // Built from a database of its own, in the real-async zone.
    await t.runAsync(() async {
      final other = createTestDb();
      h.files.pick = await TestTransfer(other).transfer
          .buildBackup(dir: createTestDir());
      await other.close();
    });
    await t.tap(find.text('Import a backup'));
    await _untilIdle(t);
    expect(find.text('Import this backup?'), findsOneWidget);
    expect(find.textContaining('Made on'), findsOneWidget);
    expect(
      find.text('No coffees · No bags · No brews · No ratings'),
      findsOneWidget,
    );
    // Replace asks first; cancelling keeps the sheet.
    await t.tap(find.text('Replace all data'));
    await t.pumpAndSettle();
    expect(find.text('Replace all data?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('Import this backup?'), findsOneWidget);
    await t.tap(find.text('Merge'));
    await _untilIdle(t);
    expect(find.text('Backup merged'), findsOneWidget);
    expect(container.read(importSnapshotDateProvider).value, isNotNull);
    await t.tap(find.text('Undo'));
    await _untilIdle(t);
    expect(find.text('Import undone'), findsOneWidget);
    expect(container.read(importSnapshotDateProvider).value, isNull);
    // Let the SnackBar leave before the page is torn down.
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
  });

  testWidgets('Italian page fits a phone', (t) async {
    await _pumpData(
      t,
      settings: const AppSettings(locale: Locale('it')),
      state: const BackupState(location: _place, auto: true),
    );
    expect(find.text('Backup automatico'), findsWidgets);
    expect(t.takeException(), isNull);
    expect(Sizes.minTouch, greaterThan(0));
  });
}
