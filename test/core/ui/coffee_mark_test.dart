import 'dart:ui' as ui;

import 'package:coffee_diary/core/ui/coffee_mark.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, ThemeData theme, Widget mark) =>
    tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(body: Center(child: mark)),
      ),
    );

void main() {
  testWidgets('exposes the label only when given', (tester) async {
    await _pump(tester, AppTheme.light(), const CoffeeMark());
    expect(find.bySemanticsLabel('Coffee Diary'), findsNothing);
    await _pump(
      tester,
      AppTheme.light(),
      const CoffeeMark(semanticLabel: 'Coffee Diary'),
    );
    expect(find.bySemanticsLabel('Coffee Diary'), findsOneWidget);
  });

  testWidgets('paints at icon sizes, centred, inside the safe zone', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final size in [16.0, 108.0, 1024.0]) {
        final recorder = ui.PictureRecorder();
        paintCoffeeMark(
          ui.Canvas(recorder),
          ui.Size.square(size),
          CoffeeMarkColors.brandLight.withoutPaper(),
          fill: 0.61,
        );
        final px = size.round();
        final image = await recorder.endRecording().toImage(px, px);
        final data = (await image.toByteData())!;
        int alphaAt(double fx, double fy) =>
            data.getUint8(((fy * px).floor() * px + (fx * px).floor()) * 4 + 3);
        expect(alphaAt(0.6, 0.55), greaterThan(0)); // cup body
        expect(alphaAt(0.02, 0.02), 0); // transparent corner
        expect(alphaAt(0.5, 0.05), 0); // outside the safe zone
        image.dispose();
      }
    });
  });
}
