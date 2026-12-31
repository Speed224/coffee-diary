import 'dart:io';
import 'dart:isolate';

import '../export/zip.dart';

/// The files that make up a diary, relative to the documents directory: the
/// database (named by `AppDatabase.open`) with its journals, and the photos.
const List<String> diaryFileNames = [
  'coffee_diary.sqlite',
  'coffee_diary.sqlite-wal',
  'coffee_diary.sqlite-shm',
  'coffee_diary.sqlite-journal',
  'photos',
];

/// Folder of the app-support directory that holds the diaries set aside.
const String setAsideFolder = 'set_aside';

/// Written in a set-aside folder before the first file moves and deleted once
/// the new diary works: while it is there the move must be undone.
const String movingMarker = 'moving.json';

/// A diary that would not open, kept after the app started a new one
/// (ADR-0064).
class SetAsideDiary {
  /// The diary in [dir], set aside at [at].
  const SetAsideDiary(this.dir, this.at);

  /// Its folder: the same files as in the documents directory.
  final Directory dir;

  /// When it was set aside (local time).
  final DateTime at;

  /// Deletes it for good.
  Future<void> delete() => dir.delete(recursive: true);
}

/// The diaries set aside under [support], newest first. A move still marked
/// as unfinished is not listed.
Future<List<SetAsideDiary>> listSetAside(Directory support) async {
  final root = Directory('${support.path}/$setAsideFolder');
  if (!root.existsSync()) return const [];
  final found = <SetAsideDiary>[];
  for (final dir in root.listSync().whereType<Directory>()) {
    final ms = int.tryParse(dir.path.split(Platform.pathSeparator).last);
    if (ms == null || File('${dir.path}/$movingMarker').existsSync()) continue;
    if (!diaryFileNames.any((n) => existsAt('${dir.path}/$n'))) continue;
    found.add(SetAsideDiary(dir, DateTime.fromMillisecondsSinceEpoch(ms)));
  }
  return found..sort((a, b) => b.at.compareTo(a.at));
}

/// Whether a file or folder is at [path].
bool existsAt(String path) =>
    FileSystemEntity.typeSync(path, followLinks: false) !=
    FileSystemEntityType.notFound;

/// Zips the diary files of [from] as they are into [target], which a failure
/// does not leave behind.
Future<File> packDiary(Directory from, File target) async {
  final fromPath = from.path;
  final path = target.path;
  try {
    await Isolate.run(() => _pack(fromPath, path));
  } on Object {
    if (target.existsSync()) await target.delete();
    rethrow;
  }
  return target;
}

Future<void> _pack(String from, String target) async {
  final zip = await ZipWriter.create(File(target));
  for (final name in diaryFileNames) {
    final path = '$from/$name';
    if (FileSystemEntity.isFileSync(path)) {
      await zip.addFile(name, File(path));
    } else if (FileSystemEntity.isDirectorySync(path)) {
      final files = Directory(path).listSync(followLinks: false);
      for (final file in files.whereType<File>()) {
        final entry = '$name/${file.uri.pathSegments.last}';
        await zip.addFile(entry, file, deflate: false);
      }
    }
  }
  await zip.close();
}
