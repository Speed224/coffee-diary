import 'package:coffee_diary/core/ui/fit_text_height.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<FitTextHeightState> _pump(WidgetTester tester, int lines) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Material(
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 200,
            height: 200,
            child: FitTextHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (var i = 0; i < lines; i++) const Text('Line')],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.state<FitTextHeightState>(find.byType(FitTextHeight));
}

void main() {
  testWidgets('short child keeps text scale 1', (tester) async {
    final state = await _pump(tester, 3);
    expect(state.textScale, 1);
    expect(state.scaledDown, isFalse);
  });

  testWidgets('tall child shrinks its text and keeps the full width', (
    tester,
  ) async {
    final state = await _pump(tester, 11);
    expect(state.textScale, lessThan(1));
    expect(state.textScale, greaterThanOrEqualTo(0.7));
    expect(state.scaledDown, isFalse);
    expect(tester.getSize(find.byType(Column)).width, 200);
    expect(tester.getSize(find.byType(Column)).height, lessThanOrEqualTo(200));
  });

  testWidgets('absurdly tall child falls back to scaling', (tester) async {
    final state = await _pump(tester, 40);
    expect(state.scaledDown, isTrue);
  });
}
