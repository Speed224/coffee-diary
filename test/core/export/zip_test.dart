import 'dart:io';
import 'dart:math';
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

  int lastIndexOfSignature(File file, int signature) {
    final data = ByteData.sublistView(file.readAsBytesSync());
    for (var i = data.lengthInBytes - 4; i >= 0; i--) {
      if (data.getUint32(i, Endian.little) == signature) return i;
    }
    throw StateError('signature not found');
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

  test('addFile streams a file and extract writes it back', () async {
    final source = File('${dir.path}/source.bin')
      ..writeAsBytesSync(List.generate(300000, (i) => i % 251));
    final out = File('${dir.path}/file.zip');
    final writer = await ZipWriter.create(out);
    await writer.addFile('photos/a.jpg', source, deflate: false);
    await writer.addFile('data.json', source);
    await writer.close();
    final zip = await ZipReader.open(out);
    final target = File('${dir.path}/extracted.bin');
    await zip.extract(zip.entries.first, target, maxBytes: 1 << 20);
    expect(target.readAsBytesSync(), source.readAsBytesSync());
    await zip.extract(zip.entries.last, target, maxBytes: 1 << 20);
    expect(target.readAsBytesSync(), source.readAsBytesSync());
    await zip.close();
  });

  test('reads an archive made by the zip CLI (and sees __MACOSX)', () async {
    final zip = await ZipReader.open(File('test/fixtures/export/cli.zip'));
    expect(
      zip.entries.map((e) => e.name),
      containsAll(['data.json', '__MACOSX/._data.json']),
    );
    final json = await zip.read(
      zip.entries.firstWhere((e) => e.name == 'data.json'),
      maxBytes: 1 << 20,
    );
    expect(String.fromCharCodes(json), contains('"coffee-diary"'));
    await zip.close();
  });

  test('our archive passes unzip -t', () async {
    final unzip = await Process.run('which', ['unzip']);
    if (unzip.exitCode != 0) {
      markTestSkipped('unzip is not on the PATH');
      return;
    }
    final file = await build({
      'data.json': text,
      'raw.bin': Uint8List(1000),
      'caffè.txt': [1],
    });
    final result = await Process.run('unzip', ['-t', file.path]);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(result.stdout, contains('No errors detected'));
  });

  test('a non-ASCII name without the UTF-8 flag keeps its raw length', () async {
    final file = await build({'caffè.txt': text});
    final bytes = file.readAsBytesSync();
    final data = ByteData.sublistView(bytes);
    // Clear bit 11 in the local (0x04034b50) and central (0x02014b50) headers.
    for (var i = 0; i + 4 <= bytes.length; i++) {
      final sig = data.getUint32(i, Endian.little);
      if (sig == 0x04034b50) {
        data.setUint16(
          i + 6,
          data.getUint16(i + 6, Endian.little) & ~0x800,
          Endian.little,
        );
      } else if (sig == 0x02014b50) {
        data.setUint16(
          i + 8,
          data.getUint16(i + 8, Endian.little) & ~0x800,
          Endian.little,
        );
      }
    }
    file.writeAsBytesSync(bytes);
    final zip = await ZipReader.open(file);
    expect(zip.entries.single.name, 'caff\u00c3\u00a8.txt');
    final content = await zip.read(zip.entries.single, maxBytes: 1 << 20);
    expect(content, text);
    await zip.close();
  });

  group('refuses', () {
    test('a truncated file', () async {
      final file = await build({'a.txt': text});
      final bytes = file.readAsBytesSync();
      file.writeAsBytesSync(bytes.sublist(0, bytes.length - 10));
      await expectLater(
        ZipReader.open(file),
        throwsA(isA<ZipFormatException>()),
      );
      file.writeAsBytesSync(bytes.sublist(0, 10));
      await expectLater(
        ZipReader.open(file),
        throwsA(isA<ZipFormatException>()),
      );
    });

    test('a bad CRC', () async {
      final file = await build({'a.txt': text}, deflate: false);
      patched(file, (d) => d.setUint8(40, d.getUint8(40) ^ 0xFF));
      await expectLater(
        readAll(file, 'a.txt'),
        throwsA(isA<ZipFormatException>()),
      );
    });

    test('damaged deflate data', () async {
      final file = await build({'a.txt': text});
      patched(file, (d) {
        for (var i = 40; i < 60; i++) {
          d.setUint8(i, 0xFF);
        }
      });
      await expectLater(
        readAll(file, 'a.txt'),
        throwsA(isA<ZipFormatException>()),
      );
    });

    test('an encrypted entry', () async {
      final file = await build({'a.txt': text});
      final at = lastIndexOfSignature(file, 0x02014b50);
      patched(
        file,
        (d) => d.setUint16(
          at + 8,
          d.getUint16(at + 8, Endian.little) | 1,
          Endian.little,
        ),
      );
      await expectLater(
        ZipReader.open(file),
        throwsA(isA<ZipFormatException>()),
      );
    });

    test('a ZIP64 marker', () async {
      final file = await build({'a.txt': text});
      final end = lastIndexOfSignature(file, 0x06054b50);
      patched(file, (d) => d.setUint32(end + 16, 0xFFFFFFFF, Endian.little));
      await expectLater(
        ZipReader.open(file),
        throwsA(isA<ZipFormatException>()),
      );
      final other = await build({'a.txt': text});
      final end2 = lastIndexOfSignature(other, 0x06054b50);
      patched(other, (d) => d.setUint16(end2 + 10, 0xFFFF, Endian.little));
      await expectLater(
        ZipReader.open(other),
        throwsA(isA<ZipFormatException>()),
      );
    });

    test('an unknown method', () async {
      final file = await build({'a.txt': text});
      final at = lastIndexOfSignature(file, 0x02014b50);
      patched(file, (d) => d.setUint16(at + 10, 99, Endian.little));
      await expectLater(
        ZipReader.open(file),
        throwsA(isA<ZipFormatException>()),
      );
    });

    test('entry offsets outside the file', () async {
      final file = await build({'a.txt': text});
      final at = lastIndexOfSignature(file, 0x02014b50);
      patched(file, (d) => d.setUint32(at + 42, 5000000, Endian.little));
      await expectLater(
        ZipReader.open(file),
        throwsA(isA<ZipFormatException>()),
      );
    });

    test('duplicate names', () async {
      final file = await build({
        'a.txt': [1],
      });
      final zip = await ZipWriter.create(File('${dir.path}/dup.zip'));
      await zip.addBytes('a.txt', [1]);
      await zip.addBytes('a.txt', [2]);
      await zip.close();
      expect(file.existsSync(), isTrue);
      await expectLater(
        ZipReader.open(File('${dir.path}/dup.zip')),
        throwsA(isA<ZipFormatException>()),
      );
    });

    test('too many entries', () async {
      final file = await build({
        'a': [1],
        'b': [2],
        'c': [3],
      });
      await expectLater(
        ZipReader.open(file, maxEntries: 2),
        throwsA(isA<ZipLimitException>()),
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

    test('inflation stops as soon as maxBytes is exceeded', () async {
      final file = await build({'zeros.bin': Uint8List(5 << 20)});
      // Lie in the central directory: declare a tiny size.
      final at = lastIndexOfSignature(file, 0x02014b50);
      patched(file, (d) => d.setUint32(at + 24, 100, Endian.little));
      final zip = await ZipReader.open(file);
      final watch = Stopwatch()..start();
      await expectLater(
        zip.read(zip.entries.single, maxBytes: 1 << 20),
        throwsA(isA<ZipFormatException>()),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      await zip.close();
    });

    test('extract deletes the partial target when it fails', () async {
      final file = await build({'zeros.bin': Uint8List(1 << 20)});
      final zip = await ZipReader.open(file);
      final target = File('${dir.path}/out.bin');
      await expectLater(
        zip.extract(zip.entries.single, target, maxBytes: 10),
        throwsA(isA<ZipLimitException>()),
      );
      expect(target.existsSync(), isFalse);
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

  test('crc32 of a known string', () {
    expect(Crc32.of('123456789'.codeUnits), 0xCBF43926);
    final rnd = Random(1);
    final bytes = List.generate(1000, (_) => rnd.nextInt(256));
    final crc = Crc32()
      ..add(bytes.sublist(0, 300))
      ..add(bytes.sublist(300));
    expect(crc.value, Crc32.of(bytes));
  });
}
