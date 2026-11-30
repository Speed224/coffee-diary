import 'dart:io';

import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/temp_dir.dart';

void main() {
  final full = BackupState(
    location: const BackupLocation(ref: 'r', label: 'l'),
    auto: true,
    pending: true,
    lastSuccessAt: DateTime.utc(2026, 3, 1, 10),
    lastAttemptAt: DateTime.utc(2026, 3, 1, 11),
    lastError: BackupError.failed,
    running: true,
  );

  test('JSON round trip keeps everything but running', () {
    final back = BackupState.fromJson(full.toJson());
    expect(back.location!.ref, 'r');
    expect(back.location!.label, 'l');
    expect(back.auto, isTrue);
    expect(back.pending, isTrue);
    expect(back.lastSuccessAt!.toUtc(), DateTime.utc(2026, 3, 1, 10));
    expect(back.lastAttemptAt!.toUtc(), DateTime.utc(2026, 3, 1, 11));
    expect(back.lastError, BackupError.failed);
    expect(back.running, isFalse);
    expect(full.toJson().containsKey('running'), isFalse);
  });

  test('fromJson never throws on junk', () {
    final s = BackupState.fromJson({
      'location': 'nope',
      'auto': 'yes',
      'pending': 3,
      'lastSuccessAt': 'x',
      'lastError': 'boom',
    });
    expect(s.location, isNull);
    expect(s.auto, isFalse);
    expect(s.pending, isFalse);
    expect(s.lastSuccessAt, isNull);
    expect(s.lastError, isNull);
  });

  test('copyWith can clear nullable fields', () {
    final s = full.copyWith(location: null, lastError: null);
    expect(s.location, isNull);
    expect(s.lastError, isNull);
    expect(s.auto, isTrue);
    expect(full.copyWith(auto: false).location, isNotNull);
  });

  group('FileBackupStateStore', () {
    test('saves to backup_state.json and loads it back', () async {
      final dir = createTestDir();
      final store = FileBackupStateStore(() async => dir);
      await store.save(full);
      expect(File('${dir.path}/backup_state.json').existsSync(), isTrue);
      expect(File('${dir.path}/backup_state.json.tmp').existsSync(), isFalse);
      expect((await store.load()).location!.ref, 'r');
    });

    test('a missing or corrupt file is the default state', () async {
      final dir = createTestDir();
      final store = FileBackupStateStore(() async => dir);
      expect((await store.load()).location, isNull);
      File('${dir.path}/backup_state.json').writeAsStringSync('{broken');
      expect((await store.load()).pending, isFalse);
    });
  });
}
