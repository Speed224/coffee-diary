import 'dart:io';

import 'package:coffee_diary/core/platform/file_transfer.dart';

/// A [FileTransfer] that records calls and returns scripted results.
class FakeFileTransfer implements FileTransfer {
  /// Files passed to [share].
  final List<File> shared = [];

  /// File names passed to [saveAs].
  final List<String> saved = [];

  /// What [saveAs] returns (false = cancelled).
  bool saveResult = true;

  /// What [openFile] returns.
  File? pick;

  @override
  Future<void> share(File file, {required String mimeType}) async =>
      shared.add(file);

  @override
  Future<bool> saveAs(
    File file, {
    required String fileName,
    required String mimeType,
  }) async {
    saved.add(fileName);
    return saveResult;
  }

  @override
  Future<File?> openFile() async => pick;

  @override
  Future<BackupLocation?> chooseBackupLocation({
    required String fileName,
  }) async => null;

  @override
  Future<({BackupWriteStatus status, BackupLocation? refreshed})> writeBackup(
    BackupLocation at,
    File file,
  ) async => (status: BackupWriteStatus.ok, refreshed: null);

  @override
  Future<void> releaseBackupLocation(BackupLocation at) async {}

  @override
  Future<int?> beginBackgroundWork() async => null;

  @override
  Future<void> endBackgroundWork(int? id) async {}
}
