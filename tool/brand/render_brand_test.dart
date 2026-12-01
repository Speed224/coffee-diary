// Run on demand: `flutter test tool/brand` (ADR-0031). Not part of CI.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:coffee_diary/core/ui/coffee_mark.dart';
import 'package:flutter_test/flutter_test.dart';

import 'brand_targets.dart';
import 'png_writer.dart';

void main() {
  testWidgets('renders every brand asset', (tester) async {
    await tester.runAsync(() async {
      for (final t in brandTargets) {
        final recorder = ui.PictureRecorder();
        final size = ui.Size(t.width.toDouble(), t.height.toDouble());
        paintCoffeeMark(ui.Canvas(recorder), size, t.colors, fill: t.kind.fill);
        final image = await recorder.endRecording().toImage(t.width, t.height);
        final data = await image.toByteData(
          format: ui.ImageByteFormat.rawStraightRgba,
        );
        image.dispose();
        final png = encodePng(
          data!.buffer.asUint8List(),
          t.width,
          t.height,
          alpha: t.alpha,
        );
        File(t.path)
          ..createSync(recursive: true)
          ..writeAsBytesSync(png);
        // ignore: avoid_print
        print('${t.path.padRight(86)} ${t.width}x${t.height} ${png.length} B');
      }
    });
  });
}
