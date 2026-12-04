import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:coffee_diary/core/coffee_link/coffee_link.dart';
import 'package:coffee_diary/core/ui/qr_code_view.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:coffee_diary/features/share/ui/card_preview_parts.dart';
import 'package:coffee_diary/features/share/ui/qr_card.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';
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

  test('the logo knockout is a rounded square', () {
    const n = 57;
    final k = QrCodeView.knockoutModules(n);
    final first = (n - k) ~/ 2;
    final last = first + k - 1;
    // The corner module sits outside the curve and stays; the middle of every
    // side and the centre are inside.
    expect(QrCodeView.insideKnockout(n, first, first), isFalse);
    expect(QrCodeView.insideKnockout(n, last, last), isFalse);
    expect(QrCodeView.insideKnockout(n, first, first + k ~/ 2), isTrue);
    expect(QrCodeView.insideKnockout(n, first + k ~/ 2, last), isTrue);
    expect(
      QrCodeView.insideKnockout(n, first + k ~/ 2, first + k ~/ 2),
      isTrue,
    );
    expect(QrCodeView.insideKnockout(n, first - 1, first + k ~/ 2), isFalse);
  });

  testWidgets('a dark corner module outside the curve is painted, the knockout '
      'centre is paper', (tester) async {
    // Find data whose symbol is dark at the knockout corner.
    late String data;
    late QrImage image;
    for (var i = 0; ; i++) {
      data = 'https://speed224.dev/coffee-diary/c/#1.corner$i${'x' * 60}';
      image = QrImage(
        QrCode(
          payload: QrPayload.fromString(data),
          errorCorrectLevel: QrErrorCorrectLevel.high,
        ),
      );
      final k = QrCodeView.knockoutModules(image.moduleCount);
      final f = (image.moduleCount - k) ~/ 2;
      if (image.isDark(f, f)) break;
    }
    final n = image.moduleCount;
    final k = QrCodeView.knockoutModules(n);
    final first = (n - k) ~/ 2;
    const side = 600.0;
    final key = GlobalKey();
    const ink = Color(0xFF000000);
    const paper = Color(0xFFFFFFFF);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: side,
              height: side,
              child: QrCodeView(data: data, ink: ink, paper: paper),
            ),
          ),
        ),
      ),
    );
    late ByteData bytes;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      bytes = (await image.toByteData())!;
    });
    final module = side / (n + 2 * QrCodeView.quietZone);
    int red(double mx, double my) {
      final x = ((QrCodeView.quietZone + mx) * module).floor();
      final y = ((QrCodeView.quietZone + my) * module).floor();
      return bytes.getUint8((y * side.toInt() + x) * 4);
    }

    // Just inside the corner module's own corner pixel: still on the module
    // but outside the curve, so it stays ink.
    expect(red(first + 0.1, first + 0.1), 0);
    // The centre of the knockout is paper (the mark is drawn at its middle,
    // so look at a point between the centre and an edge, off the mark).
    expect(red(first + 0.5, first + k / 2), 255);
  });

  testWidgets('CardFrame follows the card shape: outline, shadow and no '
      'square corner', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.of(Brightness.dark),
        home: CardFrame(
          boundary: GlobalKey(),
          child: const SizedBox(width: 100, height: 100),
        ),
      ),
    );
    final material = tester.widget<Material>(
      find.descendant(
        of: find.byType(CardFrame),
        matching: find.byType(Material),
      ),
    );
    final cardShape = AppTheme.of(Brightness.dark).cardTheme.shape!;
    final expected = (cardShape as RoundedRectangleBorder).borderRadius;
    expect((material.shape! as RoundedRectangleBorder).borderRadius, expected);
    expect(material.color, Colors.transparent);
    final outline = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(CardFrame),
        matching: find.byType(DecoratedBox),
      ),
    );
    final deco = outline.decoration as ShapeDecoration;
    final border = deco.shape as RoundedRectangleBorder;
    expect(border.borderRadius, expected);
    expect(border.side.width, greaterThan(0));
  });

  test('the card is 5 cm at 600 dpi', () {
    expect(qrCardPixels / qrCardDpi * 2.54, closeTo(5.0, 0.01));
    expect(qrCardSize.width * qrCardPixelRatio, qrCardPixels);
  });
}
