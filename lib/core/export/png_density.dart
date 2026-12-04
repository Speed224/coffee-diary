import 'dart:typed_data';

import 'zip.dart';

const List<int> _signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

/// [png] with a `pHYs` chunk of [dpi] dots per inch right after `IHDR` (unit:
/// metre, `round(dpi / 0.0254)` pixels per metre on both axes); an existing
/// `pHYs` is replaced. Printing at the native size then gives the physical
/// size (1181 px at 600 dpi = 5 cm). Throws [FormatException] when [png] is
/// not a PNG.
Uint8List withPngDensity(Uint8List png, {required int dpi}) {
  if (png.length < 33 ||
      [for (var i = 0; i < 8; i++) png[i]].toString() !=
          _signature.toString()) {
    throw const FormatException('not a PNG');
  }
  final data = ByteData.sublistView(png);
  final ihdrEnd = 8 + 12 + data.getUint32(8);
  if (ihdrEnd > png.length || String.fromCharCodes(png, 12, 16) != 'IHDR') {
    throw const FormatException('PNG without IHDR');
  }
  final out = BytesBuilder(copy: false)
    ..add(Uint8List.sublistView(png, 0, ihdrEnd))
    ..add(_physChunk(dpi));
  var at = ihdrEnd;
  while (at + 12 <= png.length) {
    final end = at + 12 + data.getUint32(at);
    if (end > png.length) throw const FormatException('truncated PNG');
    if (String.fromCharCodes(png, at + 4, at + 8) != 'pHYs') {
      out.add(Uint8List.sublistView(png, at, end));
    }
    at = end;
  }
  return out.takeBytes();
}

Uint8List _physChunk(int dpi) {
  final perMetre = (dpi / 0.0254).round();
  final chunk = ByteData(21)
    ..setUint32(0, 9)
    ..setUint8(4, 0x70) // p
    ..setUint8(5, 0x48) // H
    ..setUint8(6, 0x59) // Y
    ..setUint8(7, 0x73) // s
    ..setUint32(8, perMetre)
    ..setUint32(12, perMetre)
    ..setUint8(16, 1); // unit: metre
  final bytes = chunk.buffer.asUint8List();
  final crc = Crc32()..add(Uint8List.sublistView(bytes, 4, 17));
  chunk.setUint32(17, crc.value);
  return bytes;
}
