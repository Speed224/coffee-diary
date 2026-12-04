import 'dart:io';

import 'package:coffee_diary/core/backup/drive_backup.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';

/// A [DriveBackup] with scripted results that records its calls, for widget
/// and service tests that must not open a socket (override
/// `driveBackupProvider`). For wire-level behaviour use `FakeDriveServer`.
class FakeDriveBackup implements DriveBackup {
  // Tuning of the real client; unused by the fake.
  @override
  Duration get timeout => const Duration(seconds: 5);

  @override
  Duration get minUploadTime => const Duration(seconds: 5);

  @override
  int get uploadBytesPerSecond => 32 * 1024;

  /// What [isAvailable] returns.
  bool available = true;

  /// What [choose] returns (null: the user cancelled).
  DriveChoice? choice;

  /// Thrown by [choose] when set (e.g. a `GoogleAuthException`).
  Object? chooseError;

  /// What [versions] returns, newest first.
  List<DriveBackupVersion> versionList = [];

  /// Thrown by [versions] when set (e.g. `DriveFailure(offline)`).
  Object? versionsError;

  /// The bytes [download] writes, unless [bytesFor] has the version.
  List<int> downloadBytes = const [];

  /// Per-version bytes, keyed by `revisionId ?? fileId`.
  final Map<String, List<int>> bytesFor = {};

  /// Thrown by [download] when set.
  Object? downloadError;

  /// Thrown by [keepPrevious] when set (a failed copy).
  Object? keepPreviousError;

  /// Results of [write], in order; `ok` once empty.
  final List<({BackupWriteStatus status, BackupLocation? refreshed})>
  writeResults = [];

  /// Every call in order: `choose`, `write`, `versions`, `download:<kind>`,
  /// `keepPrevious`, `release`.
  final List<String> calls = [];

  /// The bytes of each file passed to [write], in order.
  final List<List<int>> written = [];

  /// The versions passed to [download], in order.
  final List<DriveBackupVersion> downloaded = [];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<DriveChoice?> choose({
    required String folderName,
    required String fileName,
  }) async {
    calls.add('choose');
    if (chooseError case final e?) throw e;
    return choice;
  }

  @override
  Future<({BackupWriteStatus status, BackupLocation? refreshed})> write(
    BackupLocation at,
    File file, {
    required String folderName,
    required String fileName,
  }) async {
    calls.add('write');
    written.add(file.readAsBytesSync());
    return writeResults.isEmpty
        ? (status: BackupWriteStatus.ok, refreshed: null)
        : writeResults.removeAt(0);
  }

  @override
  Future<List<DriveBackupVersion>> versions(
    BackupLocation at, {
    required String fileName,
    required String previousName,
  }) async {
    calls.add('versions');
    if (versionsError case final e?) throw e;
    return List.of(versionList);
  }

  @override
  Future<void> download(
    BackupLocation at,
    DriveBackupVersion v,
    File to,
  ) async {
    calls.add('download:${v.kind.name}');
    downloaded.add(v);
    if (downloadError case final e?) throw e;
    to.parent.createSync(recursive: true);
    to.writeAsBytesSync(bytesFor[v.revisionId ?? v.fileId] ?? downloadBytes);
  }

  @override
  Future<void> keepPrevious(
    BackupLocation at, {
    required String fileName,
    required String previousName,
  }) async {
    calls.add('keepPrevious');
    if (keepPreviousError case final e?) throw e;
  }

  @override
  Future<void> release(BackupLocation at) async => calls.add('release');
}
