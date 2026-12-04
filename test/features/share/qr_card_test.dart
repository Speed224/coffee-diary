import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:coffee_diary/core/coffee_link/coffee_link.dart';
import 'package:coffee_diary/features/share/ui/qr_card.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zxing2/qrcode.dart';

String _link(int length) =>
    'https://speed224.dev/coffee-diary/c/#1.${List.generate(length, (i) => 'AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_'[(i * 7 + i ~/ 5) % 38]).join()}';

Future<String> _scan(WidgetTester tester, String link, Brightness b) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: QrCard(link: link, brightness: b),
        ),
      ),
    ),
  );
  late ui.Image image;
  late ByteData bytes;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    image = await boundary.toImage(pixelRatio: qrCardPixelRatio);
    bytes = (await image.toByteData())!;
  });
  expect(image.width, qrCardPixels);
  expect(image.height, qrCardPixels);
  // Transparent corners print on white paper.
  final pixels = Int32List(image.width * image.height);
  for (var i = 0; i < pixels.length; i++) {
    final a = bytes.getUint8(i * 4 + 3);
    final r = a == 0 ? 255 : bytes.getUint8(i * 4);
    final g = a == 0 ? 255 : bytes.getUint8(i * 4 + 1);
    final bl = a == 0 ? 255 : bytes.getUint8(i * 4 + 2);
    pixels[i] = 0xFF000000 | (r << 16) | (g << 8) | bl;
  }
  final source = RGBLuminanceSource(image.width, image.height, pixels);
  final bitmap = BinaryBitmap(HybridBinarizer(source));
  return QRCodeReader().decode(bitmap).text;
}

void main() {
  testWidgets('the painted QR card decodes back to the link, light and dark', (
    tester,
  ) async {
    for (final length in [120, 190]) {
      final link = _link(length);
      for (final b in Brightness.values) {
        expect(await _scan(tester, link, b), link, reason: '$length $b');
      }
    }
  });

  testWidgets('a 280-byte link with escapes, commas and stars decodes, light '
      'and dark', (tester) async {
    const head =
        'https://speed224.dev/coffee-diary/c/#1~Caf%C3%A9+Ni%C3%B1o~Tosta~ET~*Gu+ji~';
    final link = (head + List.filled(300, 'a%C3%A9,*+~').join()).substring(
      0,
      maxCoffeeLinkBytes,
    );
    expect(link.length, maxCoffeeLinkBytes);
    for (final b in Brightness.values) {
      expect(await _scan(tester, link, b), link, reason: '$b');
    }
  });

  test('the card is 5 cm at 600 dpi', () {
    expect(qrCardPixels / qrCardDpi * 2.54, closeTo(5.0, 0.01));
    expect(qrCardSize.width * qrCardPixelRatio, qrCardPixels);
  });
}
