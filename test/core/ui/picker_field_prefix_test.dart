import 'package:coffee_diary/core/stock/label_color.dart';
import 'package:coffee_diary/core/ui/label_swatch_dot.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final direction in TextDirection.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('prefix dot stays 24 dp inside the field '
          '(${direction.name}, x$scale)', (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.of(Brightness.dark),
            builder: (context, child) => Directionality(
              textDirection: direction,
              child: MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
            ),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: PickerField(
                  label: 'Label colour',
                  value: 'Paper',
                  onTap: () {},
                  prefix: const LabelSwatchDot(color: LabelColor.paper),
                ),
              ),
            ),
          ),
        );
        final field = tester.getRect(find.byType(InputDecorator));
        final dot = tester.getRect(find.byType(LabelSwatchDot));
        expect(dot.size, const Size(24, 24));
        expect(dot.left, greaterThanOrEqualTo(field.left + 8));
        expect(dot.top, greaterThanOrEqualTo(field.top + 8));
        expect(dot.bottom, lessThanOrEqualTo(field.bottom - 8));
        expect(dot.right, lessThanOrEqualTo(field.right - 8));
        // On the start side: left in LTR, right in RTL.
        final start = direction == TextDirection.ltr
            ? dot.left - field.left
            : field.right - dot.right;
        expect(start, lessThan(48));
      });
    }
  }
}
