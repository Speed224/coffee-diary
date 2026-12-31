import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/export/zip.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/platform/google_auth.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_file_transfer.dart';
import 'fake_google_auth.dart';
import 'pump_app.dart';
import 'temp_dir.dart';
import 'test_db.dart';
import 'transfer.dart';

/// Lets real I/O and isolates finish while the progress dialog is up (its
/// spinner never settles), then settles the page.
///
/// The database lives in the fake-async zone and the isolate in the real one:
/// alternate a real-zone yield and a pump. Work in the fake zone (each drift
/// step) needs a pump, not real time, so the yield is zero-length: a 10 ms
/// real sleep per pump made each export or import cost ~6 s.
///
/// Done = [_quietTurns] turns in a row with no spinner and no frame scheduled.
/// Never `pumpAndSettle` here: a second spinner (the label review after the
/// photo dialog) may wait for real I/O, which `pumpAndSettle` never lets run.
/// A dialog that has not shown yet gets [_grace] of real time and
/// [_graceTurns] turns, so a loaded machine waits longer, not less.
Future<void> untilIdle(WidgetTester t) async {
  var spun = false;
  var turns = 0;
  var quiet = 0;
  final clock = Stopwatch()..start();
  while (clock.elapsed < _patience) {
    await _step(t);
    turns++;
    final up = find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
    if (up) spun = true;
    quiet = up || t.binding.hasScheduledFrame ? 0 : quiet + 1;
    final shown = spun || (turns >= _graceTurns && clock.elapsed > _grace);
    if (shown && quiet >= _quietTurns) return;
  }
  fail('the page did not become idle in $_patience');
}

/// Waits (real time, bounded) until [done] is true, pumping between checks;
/// for work that has no progress dialog (the automatic backup).
Future<void> untilTrue(WidgetTester t, bool Function() done) async {
  final clock = Stopwatch()..start();
  while (!done() && clock.elapsed < _patience) {
    await _step(t);
  }
  expect(done(), isTrue, reason: 'condition not reached in time');
}

/// How long [untilIdle] waits for a progress dialog that may never show.
const _grace = Duration(milliseconds: 300);

/// The least turns [untilIdle] waits for that dialog.
const _graceTurns = 50;

/// How many turns in a row without a spinner or a frame count as idle.
const _quietTurns = 5;

/// The most [untilIdle] and [untilTrue] wait in real time.
const _patience = Duration(seconds: 30);

/// One turn of the real event loop (isolates, files), then 20 ms of fake time.
Future<void> _step(WidgetTester t) async {
  await t.runAsync(() => Future<void>.delayed(Duration.zero));
  await t.pump(const Duration(milliseconds: 20));
}

/// Scrolls the page until [text] is on screen.
Future<void> seeText(WidgetTester t, String text) async {
  await t.scrollUntilVisible(
    find.text(text),
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await t.pumpAndSettle();
}

/// The app opened on Settings or on the data page, with fakes.
class DataRig {
  /// Creates the rig.
  DataRig({
    required this.db,
    required this.files,
    required this.store,
    required this.root,
    required this.container,
  });

  /// The app's database.
  final AppDatabase db;

  /// The fake platform.
  final FakeFileTransfer files;

  /// The backup state store.
  final MemoryBackupStateStore store;

  /// Temp and support directory of the app.
  final Directory root;

  /// The app's provider container.
  final ProviderContainer container;
}

/// Pumps the real app at phone size, goes to Settings and, with [openPage],
/// into Settings > Backup & export. Google [auth] defaults to a device
/// without Play services (folder only). Reuses [files] / [store] when given.
Future<DataRig> pumpData(
  WidgetTester tester, {
  BackupState state = const BackupState(),
  AppSettings settings = const AppSettings(),
  AppDatabase? db,
  FakeFileTransfer? files,
  bool openPage = true,
  Size? size,
  List<Override> overrides = const [],
  FakeGoogleAuth? auth,
}) async {
  if (size == null) {
    usePhoneView(tester);
  } else {
    useTallView(tester, size: size);
  }
  final fake = files ?? FakeFileTransfer();
  final store = MemoryBackupStateStore(state);
  final root = createTestDir();
  final database = await pumpCoffeeDiary(
    tester,
    settings: settings,
    db: db,
    backupStore: store,
    overrides: [
      fileTransferProvider.overrideWithValue(fake),
      tempDirProvider.overrideWithValue(() async => root),
      supportDirProvider.overrideWithValue(() async => root),
      // Folder only unless a test brings its own Google auth.
      googleAuthProvider.overrideWithValue(
        auth ?? (FakeGoogleAuth()..available = false),
      ),
      ...overrides,
    ],
  );
  final it = settings.locale?.languageCode == 'it';
  await tester.tap(find.text(it ? 'Impostazioni' : 'Settings'));
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  if (openPage) {
    final row = find.text(it ? 'Backup ed esportazione' : 'Backup & export');
    await tester.scrollUntilVisible(row, 200);
    // To the top of the list: clear of the bottom navigation, whatever the
    // rows below it (a fixed drag pushed it under the app bar once Settings
    // grew a row).
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }
  return DataRig(
    db: database,
    files: fake,
    store: store,
    root: root,
    container: container,
  );
}

/// Writes [content] (String, bytes or JSON-encodable) to a new file.
File fileWith(Object content, {String name = 'in.zip'}) {
  final file = File('${createTestDir().path}/$name');
  if (content is List<int>) {
    file.writeAsBytesSync(content);
  } else if (content is String) {
    file.writeAsStringSync(content);
  } else {
    file.writeAsStringSync(jsonEncode(content));
  }
  return file;
}

/// The valid minimal v5 fixture as a JSON map.
Map<String, dynamic> v5Json() =>
    jsonDecode(File('test/fixtures/export/v5.json').readAsStringSync())
        as Map<String, dynamic>;

/// A real backup ZIP of a database filled by [fill], made on a database of its
/// own in the real-async zone.
Future<File> backupOf(
  WidgetTester t,
  Future<void> Function(AppDatabase db) fill, {
  AppSettings settings = const AppSettings(),
}) async {
  late File file;
  await t.runAsync(() async {
    final other = createTestDb();
    await fill(other);
    final tt = TestTransfer(other)..settings = settings;
    file = await tt.transfer.buildBackup(dir: createTestDir());
  });
  return file;
}

/// The `data.json` text inside the ZIP [zip].
Future<String> dataJsonOf(WidgetTester t, File zip) async {
  late String text;
  await t.runAsync(() async {
    final reader = await ZipReader.open(zip);
    final entry = reader.entries.firstWhere((e) => e.name == 'data.json');
    text = utf8.decode(await reader.read(entry, maxBytes: 50 << 20));
    await reader.close();
  });
  return text;
}

/// The rows of [table] in a decoded `data.json`, typed.
List<Map<String, dynamic>> rowsOf(Map<String, dynamic> json, String table) =>
    (json[table] as List).cast<Map<String, dynamic>>();
