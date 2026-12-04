import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/core/platform/file_transfer.dart';

/// A [FileTransfer] that records calls and returns scripted results.
class FakeFileTransfer implements FileTransfer {
  /// Files passed to [share].
  final List<File> shared = [];

  /// Texts passed to [share] (null when none), parallel to [shared].
  final List<String?> sharedTexts = [];

  /// File names passed to [saveAs].
  final List<String> saved = [];

  /// What [saveAs] returns (false = cancelled).
  bool saveResult = true;

  /// What [openFile] returns.
  File? pick;

  /// Set to make [share], [saveAs] and [openFile] throw.
  Exception? deliverError;

  @override
  Future<void> share(
    File file, {
    required String mimeType,
    String? text,
  }) async {
    final error = deliverError;
    if (error != null) throw error;
    shared.add(file);
    sharedTexts.add(text);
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

  /// Images passed to [saveImageToGallery], in order.
  final List<({Uint8List bytes, String fileName, String album})> gallery = [];

  /// What [saveImageToGallery] returns.
  GallerySaveStatus galleryResult = GallerySaveStatus.saved;

  @override
  Future<GallerySaveStatus> saveImageToGallery(
    Uint8List bytes, {
    required String fileName,
    required String album,
  }) async {
    final error = deliverError;
    if (error != null) throw error;
    gallery.add((bytes: bytes, fileName: fileName, album: album));
    return galleryResult;
  }

  @override
  Future<File?> openFile() async {
    final error = deliverError;
    if (error != null) throw error;
    return pick;
  }

  /// What [chooseBackupLocation] returns (null = cancelled).
  BackupLocation? chosen;

  /// The backup [chooseBackupLocation] finds in [chosen] (null = none).
  FolderBackup? found;

  /// The bytes [readBackup] copies.
  List<int> backupBytes = const [];

  /// Thrown by [readBackup] when set.
  Object? readError;

  /// Locations passed to [readBackup], in order.
  final List<BackupLocation> reads = [];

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

  /// Folder names passed to [chooseBackupLocation], in order.
  final List<String> chosenFolders = [];

  @override
  Future<BackupChoice?> chooseBackupLocation({
    required String fileName,
    required String folderName,
  }) async {
    chosenFolders.add(folderName);
    if (rejectChoice) throw const BackupLocationRejected();
    final at = chosen;
    return at == null ? null : (location: at, existing: found);
  }

  @override
  Future<void> readBackup(
    BackupLocation at,
    File to, {
    required String fileName,
    required String folderName,
  }) async {
    reads.add(at);
    if (readError case final e?) throw e;
    to.parent.createSync(recursive: true);
    to.writeAsBytesSync(backupBytes);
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

  /// URLs passed to [openUrl], in order.
  final List<String> openedUrls = [];

  /// What [openUrl] returns (false = no browser).
  bool openUrlResult = true;

  @override
  Future<bool> openUrl(String url) async {
    openedUrls.add(url);
    return openUrlResult;
  }
}
