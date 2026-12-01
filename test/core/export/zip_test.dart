import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/export/zip.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/temp_dir.dart';

void main() {
  late Directory dir;
  setUp(() => dir = createTestDir());

  Future<File> build(
    Map<String, List<int>> entries, {
    bool deflate = true,
  }) async {
    final file = File('${dir.path}/test.zip');
    final zip = await ZipWriter.create(file);
    for (final e in entries.entries) {
      await zip.addBytes(e.key, e.value, deflate: deflate);
    }
    await zip.close();
    return file;
  }

  Future<Uint8List> readAll(File file, String name, {int max = 1 << 30}) async {
    final zip = await ZipReader.open(file);
    try {
      return await zip.read(
        zip.entries.firstWhere((e) => e.name == name),
        maxBytes: max,
      );
    } finally {
      await zip.close();
    }
  }

  Uint8List patched(File file, void Function(ByteData data) edit) {
    final bytes = file.readAsBytesSync();
    edit(ByteData.sublistView(bytes));
    file.writeAsBytesSync(bytes);
    return bytes;
  }

  final text = Uint8List.fromList(List.generate(5000, (i) => 65 + i % 26));

  for (final deflate in [true, false]) {
    test('round trip, ${deflate ? 'deflated' : 'stored'}', () async {
      final big = Uint8List.fromList(
        List.generate(5 << 20, (i) => (i * 31 + i ~/ 7) & 0xFF),
      );
      final file = await build({
        'data.json': text,
        'empty.txt': const [],
        'big.bin': big,
        'caffè/tè ☕.txt': [1, 2, 3],
      }, deflate: deflate);
      final zip = await ZipReader.open(file);
      expect(zip.entries.map((e) => e.name), [
        'data.json',
        'empty.txt',
        'big.bin',
        'caffè/tè ☕.txt',
      ]);
      final byName = {for (final e in zip.entries) e.name: e};
      expect(byName['empty.txt']!.size, 0);
      expect(byName['big.bin']!.size, big.length);
      await zip.close();
      expect(await readAll(file, 'data.json'), text);
      expect(await readAll(file, 'empty.txt'), isEmpty);
      expect(await readAll(file, 'big.bin'), big);
      expect(await readAll(file, 'caffè/tè ☕.txt'), [1, 2, 3]);
    });
  }

  group('refuses', () {
    test('a bad CRC', () async {
      final file = await build({'a.txt': text}, deflate: false);
      patched(file, (d) => d.setUint8(40, d.getUint8(40) ^ 0xFF));
      await expectLater(
        readAll(file, 'a.txt'),
        throwsA(isA<ZipFormatException>()),
      );
    });
  });

  group('limits', () {
    test('a declared size over maxBytes is refused before inflating', () async {
      final file = await build({'zeros.bin': Uint8List(5 << 20)});
      final zip = await ZipReader.open(file);
      final entry = zip.entries.single;
      expect(entry.compressedSize, lessThan(100 << 10));
      await expectLater(
        zip.read(entry, maxBytes: 1000),
        throwsA(isA<ZipLimitException>()),
      );
      await zip.close();
    });
  });

  test('entry names are matched by a whitelist, never used as paths', () {
    for (final name in [
      '../x',
      '/abs',
      'photos/../x',
      'photos/a/b.jpg',
      'photos/a.exe',
      'photos/.jpg',
      '__MACOSX/._data.json',
      'data.json/',
      'DATA.JSON',
    ]) {
      expect(isBackupEntryName(name), isFalse, reason: name);
    }
    for (final name in [
      'data.json',
      'photos/3f2a-ab_1.jpg',
      'photos/x.jpeg',
      'photos/${'a' * 64}.png',
    ]) {
      expect(isBackupEntryName(name), isTrue, reason: name);
    }
    expect(isBackupEntryName('photos/${'a' * 65}.png'), isFalse);
  });
}
