import 'dart:typed_data';

import 'package:coffee_diary/core/export/png_density.dart';
import 'package:coffee_diary/core/export/zip.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List chunk(String type, List<int> body) {
  final bytes = ByteData(12 + body.length)..setUint32(0, body.length);
  final out = bytes.buffer.asUint8List()
    ..setRange(4, 8, type.codeUnits)
    ..setRange(8, 8 + body.length, body);
  final crc = Crc32()..add(out.sublist(4, 8 + body.length));
  bytes.setUint32(8 + body.length, crc.value);
  return out;
}

Uint8List png([List<Uint8List> extra = const []]) => Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  ...chunk('IHDR', [0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0]),
  for (final c in extra) ...c,
  ...chunk('IDAT', [1, 2, 3]),
  ...chunk('IEND', []),
]);

/// Chunk types in order, with the body of each.
List<(String, Uint8List)> chunksOf(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final out = <(String, Uint8List)>[];
  for (var at = 8; at < bytes.length;) {
    final length = data.getUint32(at);
    final type = String.fromCharCodes(bytes, at + 4, at + 8);
    final crc = Crc32()..add(bytes.sublist(at + 4, at + 8 + length));
    expect(data.getUint32(at + 8 + length), crc.value, reason: '$type crc');
    out.add((type, bytes.sublist(at + 8, at + 8 + length)));
    at += 12 + length;
  }
  return out;
}

void main() {
  test('pHYs right after IHDR: 23622 px/m on both axes, unit metre', () {
    final out = chunksOf(withPngDensity(png(), dpi: 600));
    expect(out.map((c) => c.$1), ['IHDR', 'pHYs', 'IDAT', 'IEND']);
    final body = ByteData.sublistView(out[1].$2);
    expect(
      (body.getUint32(0), body.getUint32(4), body.getUint8(8)),
      (23622, 23622, 1),
    );
  });

  test('an existing pHYs is replaced, not duplicated', () {
    final old = chunk('pHYs', [0, 0, 11, 19, 0, 0, 11, 19, 1]);
    final out = chunksOf(withPngDensity(png([old]), dpi: 600));
    expect(out.where((c) => c.$1 == 'pHYs'), hasLength(1));
    expect(ByteData.sublistView(out[1].$2).getUint32(0), 23622);
  });

  test('anything but a PNG is refused', () {
    expect(
      () => withPngDensity(Uint8List(40), dpi: 600),
      throwsFormatException,
    );
  });
}
