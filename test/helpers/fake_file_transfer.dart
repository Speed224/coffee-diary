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

  /// Set to make [share], [saveAs] and [openFile] throw.
  Exception? deliverError;

  @override
  Future<void> share(File file, {required String mimeType}) async {
    final error = deliverError;
    if (error != null) throw error;
    shared.add(file);
  }

  @override
  Future<bool> saveAs(
    File file, {
    required String fileName,
    required String mimeType,
  }) async {
    final error = deliverError;
    if (error != null) throw error;
    saved.add(fileName);
    return saveResult;
  }

  @override
  Future<File?> openFile() async {
    final error = deliverError;
    if (error != null) throw error;
    return pick;
  }

  /// What [chooseBackupLocation] returns (null = cancelled).
  BackupLocation? chosen;

  /// Set to make [chooseBackupLocation] throw [BackupLocationRejected].
  bool rejectChoice = false;

  /// Scripted [writeBackup] results, consumed in order; `ok` once empty.
  final List<({BackupWriteStatus status, BackupLocation? refreshed})>
  writeResults = [];

  /// Set to make [writeBackup] throw.
  Object? writeError;

  /// When set, [writeBackup] waits for it (a backup that is still running).
  Future<void>? writeGate;

  /// Locations passed to [writeBackup], in order.
  final List<BackupLocation> writes = [];

  /// Sizes of the files passed to [writeBackup], in order.
  final List<int> writtenBytes = [];

  /// Locations passed to [releaseBackupLocation].
  final List<BackupLocation> released = [];

  /// Background-work calls: `begin`, `end:<id>`.
  final List<String> background = [];

  /// What [backupTargets] returns.
  Set<BackupTarget> targets = {BackupTarget.folder};

  /// Targets passed to [chooseBackupLocation], in order.
  final List<BackupTarget> chosenTargets = [];

  /// Folder names passed to [chooseBackupLocation], in order.
  final List<String> chosenFolders = [];

  @override
  Future<Set<BackupTarget>> backupTargets() async => targets;

  @override
  Future<BackupLocation?> chooseBackupLocation({
    required String fileName,
    required String folderName,
    BackupTarget target = BackupTarget.folder,
  }) async {
    chosenTargets.add(target);
    chosenFolders.add(folderName);
    if (rejectChoice) throw const BackupLocationRejected();
    return chosen;
  }

  @override
  Future<({BackupWriteStatus status, BackupLocation? refreshed})> writeBackup(
    BackupLocation at,
    File file,
  ) async {
    writes.add(at);
    writtenBytes.add(file.lengthSync());
    await writeGate;
    final error = writeError;
    if (error != null) throw error;
    return writeResults.isEmpty
        ? (status: BackupWriteStatus.ok, refreshed: null)
        : writeResults.removeAt(0);
  }

  @override
  Future<void> releaseBackupLocation(BackupLocation at) async =>
      released.add(at);

  @override
  Future<int?> beginBackgroundWork() async {
    background.add('begin');
    return 7;
  }

  @override
  Future<void> endBackgroundWork(int? id) async => background.add('end:$id');
}
