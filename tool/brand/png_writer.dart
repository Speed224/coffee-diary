import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/core/export/zip.dart';

/// Encodes straight-alpha [rgba] pixels as an 8-bit PNG.
///
/// With [alpha] false the file is RGB (color type 2): pixels are composited on
/// [background] (0xRRGGBB) and no alpha channel is written, as the App Store
/// requires for the 1024 px icon.
Uint8List encodePng(
  Uint8List rgba,
  int width,
  int height, {
  bool alpha = true,
  int background = 0xFFFFFF,
}) {
  final channels = alpha ? 4 : 3;
  final raw = BytesBuilder();
  for (var y = 0; y < height; y++) {
    raw.addByte(0); // filter: none
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      if (alpha) {
        raw.add(rgba.sublist(i, i + 4));
      } else {
        final a = rgba[i + 3];
        for (var c = 0; c < 3; c++) {
          final bg = (background >> (16 - 8 * c)) & 0xFF;
          raw.addByte(((rgba[i + c] * a + bg * (255 - a)) / 255).round());
        }
      }
    }
  }
  assert(raw.length == height * (1 + width * channels));
  final out = BytesBuilder()..add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    out
      ..add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List())
      ..add(body)
      ..add(
        (ByteData(
          4,
        )..setUint32(0, (Crc32()..add(body)).value)).buffer.asUint8List(),
      );
  }

  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8)
    ..setUint8(9, alpha ? 6 : 2);
  chunk('IHDR', header.buffer.asUint8List());
  chunk('IDAT', ZLibEncoder(level: 9).convert(raw.toBytes()));
  chunk('IEND', const []);
  return out.toBytes();
}
