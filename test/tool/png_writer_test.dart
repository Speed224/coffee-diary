import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import '../../tool/brand/png_writer.dart';

Future<List<int>> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData();
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('encodePng writes RGBA (type 6) and opaque RGB (type 2)', (
    tester,
  ) async {
    // 3 x 2: red, green, blue / white, half-transparent black, transparent.
    final rgba = Uint8List.fromList([
      255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, //
      255, 255, 255, 255, 0, 0, 0, 128, 0, 0, 0, 0,
    ]);
    final withAlpha = encodePng(rgba, 3, 2);
    final flat = encodePng(rgba, 3, 2, alpha: false);
    expect(withAlpha[25], 6); // IHDR color type
    expect(flat[25], 2);

    await tester.runAsync(() async {
      expect(await _decode(withAlpha), rgba);
      // Without alpha the pixels are composited on white.
      expect(await _decode(flat), [
        255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, //
        255, 255, 255, 255, 127, 127, 127, 255, 255, 255, 255, 255,
      ]);
    });
  });
}
