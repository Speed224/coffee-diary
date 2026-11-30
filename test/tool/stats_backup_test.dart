// Makes the big backup for the statistics device check (m8-stats.md section 7).
//
//   STATS_BACKUP_OUT=/tmp/stats-2500.zip STATS_BACKUP_BREWS=2500 \
//     flutter test test/tool/stats_backup_test.dart
//
// Without STATS_BACKUP_OUT it only checks the generator on a small backup.
// Import the ZIP in Settings > Data on the device (replace mode).
import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/export/zip.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/stats_bulk.dart';
import '../helpers/temp_dir.dart';
import '../helpers/test_db.dart';
import '../helpers/transfer.dart';

Future<File> _build(int brews, {String? to}) async {
  final db = createTestDb();
  // Ends today, so the last 12 weeks and months have data.
  final start = DateTime.now().toUtc().subtract(Duration(hours: brews));
  await seedBulkBrews(db, brews, start: start);
  final built = await TestTransfer(
    db,
    now: DateTime.now,
  ).transfer.buildBackup(dir: createTestDir());
  if (to == null) return built;
  return built.copy(to);
}

void main() {
  final out = Platform.environment['STATS_BACKUP_OUT'];
  final count =
      int.tryParse(Platform.environment['STATS_BACKUP_BREWS'] ?? '') ?? 2500;

  test('a small backup holds the generated brews', () async {
    final file = await _build(60);
    final reader = await ZipReader.open(file);
    final entry = reader.entries.firstWhere((e) => e.name == 'data.json');
    final data = jsonDecode(
      utf8.decode(await reader.read(entry, maxBytes: 50 << 20)),
    ) as Map<String, dynamic>;
    await reader.close();
    expect((data['brews'] as List).length, 60);
    expect((data['ratings'] as List).length, 40);
  });

  test('writes the big backup to STATS_BACKUP_OUT', () async {
    final file = await _build(count, to: out);
    expect(file.lengthSync(), greaterThan(0));
    // ignore: avoid_print
    print('Wrote $count brews to ${file.path}');
  }, skip: out == null ? 'set STATS_BACKUP_OUT to write the backup' : false);
}
