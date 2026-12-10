import 'package:coffee_diary/features/stock/ui/widgets/stock_view_sheets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/pump_app.dart';

void main() {
  testWidgets('a Stock sheet opens above the shell FABs and search bar', (
    tester,
  ) async {
    await pumpCoffeeDiary(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Stock'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    expect(find.byType(StockFiltersSheet), findsOneWidget);

    // Whatever the shell draws must not receive touches that land on it
    // while the sheet is open: the sheet covers the whole shell.
    final shellParts = [
      ...find.byType(FloatingActionButton).evaluate(),
      ...find.byType(TextField).evaluate(),
    ];
    expect(shellParts, isNotEmpty);
    for (final element in shellParts) {
      final box = element.renderObject! as RenderBox;
      final centre = box.localToGlobal(box.size.center(Offset.zero));
      final hit = tester.hitTestOnBinding(centre);
      expect(
        hit.path.any((entry) => entry.target == box),
        isFalse,
        reason: '${element.widget.runtimeType} is drawn over the sheet',
      );
    }
  });
}
