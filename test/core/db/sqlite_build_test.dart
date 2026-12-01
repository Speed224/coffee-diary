import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';

/// The sqlite3 build hook compiles `third_party/sqlite/sqlite3.c` (pubspec
/// `hooks.user_defines`) instead of downloading a prebuilt library.
void main() {
  const vendoredSource = 'third_party/sqlite/sqlite3.c';

  String vendoredDefine(String name) {
    final header = File('third_party/sqlite/sqlite3.h').readAsStringSync();
    final match = RegExp('#define $name\\s+"([^"]+)"').firstMatch(header);
    expect(match, isNotNull, reason: '$name not found in sqlite3.h');
    return match!.group(1)!;
  }

  test('pubspec points the sqlite3 hook at the vendored amalgamation', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('source: source'));
    expect(pubspec, contains('path: $vendoredSource'));
    expect(File(vendoredSource).existsSync(), isTrue);
  });

  test('the runtime SQLite matches the vendored header', () async {
    final db = createTestDb();
    final row = await db
        .customSelect('SELECT sqlite_version() AS v, sqlite_source_id() AS s')
        .getSingle();
    expect(row.read<String>('v'), vendoredDefine('SQLITE_VERSION'));
    expect(row.read<String>('s'), vendoredDefine('SQLITE_SOURCE_ID'));
  });

  test('the build keeps the default compile-time options', () async {
    final db = createTestDb();
    final rows = await db.customSelect('PRAGMA compile_options').get();
    final options = rows.map((r) => r.data.values.single as String).toSet();
    expect(
      options,
      containsAll(<String>[
        'ENABLE_FTS5',
        'ENABLE_MATH_FUNCTIONS',
        'OMIT_DEPRECATED',
        'TEMP_STORE=2',
      ]),
    );
  });
}
