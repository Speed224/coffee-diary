import 'dart:io';

import '../platform/file_transfer.dart';

/// Where an export goes.
enum ExportDestination {
  /// The system share sheet.
  share,

  /// The system "save as" picker.
  saveAs,
}

/// Prepares and hands over export files. Needs no database, so the recovery
/// screen can use it (ADR-0064).
class ExportFiles {
  /// Creates it; [tempDir] comes from `path_provider`.
  const ExportFiles(this._files, this._tempDir);

  final FileTransfer _files;
  final Future<Directory> Function() _tempDir;

  /// Empties `<temp>/exports/` and returns `<temp>/exports/<fileName>` (not
  /// created). The only code that prepares that directory: the share target
  /// may still read the previous file until the next export starts.
  Future<File> newFile(String fileName) async {
    final dir = Directory('${(await _tempDir()).path}/exports');
    if (dir.existsSync()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    return File('${dir.path}/$fileName');
  }

  /// Shares or saves [file]; true when shared, or when saved (false = the
  /// user cancelled). [text] travels with a share only (a coffee import
  /// link); a save ignores it.
  Future<bool> deliver(
    File file,
    ExportDestination to,
    String mimeType, {
    String? text,
  }) async {
    switch (to) {
      case ExportDestination.share:
        await _files.share(file, mimeType: mimeType, text: text);
        return true;
      case ExportDestination.saveAs:
        return _files.saveAs(
          file,
          fileName: file.uri.pathSegments.last,
          mimeType: mimeType,
        );
    }
  }
}
